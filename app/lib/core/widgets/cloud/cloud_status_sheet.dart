import 'dart:async';

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../cloud/cloud_sync_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../status_badge.dart';
import 'cloud_conflict_dialog.dart';
import 'cloud_sync_formatters.dart';

/// Executes an immediate cloud sync from pull-to-refresh on Home/Library and
/// presents a discreet localized floating [SnackBar] with the outcome.
Future<void> triggerPullToRefreshCloudSync(
  BuildContext context, {
  CloudSyncService? service,
}) async {
  final svc = service ?? CloudSyncService.instance;
  final l10n = AppLocalizations.of(context);
  if (!svc.isInitialized) {
    await svc.initialize();
  }
  if (!svc.isConnected) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            l10n?.cloudPullDisconnected ??
                'Conecte o Google Drive no ícone de nuvem no topo para sincronizar.',
          ),
        ),
      );
    }
    return;
  }

  final res = await svc.syncNow();
  if (!context.mounted) return;

  final String message;
  if (res.uploaded > 0 || res.downloaded > 0) {
    message = l10n?.cloudPullUpdated(res.downloaded, res.uploaded) ??
        'Nuvem atualizada: ${res.downloaded} baixado(s), ${res.uploaded} enviado(s)';
  } else if (res.conflicts > 0 || svc.conflicts.isNotEmpty) {
    message = l10n?.cloudSyncConflictTitle ?? 'Conflito de Save Detectado';
  } else if (res.hasErrors) {
    message = l10n?.cloudPullOfflineQueued ??
        'Sem conexão — saves mantidos na fila offline';
  } else {
    message = l10n?.cloudPullUpToDate ??
        'Tudo já está sincronizado com a nuvem';
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
      content: Text(message),
    ),
  );
}

/// Opens the compact Steam Cloud-style quick sheet (bottom sheet on mobile,
/// compact top-right popover dialog on desktop).
Future<void> showCloudStatusSheet(
  BuildContext context, {
  CloudSyncService? service,
}) {
  final svc = service ?? CloudSyncService.instance;
  final isMobile = MediaQuery.sizeOf(context).width < 760;

  if (isMobile) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (_) => SafeArea(
        child: CloudStatusSheet(service: svc),
      ),
    );
  }

  return showDialog<void>(
    context: context,
    barrierColor: Colors.black38,
    builder: (_) => Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 64, right: Spacing.xl),
        child: Material(
          color: AppColors.surface,
          elevation: 16,
          shape: RoundedRectangleBorder(
            borderRadius: Radii.mdAll,
            side: const BorderSide(color: AppColors.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: CloudStatusSheet(service: svc),
          ),
        ),
      ),
    ),
  );
}

/// Visual state categories rendered by [CloudStatusButton].
enum CloudHeaderState {
  synced,
  syncing,
  alert,
  disconnected,
}

/// Always-visible top-bar Cloud Sync button for both Mobile and Desktop headers.
class CloudStatusButton extends StatefulWidget {
  final CloudSyncService? service;
  final bool compactMobile;

  const CloudStatusButton({
    super.key,
    this.service,
    this.compactMobile = false,
  });

  @override
  State<CloudStatusButton> createState() => _CloudStatusButtonState();
}

