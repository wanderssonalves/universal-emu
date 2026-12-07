import 'package:flutter/material.dart';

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
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final List<String> _romFolders = <String>[
    'C:/ROMs/GBA',
    'C:/ROMs/SNES',
    'C:/ROMs/PS1',
  ];

  final List<BiosEntry> _biosEntries = <BiosEntry>[
    const BiosEntry(
      fileName: 'scph5501.bin',
      system: 'PlayStation (NTSC-U)',
      expectedMd5: '490f666e1afb15b7362b406ed1cea246',
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5500.bin',
      system: 'PlayStation (NTSC-J)',
      expectedMd5: '8dd7d5296a650fac7319bce665a6a53c',
      status: BiosValidationStatus.valid,
    ),
    const BiosEntry(
      fileName: 'gba_bios.bin',
      system: 'Game Boy Advance (Opcional)',
      expectedMd5: 'a860e8c0b6d573d191e4ec7db1b1e4f6',
      status: BiosValidationStatus.missing,
    ),
  ];

  final Map<String, String> _controlBindings = <String, String>{
    'D-Pad Cima': 'Tecla W / D-Pad Up',
    'D-Pad Baixo': 'Tecla S / D-Pad Down',
    'D-Pad Esquerda': 'Tecla A / D-Pad Left',
    'D-Pad Direita': 'Tecla D / D-Pad Right',
    'Botão A': 'Tecla Z / Gamepad A',
    'Botão B': 'Tecla X / Gamepad B',
    'Botão X': 'Tecla C / Gamepad X',
    'Botão Y': 'Tecla V / Gamepad Y',
    'L1 / L': 'Tecla Q / Gamepad LB',
    'R1 / R': 'Tecla E / Gamepad RB',
    'Start': 'Enter / Gamepad Start',
    'Select': 'Shift / Gamepad Back',
  };

  bool _hideTouchWithGamepad = true;

  Future<void> _addRomFolder() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Adicionar pasta de ROMs'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Caminho da pasta',
            hintText: 'Ex: D:/Jogos/Retro',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (result != null && result.isNotEmpty && !_romFolders.contains(result)) {
      setState(() => _romFolders.add(result));
    }
  }

  Future<void> _importBios(int index) async {
    final entry = _biosEntries[index];
    final controller = TextEditingController(text: entry.expectedMd5);
    final md5Input = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Importar ${entry.fileName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MD5 esperado:\n${entry.expectedMd5}',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Hash MD5 do arquivo selecionado',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(controller.text.trim().toLowerCase()),
            child: const Text('Validar e importar'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (md5Input == null || md5Input.isEmpty) return;

    final isValid = md5Input == entry.expectedMd5.toLowerCase();
    setState(() {
      _biosEntries[index] = entry.copyWith(
        status: isValid
            ? BiosValidationStatus.valid
            : BiosValidationStatus.invalid,
      );
    });
  }

  Future<void> _remapControl(String action) async {
    final controller = TextEditingController(text: _controlBindings[action]);
    final newBinding = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remapear $action'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nova tecla ou botão do gamepad',
            hintText: 'Ex: Tecla K / Gamepad Y',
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

    if (newBinding != null && newBinding.isNotEmpty) {
      setState(() => _controlBindings[action] = newBinding);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _SectionHeader(
          title: 'Pastas de ROMs',
          trailing: FilledButton.tonalIcon(
            onPressed: _addRomFolder,
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: const Text('Adicionar pasta'),
          ),
        ),
        Card(
          child: _romFolders.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Nenhuma pasta configurada.',
                    style: TextStyle(color: Colors.white54),
                  ),
                )
              : Column(
                  children: [
                    for (int i = 0; i < _romFolders.length; i++) ...[
                      ListTile(
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(_romFolders[i]),
                        trailing: IconButton(
                          tooltip: 'Remover pasta',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () =>
                              setState(() => _romFolders.removeAt(i)),
                        ),
                      ),
                      if (i < _romFolders.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 24),
        const _SectionHeader(title: 'Arquivos de BIOS (Validação MD5)'),
        Card(
          child: Column(
            children: [
              for (int i = 0; i < _biosEntries.length; i++) ...[
                _buildBiosTile(i, _biosEntries[i]),
                if (i < _biosEntries.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        const _SectionHeader(title: 'Controles e Gamepad'),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text(
                  'Ocultar controles touch com gamepad físico',
                ),
                subtitle: const Text(
                  'Esconde automaticamente o overlay touch ao detectar controle USB ou Bluetooth.',
                ),
                value: _hideTouchWithGamepad,
                onChanged: (value) =>
                    setState(() => _hideTouchWithGamepad = value),
              ),
              const Divider(height: 1),
              for (final entry in _controlBindings.entries) ...[
                ListTile(
                  leading: const Icon(Icons.gamepad_outlined, size: 20),
                  title: Text(entry.key),
                  subtitle: Text(
                    entry.value,
                    style: const TextStyle(color: Colors.white60),
                  ),
                  trailing: TextButton(
                    onPressed: () => _remapControl(entry.key),
                    child: const Text('Remapear'),
                  ),
                ),
                if (entry.key != _controlBindings.keys.last)
                  const Divider(height: 1),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBiosTile(int index, BiosEntry entry) {
    final (IconData icon, Color color, String label) = switch (entry.status) {
      BiosValidationStatus.valid => (
          Icons.verified_outlined,
          Colors.greenAccent,
          'MD5 válido',
        ),
      BiosValidationStatus.invalid => (
          Icons.error_outline,
          Colors.redAccent,
          'MD5 inválido',
        ),
      BiosValidationStatus.missing => (
          Icons.warning_amber_outlined,
          Colors.amberAccent,
          'Ausente',
        ),
    };

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text('${entry.fileName} — ${entry.system}'),
      subtitle: Text(
        'Status: $label • MD5: ${entry.expectedMd5.substring(0, 12)}...',
        style: const TextStyle(fontSize: 12, color: Colors.white60),
      ),
      trailing: FilledButton.tonal(
        onPressed: () => _importBios(index),
        child: Text(
          entry.status == BiosValidationStatus.valid ? 'Revalidar' : 'Importar',
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const _SectionHeader({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
