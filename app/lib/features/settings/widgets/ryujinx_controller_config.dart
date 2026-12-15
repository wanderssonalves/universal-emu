import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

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

  static const List<String> _players = [
    'Jogador 1',
    'Jogador 2',
    'Jogador 3',
    'Jogador 4',
  ];

  int get _playerPort {
    final idx = _players.indexOf(_player);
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

  late Map<String, String> _map;
  String? _listeningKey;
  Timer? _liveTimer;
  int _liveMask = 0;
  double _liveLx = 0.0;
  double _liveLy = 0.0;
  double _liveRx = 0.0;
  double _liveRy = 0.0;

  // Left stick config
  bool _lInvertX = false;
  bool _lInvertY = false;
  bool _lRotate90 = false;
  double _lDeadzone = 0.10;
  double _lRange = 1.00;

  // Right stick config
  bool _rInvertX = false;
  bool _rInvertY = false;
  bool _rRotate90 = false;
  double _rDeadzone = 0.10;
  double _rRange = 1.00;

  // Center options
  double _triggerThreshold = 0.50;
  bool _motion = true;
  bool _rumble = false;
  bool _led = false;
  bool _confirmReset = false;

  static const Map<String, String> _defaults = {
    'ZL': 'Left Trigger (Q)',
    'L': 'Left Shoulder (Q)',
    '-': 'Select (Shift)',
    'ZR': 'Right Trigger (E)',
    'R': 'Right Shoulder (E)',
    '+': 'Start (Enter)',
    'L Stick Button': 'L3',
    'Left Stick': 'WASD / Left Stick',
    'R Stick Button': 'R3',
    'Right Stick': 'Right Stick',
    'Up': 'Up / W',
    'Down': 'Down / S',
    'Left': 'Left / A',
    'Right': 'Right / D',
    'A': 'X / Botão A',
    'B': 'Z / Botão B',
    'X': 'V / Botão X',
    'Y': 'C / Botão Y',
  };

  @override
  void initState() {
    super.initState();
    _map = Map<String, String>.from(_defaults)..addAll(widget.initialBindings);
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
            const names = {
              0: 'Pad B / Cruz',
              1: 'Pad Y / Quadrado',
              2: 'Pad Select / Share',
              3: 'Pad Start / Options',
              4: 'D-Pad Cima',
              5: 'D-Pad Baixo',
              6: 'D-Pad Esquerda',
              7: 'D-Pad Direita',
              8: 'Pad A / Círculo',
              9: 'Pad X / Triângulo',
              10: 'Pad L1',
              11: 'Pad R1',
              12: 'Pad L2',
              13: 'Pad R2',
            };
            for (final e in names.entries) {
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
      _map = Map<String, String>.from(_defaults);
      _lInvertX = false;
      _lInvertY = false;
      _lRotate90 = false;
      _lDeadzone = 0.10;
      _lRange = 1.00;
      _rInvertX = false;
      _rInvertY = false;
      _rRotate90 = false;
      _rDeadzone = 0.10;
      _rRange = 1.00;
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
        // Top header bar (Player, Profile, Input Device, Controller Type)
        Container(
          padding: const EdgeInsets.all(Spacing.md),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 560;
              final playerField = Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text('Jogador',
                        style: AppTypography.caption
                            .copyWith(color: AppColors.textMuted)),
                  ),
                  Expanded(
                    child: _dropdown(
                      value: _player,
                      items: _players,
                      onChanged: _onPlayerChanged,
                    ),
                  ),
                ],
              );
              final profileField = Row(
                children: [
                  SizedBox(
                    width: isNarrow ? 82 : 64,
                    child: Text('Perfil',
                        style: AppTypography.caption
                            .copyWith(color: AppColors.textMuted)),
                  ),
                  Expanded(
                    child: _dropdown(
                      value: _profile,
                      items: const ['Padrão', 'Portátil', 'Arcade'],
                      onChanged: (v) => setState(() => _profile = v),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  _squareIconBtn(
                      Icons.save_outlined, 'Salvar perfil', _applyAndSave),
                ],
              );
              final deviceField = Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: Text('Dispositivo',
                        style: AppTypography.caption
                            .copyWith(color: AppColors.textMuted)),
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
                    child: Text('Tipo',
                        style: AppTypography.caption
                            .copyWith(color: AppColors.textMuted)),
                  ),
                  Expanded(
                    child: _dropdown(
                      value: _controllerType,
                      items: const [
                        'Pro Controller',
                        'Gamepad Clássico',
                        'Portátil (GBA/PSP)',
                      ],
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
        ),
        const SizedBox(height: 12),

        // 3-Column Ryujinx Body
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

        // Bottom Bar (Reset Settings + Checkbox | Aplicar / Salvar)
        Container(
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
                    onChanged: (v) =>
                        setState(() => _confirmReset = v ?? false),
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
        ),
      ],
    );
  }

  Widget _buildLeftColumn() {
    return Column(
      children: [
        _sectionCard(
          child: Column(
            children: [
              _bindRow('ZL', _map['ZL'] ?? 'Left Trigger'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _bindRow('L', _map['L'] ?? 'L')),
                  const SizedBox(width: 6),
                  Expanded(child: _bindRow('-', _map['-'] ?? 'Select')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'Analógico Esquerdo',
          child: Column(
            children: [
              _bindRow('Botão', _map['L Stick Button'] ?? 'L3', keyName: 'L Stick Button'),
              const SizedBox(height: 6),
              _bindRow('Stick', _map['Left Stick'] ?? 'Left Stick', keyName: 'Left Stick'),
              const Divider(height: 18),
              _checkRow('Inverter Eixo X', _lInvertX, (v) => setState(() => _lInvertX = v)),
              _checkRow('Inverter Eixo Y', _lInvertY, (v) => setState(() => _lInvertY = v)),
              _checkRow('Girar 90° Horário', _lRotate90, (v) => setState(() => _lRotate90 = v)),
              const Divider(height: 16),
              _sliderRow('Zona Morta', _lDeadzone, 0.0, 0.5, (v) => setState(() => _lDeadzone = v)),
              _sliderRow('Alcance', _lRange, 0.5, 1.5, (v) => setState(() => _lRange = v)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'Direcional (D-Pad)',
          child: Column(
            children: [
              _bindRow('Cima', _map['Up'] ?? 'Up', keyName: 'Up'),
              const SizedBox(height: 6),
              _bindRow('Baixo', _map['Down'] ?? 'Down', keyName: 'Down'),
              const SizedBox(height: 6),
              _bindRow('Esquerda', _map['Left'] ?? 'Left', keyName: 'Left'),
              const SizedBox(height: 6),
              _bindRow('Direita', _map['Right'] ?? 'Right', keyName: 'Right'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCenterColumn() {
    return Column(
      children: [
        _sectionCard(
          child: Column(
            children: [
              SizedBox(
                height: 250,
                width: double.infinity,
                child: CustomPaint(
                  painter: _ProControllerPainter(
                    highlightedButton: _listeningKey,
                    liveMask: _liveMask,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Two analog stick deadzone/range visualizers (live movement!)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _stickVisualizer(_lDeadzone, 'L', _liveLx, _liveLy),
                  const SizedBox(width: 28),
                  _stickVisualizer(_rDeadzone, 'R', _liveRx, _liveRy),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'Limite de Gatilho (Trigger Threshold)',
          child: _sliderRow(
            '',
            _triggerThreshold,
            0.05,
            0.95,
            (v) => setState(() => _triggerThreshold = v),
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          child: Row(
            children: [
              Expanded(
                child: _featureToggle('Motion', _motion, (v) => setState(() => _motion = v)),
              ),
              Container(width: 1, height: 48, color: AppColors.borderSubtle),
              Expanded(
                child: _featureToggle('Rumble', _rumble, (v) => setState(() => _rumble = v)),
              ),
              Container(width: 1, height: 48, color: AppColors.borderSubtle),
              Expanded(
                child: _featureToggle('LED', _led, (v) => setState(() => _led = v)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRightColumn() {
    return Column(
      children: [
        _sectionCard(
          child: Column(
            children: [
              _bindRow('ZR', _map['ZR'] ?? 'Right Trigger'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _bindRow('+', _map['+'] ?? 'Start')),
                  const SizedBox(width: 6),
                  Expanded(child: _bindRow('R', _map['R'] ?? 'R')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'Botões',
          child: Column(
            children: [
              _bindRow('A', _map['A'] ?? 'A'),
              const SizedBox(height: 6),
              _bindRow('B', _map['B'] ?? 'B'),
              const SizedBox(height: 6),
              _bindRow('X', _map['X'] ?? 'X'),
              const SizedBox(height: 6),
              _bindRow('Y', _map['Y'] ?? 'Y'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'Analógico Direito',
          child: Column(
            children: [
              _bindRow('Botão', _map['R Stick Button'] ?? 'R3', keyName: 'R Stick Button'),
              const SizedBox(height: 6),
              _bindRow('Stick', _map['Right Stick'] ?? 'Right Stick', keyName: 'Right Stick'),
              const Divider(height: 18),
              _checkRow('Inverter Eixo X', _rInvertX, (v) => setState(() => _rInvertX = v)),
              _checkRow('Inverter Eixo Y', _rInvertY, (v) => setState(() => _rInvertY = v)),
              _checkRow('Girar 90° Horário', _rRotate90, (v) => setState(() => _rRotate90 = v)),
              const Divider(height: 16),
              _sliderRow('Zona Morta', _rDeadzone, 0.0, 0.5, (v) => setState(() => _rDeadzone = v)),
              _sliderRow('Alcance', _rRange, 0.5, 1.5, (v) => setState(() => _rRange = v)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionCard({String? title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.md),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Column(
        children: [
          if (title != null) ...[
            Text(
              title,
              style: AppTypography.caption.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          child,
        ],
      ),
    );
  }

  Widget _bindRow(String label, String value, {String? keyName}) {
    final k = keyName ?? label;
    final active = _listeningKey == k;
    return Row(
      children: [
        SizedBox(
          width: 58,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
          ),
        ),
        Expanded(
          child: GestureDetector(
            onTap: () => _captureBinding(k),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: active ? AppColors.accentSoft : AppColors.surfaceAlt,
                  borderRadius: Radii.xsAll,
                  border: Border.all(
                    color: active ? AppColors.accent : AppColors.border,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  active ? '...' : value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: active ? AppColors.accent : AppColors.text,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _checkRow(String label, bool val, ValueChanged<bool> onChanged) {
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: val,
              activeColor: AppColors.accent,
              checkColor: AppColors.onAccent,
              onChanged: (v) => onChanged(v ?? false),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sliderRow(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Column(
      children: [
        if (label.isNotEmpty)
          Text(label,
              style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
        Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 6),
                ),
                child: Slider(
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  activeColor: AppColors.accent,
                  inactiveColor: AppColors.border,
                  onChanged: onChanged,
                ),
              ),
            ),
            SizedBox(
              width: 36,
              child: Text(
                value.toStringAsFixed(2).replaceAll('.', ','),
                style: AppTypography.mono.copyWith(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stickVisualizer(double deadzone, String label, double x, double y) {
    final dx = (x * 32).clamp(-32.0, 32.0);
    final dy = (y * 32).clamp(-32.0, 32.0);
    return Container(
      width: 78,
      height: 78,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surfaceAlt,
        border: Border.all(color: AppColors.border, width: 1.4),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 78 * deadzone.clamp(0.08, 0.9),
            height: 78 * deadzone.clamp(0.08, 0.9),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.45),
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(dx, dy),
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _featureToggle(String label, bool val, ValueChanged<bool> onChanged) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: val,
                activeColor: AppColors.accent,
                checkColor: AppColors.onAccent,
                onChanged: (v) => onChanged(v ?? false),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: Radii.xsAll,
            border: Border.all(color: AppColors.border),
          ),
          child: const Icon(Icons.settings,
              size: 14, color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _dropdown({
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.xsAll,
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: AppColors.surfaceAlt,
          style: AppTypography.caption.copyWith(
            fontSize: 12.5,
            color: AppColors.text,
          ),
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _squareIconBtn(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.xsAll,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: Radii.xsAll,
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 17, color: AppColors.textMuted),
        ),
      ),
    );
  }
}

class _ProControllerPainter extends CustomPainter {
  final String? highlightedButton;
  final int liveMask;

  _ProControllerPainter({this.highlightedButton, this.liveMask = 0});

  bool _pressed(int bit) => (liveMask & (1 << bit)) != 0;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 6;
    final w = size.width * 0.72;
    final h = size.height * 0.78;

    // Shoulders L / R
    final shoulderPaint = Paint()..color = AppColors.surfaceAlt;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(cx - w * 0.28, cy - h * 0.42),
            width: w * 0.28,
            height: h * 0.14),
        const Radius.circular(Radii.md),
      ),
      shoulderPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(cx + w * 0.28, cy - h * 0.42),
            width: w * 0.28,
            height: h * 0.14),
        const Radius.circular(Radii.md),
      ),
      shoulderPaint,
    );

    // Grips
    final gripPaint = Paint()..color = AppColors.surface;
    final leftGrip = Path()
      ..moveTo(cx - w * 0.44, cy - h * 0.18)
      ..quadraticBezierTo(cx - w * 0.54, cy + h * 0.28, cx - w * 0.44, cy + h * 0.46)
      ..quadraticBezierTo(cx - w * 0.34, cy + h * 0.54, cx - w * 0.24, cy + h * 0.32)
      ..lineTo(cx - w * 0.18, cy + h * 0.10)
      ..close();
    final rightGrip = Path()
      ..moveTo(cx + w * 0.44, cy - h * 0.18)
      ..quadraticBezierTo(cx + w * 0.54, cy + h * 0.28, cx + w * 0.44, cy + h * 0.46)
      ..quadraticBezierTo(cx + w * 0.34, cy + h * 0.54, cx + w * 0.24, cy + h * 0.32)
      ..lineTo(cx + w * 0.18, cy + h * 0.10)
      ..close();
    canvas.drawPath(leftGrip, gripPaint);
    canvas.drawPath(rightGrip, gripPaint);

    // Center Pro Controller body
    final body = Path()
      ..moveTo(cx - w * 0.36, cy - h * 0.38)
      ..quadraticBezierTo(cx, cy - h * 0.44, cx + w * 0.36, cy - h * 0.38)
      ..quadraticBezierTo(cx + w * 0.48, cy - h * 0.26, cx + w * 0.42, cy + h * 0.14)
      ..quadraticBezierTo(cx + w * 0.30, cy + h * 0.24, cx, cy + h * 0.22)
      ..quadraticBezierTo(cx - w * 0.30, cy + h * 0.24, cx - w * 0.42, cy + h * 0.14)
      ..quadraticBezierTo(cx - w * 0.48, cy - h * 0.26, cx - w * 0.36, cy - h * 0.38)
      ..close();
    canvas.drawPath(body, Paint()..color = AppColors.bg);
    canvas.drawPath(
      body,
      Paint()
        ..color = AppColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Left stick & Right stick (Pro Controller asymmetric layout)
    final stickFill = Paint()..color = AppColors.surfaceAlt;
    final stickRing = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final lStick = Offset(cx - w * 0.28, cy - h * 0.14);
    final rStick = Offset(cx + w * 0.12, cy + h * 0.04);
    for (final pt in [lStick, rStick]) {
      canvas.drawCircle(pt, h * 0.105, stickFill);
      canvas.drawCircle(pt, h * 0.105, stickRing);
    }

    // D-Pad
    final dpad = Offset(cx - w * 0.14, cy + h * 0.05);
    final dpadPaint = Paint()..color = AppColors.surfaceAlt;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: dpad, width: h * 0.24, height: h * 0.08),
        const Radius.circular(3),
      ),
      dpadPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: dpad, width: h * 0.08, height: h * 0.24),
        const Radius.circular(3),
      ),
      dpadPaint,
    );

    // Center small buttons (-, +, Capture, Home)
    final smallPaint = Paint()..color = AppColors.border;
    canvas.drawCircle(Offset(cx - w * 0.12, cy - h * 0.24), h * 0.032, smallPaint);
    canvas.drawCircle(Offset(cx + w * 0.12, cy - h * 0.24), h * 0.032, smallPaint);
    canvas.drawRect(
      Rect.fromCenter(
          center: Offset(cx - w * 0.06, cy - h * 0.12),
          width: h * 0.06,
          height: h * 0.06),
      smallPaint,
    );
    canvas.drawCircle(Offset(cx + w * 0.08, cy - h * 0.12), h * 0.038, smallPaint);

    // ABXY buttons (acendem em Ember ao vivo quando pressionados no controle)
    final btnR = h * 0.058;
    final abxy = Offset(cx + w * 0.28, cy - h * 0.14);
    final d = h * 0.11;
    Paint btnPaint(String name, int bit) => Paint()
      ..color = (highlightedButton == name || _pressed(bit))
          ? AppColors.accent
          : AppColors.surfaceAlt;

    canvas.drawCircle(abxy.translate(0, -d), btnR, btnPaint('X', 9));
    canvas.drawCircle(abxy.translate(d, 0), btnR, btnPaint('A', 8));
    canvas.drawCircle(abxy.translate(0, d), btnR, btnPaint('B', 0));
    canvas.drawCircle(abxy.translate(-d, 0), btnR, btnPaint('Y', 1));
  }

  @override
  bool shouldRepaint(covariant _ProControllerPainter oldDelegate) =>
      oldDelegate.highlightedButton != highlightedButton ||
      oldDelegate.liveMask != liveMask;
}
