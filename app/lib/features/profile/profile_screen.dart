import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/profile/player_profile.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/status_badge.dart';

class ProfileScreen extends StatefulWidget {
  final int totalGames;
  final int totalPlaySeconds;
  final VoidCallback onOpenRetroSettings;

  const ProfileScreen({
    super.key,
    required this.totalGames,
    required this.totalPlaySeconds,
    required this.onOpenRetroSettings,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<void> _pickAvatar(PlayerProfileStore profile) async {
    final path = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar foto de perfil (PNG, JPG, WEBP)',
    );
    if (path == null || path.isEmpty) return;
    await profile.setAvatarPath(path);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Foto de perfil atualizada!'),
        ),
      );
    }
  }

  Future<void> _editProfileDialog(PlayerProfileStore profile) async {
    final nameCtrl = TextEditingController(text: profile.displayName);
    final bioCtrl = TextEditingController(text: profile.bio);
    final sysCtrl = TextEditingController(text: profile.favoriteSystem);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.mdAll,
          side: const BorderSide(color: AppColors.border),
        ),
        title: const Text('Editar Perfil'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nome do Jogador'),
              ),
              const SizedBox(height: Spacing.md),
              TextField(
                controller: bioCtrl,
                decoration: const InputDecoration(labelText: 'Bio / Título'),
              ),
              const SizedBox(height: Spacing.md),
              TextField(
                controller: sysCtrl,
                decoration: const InputDecoration(labelText: 'Console Favorito'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await profile.updateProfileDetails(
        name: nameCtrl.text,
        newBio: bioCtrl.text,
        newFavoriteSystem: sysCtrl.text,
      );
    }
    nameCtrl.dispose();
    bioCtrl.dispose();
    sysCtrl.dispose();
  }

  String _formatHours(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final mins = seconds ~/ 60;
    if (mins < 60) return '${mins}m';
    final h = mins ~/ 60;
    final rem = mins % 60;
    return rem == 0 ? '${h}h' : '${h}h ${rem}m';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: PlayerProfileStore.instance,
      builder: (context, _) {
        final profile = PlayerProfileStore.instance;
        final lp = profile.levelProgress;
        final hasLocalAvatar = !kIsWeb &&
            profile.avatarPath != null &&
            File(profile.avatarPath!).existsSync();

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            Spacing.lg,
            Spacing.xl,
            Spacing.xxl,
          ),
          children: [
            // Card Principal do Perfil
            Container(
              padding: const EdgeInsets.all(Spacing.xl),
              decoration: AppTheme.cardDecoration(radius: Radii.lg),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final avatarCol = Column(
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: Radii.lgAll,
                          border: Border.all(
                            color: profile.raConnected
                                ? AppColors.accent
                                : AppColors.border,
                            width: 2,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: hasLocalAvatar
                            ? Image.file(
                                File(profile.avatarPath!),
                                fit: BoxFit.cover,
                              )
                            : (profile.raAvatarUrl != null &&
                                    profile.raAvatarUrl!.isNotEmpty
                                ? Image.network(
                                    profile.raAvatarUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.person,
                                      size: 48,
                                      color: AppColors.textMuted,
                                    ),
                                  )
                                : const Icon(
                                    Icons.person,
                                    size: 48,
                                    color: AppColors.textMuted,
                                  )),
                      ),
                      const SizedBox(height: Spacing.sm),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _pickAvatar(profile),
                            icon: const Icon(Icons.photo_camera_outlined,
                                size: 15),
                            label: const Text('Foto'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              textStyle: AppTypography.caption,
                            ),
                          ),
                          if (hasLocalAvatar) ...[
                            const SizedBox(width: Spacing.xs),
                            IconButton(
                              tooltip: 'Remover foto',
                              onPressed: () => profile.setAvatarPath(null),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 17,
                                color: AppColors.danger,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  );
                  final infoCol = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: Spacing.sm,
                        runSpacing: Spacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            profile.displayName,
                            style: AppTypography.h2.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _editProfileDialog(profile),
                            icon: const Icon(Icons.edit_outlined, size: 15),
                            label: const Text('Editar Perfil'),
                          ),
                        ],
                      ),
                      const SizedBox(height: Spacing.xs),
                      Text(
                        '${profile.bio}  •  Console favorito: ${profile.favoriteSystem}',
                        style: AppTypography.body
                            .copyWith(fontSize: 13)
                            .copyWith(color: AppColors.textMuted),
                      ),
                      const SizedBox(height: Spacing.md),
                      Wrap(
                        spacing: Spacing.sm,
                        runSpacing: Spacing.sm,
                        children: [
                          StatusBadge(
                            label: 'Nível ${lp.level}',
                            variant: BadgeVariant.warning,
                            icon: Icons.military_tech,
                          ),
                          StatusBadge(
                            label: '${lp.totalXp} XP total',
                            variant: BadgeVariant.info,
                            icon: Icons.bolt,
                          ),
                          StatusBadge(
                            label: '${widget.totalGames} jogos',
                            variant: BadgeVariant.neutral,
                            icon: Icons.sports_esports,
                          ),
                          StatusBadge(
                            label:
                                '${_formatHours(widget.totalPlaySeconds)} jogados',
                            variant: BadgeVariant.neutral,
                            icon: Icons.schedule,
                          ),
                          if (profile.raConnected)
                            StatusBadge(
                              label:
                                  'RA: ${profile.raUsername} (${profile.raScore} pts)',
                              variant: BadgeVariant.success,
                              icon: Icons.emoji_events,
                            ),
                        ],
                      ),
                      const SizedBox(height: Spacing.md),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Progresso para o Nível ${lp.level + 1}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${lp.xpIntoLevel} / ${lp.xpForNextLevel} XP',
                            style: AppTypography.mono.copyWith(
                              fontSize: 12,
                              color: AppColors.accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Spacing.xs),
                      ClipRRect(
                        borderRadius: Radii.xsAll,
                        child: LinearProgressIndicator(
                          value: lp.fraction,
                          minHeight: 8,
                          backgroundColor: AppColors.surfaceAlt,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  );
                  if (constraints.maxWidth < 480) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(child: avatarCol),
                        const SizedBox(height: Spacing.lg),
                        infoCol,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      avatarCol,
                      const SizedBox(width: Spacing.xl),
                      Expanded(child: infoCol),
                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: Spacing.xl),

            // RetroAchievements & Conquistas Desbloqueadas
            Container(
              padding: const EdgeInsets.all(Spacing.lg),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Icon(Icons.emoji_events_outlined,
                          color: AppColors.accent),
                      Text(
                        'Conquistas RetroAchievements',
                        style: AppTypography.h3,
                      ),
                      FilledButton.tonalIcon(
                        onPressed: widget.onOpenRetroSettings,
                        icon: Icon(
                          profile.raConnected
                              ? Icons.manage_accounts_outlined
                              : Icons.login,
                          size: 16,
                        ),
                        label: Text(
                          profile.raConnected
                              ? 'Gerenciar Conta'
                              : 'Conectar Conta RA',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.sm),
                  Text(
                    profile.raConnected
                        ? 'Conectado como ${profile.raUsername} • ${profile.raScore} pts Hardcore • ${profile.raScoreCasual} pts Softcore'
                        : 'Conecte sua conta RetroAchievements para sincronizar e desbloquear conquistas durante as partidas.',
                    style: AppTypography.body.copyWith(fontSize: 13).copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                  if (profile.unlockedAchievements.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(Spacing.lg),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: Radii.smAll,
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Text(
                        'Nenhuma conquista registrada ainda neste dispositivo. Inicie um jogo compatível para começar a desbloquear!',
                        style: AppTypography.body.copyWith(fontSize: 13).copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: profile.unlockedAchievements.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 12, color: AppColors.borderSubtle),
                      itemBuilder: (_, i) {
                        final a = profile.unlockedAchievements[i];
                        return Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.accentSoft,
                                borderRadius: Radii.smAll,
                                border: Border.all(
                                  color: AppColors.accent.withValues(alpha: 0.4),
                                ),
                              ),
                              child: const Icon(
                                Icons.emoji_events,
                                size: 18,
                                color: AppColors.accent,
                              ),
                            ),
                            const SizedBox(width: Spacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.title,
                                    style: AppTypography.body.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    [
                                      if (a.gameTitle.isNotEmpty) a.gameTitle,
                                      if (a.description.isNotEmpty) a.description,
                                    ].join(' • '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusBadge(
                              label:
                                  '${a.points} pts${a.hardcore ? ' HC' : ''}',
                              variant: a.hardcore
                                  ? BadgeVariant.warning
                                  : BadgeVariant.success,
                            ),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),

            const SizedBox(height: Spacing.xl),

            // Marcos Locais & Histórico de XP
            LayoutBuilder(
              builder: (context, constraints) {
                final milestonesCard = Container(
                  padding: const EdgeInsets.all(Spacing.lg),
                  decoration: AppTheme.cardDecoration(radius: Radii.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Marcos do Jogador', style: AppTypography.h3),
                      const SizedBox(height: Spacing.md),
                      for (final m in const [
                        ('first_rom', 'Colecionador Iniciante', 'Adicione 1 jogo', 50),
                        ('first_play', 'Primeira Partida', 'Jogue pela 1ª vez', 50),
                        ('ra_connected', 'Caçador de Conquistas', 'Conecte o RA', 50),
                        ('play_10m', 'Aquecendo os Controles', '10 minutos jogados', 75),
                        ('multi_console_3', 'Explorador Retrô', '3+ consoles', 100),
                        ('play_1h', 'Maratonista', '1 hora jogada', 200),
                      ]) ...[
                        _MilestoneRow(
                          title: m.$2,
                          subtitle: m.$3,
                          xp: m.$4,
                          unlocked: profile.unlockedMilestones.contains(m.$1),
                        ),
                        const SizedBox(height: Spacing.sm),
                      ],
                    ],
                  ),
                );
                final historyCard = Container(
                  padding: const EdgeInsets.all(Spacing.lg),
                  decoration: AppTheme.cardDecoration(radius: Radii.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Histórico de XP', style: AppTypography.h3),
                      const SizedBox(height: Spacing.md),
                      if (profile.recentLog.isEmpty)
                        Text(
                          'Jogue ou desbloqueie conquistas para registrar XP.',
                          style: AppTypography.body.copyWith(fontSize: 13).copyWith(
                            color: AppColors.textMuted,
                          ),
                        )
                      else
                        for (final entry in profile.recentLog.take(10)) ...[
                          Row(
                            children: [
                              Icon(
                                entry.kind == 'achievement'
                                    ? Icons.emoji_events
                                    : entry.kind == 'milestone'
                                        ? Icons.star
                                        : Icons.timer,
                                size: 16,
                                color: entry.kind == 'achievement'
                                    ? AppColors.accent
                                    : AppColors.textMuted,
                              ),
                              const SizedBox(width: Spacing.sm),
                              Expanded(
                                child: Text(
                                  entry.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.body.copyWith(fontSize: 13),
                                ),
                              ),
                              Text(
                                '+${entry.xp} XP',
                                style: AppTypography.mono.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: Spacing.sm),
                        ],
                    ],
                  ),
                );
                if (constraints.maxWidth < 680) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      milestonesCard,
                      const SizedBox(height: Spacing.lg),
                      historyCard,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: milestonesCard),
                    const SizedBox(width: Spacing.lg),
                    Expanded(child: historyCard),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _MilestoneRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final int xp;
  final bool unlocked;

  const _MilestoneRow({
    required this.title,
    required this.subtitle,
    required this.xp,
    required this.unlocked,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          unlocked ? Icons.check_circle : Icons.radio_button_unchecked,
          size: 18,
          color: unlocked ? AppColors.success : AppColors.textDisabled,
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.body.copyWith(fontSize: 13).copyWith(
                  fontWeight: FontWeight.w600,
                  color: unlocked ? AppColors.text : AppColors.textMuted,
                ),
              ),
              Text(
                subtitle,
                style: AppTypography.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Text(
          '+$xp XP',
          style: AppTypography.mono.copyWith(
            fontSize: 11.5,
            color: unlocked ? AppColors.success : AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}
