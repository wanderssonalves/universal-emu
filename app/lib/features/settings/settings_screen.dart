import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/profile/player_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';
import 'widgets/gamepad_diagram.dart';
import 'widgets/ryujinx_controller_config.dart';

enum BiosValidationStatus { valid, missing, invalid }

class BiosEntry {
  final String fileName;
  final String system;
  final String expectedMd5;
  final bool requiredFile;
  final BiosValidationStatus status;

  const BiosEntry({
    required this.fileName,
    required this.system,
    required this.expectedMd5,
    required this.requiredFile,
    required this.status,
  });

  BiosEntry copyWith({BiosValidationStatus? status}) {
    return BiosEntry(
      fileName: fileName,
      system: system,
      expectedMd5: expectedMd5,
      requiredFile: requiredFile,
      status: status ?? this.status,
    );
  }
}

class SettingsScreen extends StatefulWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final Future<int> Function(String folderPath)? onScanRomFolder;
  final void Function(Map<String, String> standalonePaths)? onStandaloneChanged;

  const SettingsScreen({
    super.key,
    required this.selectedTab,
    required this.onTabChanged,
    this.onScanRomFolder,
    this.onStandaloneChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final List<String> _romFolders = <String>[];
  final Map<String, int> _folderCounts = <String, int>{};
  final Map<String, String> _standaloneExes = <String, String>{};
  bool _hideTouchWithGamepad = true;
  bool _autoSaveLoad = true;
  String _globalAspect = 'original';
  String _globalFilter = 'crisp';
  bool _showBezel = true;
  bool _backingUpSaves = false;
  final TextEditingController _raUserCtrl = TextEditingController();
  final TextEditingController _raPassCtrl = TextEditingController();
  final TextEditingController _displayNameCtrl = TextEditingController();

  static const Map<String, String> _defaultBindings = {
    'LT': 'Ação Secundária (Q)',
    'LB': 'Alternar Aba / L',
    'L': 'Movimento (WASD)',
    'D-Pad': 'Navegar (Setas)',
    'RT': 'Ação Principal (E)',
    'RB': 'Menu Rápido / R',
    'Y': 'Opções / Ação Extra (C)',
    'B': 'Voltar / Cancelar (Z)',
    'A': 'Confirmar / Jogar (X)',
    'X': 'Abrir Menu (V)',
  };

  late Map<String, String> _bindings;

  List<BiosEntry> _biosEntries = <BiosEntry>[
    const BiosEntry(
      fileName: 'gba_bios.bin',
      system: 'Game Boy Advance',
      expectedMd5: 'a860e8c0b6d573d191e4ec7db1b1e4f6',
      requiredFile: false,
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5501.bin',
      system: 'PlayStation 1 (NTSC-U)',
      expectedMd5: '490f666e1afb15b7362b406ed1cea246',
      requiredFile: true,
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5500.bin',
      system: 'PlayStation 1 (NTSC-J)',
      expectedMd5: '8dd7d5296a650fac7319bce665a6a53c',
      requiredFile: true,
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5502.bin',
      system: 'PlayStation 1 (PAL)',
      expectedMd5: '32736f17079d0b2b7024407c39bd3050',
      requiredFile: true,
      status: BiosValidationStatus.missing,
    ),
  ];

  static const _standaloneSystems = <(String, String)>[
    ('ryujinx', 'Nintendo Switch (Ryujinx)'),
  ];

  @override
  void initState() {
    super.initState();
    _bindings = Map<String, String>.from(_defaultBindings);
    _loadSettings();
    _refreshBiosStatuses();
  }

  Future<void> _loadSettings() async {
    final raw = await NativeBridge.instance.loadSettingsJson();
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final folders = (map['romFolders'] as List<dynamic>?)?.cast<String>() ?? [];
      final counts = (map['folderCounts'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, (v as num).toInt()),
          ) ??
          {};
      final standalones =
          (map['standaloneExes'] as Map<String, dynamic>?)?.map(
                (k, v) => MapEntry(k, v.toString()),
              ) ??
              {};
      final savedBindings = (map['bindings'] as Map<String, dynamic>?)?.map(
        (k, v) => MapEntry(k, v.toString()),
      );
      final hideTouch = (map['hideTouchWithGamepad'] as bool?) ?? true;
      final autoSaveLoad = (map['autoSaveLoad'] as bool?) ?? true;
      final globalAspect = (map['globalAspect'] as String?) ?? 'original';
      final globalFilter = (map['globalFilter'] as String?) ?? 'crisp';
      final showBezel = (map['showBezel'] as bool?) ?? true;
      if (mounted) {
        setState(() {
          _romFolders
            ..clear()
            ..addAll(folders);
          _folderCounts
            ..clear()
            ..addAll(counts);
          _standaloneExes
            ..clear()
            ..addAll(standalones);
          if (savedBindings != null && savedBindings.isNotEmpty) {
            _bindings = Map<String, String>.from(savedBindings);
          }
          _hideTouchWithGamepad = hideTouch;
          _autoSaveLoad = autoSaveLoad;
          _globalAspect = globalAspect;
          _globalFilter = globalFilter;
          _showBezel = showBezel;
        });
        widget.onStandaloneChanged?.call(Map<String, String>.from(_standaloneExes));
      }
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    final json = jsonEncode({
      'romFolders': _romFolders,
      'folderCounts': _folderCounts,
      'standaloneExes': _standaloneExes,
      'bindings': _bindings,
      'hideTouchWithGamepad': _hideTouchWithGamepad,
      'autoSaveLoad': _autoSaveLoad,
      'globalAspect': _globalAspect,
      'globalFilter': _globalFilter,
      'showBezel': _showBezel,
    });
    await NativeBridge.instance.saveSettingsJson(json);
    widget.onStandaloneChanged?.call(Map<String, String>.from(_standaloneExes));
  }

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
    setState(() => _biosEntries = updated);
  }

  Future<void> _addAndScanFolder() async {
    final folder = await NativeBridge.instance.pickFolder();
    if (folder == null || folder.isEmpty) return;

    if (!_romFolders.contains(folder)) {
      setState(() => _romFolders.add(folder));
    }
    final count = await widget.onScanRomFolder?.call(folder) ?? 0;
    if (mounted) {
      setState(() => _folderCounts[folder] = count);
    }
    await _saveSettings();
  }

  Future<void> _scaffoldEmuDeckFolders() async {
    final romsPath = await NativeBridge.instance.scaffoldEmuDeckFolders();
    if (romsPath == null || romsPath.isEmpty) return;
    if (!_romFolders.contains(romsPath)) {
      setState(() => _romFolders.add(romsPath));
    }
    final count = await widget.onScanRomFolder?.call(romsPath) ?? 0;
    if (mounted) {
      setState(() => _folderCounts[romsPath] = count);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Estrutura EmuDeck criada em $romsPath ($count ROMs encontradas).'),
        ),
      );
    }
    await _saveSettings();
  }

  Future<void> _backupSavesZip() async {
    if (_backingUpSaves) return;
    setState(() => _backingUpSaves = true);
    final zipPath = await NativeBridge.instance.backupSavesZip();
    if (mounted) {
      setState(() => _backingUpSaves = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            zipPath != null
                ? 'Backup salvo em: $zipPath'
                : 'Nenhum save encontrado ou falha ao gerar backup .zip.',
          ),
        ),
      );
    }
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

  Future<void> _pickStandaloneExe(String coreId, String label) async {
    final path = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar executável de $label (.exe)',
    );
    if (path == null || path.isEmpty) return;
    setState(() => _standaloneExes[coreId] = path);
    await _saveSettings();
  }

  Future<void> _editBinding(String key) async {
    final controller = TextEditingController(text: _bindings[key] ?? '');
    final updated = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.mdAll,
          side: const BorderSide(color: AppColors.border),
        ),
        title: Text('Remapear botão $key', style: AppTypography.title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nova ação / tecla',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated != null && updated.isNotEmpty) {
      setState(() => _bindings[key] = updated);
      await _saveSettings();
    }
  }

  Future<void> _restoreDefaultBindings() async {
    setState(() => _bindings = Map<String, String>.from(_defaultBindings));
    await _saveSettings();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Mapeamento de controles restaurado para o padrão.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header + 4 SettingsTabs
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            Spacing.lg,
            Spacing.xl,
            Spacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.settings_rounded,
                      size: 22, color: AppColors.accent),
                  const SizedBox(width: Spacing.sm),
                  Text(
                    'Ajustes',
                    style: AppTypography.h3.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              SettingsTabs(
                selectedIndex: widget.selectedTab,
                onSelect: widget.onTabChanged,
              ),
            ],
          ),
        ),

        Expanded(
          child: switch (widget.selectedTab) {
            0 => _buildGeneralTab(),
            1 => _buildFoldersAndBiosTab(),
            2 => _buildControlsTab(),
            _ => _buildRetroAchievementsTab(),
          },
        ),
      ],
    );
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
                const Icon(Icons.folder_open_rounded,
                    color: AppColors.warning, size: 28),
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
                  setState(() => _folderCounts[folder] = c);
                  await _saveSettings();
                }
              },
              onRemove: () async {
                setState(() {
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
                Text('Adicionar Pasta de ROMs',
                    style: TextStyle(color: AppColors.onAccent)),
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
                Icon(Icons.create_new_folder_outlined,
                    size: 18, color: AppColors.accent),
                SizedBox(width: Spacing.sm),
                Text('Criar Estrutura de Pastas (EmuDeck)'),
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
              Row(
                children: [
                  const Icon(Icons.memory_rounded,
                      size: 18, color: AppColors.accent),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Text(
                      'Arquivos de BIOS',
                      style: AppTypography.title.copyWith(color: AppColors.text),
                    ),
                  ),
                  StatusBadge(
                    label: '$validBiosCount/${_biosEntries.length} válidas'
                        '${missingBiosCount > 0 ? ' • $missingBiosCount ausentes' : ''}',
                    variant: biosSummaryVariant,
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Abrir pasta de BIOS',
                    icon: const Icon(Icons.folder_open_rounded,
                        size: 18, color: AppColors.textMuted),
                    onPressed: () => NativeBridge.instance
                        .openFolderInExplorer(NativeBridge.instance.biosDir),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.xs),
              Text(
                'Gerencie e valide os arquivos de BIOS necessários.',
                style: AppTypography.caption.copyWith(color: AppColors.textMuted),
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
        const SizedBox(height: Spacing.lg),
        GamepadDiagram(bindings: _bindings),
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

  Widget _buildGeneralTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.xs,
        Spacing.xl,
        Spacing.xl,
      ),
      children: [
        Text(
          'Quick Settings Globais (estilo EmuDeck)',
          style: AppTypography.title.copyWith(color: AppColors.text),
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          'Aplica automaticamente em todos os emuladores integrados ao iniciar e sair dos jogos.',
          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: Spacing.md),
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-Save / Auto-Load (Quick Resume)'),
                subtitle: Text(
                  'Salva automaticamente ao sair do jogo e retoma do mesmo ponto ao abrir.',
                  style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                ),
                value: _autoSaveLoad,
                onChanged: (v) async {
                  setState(() => _autoSaveLoad = v);
                  await _saveSettings();
                },
              ),
              const Divider(height: Spacing.lg, color: AppColors.borderSubtle),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Exibir Bezel / Moldura do Console'),
                subtitle: Text(
                  'Mostra a moldura temática do console ao redor da tela do jogo.',
                  style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                ),
                value: _showBezel,
                onChanged: (v) async {
                  setState(() => _showBezel = v);
                  await _saveSettings();
                },
              ),
              const Divider(height: Spacing.lg, color: AppColors.borderSubtle),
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
                        setState(() => _globalAspect = value);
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
                        setState(() => _globalFilter = value);
                        await _saveSettings();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.lg),
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Row(
            children: [
              const Icon(Icons.archive_outlined,
                  size: 26, color: AppColors.accent),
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
                      'Compacta todos os saves em um .zip na pasta Downloads.',
                      style: AppTypography.caption
                          .copyWith(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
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
              const SizedBox(width: Spacing.sm),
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
          ),
        ),
        const SizedBox(height: Spacing.xl),
        Text(
          'Modo Launcher (Consoles Modernos)',
          style: AppTypography.title.copyWith(color: AppColors.text),
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          'Configure aqui o executável do Switch. Para PS3, coloque PS3UPDAT.PUP em bios/rpcs3/. Para Vita, coloque os arquivos .PUP em bios/vita3k/.',
          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: Spacing.md),
        for (final (coreId, label) in _standaloneSystems) ...[
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.lg,
              vertical: Spacing.md,
            ),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Row(
              children: [
                ConsoleLogo(brand: ConsoleBranding.of(coreId), size: 38),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: AppTypography.title.copyWith(
                            fontSize: 14,
                            color: AppColors.text,
                          )),
                      const SizedBox(height: Spacing.xxs),
                      Text(
                        _standaloneExes[coreId] ?? 'Não configurado',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.mono
                            .copyWith(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                FocusableButton(
                  onPressed: () => _pickStandaloneExe(coreId, label),
                  backgroundColor: AppColors.surfaceAlt,
                  borderColor: AppColors.border,
                  foregroundColor: AppColors.text,
                  borderRadius: Radii.sm,
                  child: const Text('Selecionar .exe'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.sm),
        ],
        const SizedBox(height: Spacing.lg),
        Container(
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: SwitchListTile(
            title: const Text('Ocultar controles touch com gamepad físico'),
            subtitle: Text(
              'Esconde os botões na tela quando um controle USB/Bluetooth estiver conectado.',
              style: AppTypography.caption.copyWith(color: AppColors.textMuted),
            ),
            value: _hideTouchWithGamepad,
            onChanged: (v) async {
              setState(() => _hideTouchWithGamepad = v);
              await _saveSettings();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildControlsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: RyujinxControllerConfig(
        initialBindings: _bindings,
        onSaveBindings: (updated) async {
          setState(() => _bindings = updated);
          await _saveSettings();
        },
      ),
    );
  }

  Widget _buildRetroAchievementsTab() {
    return ListenableBuilder(
      listenable: PlayerProfileStore.instance,
      builder: (context, _) {
        final profile = PlayerProfileStore.instance;
        final lp = profile.levelProgress;
        if (_displayNameCtrl.text.isEmpty) {
          _displayNameCtrl.text = profile.displayName;
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(Spacing.lg),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.military_tech, color: AppColors.accent),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        'Perfil & Sistema de XP • Nível ${lp.level}',
                        style: AppTypography.title.copyWith(color: AppColors.text),
                      ),
                      const Spacer(),
                      Text(
                        '${lp.totalXp} XP total',
                        style: AppTypography.mono.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.sm),
                  ClipRRect(
                    borderRadius: Radii.xsAll,
                    child: LinearProgressIndicator(
                      value: lp.fraction,
                      minHeight: 8,
                      backgroundColor: AppColors.border,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${lp.xpIntoLevel} / ${lp.xpForNextLevel} XP para o Nível ${lp.level + 1} • Ganhe XP jogando (10 XP/min), completando marcos e desbloqueando conquistas.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: Spacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _displayNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nome do Jogador',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      FilledButton(
                        onPressed: () async {
                          await profile.setDisplayName(_displayNameCtrl.text);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text('Nome atualizado!'),
                              ),
                            );
                          }
                        },
                        child: const Text('Salvar Nome'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Spacing.lg),
            Container(
              padding: const EdgeInsets.all(Spacing.lg),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.emoji_events, color: AppColors.accent),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        'RetroAchievements',
                        style: AppTypography.title.copyWith(color: AppColors.text),
                      ),
                      const Spacer(),
                      StatusBadge(
                        label: profile.raConnected ? 'Conectado' : 'Desconectado',
                        variant: profile.raConnected
                            ? BadgeVariant.success
                            : BadgeVariant.neutral,
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.sm),
                  Text(
                    'Conecte sua conta gratuita de retroachievements.org para desbloquear conquistas em tempo real durante o jogo e ganhar XP bônus.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: Spacing.md),
                  if (profile.raConnected) ...[
                    Container(
                      padding: const EdgeInsets.all(Spacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: Radii.smAll,
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile.raUsername ?? '',
                                  style: AppTypography.title.copyWith(
                                    fontSize: 15,
                                    color: AppColors.text,
                                  ),
                                ),
                                const SizedBox(height: Spacing.xxs),
                                Text(
                                  '${profile.raScore} pts (Hardcore) • ${profile.raScoreCasual} pts (Softcore)',
                                  style: AppTypography.mono
                                      .copyWith(color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => profile.logoutRetroAchievements(),
                            icon: const Icon(Icons.logout, size: 16),
                            label: const Text('Desconectar'),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _raUserCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Usuário RetroAchievements',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _raPassCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Senha',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          onPressed: profile.raConnecting
                              ? null
                              : () async {
                                  final err = await profile.loginRetroAchievements(
                                    _raUserCtrl.text,
                                    _raPassCtrl.text,
                                  );
                                  if (err == null) {
                                    _raPassCtrl.clear();
                                  }
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        behavior: SnackBarBehavior.floating,
                                        content: Text(
                                          err == null
                                              ? 'Conectado ao RetroAchievements!'
                                              : 'Erro: $err',
                                        ),
                                      ),
                                    );
                                  }
                                },
                          icon: profile.raConnecting
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.login, size: 16),
                          label: Text(profile.raConnecting ? 'Conectando...' : 'Entrar'),
                        ),
                      ],
                    ),
                    if (profile.raError != null) ...[
                      const SizedBox(height: Spacing.sm),
                      Text(
                        profile.raError!,
                        style: AppTypography.caption
                            .copyWith(color: AppColors.danger),
                      ),
                    ],
                  ],
                  const SizedBox(height: Spacing.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Modo Hardcore (+50% XP por conquista)'),
                    subtitle: Text(
                      'Desbloqueia conquistas no ranking Hardcore oficial do RetroAchievements.',
                      style: AppTypography.caption
                          .copyWith(color: AppColors.textMuted),
                    ),
                    value: profile.raHardcore,
                    onChanged: (v) => profile.setHardcore(v),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class SettingsTabs extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const SettingsTabs({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    const items = <(IconData, String)>[
      (Icons.tune_rounded, 'Geral'),
      (Icons.folder_copy_outlined, 'Pastas & BIOS'),
      (Icons.sports_esports_outlined, 'Controles'),
      (Icons.emoji_events_outlined, 'RetroAchievements & XP'),
    ];

    return Row(
      children: [
        for (int i = 0; i < items.length; i++) ...[
          Expanded(
            child: GestureDetector(
              onTap: () => onSelect(i),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: Motion.medium,
                  curve: Motion.standard,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    borderRadius: Radii.smAll,
                    color: selectedIndex == i
                        ? AppColors.accentSoft
                        : AppColors.surface,
                    border: Border.all(
                      color: selectedIndex == i
                          ? AppColors.accent
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        items[i].$1,
                        size: 18,
                        color: selectedIndex == i
                            ? AppColors.accent
                            : AppColors.textMuted,
                      ),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        items[i].$2,
                        style: AppTypography.caption.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: selectedIndex == i
                              ? AppColors.text
                              : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (i < items.length - 1) const SizedBox(width: Spacing.sm),
        ],
      ],
    );
  }
}

class RomFolderCard extends StatelessWidget {
  final String path;
  final int? gameCount;
  final VoidCallback onRescan;
  final VoidCallback onRemove;

  const RomFolderCard({
    super.key,
    required this.path,
    this.gameCount,
    required this.onRescan,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.md,
      ),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Row(
        children: [
          const Icon(Icons.folder_rounded,
              color: AppColors.accent, size: 28),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title.copyWith(
                    fontSize: 13,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  gameCount != null
                      ? '$gameCount jogos encontrados'
                      : 'Diretório configurado',
                  style: AppTypography.mono.copyWith(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Reescanear',
            icon: const Icon(Icons.refresh_rounded,
                size: 18, color: AppColors.textMuted),
            onPressed: onRescan,
          ),
          IconButton(
            tooltip: 'Remover pasta',
            icon: const Icon(Icons.delete_outline_rounded,
                size: 19, color: AppColors.danger),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class BiosCard extends StatelessWidget {
  final BiosEntry entry;
  final VoidCallback onImport;
  final VoidCallback onRevalidate;

  const BiosCard({
    super.key,
    required this.entry,
    required this.onImport,
    required this.onRevalidate,
  });

  @override
  Widget build(BuildContext context) {
    final (BadgeVariant variant, String label, IconData icon) =
        switch (entry.status) {
      BiosValidationStatus.valid => (
          BadgeVariant.success,
          'Válido',
          Icons.check_circle_rounded,
        ),
      BiosValidationStatus.invalid => (
          BadgeVariant.danger,
          'Inválido',
          Icons.error_rounded,
        ),
      BiosValidationStatus.missing => (
          BadgeVariant.warning,
          'Ausente',
          Icons.warning_amber_rounded,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          const Icon(Icons.description_outlined,
              size: 22, color: AppColors.textMuted),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.fileName} - ${entry.system} (${entry.requiredFile ? "Obrigatório" : "Opcional"})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title.copyWith(
                    fontSize: 12.5,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  'MD5: ${entry.expectedMd5.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Spacing.sm),
          StatusBadge(label: label, variant: variant, icon: icon),
          const SizedBox(width: Spacing.sm),
          if (entry.status == BiosValidationStatus.missing)
            FocusableButton(
              onPressed: onImport,
              backgroundColor: AppColors.success,
              borderColor: AppColors.success,
              foregroundColor: AppColors.onAccent,
              borderRadius: Radii.sm,
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.md,
                vertical: 7,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_rounded,
                      size: 15, color: AppColors.onAccent),
                  SizedBox(width: 5),
                  Text('Importar',
                      style: TextStyle(fontSize: 12, color: AppColors.onAccent)),
                ],
              ),
            )
          else
            FocusableButton(
              onPressed: onRevalidate,
              backgroundColor: AppColors.surface,
              borderColor: AppColors.border,
              foregroundColor: AppColors.text,
              borderRadius: Radii.sm,
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.md,
                vertical: 7,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.refresh_rounded,
                      size: 15, color: AppColors.text),
                  SizedBox(width: 5),
                  Text('Revalidar', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
