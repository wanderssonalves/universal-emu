import 'package:flutter/material.dart';

import '../cores/cores_screen.dart';
import '../settings/tabs/cloud_drive_setup_dialog.dart';
import '../../core/cloud/cloud_sync_service.dart';
import '../../core/profile/player_profile.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/brand_mark.dart';

/// Tela de boas-vindas exibida apenas na primeira abertura da aplicação:
/// Tour rápido + escolha de motores para baixar + RetroAchievements (opcional)
/// + Google Drive Cloud Sync (opcional).
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;
  final List<CoreItem> cores;
  final Set<String> readyCoreIds;
  final Future<bool> Function(String coreId)? onInstallCore;
  final CloudSyncService? cloudSyncService;

  const OnboardingScreen({
    super.key,
    required this.onComplete,
    this.cores = const [],
    this.readyCoreIds = const {},
    this.onInstallCore,
    this.cloudSyncService,
  });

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
  bool _connectingDrive = false;
  String? _driveFeedback;
  bool _driveSuccess = false;
  final Set<String> _selectedCoreIds = <String>{};
  final Set<String> _installedNow = <String>{};
  bool _downloadingCores = false;
  String? _downloadStatus;

  CloudSyncService get _cloudService =>
      widget.cloudSyncService ?? CloudSyncService.instance;

  @override
  void initState() {
    super.initState();
    for (final c in widget.cores) {
      if (const {'ryujinx', 'cemu', 'vita3k', 'rpcs3', 'ue_switch', 'ue_vita'}.contains(c.id)) continue;
      if (!widget.readyCoreIds.contains(c.id)) {
        // Pré-seleciona os 4 consoles mais populares para facilitar
        if (const {'mgba', 'snes9x', 'melonds', 'pcsx_rearmed'}.contains(c.id)) {
          _selectedCoreIds.add(c.id);
        }
      }
    }
  }

  Future<void> _downloadSelectedCores() async {
    if (_downloadingCores || _selectedCoreIds.isEmpty || widget.onInstallCore == null) {
      return;
    }
    setState(() {
      _downloadingCores = true;
      _downloadStatus = 'Preparando download...';
    });
    final ids = _selectedCoreIds.toList();
    var okCount = 0;
    for (var i = 0; i < ids.length; i++) {
      if (!mounted) return;
      final id = ids[i];
      setState(() {
        _downloadStatus = 'Baixando $id (${i + 1}/${ids.length})...';
      });
      final ok = await widget.onInstallCore!(id);
      if (ok && mounted) {
        okCount++;
        setState(() {
          _installedNow.add(id);
          _selectedCoreIds.remove(id);
        });
      }
    }
    if (!mounted) return;
    setState(() {
      _downloadingCores = false;
      _downloadStatus = okCount > 0
          ? '$okCount motor(es) pronto(s)!'
          : 'Não foi possível baixar agora. Você pode tentar depois na aba Motores.';
    });
  }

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
    final err = await PlayerProfileStore.instance.loginRetroAchievements(user, pass);
    if (!mounted) return;
    if (err == null) {
      final uname = PlayerProfileStore.instance.raUsername ?? user;
      final score = PlayerProfileStore.instance.raScore;
      setState(() {
        _loggingIn = false;
        _raSuccess = true;
        _raFeedback = 'Conectado como $uname ($score pts)!';
      });
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (mounted) _goToPage(3);
    } else {
      setState(() {
        _loggingIn = false;
        _raSuccess = false;
        _raFeedback = err;
      });
    }
  }

  Future<void> _connectGoogleDrive() async {
    if (_connectingDrive) return;
    final hasClientId = await _cloudService.hasOAuthClientId();
    if (!hasClientId) {
      if (!mounted) return;
      final saved = await CloudDriveSetupDialog.show(
        context,
        service: _cloudService,
      );
      if (!saved || !mounted) return;
    }
    setState(() {
      _connectingDrive = true;
      _driveFeedback = null;
    });
    final ok = await _cloudService.connect();
    if (!mounted) return;
    if (ok) {
      final email = _cloudService.accountEmail?.trim();
      setState(() {
        _connectingDrive = false;
        _driveSuccess = true;
        _driveFeedback = (email != null && email.isNotEmpty)
            ? 'Google Drive conectado ($email)!'
            : 'Google Drive conectado com sucesso!';
      });
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (mounted) _goToPage(4);
    } else {
      setState(() {
        _connectingDrive = false;
        _driveSuccess = false;
        _driveFeedback = _cloudService.lastError ??
            'Não foi possível conectar ao Google Drive.';
      });
    }
  }

  Future<void> _configureDriveOAuth() async {
    if (_connectingDrive) return;
    final saved = await CloudDriveSetupDialog.show(
      context,
      service: _cloudService,
    );
    if (saved && mounted) {
      await _connectGoogleDrive();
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
                      Expanded(
                        child: Text(
                          'Universal Emu',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.h3.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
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
                        _buildCoresPage(),
                        _buildRetroAchievementsPage(),
                        _buildGoogleDrivePage(),
                        _buildReadyPage(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < 5; i++)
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
                          onPressed: (_downloadingCores || _connectingDrive)
                              ? null
                              : () => _goToPage(_page - 1),
                          child: const Text('Voltar'),
                        )
                      else
                        const SizedBox.shrink(),
                      const Spacer(),
                      if (_page < 4)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                          ),
                          onPressed: (_downloadingCores || _connectingDrive)
                              ? null
                              : () => _goToPage(_page + 1),
                          child: Text(
                            _page == 2
                                ? (_raSuccess ? 'Próximo' : 'Continuar sem login')
                                : _page == 3
                                    ? (_driveSuccess || _cloudService.isConnected
                                        ? 'Próximo'
                                        : 'Continuar sem Drive')
                                    : 'Próximo',
                          ),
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

  Widget _buildCoresPage() {
    final available = widget.cores
        .where((c) => !const {'ryujinx', 'cemu', 'vita3k', 'rpcs3', 'ue_switch', 'ue_vita'}.contains(c.id))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Text(
          'Escolha seus motores',
          style: AppTypography.h2.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Selecione os consoles que deseja baixar agora. Você também pode baixar ou remover qualquer motor depois na aba Motores.',
          style: AppTypography.bodyMuted,
        ),
        const SizedBox(height: 12),
        if (_downloadStatus != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: Radii.mdAll,
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                if (_downloadingCores) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(_downloadStatus!, style: AppTypography.bodyMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        Expanded(
          child: available.isEmpty
              ? Center(
                  child: Text(
                    'Motores prontos para uso! Você pode gerenciá-los na aba Motores.',
                    style: AppTypography.bodyMuted,
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView.separated(
                  itemCount: available.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final core = available[index];
                    final isReady = widget.readyCoreIds.contains(core.id) ||
                        _installedNow.contains(core.id);
                    final isSelected = _selectedCoreIds.contains(core.id);
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: Radii.mdAll,
                        border: Border.all(
                          color: isReady
                              ? Colors.greenAccent.withValues(alpha: 0.4)
                              : (isSelected ? AppColors.accent : AppColors.border),
                        ),
                      ),
                      child: CheckboxListTile(
                        dense: true,
                        value: isReady || isSelected,
                        onChanged: (isReady || _downloadingCores)
                            ? null
                            : (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedCoreIds.add(core.id);
                                  } else {
                                    _selectedCoreIds.remove(core.id);
                                  }
                                });
                              },
                        title: Text(
                          core.system,
                          style: AppTypography.body.copyWith(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          isReady ? '${core.name} · Instalado' : core.name,
                          style: AppTypography.bodyMuted.copyWith(fontSize: 12),
                        ),
                        secondary: Icon(
                          isReady ? Icons.check_circle_rounded : Icons.download_for_offline_outlined,
                          color: isReady ? Colors.greenAccent : AppColors.accent,
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (_selectedCoreIds.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: _downloadingCores ? null : _downloadSelectedCores,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text('Baixar selecionados (${_selectedCoreIds.length})'),
            ),
          ),
        ],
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

  Widget _buildGoogleDrivePage() {
    final connected = _driveSuccess || _cloudService.isConnected;
    final email = _cloudService.accountEmail?.trim();
    return ListView(
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(
              Icons.cloud_sync_rounded,
              color: AppColors.accent,
              size: 28,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Google Drive — Cloud Sync (Opcional)',
                style: AppTypography.h2.copyWith(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Quer conectar sua conta do Google Drive para manter seus saves sincronizados automaticamente entre PC e celular?',
          style: AppTypography.bodyMuted,
        ),
        const SizedBox(height: 18),
        _tourCard(
          Icons.sync_rounded,
          'Backup automático de saves',
          'Seus saves de bateria (.srm, .sav, .mcr) são enviados ao iniciar e encerrar cada jogo.',
        ),
        const SizedBox(height: 10),
        _tourCard(
          Icons.lock_outline_rounded,
          'Privado na sua conta Google',
          'Os arquivos ficam apenas no seu Google Drive, com credenciais protegidas pelo sistema.',
        ),
        const SizedBox(height: 18),
        if (connected)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.12),
              borderRadius: Radii.mdAll,
              border: Border.all(
                color: AppColors.success.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.cloud_done_rounded,
                  color: AppColors.success,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    (email != null && email.isNotEmpty)
                        ? 'Conectado como $email'
                        : 'Google Drive conectado com sucesso!',
                    style: AppTypography.body.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          SizedBox(
            width: double.infinity,
            height: 44,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.onAccent,
              ),
              onPressed: _connectingDrive ? null : _connectGoogleDrive,
              icon: _connectingDrive
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.onAccent,
                      ),
                    )
                  : const Icon(Icons.add_to_drive_rounded, size: 18),
              label: Text(
                _connectingDrive
                    ? 'Conectando...'
                    : 'Sim, conectar Google Drive',
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: OutlinedButton(
              onPressed: _connectingDrive ? null : () => _goToPage(4),
              child: const Text('Não agora, configurar depois'),
            ),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _connectingDrive ? null : _configureDriveOAuth,
              icon: const Icon(Icons.vpn_key_outlined, size: 15),
              label: const Text('Configurar Client ID OAuth'),
            ),
          ),
        ],
        if (_driveFeedback != null) ...[
          const SizedBox(height: 10),
          Text(
            _driveFeedback!,
            style: AppTypography.caption.copyWith(
              color: _driveSuccess ? AppColors.success : AppColors.danger,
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
