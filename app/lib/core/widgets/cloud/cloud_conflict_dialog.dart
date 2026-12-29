import 'package:flutter/material.dart';

import '../../cloud/cloud_sync_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../status_badge.dart';
import 'cloud_sync_formatters.dart';

typedef CloudConflictDialog = CloudConflictResolutionDialog;

/// Modal responsivo para resolução de conflitos de save (Local vs Google Drive).
class CloudConflictResolutionDialog extends StatefulWidget {
  final CloudSyncService service;
  final Set<String>? filterRelativePaths;

  const CloudConflictResolutionDialog({
    super.key,
    required this.service,
    this.filterRelativePaths,
  });

  @override
  State<CloudConflictResolutionDialog> createState() =>
      _CloudConflictResolutionDialogState();
}

class _CloudConflictResolutionDialogState
    extends State<CloudConflictResolutionDialog> {
  bool _resolving = false;
  String? _error;

  List<CloudSyncConflict> get _visibleConflicts {
    final all = widget.service.conflicts;
    final filter = widget.filterRelativePaths;
    if (filter == null || filter.isEmpty) return all;
    final filtered =
        all.where((c) => filter.contains(c.relativePath)).toList(growable: false);
    return filtered.isNotEmpty ? filtered : all;
  }

  Future<void> _resolve(
    CloudSyncConflict conflict,
    CloudConflictResolution resolution,
  ) async {
    if (_resolving) return;
    setState(() {
      _resolving = true;
      _error = null;
    });
    try {
      await widget.service.resolveConflict(conflict, resolution);
      if (!mounted) return;
      final remaining = widget.filterRelativePaths != null
          ? widget.service.conflicts
              .where((c) => widget.filterRelativePaths!.contains(c.relativePath))
              .isEmpty
          : widget.service.conflicts.isEmpty;
      if (remaining) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Falha ao resolver conflito: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _resolving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.mdAll,
        side: const BorderSide(color: AppColors.border),
      ),
      insetPadding: const EdgeInsets.all(Spacing.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListenableBuilder(
          listenable: widget.service,
          builder: (context, _) {
            final conflicts = _visibleConflicts;
            if (conflicts.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(Spacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 32,
                      color: AppColors.success,
                    ),
                    const SizedBox(height: Spacing.sm),
                    Text(
                      'Todos os conflitos foram resolvidos.',
                      style: AppTypography.title.copyWith(fontSize: 15),
                    ),
                    const SizedBox(height: Spacing.md),
                    FocusableButton(
                      onPressed: () => Navigator.of(context).pop(),
                      backgroundColor: AppColors.accent,
                      borderColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                      borderRadius: Radii.sm,
                      child: const Text(
                        'Fechar',
                        style: TextStyle(color: AppColors.onAccent),
                      ),
                    ),
                  ],
                ),
              );
            }

            final conflict = conflicts.first;
            final localCard = _ConflictSideCard(
              title: 'Local (Este dispositivo)',
              icon: Icons.computer_rounded,
              dateText:
                  CloudSyncFormatters.formatDateTime(conflict.localModifiedUtc),
              sizeText:
                  CloudSyncFormatters.formatBytes(conflict.localSizeBytes),
              deviceText: 'Arquivo local',
              hashPrefix: conflict.localSha256.length >= 8
                  ? conflict.localSha256.substring(0, 8)
                  : conflict.localSha256,
            );
            final remoteCard = _ConflictSideCard(
              title: 'Google Drive (Remoto)',
              icon: Icons.cloud_outlined,
              dateText: CloudSyncFormatters.formatDateTime(
                conflict.remoteModifiedUtc,
              ),
              sizeText:
                  CloudSyncFormatters.formatBytes(conflict.remoteSizeBytes),
              deviceText: (conflict.remoteDevice != null &&
                      conflict.remoteDevice!.trim().isNotEmpty)
                  ? conflict.remoteDevice!.trim()
                  : 'Outro dispositivo',
              hashPrefix: conflict.remoteSha256.length >= 8
                  ? conflict.remoteSha256.substring(0, 8)
                  : conflict.remoteSha256,
            );

            return SingleChildScrollView(
              padding: const EdgeInsets.all(Spacing.xl),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stackCards = constraints.maxWidth < 440;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.compare_arrows_rounded,
                            color: AppColors.warning,
                            size: 22,
                          ),
                          const SizedBox(width: Spacing.sm),
                          Expanded(
                            child: Text(
                              'Resolução de Conflito de Save',
                              style: AppTypography.title.copyWith(
                                fontSize: 16,
                                color: AppColors.text,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _resolving
                                ? null
                                : () => Navigator.of(context).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AppColors.textMuted,
                            ),
                            tooltip: 'Fechar',
                          ),
                        ],
                      ),
                      const SizedBox(height: Spacing.xs),
                      Wrap(
                        spacing: Spacing.sm,
                        runSpacing: Spacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge(
                            label: conflict.coreId ==
                                    CloudSyncService.rootSavesBucket
                                ? 'Saves'
                                : conflict.coreId,
                            variant: BadgeVariant.info,
                          ),
                          if (conflicts.length > 1)
                            StatusBadge(
                              label: '1 de ${conflicts.length}',
                              variant: BadgeVariant.warning,
                            ),
                          Text(
                            conflict.fileName,
                            style: AppTypography.mono.copyWith(
                              color: AppColors.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Spacing.md),
                      if (stackCards) ...[
                        localCard,
                        const SizedBox(height: Spacing.sm),
                        remoteCard,
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: localCard),
                            const SizedBox(width: Spacing.md),
                            Expanded(child: remoteCard),
                          ],
                        ),
                      if (_error != null) ...[
                        const SizedBox(height: Spacing.md),
                        Text(
                          _error!,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ],
                      const SizedBox(height: Spacing.lg),
                      if (_resolving)
                        const Padding(
                          padding: EdgeInsets.only(bottom: Spacing.md),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.accent,
                                ),
                              ),
                              SizedBox(width: Spacing.sm),
                              Text('Aplicando resolução...'),
                            ],
                          ),
                        ),
                      Wrap(
                        spacing: Spacing.sm,
                        runSpacing: Spacing.sm,
                        children: [
                          FocusableButton(
                            onPressed: _resolving
                                ? null
                                : () => _resolve(
                                      conflict,
                                      CloudConflictResolution.keepLocal,
                                    ),
                            backgroundColor: AppColors.accent,
                            borderColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                            borderRadius: Radii.sm,
                            child: const Text(
                              'Manter Local (enviar)',
                              style: TextStyle(color: AppColors.onAccent),
                            ),
                          ),
                          FocusableButton(
                            onPressed: _resolving
                                ? null
                                : () => _resolve(
                                      conflict,
                                      CloudConflictResolution.useRemote,
                                    ),
                            backgroundColor: AppColors.surfaceAlt,
                            borderColor: AppColors.border,
                            foregroundColor: AppColors.text,
                            borderRadius: Radii.sm,
                            child: const Text('Usar do Google Drive'),
                          ),
                          FocusableButton(
                            onPressed: _resolving
                                ? null
                                : () => _resolve(
                                      conflict,
                                      CloudConflictResolution.keepBoth,
                                    ),
                            backgroundColor: AppColors.surfaceAlt,
                            borderColor: AppColors.border,
                            foregroundColor: AppColors.text,
                            borderRadius: Radii.sm,
                            child: const Text('Manter Ambos'),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ConflictSideCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String dateText;
  final String sizeText;
  final String deviceText;
  final String hashPrefix;

  const _ConflictSideCard({
    required this.title,
    required this.icon,
    required this.dateText,
    required this.sizeText,
    required this.deviceText,
    required this.hashPrefix,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.accent),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.caption.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          _DetailRow(label: 'Data', value: dateText),
          const SizedBox(height: Spacing.xs),
          _DetailRow(label: 'Tamanho', value: sizeText),
          const SizedBox(height: Spacing.xs),
          _DetailRow(label: 'Origem', value: deviceText),
          const SizedBox(height: Spacing.xs),
          _DetailRow(label: 'SHA-256', value: hashPrefix),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label: ',
          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.mono.copyWith(
              fontSize: 11.5,
              color: AppColors.text,
            ),
          ),
        ),
      ],
    );
  }
}
