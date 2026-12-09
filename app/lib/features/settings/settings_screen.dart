import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/profile/player_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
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
        backgroundColor: AppColors.bgSecondary,
        title: Text('Remapear botão $key'),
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
        // Header + 3 SettingsTabs (Geral | Pastas & BIOS | Controles)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.settings_rounded,
                      size: 22, color: AppColors.textPrimary),
                  SizedBox(width: 10),
                  Text(
                    'Ajustes',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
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
        const Text(
          'Pastas de ROMs',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Define onde seus jogos (ROMs) estão armazenados.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 14),
        if (_romFolders.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.neonCardDecoration(),
            child: const Row(
              children: [
                Icon(Icons.folder_open_rounded,
                    color: AppColors.yellowAlert, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Nenhuma pasta configurada ainda.\nAdicione uma pasta abaixo para escanear seus jogos.',
                    style:
                        TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FocusableButton(
            onPressed: _addAndScanFolder,
            backgroundColor: AppColors.bluePrimary,
            glowColor: AppColors.bluePrimary,
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_rounded, size: 18, color: Colors.white),
                SizedBox(width: 8),
                Text('Adicionar Pasta de ROMs'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FocusableButton(
            onPressed: _scaffoldEmuDeckFolders,
            backgroundColor: const Color(0xFF1F2737),
            borderColor: AppColors.blueAccent.withValues(alpha: 0.6),
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.create_new_folder_outlined,
                    size: 18, color: AppColors.blueAccent),
                SizedBox(width: 8),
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
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.neonCardDecoration(radius: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.memory_rounded,
                      size: 18, color: AppColors.blueAccent),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Arquivos de BIOS',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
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
                        size: 18, color: AppColors.textSecondary),
                    onPressed: () => NativeBridge.instance
                        .openFolderInExplorer(NativeBridge.instance.biosDir),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Gerencie e valide os arquivos de BIOS necessários.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              for (int i = 0; i < _biosEntries.length; i++) ...[
                BiosCard(
                  entry: _biosEntries[i],
                  onImport: () => _importRealBios(i),
                  onRevalidate: _refreshBiosStatuses,
                ),
                if (i < _biosEntries.length - 1) const SizedBox(height: 10),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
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
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      children: [
        const Text(
          'Quick Settings Globais (estilo EmuDeck)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Aplica automaticamente em todos os emuladores integrados ao iniciar e sair dos jogos.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: AppTheme.neonCardDecoration(radius: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-Save / Auto-Load (Quick Resume)'),
                subtitle: const Text(
                  'Salva automaticamente ao sair do jogo e retoma do mesmo ponto ao abrir.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                value: _autoSaveLoad,
                onChanged: (v) async {
                  setState(() => _autoSaveLoad = v);
                  await _saveSettings();
                },
              ),
              const Divider(height: 16, color: AppColors.borderSubtle),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Exibir Bezel / Moldura do Console'),
                subtitle: const Text(
                  'Mostra a moldura temática do console ao redor da tela do jogo.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                value: _showBezel,
                onChanged: (v) async {
                  setState(() => _showBezel = v);
                  await _saveSettings();
                },
              ),
              const Divider(height: 16, color: AppColors.borderSubtle),
              const Text(
                'Proporção de Tela Global',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (value, label) in const [
                    ('original', 'Original (4:3)'),
                    ('widescreen', 'Widescreen (16:9)'),
                    ('pixelPerfect', 'Pixel Perfect'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _globalAspect == value,
                      onSelected: (_) async {
                        setState(() => _globalAspect = value);
                        await _saveSettings();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Filtro Visual Global (Shaders)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (value, label) in const [
                    ('crisp', 'Nítido (Crisp)'),
                    ('crtScanlines', 'CRT Scanlines'),
                    ('lcdGrid', 'Grade LCD'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _globalFilter == value,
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
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: AppTheme.neonCardDecoration(radius: 12),
          child: Row(
            children: [
              const Icon(Icons.archive_outlined,
                  size: 26, color: AppColors.blueAccent),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Backup Rápido de Saves & States',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Compacta todos os saves em um .zip na pasta Downloads.',
                      style: TextStyle(
                          fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              FocusableButton(
                onPressed: _backingUpSaves ? null : _backupSavesZip,
                backgroundColor: AppColors.bluePrimary,
                glowColor: AppColors.bluePrimary,
                child: Text(_backingUpSaves
                    ? 'Compactando...'
                    : 'Backup (.zip)'),
              ),
              const SizedBox(width: 8),
              FocusableButton(
                onPressed: () => NativeBridge.instance
                    .openFolderInExplorer(NativeBridge.instance.savesDir),
                backgroundColor: AppColors.cardSurfaceHover,
                borderColor: AppColors.border,
                child: const Text('Abrir Pasta de Saves'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Modo Launcher (Consoles Modernos)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Configure aqui o executável do Switch. Para PS3, coloque PS3UPDAT.PUP em bios/rpcs3/. Para Vita, coloque os arquivos .PUP em bios/vita3k/.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        for (final (coreId, label) in _standaloneSystems) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: AppTheme.neonCardDecoration(),
            child: Row(
              children: [
                ConsoleLogo(brand: ConsoleBranding.of(coreId), size: 38),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        _standaloneExes[coreId] ?? 'Não configurado',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                FocusableButton(
                  onPressed: () => _pickStandaloneExe(coreId, label),
                  backgroundColor: AppColors.cardSurfaceHover,
                  borderColor: AppColors.border,
                  child: const Text('Selecionar .exe'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 16),
        Container(
          decoration: AppTheme.neonCardDecoration(),
          child: SwitchListTile(
            title: const Text('Ocultar controles touch com gamepad físico'),
            subtitle: const Text(
              'Esconde os botões na tela quando um controle USB/Bluetooth estiver conectado.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
              padding: const EdgeInsets.all(18),
              decoration: AppTheme.neonCardDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.military_tech, color: AppColors.yellowAlert),
                      const SizedBox(width: 8),
                      Text(
                        'Perfil & Sistema de XP • Nível ${lp.level}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${lp.totalXp} XP total',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.blueAccent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: lp.fraction,
                      minHeight: 8,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.blueAccent),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${lp.xpIntoLevel} / ${lp.xpForNextLevel} XP para o Nível ${lp.level + 1} • Ganhe XP jogando (10 XP/min), completando marcos e desbloqueando conquistas.',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 14),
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
                      const SizedBox(width: 10),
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
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: AppTheme.neonCardDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.emoji_events, color: AppColors.yellowAlert),
                      const SizedBox(width: 8),
                      const Text(
                        'RetroAchievements',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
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
                  const SizedBox(height: 8),
                  const Text(
                    'Conecte sua conta gratuita de retroachievements.org para desbloquear conquistas em tempo real durante o jogo e ganhar XP bônus.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  if (profile.raConnected) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.bgSecondary,
                        borderRadius: BorderRadius.circular(10),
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
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${profile.raScore} pts (Hardcore) • ${profile.raScoreCasual} pts (Softcore)',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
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
                      const SizedBox(height: 8),
                      Text(
                        profile.raError!,
                        style: const TextStyle(fontSize: 12, color: Colors.redAccent),
                      ),
                    ],
                  ],
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Modo Hardcore (+50% XP por conquista)'),
                    subtitle: const Text(
                      'Desbloqueia conquistas no ranking Hardcore oficial do RetroAchievements.',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: selectedIndex == i
                        ? const LinearGradient(
                            colors: [
                              AppColors.bluePrimary,
                              AppColors.blueAccent,
                            ],
                          )
                        : null,
                    color: selectedIndex == i ? null : AppColors.bgSecondary,
                    border: Border.all(
                      color: selectedIndex == i
                          ? AppColors.blueAccent
                          : AppColors.border,
                    ),
                    boxShadow: selectedIndex == i
                        ? [
                            BoxShadow(
                              color:
                                  AppColors.bluePrimary.withValues(alpha: 0.4),
                              blurRadius: 14,
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        items[i].$1,
                        size: 18,
                        color: selectedIndex == i
                            ? Colors.white
                            : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        items[i].$2,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: selectedIndex == i
                              ? Colors.white
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (i < items.length - 1) const SizedBox(width: 10),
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: AppTheme.neonCardDecoration(radius: 11),
      child: Row(
        children: [
          const Icon(Icons.folder_rounded,
              color: AppColors.yellowAlert, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  gameCount != null
                      ? '$gameCount jogos encontrados'
                      : 'Diretório configurado',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Reescanear',
            icon: const Icon(Icons.refresh_rounded,
                size: 18, color: AppColors.textSecondary),
            onPressed: onRescan,
          ),
          IconButton(
            tooltip: 'Remover pasta',
            icon: const Icon(Icons.delete_outline_rounded,
                size: 19, color: AppColors.redDanger),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          const Icon(Icons.description_outlined,
              size: 22, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.fileName} - ${entry.system} (${entry.requiredFile ? "Obrigatório" : "Opcional"})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'MD5: ${entry.expectedMd5.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontFamily: 'Consolas',
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          StatusBadge(label: label, variant: variant, icon: icon),
          const SizedBox(width: 10),
          if (entry.status == BiosValidationStatus.missing)
            FocusableButton(
              onPressed: onImport,
              backgroundColor: AppColors.greenAction,
              glowColor: AppColors.greenAction,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_rounded, size: 15, color: Colors.white),
                  SizedBox(width: 5),
                  Text('Importar', style: TextStyle(fontSize: 12)),
                ],
              ),
            )
          else
            FocusableButton(
              onPressed: onRevalidate,
              backgroundColor: const Color(0xFF1F2737),
              borderColor: AppColors.border,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.refresh_rounded,
                      size: 15, color: AppColors.textPrimary),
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