class _CloudStatusButtonState extends State<CloudStatusButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  bool _hovered = false;
  bool _focused = false;

  CloudSyncService get _svc => widget.service ?? CloudSyncService.instance;

  @override
  void initState() {
    super.initState();
    _svc.addListener(_syncSpinState);
    _syncSpinState();
  }

  @override
  void didUpdateWidget(covariant CloudStatusButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSvc = oldWidget.service ?? CloudSyncService.instance;
    if (!identical(oldSvc, _svc)) {
      oldSvc.removeListener(_syncSpinState);
      _svc.addListener(_syncSpinState);
      _syncSpinState();
    }
  }

  void _syncSpinState() {
    if (_svc.isSyncing) {
      if (!_spinController.isAnimating) {
        _spinController.repeat();
      }
    } else if (_spinController.isAnimating) {
      _spinController.stop();
      _spinController.value = 0;
    }
  }

  @override
  void dispose() {
    _svc.removeListener(_syncSpinState);
    _spinController.dispose();
    super.dispose();
  }

  CloudHeaderState _resolveState(CloudSyncService svc) {
    if (svc.isSyncing) return CloudHeaderState.syncing;
    if (!svc.isConnected) return CloudHeaderState.disconnected;
    if (svc.conflicts.isNotEmpty ||
        svc.pendingUploads.isNotEmpty ||
        svc.lastError != null) {
      return CloudHeaderState.alert;
    }
    return CloudHeaderState.synced;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _svc,
      builder: (context, _) {
        final state = _resolveState(_svc);
        final hasConflict = _svc.conflicts.isNotEmpty;

        final (
          IconData icon,
          Color color,
          String tooltip,
          Key iconKey,
        ) = switch (state) {
          CloudHeaderState.syncing => (
              Icons.sync_rounded,
              AppColors.accent,
              l10n?.cloudStatusSyncingTooltip ??
                  'Sincronizando saves com o Google Drive...',
              const ValueKey<String>('cloud-status-syncing'),
            ),
          CloudHeaderState.alert => (
              hasConflict
                  ? Icons.cloud_sync_rounded
                  : Icons.cloud_queue_rounded,
              hasConflict ? AppColors.danger : AppColors.warning,
              l10n?.cloudStatusAlertTooltip ??
                  'Atenção na nuvem: conflito ou envio pendente',
              const ValueKey<String>('cloud-status-alert'),
            ),
          CloudHeaderState.synced => (
              Icons.cloud_done_rounded,
              AppColors.success,
              l10n?.cloudStatusConnectedTooltip ??
                  'Nuvem sincronizada (Google Drive)',
              const ValueKey<String>('cloud-status-synced'),
            ),
          CloudHeaderState.disconnected => (
              Icons.cloud_off_rounded,
              AppColors.textMuted,
              l10n?.cloudStatusDisconnectedTooltip ??
                  'Google Drive desconectado (toque para configurar)',
              const ValueKey<String>('cloud-status-disconnected'),
            ),
        };

        Widget iconWidget = Icon(
          icon,
          key: iconKey,
          size: widget.compactMobile ? 19 : 17,
          color: color,
        );
        if (state == CloudHeaderState.syncing) {
          iconWidget = RotationTransition(
            turns: _spinController,
            child: iconWidget,
          );
        }

        final badgeIcon = Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            iconWidget,
            if (state == CloudHeaderState.alert)
              Positioned(
                top: -2,
                right: -3,
                child: Container(
                  key: const ValueKey<String>('cloud-status-alert-dot'),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hasConflict ? AppColors.danger : AppColors.warning,
                    border: Border.all(
                      color: AppColors.surface,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
          ],
        );

        if (widget.compactMobile) {
          return Tooltip(
            message: tooltip,
            child: InkWell(
              key: const ValueKey<String>('cloud-status-button'),
              customBorder: const CircleBorder(),
              onTap: () => showCloudStatusSheet(context, service: _svc),
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: state == CloudHeaderState.alert
                        ? color.withValues(alpha: 0.55)
                        : AppColors.border,
                  ),
                ),
                child: badgeIcon,
              ),
            ),
          );
        }

        return Tooltip(
          message: tooltip,
          child: FocusableActionDetector(
            onShowHoverHighlight: (v) => setState(() => _hovered = v),
            onShowFocusHighlight: (v) => setState(() => _focused = v),
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  showCloudStatusSheet(context, service: _svc);
                  return null;
                },
              ),
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                key: const ValueKey<String>('cloud-status-button'),
                onTap: () => showCloudStatusSheet(context, service: _svc),
                child: AnimatedContainer(
                  duration: Motion.fast,
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _hovered
                        ? AppColors.surfaceAlt
                        : color.withValues(alpha: 0.10),
                    borderRadius: Radii.smAll,
                    border: Border.all(
                      color: _focused
                          ? AppColors.accent
                          : color.withValues(alpha: 0.30),
                    ),
                  ),
                  child: badgeIcon,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Compact 1-tap Steam Cloud popover / bottom sheet.
class CloudStatusSheet extends StatefulWidget {
  final CloudSyncService service;

  const CloudStatusSheet({
    super.key,
    required this.service,
  });

  @override
  State<CloudStatusSheet> createState() => _CloudStatusSheetState();
}

class _CloudStatusSheetState extends State<CloudStatusSheet> {
  bool _connecting = false;

