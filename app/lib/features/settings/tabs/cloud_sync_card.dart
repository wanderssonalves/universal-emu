import 'package:flutter/material.dart';

import '../../../core/cloud/cloud_sync_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';
import 'cloud_drive_setup_dialog.dart';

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

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String _formatTimestamp(DateTime? utc) {
    if (utc == null) return 'Nunca sincronizado';
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  static String _formatEventTime(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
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
                      _MetricChip(
                        icon: Icons.folder_copy_outlined,
                        label:
                            '${_service.syncedFileCount} arquivo(s) • ${_formatBytes(_service.syncedTotalBytes)}',
                      ),
                      _MetricChip(
                        icon: Icons.schedule_rounded,
                        label:
                            'Último sync: ${_formatTimestamp(_service.lastSyncUtc)}',
                      ),
                      if (pendingCount > 0)
                        _MetricChip(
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
                    _ConflictBanner(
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
                                color: event.isError
                                    ? AppColors.danger
                                    : AppColors.success,
                              ),
                            ),
                            const SizedBox(width: Spacing.sm),
                            Text(
                              _formatEventTime(event.timestampUtc),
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
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _MetricChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _MetricChip({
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

class _ConflictBanner extends StatelessWidget {
  final int count;
  final VoidCallback onResolve;

  const _ConflictBanner({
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

/// Modal responsivo para resolução de conflitos de save (Local vs Google Drive).
class CloudConflictResolutionDialog extends StatefulWidget {
  final CloudSyncService service;

  const CloudConflictResolutionDialog({
    super.key,
    required this.service,
  });

  @override
  State<CloudConflictResolutionDialog> createState() =>
      _CloudConflictResolutionDialogState();
}

class _CloudConflictResolutionDialogState
    extends State<CloudConflictResolutionDialog> {
  bool _resolving = false;
  String? _error;

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String _formatDateTime(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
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
      if (widget.service.conflicts.isEmpty) {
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
            final conflicts = widget.service.conflicts;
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
              dateText: _formatDateTime(conflict.localModifiedUtc),
              sizeText: _formatBytes(conflict.localSizeBytes),
              deviceText: 'Arquivo local',
              hashPrefix: conflict.localSha256.length >= 8
                  ? conflict.localSha256.substring(0, 8)
                  : conflict.localSha256,
            );
            final remoteCard = _ConflictSideCard(
              title: 'Google Drive (Remoto)',
              icon: Icons.cloud_outlined,
              dateText: _formatDateTime(conflict.remoteModifiedUtc),
              sizeText: _formatBytes(conflict.remoteSizeBytes),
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
                            label: conflict.coreId,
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
