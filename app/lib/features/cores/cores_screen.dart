import 'package:flutter/material.dart';

import '../../core/theme/console_branding.dart';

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
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final core = catalog[index];
        final brand = ConsoleBranding.of(core.id);
        final installed = installedIds.contains(core.id);

        return Card(
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: ConsoleLogo(brand: brand, size: 44),
            title: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: brand.primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border:
                        Border.all(color: brand.primary.withValues(alpha: 0.6)),
                  ),
                  child: Text(
                    brand.deviceCode,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: brand.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    brand.deviceName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Motor: ${core.name} • ${core.extensions.join(", ")}'
                '${core.requiresBios ? " • Requer BIOS" : ""}',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            trailing: installed
                ? OutlinedButton.icon(
                    onPressed: () => onToggleInstall(core.id),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Remover'),
                  )
                : FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: brand.primary),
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
