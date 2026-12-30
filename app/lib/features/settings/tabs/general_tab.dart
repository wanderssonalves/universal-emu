part of '../settings_screen.dart';

extension _SettingsGeneralTab on _SettingsScreenState {
  String get _switchRootDir =>
      '${NativeBridge.instance.biosDir}${Platform.pathSeparator}switch';

  String get _switchSavesDir =>
      '$_switchRootDir${Platform.pathSeparator}bis${Platform.pathSeparator}user${Platform.pathSeparator}save';

  Future<void> _loadSwitchConfigAndStatus() async {
    if (!kIsWeb) {
      final sep = Platform.pathSeparator;
      final prodOk =
          File('$_switchRootDir${sep}system${sep}prod.keys').existsSync();
      final titleOk =
          File('$_switchRootDir${sep}system${sep}title.keys').existsSync();
      final motorOk = NativeBridge.instance.isCoreInstalled('ue_switch');
      if (mounted) {
        _updateState(() {
          _hasProdKeys = prodOk;
          _hasTitleKeys = titleOk;
          _switchMotorReady = motorOk;
        });
      }
      if (motorOk) {
        final fwVer = await NativeBridge.instance.getSwitchFirmwareVersion();
        if (mounted) {
          _updateState(() => _switchFwVersion = fwVer);
        }
      }
    }
  }

