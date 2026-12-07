import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/theme/console_branding.dart';

enum BiosValidationStatus { valid, missing, invalid }

class BiosEntry {
  final String fileName;
  final String system;
  final String expectedMd5;
  final BiosValidationStatus status;

  const BiosEntry({
    required this.fileName,
    required this.system,
    required this.expectedMd5,
    required this.status,
  });

  BiosEntry copyWith({BiosValidationStatus? status}) {
    return BiosEntry(
      fileName: fileName,
      system: system,
      expectedMd5: expectedMd5,
      status: status ?? this.status,
    );
  }
}

class SettingsScreen extends StatefulWidget {
  final Future<void> Function(String folderPath)? onScanRomFolder;
  final void Function(Map<String, String> standalonePaths)? onStandaloneChanged;

  const SettingsScreen({
    super.key,
    this.onScanRomFolder,
    this.onStandaloneChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final List<String> _romFolders = <String>[];
  final Map<String, String> _standaloneExes = <String, String>{};
  bool _hideTouchWithGamepad = true;

  List<BiosEntry> _biosEntries = <BiosEntry>[
    const BiosEntry(
      fileName: 'scph5501.bin',
      system: 'PlayStation 1 (NTSC-U)',
      expectedMd5: '490f666e1afb15b7362b406ed1cea246',
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5500.bin',
      system: 'PlayStation 1 (NTSC-J)',
      expectedMd5: '8dd7d5296a650fac7319bce665a6a53c',
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5502.bin',
      system: 'PlayStation 1 (PAL)',
      expectedMd5: '32736f17079d0b2b7024407c39bd3050',
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'gba_bios.bin',
      system: 'Game Boy Advance (Opcional)',
      expectedMd5: 'a860e8c0b6d573d191e4ec7db1b1e4f6',
      status: BiosValidationStatus.missing,
    ),
  ];

  static const _standaloneSystems = <(String, String)>[
    ('ryujinx', 'Nintendo Switch (Ryujinx)'),
    ('rpcs3', 'PlayStation 3 (RPCS3)'),
    ('cemu', 'Wii U (Cemu)'),
    ('vita3k', 'PlayStation Vita (Vita3K)'),
  ];

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _refreshBiosStatuses();
  }

  Future<void> _loadSettings() async {
    final raw = await NativeBridge.instance.loadSettingsJson();
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final folders = (map['romFolders'] as List<dynamic>?)?.cast<String>() ?? [];
      final standalones =
          (map['standaloneExes'] as Map<String, dynamic>?)?.map(
                (k, v) => MapEntry(k, v.toString()),
              ) ??
              {};
      final hideTouch = (map['hideTouchWithGamepad'] as bool?) ?? true;
      if (mounted) {
        setState(() {
          _romFolders
            ..clear()
            ..addAll(folders);
          _standaloneExes
            ..clear()
            ..addAll(standalones);
          _hideTouchWithGamepad = hideTouch;
        });
        widget.onStandaloneChanged?.call(Map<String, String>.from(_standaloneExes));
      }
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    final json = jsonEncode({
      'romFolders': _romFolders,
      'standaloneExes': _standaloneExes,
      'hideTouchWithGamepad': _hideTouchWithGamepad,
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
      await _saveSettings();
    }
    await widget.onScanRomFolder?.call(folder);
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
                ? '${entry.fileName} importada e validada (MD5 OK)!'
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

  Widget _buildBiosChip(BiosValidationStatus status) {
    switch (status) {
      case BiosValidationStatus.valid:
        return const Chip(
          avatar: Icon(Icons.check_circle, size: 16, color: Colors.greenAccent),
          label: Text('MD5 Válido'),
        );
      case BiosValidationStatus.invalid:
        return const Chip(
          avatar: Icon(Icons.error, size: 16, color: Colors.redAccent),
          label: Text('MD5 Inválido'),
        );
      case BiosValidationStatus.missing:
        return const Chip(
          avatar: Icon(Icons.warning_amber, size: 16, color: Colors.amber),
          label: Text('Ausente'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Pastas de ROMs com Scanner Real
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Pastas de Jogos (ROMs)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            FilledButton.tonalIcon(
              onPressed: _addAndScanFolder,
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('Adicionar & Escanear'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_romFolders.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.folder_open),
              title: Text('Nenhuma pasta adicionada'),
              subtitle: Text(
                'Clique em "Adicionar & Escanear" para importar todos os jogos de uma pasta de uma vez.',
              ),
            ),
          )
        else
          for (final folder in _romFolders)
            Card(
              child: ListTile(
                leading: const Icon(Icons.folder),
                title: Text(folder, overflow: TextOverflow.ellipsis),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Reescanear pasta',
                      icon: const Icon(Icons.refresh),
                      onPressed: () => widget.onScanRomFolder?.call(folder),
                    ),
                    IconButton(
                      tooltip: 'Remover pasta',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        setState(() => _romFolders.remove(folder));
                        await _saveSettings();
                      },
                    ),
                  ],
                ),
              ),
            ),

        const SizedBox(height: 24),

        // 2. Importador Real de BIOS com Validação MD5
        const Text(
          'Arquivos de BIOS (Validação MD5 Real)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Pasta local: ${NativeBridge.instance.biosDir}',
          style: const TextStyle(fontSize: 12, color: Colors.white54),
        ),
        const SizedBox(height: 8),
        for (int i = 0; i < _biosEntries.length; i++)
          Card(
            child: ListTile(
              title: Text(_biosEntries[i].fileName),
              subtitle: Text(_biosEntries[i].system),
              trailing: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildBiosChip(_biosEntries[i].status),
                  OutlinedButton(
                    onPressed: () => _importRealBios(i),
                    child: const Text('Importar'),
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 24),

        // 3. Emuladores Externos (Modo Launcher)
        const Text(
          'Modo Launcher (Consoles Modernos)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Aponte o executável oficial para abrir jogos de Switch, PS3, Wii U e Vita direto da biblioteca.',
          style: TextStyle(fontSize: 12, color: Colors.white54),
        ),
        const SizedBox(height: 8),
        for (final (coreId, label) in _standaloneSystems)
          Card(
            child: ListTile(
              leading: ConsoleLogo(brand: ConsoleBranding.of(coreId), size: 36),
              title: Text(label),
              subtitle: Text(
                _standaloneExes[coreId] ?? 'Não configurado',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: OutlinedButton(
                onPressed: () => _pickStandaloneExe(coreId, label),
                child: const Text('Selecionar .exe'),
              ),
            ),
          ),

        const SizedBox(height: 24),

        // 4. Controles Físicos & Touch
        const Text(
          'Controles (Teclado, Gamepad USB/BT e Touch)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              const ListTile(
                leading: Icon(Icons.sports_esports, color: Colors.greenAccent),
                title: Text('Suporte a Controles Físicos Ativo'),
                subtitle: Text(
                  'Xbox, PlayStation e 8BitDo são detectados automaticamente durante o jogo.',
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('Ocultar controles touch com gamepad físico'),
                subtitle: const Text(
                  'Esconde os botões na tela do celular quando um controle Bluetooth/USB estiver conectado.',
                ),
                value: _hideTouchWithGamepad,
                onChanged: (v) async {
                  setState(() => _hideTouchWithGamepad = v);
                  await _saveSettings();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