  Future<void> _handleConnect() async {
    if (_connecting) return;
    setState(() => _connecting = true);
    try {
      final ok = await widget.service.connect();
      if (ok && widget.service.autoSync) {
        unawaited(widget.service.syncNow());
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';

    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) {
        final svc = widget.service;
        final connected = svc.isConnected;
        final syncing = svc.isSyncing;
        final conflictsCount = svc.conflicts.length;
        final pendingCount = svc.pendingUploads.length;
        final lastSyncText = CloudSyncFormatters.formatRelativeTime(
          svc.lastSyncUtc,
          english: isEnglish,
          neverLabel: l10n?.cloudSheetNeverSynced,
          justNowLabel: l10n?.cloudSheetJustNow,
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    connected
                        ? Icons.cloud_done_rounded
                        : Icons.cloud_off_rounded,
                    color: connected ? AppColors.success : AppColors.textMuted,
                    size: 20,
                  ),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Text(
                      l10n?.cloudSheetTitle ?? 'Google Drive Cloud',
                      style: AppTypography.title.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (connected)
                    StatusBadge(
                      label: l10n?.cloudSyncSynced ?? 'Sincronizado',
                      variant: conflictsCount > 0
                          ? BadgeVariant.warning
                          : BadgeVariant.success,
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.xs),
              Text(
                connected
                    ? (svc.accountEmail != null && svc.accountEmail!.isNotEmpty
                        ? '${svc.accountEmail} · ${l10n?.cloudSyncLastSync ?? 'Última sincronização'}: $lastSyncText'
                        : '${l10n?.cloudSyncLastSync ?? 'Última sincronização'}: $lastSyncText')
                    : (l10n?.cloudSheetSubtitleDisconnected ??
                        'Conecte sua conta Google para sincronizar saves automaticamente estilo Steam Cloud.'),
                style: AppTypography.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              if (svc.lastError != null && svc.lastError!.isNotEmpty) ...[
                const SizedBox(height: Spacing.sm),
                Text(
                  svc.lastError!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: Spacing.md),
              if (!connected)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey<String>('cloud-sheet-connect-btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                    ),
                    onPressed: _connecting ? null : _handleConnect,
                    icon: _connecting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onAccent,
                            ),
                          )
                        : const Icon(Icons.add_to_drive_rounded, size: 18),
                    label: Text(
                      l10n?.cloudSheetConnectButton ?? 'Conectar Google Drive',
                    ),
                  ),
                )
              else ...[
                if (conflictsCount > 0) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey<String>('cloud-sheet-resolve-btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.warning,
                        foregroundColor: AppColors.onAccent,
                      ),
                      onPressed: () {
                        Navigator.of(context).pop();
                        showDialog<void>(
                          context: context,
                          builder: (_) => CloudConflictDialog(service: svc),
                        );
                      },
                      icon: const Icon(Icons.warning_amber_rounded, size: 18),
                      label: Text(
                        '${l10n?.cloudSheetResolveConflicts ?? 'Resolver Conflito(s)'} ($conflictsCount)',
                      ),
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                ],
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey<String>('cloud-sheet-sync-now-btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                    ),
                    onPressed: syncing ? null : () => unawaited(svc.syncNow()),
                    icon: syncing
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onAccent,
                            ),
                          )
                        : const Icon(Icons.sync_rounded, size: 18),
                    label: Text(l10n?.cloudSyncNow ?? 'Sincronizar Agora'),
                  ),
                ),
                const SizedBox(height: Spacing.md),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: Radii.smAll,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n?.cloudSheetAutoSyncTitle ??
                                  'Sincronização Automática',
                              style: AppTypography.body.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              l10n?.cloudSheetAutoSyncSubtitle ??
                                  'Baixa ao abrir jogos e envia ao salvar ou sair',
                              style: AppTypography.caption.copyWith(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        key: const ValueKey<String>('cloud-sheet-autosync-switch'),
                        value: svc.autoSync,
                        activeTrackColor: AppColors.accent,
                        onChanged: (v) => unawaited(svc.setAutoSync(v)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Row(
                  children: [
                    Icon(
                      pendingCount > 0
                          ? Icons.cloud_upload_outlined
                          : Icons.inventory_2_outlined,
                      size: 14,
                      color: pendingCount > 0
                          ? AppColors.warning
                          : AppColors.textMuted,
                    ),
                    const SizedBox(width: Spacing.xs),
                    Expanded(
                      child: Text(
                        pendingCount > 0
                            ? '${l10n?.cloudSheetPendingQueue ?? 'Envios pendentes na fila offline'}: $pendingCount'
                            : '${svc.syncedFileCount} arquivo(s) · ${CloudSyncFormatters.formatBytes(svc.syncedTotalBytes)}',
                        style: AppTypography.mono.copyWith(
                          fontSize: 11,
                          color: pendingCount > 0
                              ? AppColors.warning
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: AppColors.textMuted,
                      ),
                      onPressed:
                          syncing ? null : () => unawaited(svc.disconnect()),
                      child: Text(
                        l10n?.cloudSyncDisconnect ?? 'Desconectar',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
