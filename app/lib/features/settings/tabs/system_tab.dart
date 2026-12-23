part of '../settings_screen.dart';

extension _SettingsSystemTab on _SettingsScreenState {
  Future<void> _clearCoverCache() async {
    if (kIsWeb) return;
    var removed = 0;
    try {
      final dir = Directory(NativeBridge.instance.coversDir);
      if (dir.existsSync()) {
        for (final entity in dir.listSync(recursive: true)) {
          if (entity is File && entity.path.toLowerCase().endsWith('.png')) {
            entity.deleteSync();
            removed++;
          }
        }
      }
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Cache de capas limpo ($removed arquivos removidos).'),
        ),
      );
    }
  }

  Future<void> _openLogViewerDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => LogViewerDialog(
        onExportDiagnostic: _openDiagnosticExportDialog,
      ),
    );
  }

  Future<void> _openDiagnosticExportDialog() async {
    final report = DiagnosticExporter.buildSanitizedReport(
      bridgeAvailable: NativeBridge.instance.isAvailable,
      logLevel: _logLevel,
      globalAspect: _globalAspect,
      globalFilter: _globalFilter,
      autoSaveLoad: _autoSaveLoad,
      vsyncEnabled: _vsyncEnabled,
      rewindEnabled: _rewindEnabled,
      hardwareAccel: _hardwareAccel,
      audioLatencyMs: _audioLatencyMs,
      audioSampleRate: _audioSampleRate,
      switchBackend: 'ryujinx',
      switchResWidth: 1280,
      switchResHeight: 720,
      switchDocked: true,
      switchMotorReady: _switchMotorReady,
      switchFwVersion: _switchFwVersion,
      hasProdKeys: _hasProdKeys,
      hasTitleKeys: _hasTitleKeys,
      biosStatuses: {
        for (final b in _biosEntries) b.fileName: b.status.name,
      },
      romFolderCount: _romFolders.length,
    );

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => DiagnosticExportDialog(report: report),
    );
  }

  Widget _buildTechnicalTab() {
    final l10n = AppLocalizations.of(context);
    final paths = <(String, String)>[
      ('Raiz de Dados', NativeBridge.instance.dataRootDir),
      ('Motores (Cores)', NativeBridge.instance.coresDir),
      ('BIOS / Firmware', NativeBridge.instance.biosDir),
      ('Saves & States', NativeBridge.instance.savesDir),
      ('Cache de Capas', NativeBridge.instance.coversDir),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.xs,
        Spacing.xl,
        Spacing.xl,
      ),
      children: [
        // Vídeo & Renderização
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.display_settings_outlined,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    SizedBox(width: Spacing.sm),
                    Expanded(
                      child: Text(
                        'Vídeo & Renderização',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.h3,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                _EdenDropdownRow<String>(
                  label: 'Proporção de Tela Padrão',
                  value: _globalAspect,
                  items: const [
                    DropdownMenuItem(
                      value: 'original',
                      child: Text('Original (4:3)'),
                    ),
                    DropdownMenuItem(
                      value: 'widescreen',
                      child: Text('Widescreen (16:9)'),
                    ),
                    DropdownMenuItem(
                      value: 'pixelPerfect',
                      child: Text('Pixel Perfect'),
                    ),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    _updateState(() => _globalAspect = v);
                    await _saveSettings();
                  },
                ),
                const SizedBox(height: Spacing.sm),
                _EdenDropdownRow<String>(
                  label: 'Shader / Filtro de Imagem',
                  value: _globalFilter,
                  items: const [
                    DropdownMenuItem(
                      value: 'crisp',
                      child: Text('Nítido (Nearest)'),
                    ),
                    DropdownMenuItem(
                      value: 'crtScanlines',
                      child: Text('CRT Scanlines'),
                    ),
                    DropdownMenuItem(value: 'lcdGrid', child: Text('LCD Grid')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    _updateState(() => _globalFilter = v);
                    await _saveSettings();
                  },
                ),
                const SizedBox(height: Spacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('V-Sync (Sincronização Vertical)'),
                  subtitle: Text(
                    'Sincroniza quadros a 60 Hz para evitar tearing.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  value: _vsyncEnabled,
                  onChanged: (v) async {
                    _updateState(() => _vsyncEnabled = v);
                    await _saveSettings();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aceleração de Hardware (OpenGL HW Render)'),
                  subtitle: Text(
                    _isAndroid
                        ? 'Habilita contexto OpenGL ES para cores 3D (N64, PSP, Dreamcast, 3DS).'
                        : 'Habilita contexto OpenGL offscreen para cores 3D (N64, Wii U, PS3, Vita).',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  value: _hardwareAccel,
                  onChanged: (v) async {
                    _updateState(() => _hardwareAccel = v);
                    await _saveSettings();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aceleração Hardware (N64 / PSP — OpenGL)'),
                  subtitle: Text(
                    _hwAccelN64Psp
                        ? 'Desempenho (GLideN64 / PPSSPP Hardware OpenGL)'
                        : 'Compatibilidade máxima (Angrylion / PPSSPP Software)',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  value: _hwAccelN64Psp,
                  onChanged: (v) async {
                    _updateState(() => _hwAccelN64Psp = v);
                    NativeBridge.instance.setHwAccel(v);
                    await _saveSettings();
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),

        // Áudio
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.graphic_eq,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    SizedBox(width: Spacing.sm),
                    Text('Áudio', style: AppTypography.h3),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final label = Text(
                      'Volume Master: ${(_masterVolume * 100).round()}%',
                      style: AppTypography.body.copyWith(fontSize: 13),
                    );
                    final slider = Slider(
                      value: _masterVolume,
                      min: 0.0,
                      max: 1.0,
                      divisions: 20,
                      activeColor: AppColors.accent,
                      onChanged: (v) {
                        _updateState(() => _masterVolume = v);
                        NativeBridge.instance.setVolume(v);
                      },
                      onChangeEnd: (_) => _saveSettings(),
                    );
                    if (constraints.maxWidth < 460) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [label, slider],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: label),
                        SizedBox(width: 240, child: slider),
                      ],
                    );
                  },
                ),
                const SizedBox(height: Spacing.sm),
                _EdenDropdownRow<int>(
                  label: 'Latência do Buffer de Áudio',
                  value: _audioLatencyMs,
                  items: const [
                    DropdownMenuItem(value: 32, child: Text('Baixa (32 ms)')),
                    DropdownMenuItem(value: 64, child: Text('Padrão (64 ms)')),
                    DropdownMenuItem(value: 128, child: Text('Segura (128 ms)')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    _updateState(() => _audioLatencyMs = v);
                    await _saveSettings();
                  },
                ),
                const SizedBox(height: Spacing.sm),
                _EdenDropdownRow<int>(
                  label: 'Taxa de Amostragem',
                  value: _audioSampleRate,
                  items: const [
                    DropdownMenuItem(value: 44100, child: Text('44.100 Hz')),
                    DropdownMenuItem(value: 48000, child: Text('48.000 Hz')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    _updateState(() => _audioSampleRate = v);
                    await _saveSettings();
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),

        // Emulação, Logs & Diretórios Técnicos
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(
                      Icons.terminal,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const Text(
                      'Sistema, Diagnóstico & Caminhos',
                      style: AppTypography.h3,
                    ),
                    StatusBadge(
                      label: NativeBridge.instance.isAvailable
                          ? (_isAndroid ? 'libbridge.so OK' : 'bridge.dll OK')
                          : 'Bridge indisponível',
                      variant: NativeBridge.instance.isAvailable
                          ? BadgeVariant.success
                          : BadgeVariant.danger,
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Rebobinar (Rewind) em memória'),
                  subtitle: Text(
                    'Permite voltar alguns segundos durante o jogo (consome RAM extra).',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  value: _rewindEnabled,
                  onChanged: (v) async {
                    _updateState(() => _rewindEnabled = v);
                    await _saveSettings();
                  },
                ),
                const SizedBox(height: Spacing.sm),
                _EdenDropdownRow<String>(
                  label: 'Nível de Log do Motor',
                  value: _logLevel,
                  items: const [
                    DropdownMenuItem(
                      value: 'error',
                      child: Text('Apenas Erros'),
                    ),
                    DropdownMenuItem(value: 'warn', child: Text('Avisos')),
                    DropdownMenuItem(
                      value: 'info',
                      child: Text('Info (Padrão)'),
                    ),
                    DropdownMenuItem(
                      value: 'debug',
                      child: Text('Debug Verboso'),
                    ),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    _updateState(() => _logLevel = v);
                    await _saveSettings();
                  },
                ),
                const Divider(height: 24, color: AppColors.borderSubtle),
                for (final p in paths) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            p.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            p.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.mono.copyWith(fontSize: 11.5),
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        TextButton.icon(
                          onPressed: () => NativeBridge.instance
                              .openFolderInExplorer(p.$2),
                          icon: const Icon(Icons.folder_open, size: 15),
                          label: const Text('Abrir'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: Spacing.md),
                Wrap(
                  spacing: Spacing.md,
                  runSpacing: Spacing.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _clearCoverCache,
                      icon: const Icon(
                        Icons.cleaning_services_outlined,
                        size: 16,
                      ),
                      label: const Text('Limpar Cache de Capas'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _backingUpSaves ? null : _backupSavesZip,
                      icon: const Icon(Icons.archive_outlined, size: 16),
                      label: Text(
                        _backingUpSaves
                            ? 'Gerando .zip...'
                            : 'Backup de Saves (.zip)',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openLogViewerDialog,
                      icon: const Icon(Icons.terminal_rounded, size: 16),
                      label: const Text('Ver Logs do Sistema'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openDiagnosticExportDialog,
                      icon: const Icon(Icons.bug_report_outlined, size: 16),
                      label: const Text('Exportar diagnóstico'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),

        // Sobre & Atualizações (GitHub Releases)
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Text(
                      l10n?.settingsAboutTitle ?? 'Sobre o Universal Emu',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.h3,
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: Radii.smAll,
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: Text(
                      'v${_SettingsScreenState._currentAppVersion}',
                      style: AppTypography.mono.copyWith(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                l10n?.settingsAboutSubtitle ??
                    'Hub modular de emulação com libretro, RetroAchievements e emuladores standalone.',
                style: AppTypography.caption
                    .copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: Spacing.md),
              if (_updateAvailable && _latestReleaseUrl != null) ...[
                Container(
                  padding: const EdgeInsets.all(Spacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.12),
                    borderRadius: Radii.smAll,
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final info = Row(
                            children: [
                              const Icon(
                                Icons.system_update_alt_rounded,
                                size: 20,
                                color: AppColors.accent,
                              ),
                              const SizedBox(width: Spacing.sm),
                              Expanded(
                                child: Text(
                                  _updateStatusMessage ??
                                      '${l10n?.settingsUpdateAvailable ?? 'Nova versão disponível'} ${_latestReleaseVersion ?? ''}',
                                  style: AppTypography.body
                                      .copyWith(fontSize: 13),
                                ),
                              ),
                            ],
                          );
                          final action = FilledButton.icon(
                            onPressed: () =>
                                _openReleaseUrl(_latestReleaseUrl!),
                            icon: Icon(
                              _isAndroid
                                  ? Icons.download_rounded
                                  : Icons.open_in_new_rounded,
                              size: 15,
                            ),
                            label: Text(
                              _isAndroid
                                  ? (l10n?.settingsDownloadApk ?? 'Baixar APK')
                                  : (l10n?.settingsOpenRelease ??
                                      'Abrir Release'),
                            ),
                          );
                          if (constraints.maxWidth < 420) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                info,
                                const SizedBox(height: Spacing.sm),
                                action,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: info),
                              const SizedBox(width: Spacing.sm),
                              action,
                            ],
                          );
                        },
                      ),
                      if (_latestReleaseChangelog != null &&
                          _latestReleaseChangelog!.isNotEmpty) ...[
                        const SizedBox(height: Spacing.sm),
                        Text(
                          l10n?.settingsChangelog ?? 'Novidades da versão',
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: Spacing.xxs),
                        Text(
                          _latestReleaseChangelog!,
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption
                              .copyWith(color: AppColors.textMuted),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.sm),
              ] else if (_updateStatusMessage != null) ...[
                Text(
                  _updateStatusMessage!,
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: Spacing.sm),
              ],
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: _checkingUpdates ? null : _checkForUpdates,
                    icon: _checkingUpdates
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.update_rounded, size: 16),
                    label: Text(
                      _checkingUpdates
                          ? (l10n?.settingsCheckingUpdates ?? 'Verificando...')
                          : (l10n?.settingsCheckUpdates ??
                              'Verificar Atualizações'),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CreditsLicensesScreen(
                            appVersion: _SettingsScreenState._currentAppVersion,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.balance_rounded, size: 16),
                    label: Text(
                      l10n?.settingsCreditsLicensesButton ??
                          'Créditos & Licenças Open-Source',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
