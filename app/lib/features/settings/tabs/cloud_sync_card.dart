import 'package:flutter/material.dart';

import '../../../core/cloud/cloud_sync_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';
import '../widgets/cloud_conflict_dialog.dart';
import '../widgets/cloud_sync_subwidgets.dart';
import 'cloud_drive_setup_dialog.dart';

export '../widgets/cloud_conflict_dialog.dart'
    show CloudConflictResolutionDialog;

/// Card de sincronização de saves na nuvem via Google Drive (Console Archive).
class CloudSyncCard extends StatefulWidget {
  final CloudSyncService? service;

  const CloudSyncCard({super.key, this.service});

  @override
  State<CloudSyncCard> createState() => _CloudSyncCardState();
}

class _CloudSyncCardState extends State<CloudSyncCard> {
  late final CloudSyncService _service;
  bool _connecting = false;
  bool _disconnecting = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? CloudSyncService.instance;
    if (!_service.isInitialized) {
      _initServiceSafely();
    }
  }

  Future<void> _initServiceSafely() async {
    try {
      await _service.initialize();
    } catch (_) {
      // Ambientes de teste/headless sem acesso ao filesystem permanecem seguros.
    }
  }

  Future<void> _handleConnect() async {
    if (_connecting || _disconnecting) return;
    final hasClientId = await _service.hasOAuthClientId();
    if (!hasClientId) {
      if (!mounted) return;
      final saved = await CloudDriveSetupDialog.show(
        context,
        service: _service,
      );
      if (!saved || !mounted) return;
    }
    setState(() => _connecting = true);
    try {
      final ok = await _service.connect();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            ok
                ? 'Google Drive conectado com sucesso.'
                : (_service.lastError ??
                    'Não foi possível conectar ao Google Drive.'),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  Future<void> _handleConfigureOAuth() async {
    if (_connecting || _disconnecting) return;
    final saved = await CloudDriveSetupDialog.show(
      context,
      service: _service,
    );
    if (!saved || !mounted) return;
    if (!_service.isConnected) {
      await _handleConnect();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Credenciais OAuth do Google Drive atualizadas.'),
        ),
      );
    }
  }

  Future<void> _handleDisconnect() async {
    if (_connecting || _disconnecting) return;
    setState(() => _disconnecting = true);
    try {
      await _service.disconnect();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Conta Google Drive desconectada.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _disconnecting = false);
      }
    }
  }

  Future<void> _handleSyncNow() async {
    if (!_service.isConnected || _service.isSyncing) return;
    final summary = await _service.syncAll();
    if (!mounted) return;
    final msg = summary.hasErrors
        ? 'Sincronização concluída com avisos: ${summary.errors.first}'
        : 'Sync concluído: ${summary.uploaded} enviado(s), '
            '${summary.downloaded} baixado(s)'
            '${summary.conflicts > 0 ? ', ${summary.conflicts} conflito(s)' : ''}.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(msg),
      ),
    );
  }

  Future<void> _openConflictDialog() async {
    if (_service.conflicts.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (context) => CloudConflictResolutionDialog(service: _service),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final connected = _service.isConnected;
        final email = _service.accountEmail?.trim();
        final statusText = connected
            ? (email != null && email.isNotEmpty
                ? 'Conectado: $email'
                : 'Conectado ao Google Drive')
            : 'Não conectado';
        final conflicts = _service.conflicts;
        final events = _service.recentEvents.take(5).toList(growable: false);
        final pendingCount = _service.pendingUploads.length;

        final badge = conflicts.isNotEmpty
            ? StatusBadge(
                label: '${conflicts.length} conflito(s)',
                variant: BadgeVariant.warning,
                icon: Icons.warning_amber_rounded,
              )
            : connected
                ? const StatusBadge(
                    label: 'Conectado',
                    variant: BadgeVariant.success,
                    icon: Icons.cloud_done_outlined,
                  )
                : const StatusBadge(
                    label: 'Desconectado',
                    variant: BadgeVariant.neutral,
                    icon: Icons.cloud_off_outlined,
                  );

        return Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 480;

              final headerTitle = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.cloud_sync_outlined,
                    size: 26,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cloud Sync — Google Drive',
                          style: AppTypography.title.copyWith(
                            fontSize: 15,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: Spacing.xxs),
                        Text(
                          statusText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(
                            color: connected
                                ? AppColors.success
                                : AppColors.textMuted,
                            fontWeight:
                                connected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (compact) ...[
                    headerTitle,
                    const SizedBox(height: Spacing.sm),
                    badge,
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: headerTitle),
                        const SizedBox(width: Spacing.md),
                        badge,
                      ],
                    ),
                  const SizedBox(height: Spacing.md),
                  Wrap(
                    spacing: Spacing.lg,
                    runSpacing: Spacing.xs,
                    children: [
                      CloudSyncMetricChip(
                        icon: Icons.folder_copy_outlined,
                        label:
                            '${_service.syncedFileCount} arquivo(s) • ${CloudSyncFormatters.formatBytes(_service.syncedTotalBytes)}',
                      ),
                      CloudSyncMetricChip(
                        icon: Icons.schedule_rounded,
                        label:
                            'Último sync: ${CloudSyncFormatters.formatTimestamp(_service.lastSyncUtc)}',
                      ),
                      if (pendingCount > 0)
                        CloudSyncMetricChip(
                          icon: Icons.cloud_upload_outlined,
                          label: '$pendingCount pendente(s) na fila',
                          color: AppColors.warning,
                        ),
                    ],
                  ),
                  const SizedBox(height: Spacing.md),
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.sm,
                    children: [
                      if (!connected)
                        FocusableButton(
                          onPressed: _connecting ? null : _handleConnect,
                          backgroundColor: AppColors.accent,
                          borderColor: AppColors.accent,
                          foregroundColor: AppColors.onAccent,
                          borderRadius: Radii.sm,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_connecting) ...[
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.onAccent,
                                  ),
                                ),
                                const SizedBox(width: Spacing.sm),
                              ] else ...[
                                const Icon(
                                  Icons.add_to_drive_rounded,
                                  size: 16,
                                  color: AppColors.onAccent,
                                ),
                                const SizedBox(width: Spacing.xs),
                              ],
                              Flexible(
                                child: Text(
                                  _connecting
                                      ? 'Conectando...'
                                      : 'Conectar Google Drive',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.onAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        FocusableButton(
                          onPressed: _disconnecting || _service.isSyncing
                              ? null
                              : _handleDisconnect,
                          backgroundColor: AppColors.surfaceAlt,
                          borderColor: AppColors.border,
                          foregroundColor: AppColors.text,
                          borderRadius: Radii.sm,
                          child: Text(
                            _disconnecting ? 'Desconectando...' : 'Desconectar',
                          ),
                        ),
                      FocusableButton(
                        onPressed:
                            (!connected || _service.isSyncing || _connecting)
                                ? null
                                : _handleSyncNow,
                        backgroundColor: connected
                            ? AppColors.accentSoft
                            : AppColors.surfaceAlt,
                        borderColor:
                            connected ? AppColors.accent : AppColors.border,
                        foregroundColor:
                            connected ? AppColors.text : AppColors.textDisabled,
                        borderRadius: Radii.sm,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_service.isSyncing) ...[
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.accent,
                                ),
                              ),
                              const SizedBox(width: Spacing.sm),
                            ] else ...[
                              Icon(
                                Icons.sync_rounded,
                                size: 16,
                                color: connected
                                    ? AppColors.accent
                                    : AppColors.textDisabled,
                              ),
                              const SizedBox(width: Spacing.xs),
                            ],
                            Flexible(
                              child: Text(
                                _service.isSyncing
                                    ? 'Sincronizando...'
                                    : 'Sincronizar Agora',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FocusableButton(
                        onPressed:
                            (_connecting || _disconnecting || _service.isSyncing)
                                ? null
                                : _handleConfigureOAuth,
                        backgroundColor: AppColors.surfaceAlt,
                        borderColor: AppColors.border,
                        foregroundColor: AppColors.textMuted,
                        borderRadius: Radii.sm,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.vpn_key_outlined,
                              size: 15,
                              color: AppColors.textMuted,
                            ),
                            SizedBox(width: Spacing.xs),
                            Text('Configurar OAuth'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (conflicts.isNotEmpty) ...[
                    const SizedBox(height: Spacing.md),
                    CloudSyncConflictBanner(
                      count: conflicts.length,
                      onResolve: _openConflictDialog,
                    ),
                  ],
                  const Divider(
                    height: Spacing.xl,
                    color: AppColors.borderSubtle,
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Sincronização Automática'),
                          subtitle: Text(
                            'Sincroniza seus saves ao iniciar e encerrar cada jogo (com fila offline).',
                            style: AppTypography.caption
                                .copyWith(color: AppColors.textMuted),
                          ),
                          value: _service.autoSync,
                          onChanged: (v) => _service.setAutoSync(v),
                        ),
                        const Divider(
                          height: Spacing.md,
                          color: AppColors.borderSubtle,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Incluir Save States (máx. 32 MB)',
                          ),
                          subtitle: Text(
                            'Além dos saves de bateria (.srm/.sav/.mcr), envia também .state/.state0–9 até 32 MB.',
                            style: AppTypography.caption
                                .copyWith(color: AppColors.textMuted),
                          ),
                          value: _service.includeSaveStates,
                          onChanged: (v) => _service.setIncludeSaveStates(v),
                        ),
                      ],
                    ),
                  ),
                  if (events.isNotEmpty) ...[
                    const Divider(
                      height: Spacing.xl,
                      color: AppColors.borderSubtle,
                    ),
                    CloudSyncActivityLog(events: events),
                  ],
                ],
              );
            },
          ),
        );
      },
    );
  }
}
