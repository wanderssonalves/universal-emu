part of '../settings_screen.dart';

extension _SettingsAchievementsTab on _SettingsScreenState {
  Widget _buildRetroAchievementsTab() {
    return ListenableBuilder(
      listenable: PlayerProfileStore.instance,
      builder: (context, _) {
        final profile = PlayerProfileStore.instance;
        final lp = profile.levelProgress;
        if (_displayNameCtrl.text.isEmpty) {
          _displayNameCtrl.text = profile.displayName;
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(Spacing.lg),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.military_tech, color: AppColors.accent),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Text(
                          'Perfil & Sistema de XP • Nível ${lp.level}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.title
                              .copyWith(color: AppColors.text),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        '${lp.totalXp} XP total',
                        style: AppTypography.mono.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.sm),
                  ClipRRect(
                    borderRadius: Radii.xsAll,
                    child: LinearProgressIndicator(
                      value: lp.fraction,
                      minHeight: 8,
                      backgroundColor: AppColors.border,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${lp.xpIntoLevel} / ${lp.xpForNextLevel} XP para o Nível ${lp.level + 1} • Ganhe XP jogando (10 XP/min), completando marcos e desbloqueando conquistas.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: Spacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _displayNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nome do Jogador',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      FilledButton(
                        onPressed: () async {
                          await profile.setDisplayName(_displayNameCtrl.text);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text('Nome atualizado!'),
                              ),
                            );
                          }
                        },
                        child: const Text('Salvar Nome'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Spacing.lg),
            Container(
              padding: const EdgeInsets.all(Spacing.lg),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.emoji_events, color: AppColors.accent),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Text(
                            'RetroAchievements',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.title
                                .copyWith(color: AppColors.text),
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        StatusBadge(
                          label: profile.raConnected
                              ? 'Conectado'
                              : 'Desconectado',
                          variant: profile.raConnected
                              ? BadgeVariant.success
                              : BadgeVariant.neutral,
                        ),
                      ],
                    ),
                    const SizedBox(height: Spacing.sm),
                    Text(
                      'Conecte sua conta gratuita de retroachievements.org para desbloquear conquistas em tempo real durante o jogo e ganhar XP bônus.',
                      style: AppTypography.caption
                          .copyWith(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: Spacing.md),
                    if (profile.raConnected) ...[
                      Container(
                        padding: const EdgeInsets.all(Spacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: Radii.smAll,
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile.raUsername ?? '',
                                    style: AppTypography.title.copyWith(
                                      fontSize: 15,
                                      color: AppColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: Spacing.xxs),
                                  Text(
                                    '${profile.raScore} pts (Hardcore) • ${profile.raScoreCasual} pts (Softcore)',
                                    style: AppTypography.mono
                                        .copyWith(color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  profile.logoutRetroAchievements(),
                              icon: const Icon(Icons.logout, size: 16),
                              label: const Text('Desconectar'),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final userField = TextField(
                            controller: _raUserCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Usuário RetroAchievements',
                              isDense: true,
                            ),
                          );
                          final passField = TextField(
                            controller: _raPassCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Senha',
                              isDense: true,
                            ),
                          );
                          final loginBtn = FilledButton.icon(
                            onPressed: profile.raConnecting
                                ? null
                                : () async {
                                    final err =
                                        await profile.loginRetroAchievements(
                                      _raUserCtrl.text,
                                      _raPassCtrl.text,
                                    );
                                    if (err == null) {
                                      _raPassCtrl.clear();
                                    }
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          behavior: SnackBarBehavior.floating,
                                          content: Text(
                                            err == null
                                                ? 'Conectado ao RetroAchievements!'
                                                : 'Erro: $err',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                            icon: profile.raConnecting
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.login, size: 16),
                            label: Text(
                              profile.raConnecting ? 'Conectando...' : 'Entrar',
                            ),
                          );

                          if (constraints.maxWidth < 520) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                userField,
                                const SizedBox(height: Spacing.sm),
                                passField,
                                const SizedBox(height: Spacing.sm),
                                loginBtn,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: userField),
                              const SizedBox(width: 10),
                              Expanded(child: passField),
                              const SizedBox(width: 10),
                              loginBtn,
                            ],
                          );
                        },
                      ),
                      if (profile.raError != null) ...[
                        const SizedBox(height: Spacing.sm),
                        Text(
                          profile.raError!,
                          style: AppTypography.caption
                              .copyWith(color: AppColors.danger),
                        ),
                      ],
                    ],
                    const SizedBox(height: Spacing.sm),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Modo Hardcore (+50% XP por conquista)',
                      ),
                      subtitle: Text(
                        'Desbloqueia conquistas no ranking Hardcore oficial do RetroAchievements.',
                        style: AppTypography.caption
                            .copyWith(color: AppColors.textMuted),
                      ),
                      value: profile.raHardcore,
                      onChanged: (v) => profile.setHardcore(v),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
