import 'package:flutter/material.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/profile/player_profile.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/brand_mark.dart';

/// Tela de boas-vindas exibida apenas na primeira abertura da aplicação:
/// Tour rápido pelos recursos + opção de conectar RetroAchievements (ou pular).
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const OnboardingScreen({super.key, required this.onComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  final TextEditingController _raUserCtrl = TextEditingController();
  final TextEditingController _raPassCtrl = TextEditingController();

  int _page = 0;
  bool _loggingIn = false;
  String? _raFeedback;
  bool _raSuccess = false;

  @override
  void dispose() {
    _pageController.dispose();
    _raUserCtrl.dispose();
    _raPassCtrl.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    _pageController.animateToPage(
      index,
      duration: Motion.medium,
      curve: Motion.standard,
    );
  }

  Future<void> _loginRetroAchievements() async {
    final user = _raUserCtrl.text.trim();
    final pass = _raPassCtrl.text;
    if (user.isEmpty || pass.isEmpty) {
      setState(() {
        _raFeedback = 'Preencha usuário e senha ou clique em Pular.';
        _raSuccess = false;
      });
      return;
    }
    setState(() {
      _loggingIn = true;
      _raFeedback = null;
    });
    final res = await NativeBridge.instance.raLoginPassword(user, pass);
    if (!mounted) return;
    if (res.user != null) {
      final uname = (res.user!['username'] as String?) ?? user;
      final score = (res.user!['score'] as num?)?.toInt() ?? 0;
      await PlayerProfileStore.instance.setRetroAchievementsAccount(
        username: uname,
        score: score,
      );
      if (!mounted) return;
      setState(() {
        _loggingIn = false;
        _raSuccess = true;
        _raFeedback = 'Conectado como $uname ($score pts)!';
      });
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (mounted) _goToPage(2);
    } else {
      setState(() {
        _loggingIn = false;
        _raSuccess = false;
        _raFeedback = res.error ?? 'Não foi possível conectar. Tente novamente ou pule.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Row(
                    children: [
                      const BrandMark(size: 32),
                      const SizedBox(width: 10),
                      Text(
                        'Universal Emu',
                        style: AppTypography.h3.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: widget.onComplete,
                        child: const Text('Pular tour'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      onPageChanged: (i) => setState(() => _page = i),
                      children: [
                        _buildTourPage(),
                        _buildRetroAchievementsPage(),
                        _buildReadyPage(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < 3; i++)
                        AnimatedContainer(
                          duration: Motion.fast,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _page == i ? 24 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _page == i ? AppColors.accent : AppColors.border,
                            borderRadius: Radii.pillAll,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (_page > 0)
                        OutlinedButton(
                          onPressed: () => _goToPage(_page - 1),
                          child: const Text('Voltar'),
                        )
                      else
                        const SizedBox.shrink(),
                      const Spacer(),
                      if (_page < 2)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                          ),
                          onPressed: () => _goToPage(_page + 1),
                          child: Text(_page == 1 ? 'Continuar sem login' : 'Próximo'),
                        )
                      else
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                          ),
                          onPressed: widget.onComplete,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Começar a jogar'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTourPage() {
    return ListView(
      children: [
        const SizedBox(height: 8),
        Text(
          'Bem-vindo ao Universal Emu',
          style: AppTypography.h2.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'Todos os seus consoles favoritos em um só lugar, com motores já prontos para jogar.',
          style: AppTypography.bodyMuted,
        ),
        const SizedBox(height: 22),
        _tourCard(
          Icons.add_circle_outline_rounded,
          'Adicione suas ROMs',
          'Toque no botão "+" no topo para importar seus jogos e baixar capas automaticamente.',
        ),
        const SizedBox(height: 12),
        _tourCard(
          Icons.layers_rounded,
          'Motores embutidos',
          'Os principais consoles retrô já vêm prontos para jogar sem precisar configurar nada.',
        ),
        const SizedBox(height: 12),
        _tourCard(
          Icons.sports_esports_rounded,
          'Controles físicos e Touch',
          'Use controles Bluetooth/USB ou os controles virtuais na tela com Save States rápidos.',
        ),
      ],
    );
  }

  Widget _buildRetroAchievementsPage() {
    return ListView(
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.emoji_events_rounded, color: AppColors.accent, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'RetroAchievements (Opcional)',
                style: AppTypography.h2.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Conecte sua conta para desbloquear troféus estilo PS5 e ganhar XP enquanto joga. Você também pode pular e configurar depois em Ajustes.',
          style: AppTypography.bodyMuted,
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _raUserCtrl,
          decoration: InputDecoration(
            labelText: 'Usuário RetroAchievements',
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(borderRadius: Radii.smAll),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _raPassCtrl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'Senha',
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(borderRadius: Radii.smAll),
          ),
          onSubmitted: (_) => _loginRetroAchievements(),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
            ),
            onPressed: _loggingIn ? null : _loginRetroAchievements,
            child: _loggingIn
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Conectar conta'),
          ),
        ),
        if (_raFeedback != null) ...[
          const SizedBox(height: 12),
          Text(
            _raFeedback!,
            style: AppTypography.caption.copyWith(
              color: _raSuccess ? AppColors.success : AppColors.danger,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildReadyPage() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: AppColors.accentSoft,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.accent),
          ),
          child: const Icon(Icons.check_rounded, size: 42, color: AppColors.accent),
        ),
        const SizedBox(height: 20),
        Text(
          'Tudo pronto!',
          style: AppTypography.h2.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Text(
          'Sua biblioteca está pronta. Adicione seus jogos pelo botão "+" e aproveite o Universal Emu!',
          textAlign: TextAlign.center,
          style: AppTypography.bodyMuted,
        ),
      ],
    );
  }

  Widget _tourCard(IconData icon, String title, String desc) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: Radii.smAll,
            ),
            child: Icon(icon, color: AppColors.accent, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.title.copyWith(fontSize: 14)),
                const SizedBox(height: 2),
                Text(desc, style: AppTypography.caption.copyWith(color: AppColors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
