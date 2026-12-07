import 'package:flutter/material.dart';

class CoreItem {
  final String id;
  final String name;
  final String system;
  final List<String> extensions;
  final bool requiresBios;

  const CoreItem({
    required this.id,
    required this.name,
    required this.system,
    required this.extensions,
    required this.requiresBios,
  });
}

class CoresScreen extends StatelessWidget {
  final List<CoreItem> catalog;
  final Set<String> installedIds;
  final void Function(String coreId) onToggleInstall;

  const CoresScreen({
    super.key,
    required this.catalog,
    required this.installedIds,
    required this.onToggleInstall,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: catalog.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final core = catalog[index];
        final installed = installedIds.contains(core.id);

        return Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            title: Text(core.system, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
              'Core: ${core.name} • Extensões: ${core.extensions.join(", ")}'
              '${core.requiresBios ? " • Requer BIOS" : ""}',
            ),
            trailing: installed
                ? OutlinedButton.icon(
                    onPressed: () => onToggleInstall(core.id),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Remover'),
                  )
                : FilledButton.icon(
                    onPressed: () => onToggleInstall(core.id),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('Instalar'),
                  ),
          ),
        );
      },
    );
  }
}
