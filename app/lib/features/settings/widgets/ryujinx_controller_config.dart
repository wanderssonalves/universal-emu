import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import 'ryujinx_config_model.dart';

part 'ryujinx_controller_sections.dart';
part 'ryujinx_pro_controller_painter.dart';

/// Tela de configuração de controle inspirada fielmente no layout 3-colunas do Ryujinx:
/// Player/Profile/Input Device/Controller Type no topo, ombros/sticks/D-Pad/botões nas laterais,
/// silhueta Pro Controller + círculos de zona morta dos analógicos + Trigger Threshold + Motion/Rumble/LED no centro.
class RyujinxControllerConfig extends StatefulWidget {
  final Map<String, String> initialBindings;
  final ValueChanged<Map<String, String>> onSaveBindings;

  const RyujinxControllerConfig({
    super.key,
    required this.initialBindings,
    required this.onSaveBindings,
  });

  @override
  State<RyujinxControllerConfig> createState() =>
      _RyujinxControllerConfigState();
}

class _RyujinxControllerConfigState extends State<RyujinxControllerConfig> {
  String _player = 'Jogador 1';
  String _profile = 'Padrão';
  String _inputDevice = 'Teclado';
  String _controllerType = 'Pro Controller';
  List<({int port, String name})> _connectedDevices = const [];
  final Map<int, String> _playerAssignments = <int, String>{};

  late Map<String, String> _map;
  String? _listeningKey;
  Timer? _liveTimer;
  int _liveMask = 0;
  double _liveLx = 0.0;
  double _liveLy = 0.0;
  double _liveRx = 0.0;
  double _liveRy = 0.0;

  RyujinxStickConfig _leftStick = const RyujinxStickConfig();
  RyujinxStickConfig _rightStick = const RyujinxStickConfig();

  double _triggerThreshold = 0.50;
  bool _motion = true;
  bool _rumble = false;
  bool _led = false;
  bool _confirmReset = false;

  void _updateState(VoidCallback fn) => setState(fn);

  int get _playerPort {
    final idx = RyujinxConfigModel.players.indexOf(_player);
    return idx >= 0 ? idx : 0;
  }

  int? get _selectedPort {
    for (final d in _connectedDevices) {
      if (d.name == _inputDevice) return d.port;
    }
    return null;
  }

  List<String> get _deviceOptions {
    final opts = <String>[
      'Desativado',
      'Teclado',
      ..._connectedDevices.map((d) => d.name),
    ];
    final saved = _playerAssignments[_playerPort];
    if (saved != null && saved.isNotEmpty && !opts.contains(saved)) {
      opts.add(saved);
    }
    return opts;
  }

  String _resolveDeviceForPort(int port, {bool autoSelectFirst = false}) {
    final saved = _playerAssignments[port];
    if (saved != null && saved.isNotEmpty) {
      return saved;
    }
    if (autoSelectFirst && port == 0 && _connectedDevices.isNotEmpty) {
      return _connectedDevices.first.name;
    }
    return 'Teclado';
  }

  void _refreshDevices({bool autoSelectFirst = false}) {
    final devs = NativeBridge.instance.listInputDevices();
    final savedAssignments = NativeBridge.instance.getPlayerAssignments();
    setState(() {
      _connectedDevices = devs;
      _playerAssignments
        ..clear()
        ..addAll(savedAssignments);
      final resolved = _resolveDeviceForPort(
        _playerPort,
        autoSelectFirst: autoSelectFirst,
      );
      final options = _deviceOptions;
      if (options.contains(resolved)) {
        _inputDevice = resolved;
      } else {
        _inputDevice = devs.isNotEmpty ? devs.first.name : 'Teclado';
      }
    });
  }

  void _onPlayerChanged(String player) {
    setState(() {
      _player = player;
      _inputDevice = _resolveDeviceForPort(_playerPort);
    });
  }

  void _onDeviceChanged(String device) {
    final port = _playerPort;
    final persistedName =
        (device == 'Desativado' || device == 'Teclado') ? '' : device;
    setState(() {
      _inputDevice = device;
      if (persistedName.isEmpty) {
        _playerAssignments.remove(port);
      } else {
        _playerAssignments[port] = persistedName;
      }
    });
    NativeBridge.instance.setPlayerAssignment(port, persistedName);
  }

