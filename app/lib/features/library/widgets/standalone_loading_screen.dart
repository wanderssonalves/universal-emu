import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/models/game_item.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';

/// Tela de carregamento em tela cheia sobreposta durante o boot de jogos pesados,
/// ocultando a interface inicial do emulador até o jogo assumir a tela cheia.
class StandaloneLoadingScreen extends StatefulWidget {
  final GameItem game;
  final ConsoleBrand brand;
  final String exePath;
  final String romPath;

  const StandaloneLoadingScreen({
    super.key,
    required this.game,
    required this.brand,
    required this.exePath,
    required this.romPath,
  });

  @override
  State<StandaloneLoadingScreen> createState() =>
      _StandaloneLoadingScreenState();
}

class _StandaloneLoadingScreenState extends State<StandaloneLoadingScreen> {
  static const MethodChannel _windowChannel =
      MethodChannel('universal_emu/window');
  Timer? _autoDismissTimer;
  Timer? _releaseTopTimer;
  Timer? _sessionPollTimer;
  DateTime? _startedAt;
  bool _sawActiveSession = false;
  String _status = 'Iniciando jogo...';
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _restoreWindowFocus() async {
    try {
      await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', false);
    } catch (_) {}
  }

  Future<void> _boot() async {
    try {
      await _windowChannel.invokeMethod<bool>('setFullscreen', true);
      await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', true);
    } catch (_) {}

    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;

    final ok = NativeBridge.instance
        .launchStandalone(widget.exePath, widget.romPath);
    if (!mounted) return;

    if (!ok) {
      try {
        await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', false);
      } catch (_) {}
      setState(() {
        _failed = true;
        _status = 'Não foi possível iniciar este jogo.';
      });
      return;
    }

    _startedAt = DateTime.now();
    setState(() => _status = 'Carregando shaders e entrando em tela cheia...');

    _releaseTopTimer = Timer(const Duration(seconds: 3), () async {
      try {
        await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', false);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _status =
              'Em execução • Segure Select + Start por 2s ou feche o emulador para voltar';
        });
      }
    });

    final initialPoll = NativeBridge.instance.pollStandaloneSession();
    if (initialPoll.status == -1) {
      // Fallback caso bridge.dll ainda não exponha emu_poll_standalone_session.
      _autoDismissTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) Navigator.of(context).pop(0);
      });
      return;
    }

    _sawActiveSession = initialPoll.status == 1;
    _sessionPollTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) async {
        if (!mounted) return;
        final poll = NativeBridge.instance.pollStandaloneSession();
        if (poll.status == 1) {
          _sawActiveSession = true;
          return;
        }
        if (poll.status == 0 || (_sawActiveSession && poll.status == -1)) {
          _sessionPollTimer?.cancel();
          _releaseTopTimer?.cancel();
          final fallbackElapsed = _startedAt != null
              ? DateTime.now().difference(_startedAt!).inSeconds
              : 0;
          final elapsed =
              poll.elapsedSeconds > 0 ? poll.elapsedSeconds : fallbackElapsed;
          await _restoreWindowFocus();
          if (mounted) {
            Navigator.of(context).pop(elapsed);
          }
        }
      },
    );
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _releaseTopTimer?.cancel();
    _sessionPollTimer?.cancel();
    _windowChannel
        .invokeMethod<bool>('setAlwaysOnTop', false)
        .catchError((_) => false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cover = widget.game.coverPath;
    final hasCover =
        !kIsWeb && cover != null && cover.isNotEmpty && File(cover).existsSync();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (hasCover)
            Opacity(
              opacity: 0.16,
              child: Image.file(
                File(cover),
                fit: BoxFit.cover,
              ),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 0.9,
                colors: [
                  AppColors.bg.withValues(alpha: 0.55),
                  AppColors.bg.withValues(alpha: 0.96),
                ],
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasCover)
                  ClipRRect(
                    borderRadius: Radii.mdAll,
                    child: Image.file(
                      File(cover),
                      width: 170,
                      height: 230,
                      fit: BoxFit.cover,
                    ),
                  )
                else
                  ConsoleLogo(brand: widget.brand, size: 84, showCode: true),
                const SizedBox(height: Spacing.xl),
                Text(
                  widget.game.title,
                  textAlign: TextAlign.center,
                  style: AppTypography.h2.copyWith(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  widget.brand.deviceName,
                  style: AppTypography.mono.copyWith(
                    fontSize: 12,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                if (!_failed) ...[
                  const SizedBox(
                    width: 240,
                    child: LinearProgressIndicator(
                      color: AppColors.accent,
                      backgroundColor: AppColors.surfaceAlt,
                      minHeight: 4,
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                ],
                Text(
                  _status,
                  style: AppTypography.caption.copyWith(
                    color: _failed ? AppColors.danger : AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(_failed ? 'Voltar' : 'Ocultar tela de carregamento'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
