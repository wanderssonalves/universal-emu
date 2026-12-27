import 'package:flutter/material.dart';

import '../../../core/cloud/cloud_sync_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';

/// Shared formatting utilities for Cloud Sync cards and dialogs.
class CloudSyncFormatters {
  CloudSyncFormatters._();

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String formatTimestamp(DateTime? utc) {
    if (utc == null) return 'Nunca sincronizado';
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  static String formatDateTime(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  static String formatEventTime(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }
}

/// Compact metric chip for Cloud Sync status summaries.
class CloudSyncMetricChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const CloudSyncMetricChip({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.textMuted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: c),
        const SizedBox(width: Spacing.xs),
        Flexible(
          child: Text(
            label,
            style: AppTypography.mono.copyWith(fontSize: 11.5, color: c),
          ),
        ),
      ],
    );
  }
}

/// Warning banner displayed when one or more save conflicts need resolution.
class CloudSyncConflictBanner extends StatelessWidget {
  final int count;
  final VoidCallback onResolve;

  const CloudSyncConflictBanner({
    super.key,
    required this.count,
    required this.onResolve,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: Radii.smAll,
        border: Border.all(
          color: AppColors.warning.withValues(alpha: 0.45),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textBlock = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 20,
                color: AppColors.warning,
              ),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count == 1
                          ? '1 conflito de save detectado'
                          : '$count conflitos de save detectados',
                      style: AppTypography.caption.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.warning,
                      ),
                    ),
                    const SizedBox(height: Spacing.xxs),
                    Text(
                      'Versões local e do Google Drive foram alteradas em dispositivos diferentes. Escolha qual manter.',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final button = FocusableButton(
            onPressed: onResolve,
            backgroundColor: AppColors.warning,
            borderColor: AppColors.warning,
            foregroundColor: AppColors.onAccent,
            borderRadius: Radii.sm,
            child: const Text(
              'Resolver Conflitos',
              style: TextStyle(color: AppColors.onAccent),
            ),
          );

          if (constraints.maxWidth < 440) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                textBlock,
                const SizedBox(height: Spacing.sm),
                button,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: textBlock),
              const SizedBox(width: Spacing.md),
              button,
            ],
          );
        },
      ),
    );
  }
}

/// Recent Cloud Sync activity log section.
class CloudSyncActivityLog extends StatelessWidget {
  final List<CloudSyncEvent> events;

  const CloudSyncActivityLog({
    super.key,
    required this.events,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Atividade Recente',
          style: AppTypography.caption.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: Spacing.sm),
        for (final event in events)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    event.isError
                        ? Icons.error_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 14,
                    color: event.isError ? AppColors.danger : AppColors.success,
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Text(
                  CloudSyncFormatters.formatEventTime(event.timestampUtc),
                  style: AppTypography.mono.copyWith(
                    fontSize: 11,
                    color: AppColors.textDisabled,
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Text(
                    event.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(
                      color: event.isError
                          ? AppColors.danger
                          : AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
