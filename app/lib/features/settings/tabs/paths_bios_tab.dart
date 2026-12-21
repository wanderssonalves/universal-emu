part of '../settings_screen.dart';

extension _SettingsPathsBiosTab on _SettingsScreenState {
  void _refreshBiosStatuses() {
    final updated = <BiosEntry>[];
    for (final entry in _biosEntries) {
      if (!NativeBridge.instance.biosExists(entry.fileName)) {
        updated.add(entry.copyWith(status: BiosValidationStatus.missing));
      } else {
        final code = NativeBridge.instance.validateBios(
          NativeBridge.instance.biosFilePath(entry.fileName),
          entry.expectedMd5,
        );
        updated.add(
          entry.copyWith(
            status: code == 1
                ? BiosValidationStatus.valid
                : BiosValidationStatus.invalid,
          ),
        );
      }
    }
    _updateState(() => _biosEntries = updated);
  }

  Future<void> _addAndScanFolder() async {
    if (!kIsWeb && Platform.isAndroid) {
      final importedPaths = await NativeBridge.instance.pickRomFolder();
      if (importedPaths.isEmpty) return;
      final folder = File(importedPaths.first).parent.path;
      if (!_romFolders.contains(folder)) {
        _updateState(() => _romFolders.add(folder));
      }
      final count = await widget.onScanRomFolder?.call(folder) ?? 0;
      if (mounted) {
        _updateState(() => _folderCounts[folder] = count);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('$count jogo(s) importado(s) da pasta selecionada.'),
          ),
        );
      }
      await _saveSettings();
      return;
    }

    final folder = await NativeBridge.instance.pickFolder();
    if (folder == null || folder.isEmpty) return;

    if (!_romFolders.contains(folder)) {
      _updateState(() => _romFolders.add(folder));
    }
    final count = await widget.onScanRomFolder?.call(folder) ?? 0;
    if (mounted) {
      _updateState(() => _folderCounts[folder] = count);
    }
    await _saveSettings();
  }

  Future<void> _scaffoldEmuDeckFolders() async {
    final romsPath = await NativeBridge.instance.scaffoldEmuDeckFolders();
    if (romsPath == null || romsPath.isEmpty) return;
    if (!_romFolders.contains(romsPath)) {
      _updateState(() => _romFolders.add(romsPath));
    }
    final count = await widget.onScanRomFolder?.call(romsPath) ?? 0;
    if (mounted) {
      _updateState(() => _folderCounts[romsPath] = count);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Estrutura EmuDeck criada em $romsPath ($count ROMs encontradas).',
          ),
        ),
      );
    }
    await _saveSettings();
  }

  Future<void> _importRealBios(int index) async {
    final entry = _biosEntries[index];
    final source = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar ${entry.fileName} (${entry.system})',
    );
    if (source == null || source.isEmpty) return;

    final code = await NativeBridge.instance.importBiosFile(
      source,
      entry.fileName,
      entry.expectedMd5,
    );
    _refreshBiosStatuses();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            code == 1
                ? '${entry.fileName} importada e validada (MD5 Válido)!'
                : '${entry.fileName} copiada, mas o hash MD5 não confere.',
          ),
        ),
      );
    }
  }

  void _refreshNextGenFirmwareStatus() {
    var ps3Motor = NativeBridge.instance.isCoreInstalled('ue_ps3');
    final vitaMotor = NativeBridge.instance.isCoreInstalled('ue_vita');
    var ps3Fw = false;
    var vitaFw = false;
    String? detectedRpcs3;
    if (!kIsWeb) {
      final sep = Platform.pathSeparator;
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final userProfile = Platform.environment['USERPROFILE'] ?? '';
      final rpcs3Candidates = <String>[
        if ((_standaloneExes['ue_ps3'] ?? '').isNotEmpty)
          _standaloneExes['ue_ps3']!,
        '$exeDir${sep}emulators${sep}rpcs3${sep}rpcs3.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}RPCS3${sep}rpcs3.exe',
      ];
      for (final p in rpcs3Candidates) {
        if (File(p).existsSync()) {
          detectedRpcs3 = p;
          ps3Motor = true;
          break;
        }
      }
      final bios = NativeBridge.instance.biosDir;
      ps3Fw = File('$bios${sep}PS3UPDAT.PUP').existsSync() ||
          File('$bios${sep}rpcs3${sep}PS3UPDAT.PUP').existsSync() ||
          Directory('$bios${sep}rpcs3${sep}dev_flash').existsSync();
      vitaFw = File('$bios${sep}PSP2UPDAT.PUP').existsSync() ||
          File('$bios${sep}PSVUPDAT.PUP').existsSync() ||
          File('$bios${sep}vita3k${sep}PSP2UPDAT.PUP').existsSync() ||
          Directory('$bios${sep}vita3k${sep}vs0').existsSync() ||
          Directory('$bios${sep}vita3k${sep}os0').existsSync();
    }
    if (mounted) {
      _updateState(() {
        _ps3MotorReady = ps3Motor;
        _ps3FirmwareReady = ps3Fw;
        _rpcs3Path = detectedRpcs3;
        _vitaMotorReady = vitaMotor;
        _vitaFirmwareReady = vitaFw;
      });
    }
  }

  Future<void> _importNextGenFirmware({
    required String systemName,
    required String targetFileName,
  }) async {
    final source = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar $targetFileName ($systemName)',
    );
    if (source == null || source.isEmpty || kIsWeb) return;
    try {
      final biosDir = Directory(NativeBridge.instance.biosDir);
      if (!biosDir.existsSync()) biosDir.createSync(recursive: true);
      final dest = '${biosDir.path}${Platform.pathSeparator}$targetFileName';
      await File(source).copy(dest);
      _refreshNextGenFirmwareStatus();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('$targetFileName importado para $systemName!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Falha ao importar $targetFileName: $e'),
          ),
        );
      }
    }
  }

  Widget _buildFoldersAndBiosTab() {
    final isWide = MediaQuery.sizeOf(context).width >= 960;

    final leftCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pastas de ROMs',
          style: AppTypography.title.copyWith(color: AppColors.text),
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          'Define onde seus jogos (ROMs) estão armazenados.',
          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: Spacing.md),
        if (_romFolders.isEmpty)
          Container(
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Row(
              children: [
                const Icon(
                  Icons.folder_open_rounded,
                  color: AppColors.warning,
                  size: 28,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    'Nenhuma pasta configurada ainda.\nAdicione uma pasta abaixo para escanear seus jogos.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
          )
        else
          for (final folder in _romFolders) ...[
            RomFolderCard(
              path: folder,
              gameCount: _folderCounts[folder],
              onRescan: () async {
                final c = await widget.onScanRomFolder?.call(folder) ?? 0;
                if (mounted) {
                  _updateState(() => _folderCounts[folder] = c);
                  await _saveSettings();
                }
              },
              onRemove: () async {
                _updateState(() {
                  _romFolders.remove(folder);
                  _folderCounts.remove(folder);
                });
                await _saveSettings();
              },
            ),
            const SizedBox(height: Spacing.sm),
          ],
        const SizedBox(height: Spacing.md),
        SizedBox(
          width: double.infinity,
          child: FocusableButton(
            onPressed: _addAndScanFolder,
            backgroundColor: AppColors.accent,
            borderColor: AppColors.accent,
            foregroundColor: AppColors.onAccent,
            borderRadius: Radii.sm,
            padding: const EdgeInsets.symmetric(vertical: Spacing.md),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_rounded, size: 18, color: AppColors.onAccent),
                SizedBox(width: Spacing.sm),
                Flexible(
                  child: Text(
                    'Adicionar Pasta de ROMs',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.onAccent),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        SizedBox(
          width: double.infinity,
          child: FocusableButton(
            onPressed: _scaffoldEmuDeckFolders,
            backgroundColor: AppColors.surfaceAlt,
            borderColor: AppColors.border,
            foregroundColor: AppColors.text,
            borderRadius: Radii.sm,
            padding: const EdgeInsets.symmetric(vertical: Spacing.md),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.create_new_folder_outlined,
                  size: 18,
                  color: AppColors.accent,
                ),
                SizedBox(width: Spacing.sm),
                Flexible(
                  child: Text(
                    'Criar Estrutura de Pastas (EmuDeck)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    final validBiosCount = _biosEntries
        .where((e) => e.status == BiosValidationStatus.valid)
        .length;
    final missingBiosCount = _biosEntries.length - validBiosCount;
    final biosSummaryVariant = missingBiosCount == 0
        ? BadgeVariant.success
        : (validBiosCount > 0 ? BadgeVariant.warning : BadgeVariant.danger);

    final rightCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(
                    Icons.memory_rounded,
                    size: 18,
                    color: AppColors.accent,
                  ),
                  Text(
                    'Arquivos de BIOS',
                    style: AppTypography.title.copyWith(color: AppColors.text),
                  ),
                  StatusBadge(
                    label: '$validBiosCount/${_biosEntries.length} OK'
                        '${missingBiosCount > 0 ? ' • $missingBiosCount aus.' : ''}',
                    variant: biosSummaryVariant,
                  ),
                  IconButton(
                    tooltip: 'Abrir pasta de BIOS',
                    icon: const Icon(
                      Icons.folder_open_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () => NativeBridge.instance
                        .openFolderInExplorer(NativeBridge.instance.biosDir),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.xs),
              Text(
                'Gerencie e valide os arquivos de BIOS necessários.',
                style: AppTypography.caption
                    .copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: Spacing.md),
              for (int i = 0; i < _biosEntries.length; i++) ...[
                BiosCard(
                  entry: _biosEntries[i],
                  onImport: () => _importRealBios(i),
                  onRevalidate: _refreshBiosStatuses,
                ),
                if (i < _biosEntries.length - 1)
                  const SizedBox(height: Spacing.sm),
              ],
            ],
          ),
        ),
        if (!_isAndroid) ...[
          const SizedBox(height: Spacing.lg),
          Container(
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.system_update_alt_rounded,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: Spacing.sm),
                    Expanded(
                      child: Text(
                        'Firmware & Requisitos — PS3 (RPCS3) & PS Vita (Vita3K)',
                        style:
                            AppTypography.title.copyWith(color: AppColors.text),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Reverificar status',
                      icon: const Icon(
                        Icons.refresh_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                      onPressed: _refreshNextGenFirmwareStatus,
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  'Sistemas de 7ª/8ª geração exigem firmware oficial (.PUP) na pasta de BIOS além do motor correspondente.',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: Spacing.md),
                _NextGenFirmwareRow(
                  brand: ConsoleBranding.of('ue_ps3'),
                  title: 'PlayStation 3 (RPCS3)',
                  requirement: _rpcs3Path != null
                      ? 'RPCS3 detectado: $_rpcs3Path • Requer PS3UPDAT.PUP'
                      : 'Instale em emulators\\rpcs3\\rpcs3.exe • Requer PS3UPDAT.PUP',
                  motorReady: _ps3MotorReady,
                  firmwareReady: _ps3FirmwareReady,
                  onImport: () => _importNextGenFirmware(
                    systemName: 'PlayStation 3',
                    targetFileName: 'PS3UPDAT.PUP',
                  ),
                  onOpenFolder: () =>
                      NativeBridge.instance.openFolderInExplorer(
                    _rpcs3Path != null
                        ? File(_rpcs3Path!).parent.path
                        : NativeBridge.instance.biosDir,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                _NextGenFirmwareRow(
                  brand: ConsoleBranding.of('ue_vita'),
                  title: 'PlayStation Vita (vita3k)',
                  requirement:
                      'Requer PSP2UPDAT.PUP / PSVUPDAT.PUP (ou pasta vita3k/vs0)',
                  motorReady: _vitaMotorReady,
                  firmwareReady: _vitaFirmwareReady,
                  onImport: () => _importNextGenFirmware(
                    systemName: 'PlayStation Vita',
                    targetFileName: 'PSP2UPDAT.PUP',
                  ),
                  onOpenFolder: () => NativeBridge.instance
                      .openFolderInExplorer(NativeBridge.instance.biosDir),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: leftCol),
                const SizedBox(width: 20),
                Expanded(flex: 6, child: rightCol),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leftCol,
                const SizedBox(height: 20),
                rightCol,
              ],
            ),
    );
  }
}
