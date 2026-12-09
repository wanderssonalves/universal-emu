import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/widgets/status_badge.dart';

class CoreItem {
  final String id;
  final String name;
  final String system;
  final List<String> extensions;
  final bool requiresBios;
  final String version;

  const CoreItem({
    required this.id,
    required this.name,
    required this.system,
    required this.extensions,
    required this.requiresBios,
    this.version = 'v1.0.0',
  });
}

class CoresScreen extends StatefulWidget {
  final List<CoreItem> catalog;
  final Set<String> installedIds;
  final String searchQuery;
  final Future<void> Function(String coreId) onInstallOrUpdate;
  final Future<void> Function(String coreId) onRemove;

  const CoresScreen({
    super.key,
    required this.catalog,
    required this.installedIds,
    this.searchQuery = '',
    required this.onInstallOrUpdate,
    required this.onRemove,
  });

  @override
  State<CoresScreen> createState() => _CoresScreenState();
}

class _CoresScreenState extends State<CoresScreen> {
  final Set<String> _busyIds = <String>{};

  Future<void> _runBusy(String coreId, Future<void> Function() action) async {
    if (_busyIds.contains(coreId)) return;
    setState(() => _busyIds.add(coreId));
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(coreId));
      }
    }
  }

  static (String title, Color gradientColor) _platformVisual(
      CoreItem core, ConsoleBrand brand) {
    switch (core.id) {
      case 'fceumm':
        return ('8-Bit Retro (NES)', const Color(0xFFDC2626));
      case 'snes9x':
        return ('16-Bit Super (SNES)', const Color(0xFF7C3AED));
      case 'mgba':
        return ('Advance Handheld (GBA)', const Color(0xFF16A34A));
      case 'mupen64plus_next':
        return ('3D 64-Bit (N64)', const Color(0xFF2563EB));
      case 'melonds':
        return ('Dual Screen (NDS)', const Color(0xFFEA580C));
      default:
        return (brand.deviceName, brand.primary);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.searchQuery.trim().toLowerCase();
    final filtered = widget.catalog.where((c) {
      if (q.isEmpty) return true;
      final brand = ConsoleBranding.of(c.id);
      return c.system.toLowerCase().contains(q) ||
          c.name.toLowerCase().contains(q) ||
          brand.deviceName.toLowerCase().contains(q) ||
          brand.deviceCode.toLowerCase().contains(q);
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      children: [
        // Header
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.bluePrimary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.bluePrimary.withValues(alpha: 0.4),
                ),
              ),
              child: const Icon(
                Icons.layers_rounded,
                color: AppColors.blueAccent,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Central de Emulação e Motores',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Gerencie os sistemas, motores (núcleos) e componentes do emulador.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Horizontal platform cards
        for (final core in filtered) ...[
          EmulatorCard(
            core: core,
            brand: ConsoleBranding.of(core.id),
            displayTitle:
                _platformVisual(core, ConsoleBranding.of(core.id)).$1,
            gradientColor:
                _platformVisual(core, ConsoleBranding.of(core.id)).$2,
            installed: widget.installedIds.contains(core.id),
            busy: _busyIds.contains(core.id),
            onInstallOrUpdate: () =>
                _runBusy(core.id, () => widget.onInstallOrUpdate(core.id)),
            onRemove: () => _runBusy(core.id, () => widget.onRemove(core.id)),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class EmulatorCard extends StatefulWidget {
  final CoreItem core;
  final ConsoleBrand brand;
  final String displayTitle;
  final Color gradientColor;
  final bool installed;
  final bool busy;
  final VoidCallback onInstallOrUpdate;
  final VoidCallback onRemove;

  const EmulatorCard({
    super.key,
    required this.core,
    required this.brand,
    required this.displayTitle,
    required this.gradientColor,
    required this.installed,
    required this.busy,
    required this.onInstallOrUpdate,
    required this.onRemove,
  });

  @override
  State<EmulatorCard> createState() => _EmulatorCardState();
}

class _EmulatorCardState extends State<EmulatorCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: const [0.0, 0.32, 0.72, 1.0],
            colors: [
              widget.gradientColor.withValues(alpha: 0.72),
              widget.gradientColor.withValues(alpha: 0.28),
              AppColors.cardSurface,
              AppColors.cardSurface,
            ],
          ),
          border: Border.all(
            color: _hovered
                ? AppColors.blueAccent.withValues(alpha: 0.75)
                : AppColors.border,
          ),
          boxShadow: _hovered
              ? [
                  BoxShadow(
                    color: widget.gradientColor.withValues(alpha: 0.22),
                    blurRadius: 16,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            ConsoleLogo(brand: widget.brand, size: 48),
            const SizedBox(width: 16),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Motor: ${widget.core.name} • ${widget.core.extensions.join(", ")}'
                    '${widget.core.requiresBios ? " • Requer BIOS" : ""}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            if (isWide) ...[
              const SizedBox(width: 16),
              Expanded(
                flex: 2,
                child: Row(
                  children: [
                    if (widget.busy) ...[
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.blueAccent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Processando...',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.blueAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else if (widget.installed) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.greenAction,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Instalado (${widget.core.version})',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else ...[
                      const Icon(Icons.schedule_rounded,
                          size: 15, color: AppColors.textSecondary),
                      const SizedBox(width: 6),
                      const Text(
                        'Não instalado',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(width: 12),
            if (widget.installed) ...[
              FocusableButton(
                onPressed: widget.busy ? null : widget.onInstallOrUpdate,
                backgroundColor: AppColors.cardSurfaceHover,
                borderColor: AppColors.border,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded,
                        size: 16, color: AppColors.textPrimary),
                    SizedBox(width: 6),
                    Text('Atualizar'),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FocusableButton(
                onPressed: widget.busy ? null : widget.onRemove,
                backgroundColor: AppColors.redDanger.withValues(alpha: 0.18),
                borderColor: AppColors.redDanger.withValues(alpha: 0.65),
                glowColor: AppColors.redDanger,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_outline_rounded,
                        size: 16, color: Color(0xFFFCA5A5)),
                    SizedBox(width: 6),
                    Text('Remover',
                        style: TextStyle(color: Color(0xFFFCA5A5))),
                  ],
                ),
              ),
            ] else
              FocusableButton(
                onPressed: widget.busy ? null : widget.onInstallOrUpdate,
                backgroundColor: AppColors.bluePrimary,
                glowColor: AppColors.bluePrimary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.download_rounded, size: 17, color: Colors.white),
                    SizedBox(width: 6),
                    Text('Instalar'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