  @override
  void initState() {
    super.initState();
    _map = Map<String, String>.from(RyujinxConfigModel.defaultBindings)
      ..addAll(widget.initialBindings);
    _refreshDevices(autoSelectFirst: true);
    _liveTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (!mounted) return;
      final port = _selectedPort;
      final int mask;
      final double lx, ly, rx, ry;
      if (port != null) {
        mask = NativeBridge.instance.pollPortGamepad(port);
        (lx, ly, rx, ry) = NativeBridge.instance.pollPortSticks(port);
      } else {
        mask = 0;
        lx = 0.0;
        ly = 0.0;
        rx = 0.0;
        ry = 0.0;
      }
      if (mask != _liveMask ||
          (lx - _liveLx).abs() > 0.02 ||
          (ly - _liveLy).abs() > 0.02 ||
          (rx - _liveRx).abs() > 0.02 ||
          (ry - _liveRy).abs() > 0.02) {
        setState(() {
          _liveMask = mask;
          _liveLx = lx;
          _liveLy = ly;
          _liveRx = rx;
          _liveRy = ry;
        });
      }
    });
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  Future<void> _captureBinding(String key) async {
    setState(() => _listeningKey = key);
    final focusNode = FocusNode();
    Timer? padPoll;
    final port = _selectedPort;
    final initialMask = port != null
        ? (NativeBridge.instance.pollPortGamepad(port) & 0xFFFF)
        : 0;

    final captured = await showDialog<String>(
      context: context,
      builder: (ctx) {
        if (port != null) {
          padPoll ??= Timer.periodic(const Duration(milliseconds: 30), (t) {
            final cur = NativeBridge.instance.pollPortGamepad(port) & 0xFFFF;
            final newlyPressed = cur & ~initialMask;
            if (newlyPressed != 0) {
              t.cancel();
              for (final e in RyujinxConfigModel.gamepadBitNames.entries) {
                if ((newlyPressed & (1 << e.key)) != 0) {
                  Navigator.of(ctx).pop(e.value);
                  return;
                }
              }
            }
          });
        }

        return KeyboardListener(
          focusNode: focusNode,
          autofocus: true,
          onKeyEvent: (event) {
            if (event is KeyDownEvent) {
              final label = event.logicalKey.keyLabel.isNotEmpty
                  ? event.logicalKey.keyLabel.toUpperCase()
                  : event.logicalKey.debugName ?? 'KEY';
              Navigator.of(ctx).pop(label);
            }
          },
          child: AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: Radii.mdAll,
              side: const BorderSide(color: AppColors.border),
            ),
            title: Text('Mapear "$key"', style: AppTypography.title),
            content: Text(
              'Pressione qualquer botão no controle OU tecla no teclado...',
              style: AppTypography.bodyMuted.copyWith(fontSize: 13),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        );
      },
    );
    padPoll?.cancel();
    focusNode.dispose();
    if (mounted) {
      setState(() {
        _listeningKey = null;
        if (captured != null && captured.isNotEmpty) {
          _map[key] = captured;
        }
      });
    }
  }

  void _resetAll() {
    setState(() {
      _map = Map<String, String>.from(RyujinxConfigModel.defaultBindings);
      _leftStick = const RyujinxStickConfig();
      _rightStick = const RyujinxStickConfig();
      _triggerThreshold = 0.50;
      _motion = true;
      _rumble = false;
      _led = false;
      _confirmReset = false;
    });
    widget.onSaveBindings(Map<String, String>.from(_map));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Configurações de controle restauradas para o padrão.'),
      ),
    );
  }

  void _applyAndSave() {
    for (var port = 0; port < 4; port++) {
      NativeBridge.instance.setPlayerAssignment(
        port,
        _playerAssignments[port] ?? '',
      );
    }
    widget.onSaveBindings(Map<String, String>.from(_map));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Mapeamento e controles por jogador salvos com sucesso!'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 960;

    return Column(
      children: [
        _buildTopHeaderBar(),
        const SizedBox(height: 12),
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 26, child: _buildLeftColumn()),
              const SizedBox(width: 12),
              Expanded(flex: 48, child: _buildCenterColumn()),
              const SizedBox(width: 12),
              Expanded(flex: 26, child: _buildRightColumn()),
            ],
          )
        else
          Column(
            children: [
              _buildCenterColumn(),
              const SizedBox(height: 12),
              _buildLeftColumn(),
              const SizedBox(height: 12),
              _buildRightColumn(),
            ],
          ),
        const SizedBox(height: 14),
        _buildBottomBar(),
      ],
    );
  }

  Widget _buildTopHeaderBar() {
    return Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 560;
          final playerField = Row(
            children: [
              SizedBox(
                width: 82,
                child: Text(
                  'Jogador',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
              ),
              Expanded(
                child: _dropdown(
                  value: _player,
                  items: RyujinxConfigModel.players,
                  onChanged: _onPlayerChanged,
                ),
              ),
            ],
          );
          final profileField = Row(
            children: [
              SizedBox(
                width: isNarrow ? 82 : 64,
                child: Text(
                  'Perfil',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
              ),
              Expanded(
                child: _dropdown(
                  value: _profile,
                  items: RyujinxConfigModel.profiles,
                  onChanged: (v) => setState(() => _profile = v),
                ),
              ),
              const SizedBox(width: Spacing.sm),
              _squareIconBtn(
                Icons.save_outlined,
                'Salvar perfil',
                _applyAndSave,
              ),
            ],
          );
          final deviceField = Row(
            children: [
              SizedBox(
                width: 82,
                child: Text(
                  'Dispositivo',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
              ),
              Expanded(
                child: _dropdown(
                  value: _deviceOptions.contains(_inputDevice)
                      ? _inputDevice
                      : _deviceOptions.first,
                  items: _deviceOptions,
                  onChanged: _onDeviceChanged,
                ),
              ),
              const SizedBox(width: Spacing.sm),
              _squareIconBtn(
                Icons.refresh_rounded,
                'Atualizar dispositivos',
                () => _refreshDevices(),
              ),
            ],
          );
          final typeField = Row(
            children: [
              SizedBox(
                width: isNarrow ? 82 : 64,
                child: Text(
                  'Tipo',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
              ),
              Expanded(
                child: _dropdown(
                  value: _controllerType,
                  items: RyujinxConfigModel.controllerTypes,
                  onChanged: (v) => setState(() => _controllerType = v),
                ),
              ),
            ],
          );

          if (isNarrow) {
            return Column(
              children: [
                playerField,
                const SizedBox(height: Spacing.sm),
                profileField,
                const SizedBox(height: Spacing.sm),
                deviceField,
                const SizedBox(height: Spacing.sm),
                typeField,
              ],
            );
          }

          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: playerField),
                  const SizedBox(width: Spacing.lg),
                  Expanded(child: profileField),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              Row(
                children: [
                  Expanded(child: deviceField),
                  const SizedBox(width: Spacing.lg),
                  Expanded(child: typeField),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final resetBtn = OutlinedButton(
            onPressed: _confirmReset ? _resetAll : null,
            child: const Text('Resetar Ajustes'),
          );
          final checkRow = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: _confirmReset,
                activeColor: AppColors.accent,
                checkColor: AppColors.onAccent,
                onChanged: (v) => setState(() => _confirmReset = v ?? false),
              ),
              Flexible(
                child: Text(
                  'Quero resetar minhas configurações.',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
              ),
            ],
          );
          final saveBtn = FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
            ),
            onPressed: _applyAndSave,
            child: const Text('Aplicar & Salvar'),
          );
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                checkRow,
                const SizedBox(height: Spacing.xs),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  alignment: WrapAlignment.end,
                  children: [resetBtn, saveBtn],
                ),
              ],
            );
          }
          return Row(
            children: [
              resetBtn,
              const SizedBox(width: Spacing.sm),
              Expanded(child: checkRow),
              const SizedBox(width: Spacing.sm),
              saveBtn,
            ],
          );
        },
      ),
    );
  }
}