  Future<void> _importSwitchKey(String fileName) async {
    final path = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar $fileName (Nintendo Switch)',
    );
    if (path == null || path.isEmpty) return;
    final ok = await NativeBridge.instance.importSwitchKeyFile(path, fileName);
    await _loadSwitchConfigAndStatus();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            ok
                ? '$fileName importado com sucesso.'
                : 'Não foi possível importar $fileName.',
          ),
        ),
      );
    }
  }

  Future<void> _restoreSavesZip() async {
    final path = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar backup de saves (.zip)',
    );
    if (path == null || path.isEmpty) return;
    final ok = await NativeBridge.instance.importSavesZip(path);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            ok
                ? 'Backup de saves restaurado com sucesso.'
                : 'Não foi possível restaurar o backup (.zip). Verifique o arquivo selecionado.',
          ),
        ),
      );
    }
  }

  Future<void> _importSwitchFirmware({required bool fromZip}) async {
    final src = fromZip
        ? await NativeBridge.instance.pickSingleFile(
            title: 'Selecionar Firmware do Nintendo Switch (.zip)',
          )
        : await NativeBridge.instance.pickFolder();
    if (src == null || src.isEmpty) return;
    _updateState(() => _installingSwitchFw = true);
    final res = await NativeBridge.instance.installSwitchFirmware(src);
    await _loadSwitchConfigAndStatus();
    if (mounted) {
      _updateState(() => _installingSwitchFw = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            res.version != null
                ? 'Firmware Switch instalado: ${res.version}'
                : (res.error ?? 'Falha ao instalar firmware do Switch.'),
          ),
        ),
      );
    }
  }

  Widget _buildGeneralTab() {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.xs,
        Spacing.xl,
        Spacing.xl,
      ),
      children: [
        ListenableBuilder(
          listenable: LocaleController.instance,
          builder: (context, _) {
            final activeCode = LocaleController.instance.localeCode;
            return Container(
              padding: const EdgeInsets.all(Spacing.lg),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.language_rounded,
                          size: 18,
                          color: AppColors.accent,
                        ),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Text(
                            l10n?.settingsLanguageTitle ?? 'Idioma',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.title.copyWith(
                              fontSize: 14,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Spacing.xs),
                    Text(
                      l10n?.settingsLanguageSubtitle ??
                          'Altera o idioma da interface instantaneamente sem reiniciar o app.',
                      style: AppTypography.caption
                          .copyWith(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: Spacing.md),
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.sm,
                      children: [
                        for (final (code, label) in [
                          (
                            LocaleController.systemCode,
                            l10n?.settingsLanguageSystem ??
                                'Automático (Sistema)',
                          ),
                          (
                            LocaleController.ptCode,
                            l10n?.settingsLanguagePt ?? 'Português (Brasil)',
                          ),
                          (
                            LocaleController.enCode,
                            l10n?.settingsLanguageEn ?? 'English',
                          ),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: activeCode == code,
                            selectedColor: AppColors.accentSoft,
                            side: BorderSide(
                              color: activeCode == code
                                  ? AppColors.accent
                                  : AppColors.border,
                            ),
                            onSelected: (_) =>
                                LocaleController.instance.setLocaleCode(code),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: Spacing.lg),
        Text(
          l10n?.settingsQuickTitle ?? 'Quick Settings Globais (estilo EmuDeck)',
          style: AppTypography.title.copyWith(color: AppColors.text),
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          l10n?.settingsQuickSubtitle ??
              'Aplica automaticamente em todos os emuladores integrados ao iniciar e sair dos jogos.',
          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: Spacing.md),
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Save / Auto-Load (Quick Resume)'),
                  subtitle: Text(
                    'Salva automaticamente ao sair do jogo e retoma do mesmo ponto ao abrir.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  value: _autoSaveLoad,
                  onChanged: (v) async {
                    _updateState(() => _autoSaveLoad = v);
                    await _saveSettings();
                  },
                ),
                const Divider(
                  height: Spacing.lg,
                  color: AppColors.borderSubtle,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Exibir Bezel / Moldura do Console'),
                  subtitle: Text(
                    'Mostra a moldura temática do console ao redor da tela do jogo.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  value: _showBezel,
                  onChanged: (v) async {
                    _updateState(() => _showBezel = v);
                    await _saveSettings();
                  },
                ),
                const Divider(
                  height: Spacing.lg,
                  color: AppColors.borderSubtle,
                ),
                Text(
                  'Proporção de Tela Global',
                  style: AppTypography.caption.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    for (final (value, label) in const [
                      ('original', 'Original (4:3)'),
                      ('widescreen', 'Widescreen (16:9)'),
                      ('pixelPerfect', 'Pixel Perfect'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _globalAspect == value,
                        selectedColor: AppColors.accentSoft,
                        side: BorderSide(
                          color: _globalAspect == value
                              ? AppColors.accent
                              : AppColors.border,
                        ),
                        onSelected: (_) async {
                          _updateState(() => _globalAspect = value);
                          await _saveSettings();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                Text(
                  'Filtro Visual Global (Shaders)',
                  style: AppTypography.caption.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    for (final (value, label) in const [
                      ('crisp', 'Nítido (Crisp)'),
                      ('crtScanlines', 'CRT Scanlines'),
                      ('lcdGrid', 'Grade LCD'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _globalFilter == value,
                        selectedColor: AppColors.accentSoft,
                        side: BorderSide(
                          color: _globalFilter == value
                              ? AppColors.accent
                              : AppColors.border,
                        ),
                        onSelected: (_) async {
                          _updateState(() => _globalFilter = value);
                          await _saveSettings();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final info = Row(
                children: [
                  const Icon(
                    Icons.archive_outlined,
                    size: 26,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Backup Rápido de Saves & States',
                          style: AppTypography.title.copyWith(
                            fontSize: 14,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: Spacing.xxs),
                        Text(
                          _isAndroid
                              ? 'Compacta ou restaura todos os seus saves em um arquivo .zip.'
                              : 'Compacta todos os saves em um .zip na pasta Downloads.',
                          style: AppTypography.caption
                              .copyWith(color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final actions = Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  FocusableButton(
                    onPressed: _backingUpSaves ? null : _backupSavesZip,
                    backgroundColor: AppColors.accent,
                    borderColor: AppColors.accent,
                    foregroundColor: AppColors.onAccent,
                    borderRadius: Radii.sm,
                    child: Text(
                      _backingUpSaves ? 'Compactando...' : 'Backup (.zip)',
                      style: const TextStyle(color: AppColors.onAccent),
                    ),
                  ),
                  FocusableButton(
                    onPressed: _backingUpSaves ? null : _restoreSavesZip,
                    backgroundColor: AppColors.surfaceAlt,
                    borderColor: AppColors.border,
                    foregroundColor: AppColors.text,
                    borderRadius: Radii.sm,
                    child: const Text('Restaurar (.zip)'),
                  ),
                  if (!_isAndroid)
                    FocusableButton(
                      onPressed: () => NativeBridge.instance
                          .openFolderInExplorer(NativeBridge.instance.savesDir),
                      backgroundColor: AppColors.surfaceAlt,
                      borderColor: AppColors.border,
                      foregroundColor: AppColors.text,
                      borderRadius: Radii.sm,
                      child: const Text('Abrir Pasta de Saves'),
                    ),
                ],
              );
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    info,
                    const SizedBox(height: Spacing.md),
                    actions,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: Spacing.md),
                  actions,
                ],
              );
            },
          ),
        ),
        const SizedBox(height: Spacing.lg),
        const CloudSyncCard(),
        if (!_isAndroid) ...[
          const SizedBox(height: Spacing.xl),
          Text(
            'Nintendo Switch — Firmware, Chaves & Desempenho',
            style: AppTypography.title.copyWith(color: AppColors.text),
          ),
          const SizedBox(height: Spacing.xs),
          Text(
            'Motor integrado nativo (OpenGL 4.5 + runtime privado). Importe suas chaves e firmware para executar jogos comerciais.',
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: Spacing.md),
          Container(
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ConsoleLogo(
                      brand: ConsoleBranding.of('ue_switch'),
                      size: 36,
                    ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _switchMotorReady
                                ? 'Motor Switch instalado e pronto'
                                : 'Motor Switch ausente (ue_switch_libretro.dll / ue_switch)',
                            style: AppTypography.title.copyWith(fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Firmware: ${(_switchFwVersion != null && _switchFwVersion!.isNotEmpty) ? _switchFwVersion! : 'Não instalado'}  •  prod.keys: ${_hasProdKeys ? 'OK' : 'Ausente'}  •  title.keys: ${_hasTitleKeys ? 'OK' : 'Opcional'}',
                            style: AppTypography.mono.copyWith(
                              fontSize: 11.5,
                              color: (_hasProdKeys &&
                                      _switchFwVersion != null &&
                                      _switchFwVersion!.isNotEmpty)
                                  ? AppColors.accent
                                  : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _importSwitchKey('prod.keys'),
                      icon: Icon(
                        _hasProdKeys
                            ? Icons.check_circle_outline
                            : Icons.vpn_key_outlined,
                        size: 16,
                      ),
                      label: Text(
                        _hasProdKeys
                            ? 'Atualizar prod.keys'
                            : 'Importar prod.keys',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _importSwitchKey('title.keys'),
                      icon: Icon(
                        _hasTitleKeys
                            ? Icons.check_circle_outline
                            : Icons.key_outlined,
                        size: 16,
                      ),
                      label: Text(
                        _hasTitleKeys
                            ? 'Atualizar title.keys'
                            : 'Importar title.keys',
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _installingSwitchFw
                          ? null
                          : () => _importSwitchFirmware(fromZip: true),
                      icon: const Icon(Icons.archive_outlined, size: 16),
                      label: Text(
                        _installingSwitchFw
                            ? 'Instalando...'
                            : 'Firmware (.zip)',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _installingSwitchFw
                          ? null
                          : () => _importSwitchFirmware(fromZip: false),
                      icon: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('Firmware (Pasta)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => NativeBridge.instance
                          .openFolderInExplorer(_switchSavesDir),
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: const Text('Pasta de Saves'),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                const Divider(color: AppColors.borderSubtle),
                const SizedBox(height: Spacing.sm),
                Text(
                  'Nintendo Switch roda via Ryujinx standalone (emulators\\ryujinx\\). '
                  'Configurações gráficas, Updates/DLCs e modo Docked são gerenciados diretamente pelo Ryujinx.',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Spacing.lg),
        Container(
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              title: const Text('Ocultar controles touch com gamepad físico'),
              subtitle: Text(
                'Esconde os botões na tela quando um controle USB/Bluetooth estiver conectado.',
                style: AppTypography.caption
                    .copyWith(color: AppColors.textMuted),
              ),
              value: _hideTouchWithGamepad,
              onChanged: (v) async {
                _updateState(() => _hideTouchWithGamepad = v);
                await _saveSettings();
              },
            ),
          ),
        ),
      ],
    );
  }
}
