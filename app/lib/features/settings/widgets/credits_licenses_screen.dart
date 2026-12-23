import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../l10n/app_localizations.dart';

class EmulatorCreditEntry {
  final String name;
  final String system;
  final String license;
  final String sourceUrl;
  final BadgeVariant licenseVariant;

  const EmulatorCreditEntry({
    required this.name,
    required this.system,
    required this.license,
    required this.sourceUrl,
    this.licenseVariant = BadgeVariant.info,
  });
}

class LibraryCreditEntry {
  final String name;
  final String role;
  final String license;
  final String sourceUrl;

  const LibraryCreditEntry({
    required this.name,
    required this.role,
    required this.license,
    required this.sourceUrl,
  });
}

/// Tela dedicada de Créditos & Licenças Open-Source (Desktop & Mobile).
class CreditsLicensesScreen extends StatelessWidget {
  final String appVersion;

  const CreditsLicensesScreen({
    super.key,
    this.appVersion = '1.0.0',
  });

  static const List<EmulatorCreditEntry> emulatorCredits = <EmulatorCreditEntry>[
    EmulatorCreditEntry(
      name: 'FCEUmm',
      system: 'NES / Famicom',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/libretro/libretro-fceumm',
    ),
    EmulatorCreditEntry(
      name: 'Snes9x',
      system: 'Super Nintendo (SNES)',
      license: 'Non-Commercial',
      sourceUrl: 'https://github.com/libretro/snes9x',
      licenseVariant: BadgeVariant.warning,
    ),
    EmulatorCreditEntry(
      name: 'Gambatte',
      system: 'Game Boy / Color',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/libretro/gambatte-libretro',
    ),
    EmulatorCreditEntry(
      name: 'mGBA',
      system: 'Game Boy Advance',
      license: 'MPL-2.0',
      sourceUrl: 'https://github.com/mgba-emu/mgba',
      licenseVariant: BadgeVariant.success,
    ),
    EmulatorCreditEntry(
      name: 'Mupen64Plus-Next',
      system: 'Nintendo 64',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/libretro/mupen64plus-libretro-nx',
    ),
    EmulatorCreditEntry(
      name: 'melonDS',
      system: 'Nintendo DS',
      license: 'GPLv3',
      sourceUrl: 'https://github.com/libretro/melonDS',
    ),
    EmulatorCreditEntry(
      name: 'Citra / Azahar',
      system: 'Nintendo 3DS',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/azahar-emu/azahar',
    ),
    EmulatorCreditEntry(
      name: 'Dolphin',
      system: 'GameCube / Wii',
      license: 'GPLv2+',
      sourceUrl: 'https://github.com/libretro/dolphin',
    ),
    EmulatorCreditEntry(
      name: 'Genesis Plus GX',
      system: 'Mega Drive / Master System / Sega CD',
      license: 'Non-Commercial',
      sourceUrl: 'https://github.com/libretro/Genesis-Plus-GX',
      licenseVariant: BadgeVariant.warning,
    ),
    EmulatorCreditEntry(
      name: 'PicoDrive',
      system: 'Sega 32X / Mega Drive',
      license: 'MAME / Non-Commercial',
      sourceUrl: 'https://github.com/libretro/picodrive',
      licenseVariant: BadgeVariant.warning,
    ),
    EmulatorCreditEntry(
      name: 'Beetle Saturn',
      system: 'Sega Saturn',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/libretro/beetle-saturn-libretro',
    ),
    EmulatorCreditEntry(
      name: 'Flycast',
      system: 'Sega Dreamcast',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/flyinghead/flycast',
    ),
    EmulatorCreditEntry(
      name: 'PCSX-ReARMed',
      system: 'PlayStation 1',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/libretro/pcsx_rearmed',
    ),
    EmulatorCreditEntry(
      name: 'LRPS2 / PCSX2',
      system: 'PlayStation 2 (Desktop)',
      license: 'GPLv3',
      sourceUrl: 'https://github.com/libretro/LRPS2',
    ),
    EmulatorCreditEntry(
      name: 'Play!',
      system: 'PlayStation 2 (Android)',
      license: 'BSD-2-Clause',
      sourceUrl: 'https://github.com/jpd002/Play-',
      licenseVariant: BadgeVariant.success,
    ),
    EmulatorCreditEntry(
      name: 'PPSSPP',
      system: 'PlayStation Portable (PSP)',
      license: 'GPLv2+',
      sourceUrl: 'https://github.com/hrydgard/ppsspp',
    ),
    EmulatorCreditEntry(
      name: 'Stella',
      system: 'Atari 2600',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/stella-emu/stella',
    ),
    EmulatorCreditEntry(
      name: 'ProSystem',
      system: 'Atari 7800',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/libretro/prosystem-libretro',
    ),
    EmulatorCreditEntry(
      name: 'Beetle NeoPop',
      system: 'Neo Geo Pocket / Color',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/libretro/beetle-ngp-libretro',
    ),
    EmulatorCreditEntry(
      name: 'Beetle VB',
      system: 'Virtual Boy',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/libretro/beetle-vb-libretro',
    ),
    EmulatorCreditEntry(
      name: 'RPCS3',
      system: 'PlayStation 3 (Launcher externo)',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/RPCS3/rpcs3',
    ),
    EmulatorCreditEntry(
      name: 'Vita3K',
      system: 'PlayStation Vita (Desktop)',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/Vita3K/Vita3K',
    ),
    EmulatorCreditEntry(
      name: 'Cemu',
      system: 'Wii U (Desktop)',
      license: 'MPL-2.0',
      sourceUrl: 'https://github.com/cemu-project/Cemu',
      licenseVariant: BadgeVariant.success,
    ),
    EmulatorCreditEntry(
      name: 'Ryujinx',
      system: 'Nintendo Switch (Launcher externo)',
      license: 'MIT',
      sourceUrl: 'https://ryujinx.app/',
      licenseVariant: BadgeVariant.success,
    ),
    EmulatorCreditEntry(
      name: 'Eden',
      system: 'Nintendo Switch (Android App Launcher)',
      license: 'GPLv3+',
      sourceUrl: 'https://github.com/eden-emulator/Releases',
    ),
    EmulatorCreditEntry(
      name: 'Citron',
      system: 'Nintendo Switch (Android App Launcher)',
      license: 'GPLv3+',
      sourceUrl: 'https://git.citron-emu.org/Citron/Citron',
    ),
    EmulatorCreditEntry(
      name: 'Kenji-NX',
      system: 'Nintendo Switch (Android App Launcher)',
      license: 'MIT',
      sourceUrl: 'https://github.com/Kenji-NX/Android-Releases',
      licenseVariant: BadgeVariant.success,
    ),
    EmulatorCreditEntry(
      name: 'RPCSX',
      system: 'PlayStation 3 (Android App Launcher)',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/RPCSX/rpcsx-ui-android',
    ),
    EmulatorCreditEntry(
      name: 'aPS3e',
      system: 'PlayStation 3 (Android App Launcher)',
      license: 'GPLv2',
      sourceUrl: 'https://github.com/aenu1/aps3e',
    ),
    EmulatorCreditEntry(
      name: 'NetherSX2 / AetherSX2',
      system: 'PlayStation 2 (Android App Launcher)',
      license: 'LGPLv3 / Community',
      sourceUrl: 'https://github.com/Trixarian/NetherSX2-patch',
      licenseVariant: BadgeVariant.warning,
    ),
  ];

  static const List<LibraryCreditEntry> libraryCredits = <LibraryCreditEntry>[
    LibraryCreditEntry(
      name: 'Libretro API',
      role: 'C ABI de emulação multiplataforma',
      license: 'MIT',
      sourceUrl: 'https://github.com/libretro/RetroArch',
    ),
    LibraryCreditEntry(
      name: 'rcheevos / RetroAchievements',
      role: 'Hashing de ROMs e runtime de conquistas',
      license: 'MIT',
      sourceUrl: 'https://github.com/RetroAchievements/rcheevos',
    ),
    LibraryCreditEntry(
      name: 'Flutter & Dart SDK',
      role: 'Interface gráfica Console Archive (Windows & Android)',
      license: 'BSD-3-Clause',
      sourceUrl: 'https://github.com/flutter/flutter',
    ),
    LibraryCreditEntry(
      name: 'cpal',
      role: 'Áudio nativo de baixa latência em Rust',
      license: 'Apache-2.0',
      sourceUrl: 'https://crates.io/crates/cpal',
    ),
    LibraryCreditEntry(
      name: 'libloading',
      role: 'Carregamento dinâmico de núcleos (.dll / .so)',
      license: 'ISC',
      sourceUrl: 'https://crates.io/crates/libloading',
    ),
    LibraryCreditEntry(
      name: 'reqwest',
      role: 'Cliente HTTP/TLS (rustls) para capas, cores e RA',
      license: 'MIT / Apache-2.0',
      sourceUrl: 'https://crates.io/crates/reqwest',
    ),
    LibraryCreditEntry(
      name: 'serde / serde_json',
      role: 'Serialização de catálogos, perfis e configurações',
      license: 'MIT / Apache-2.0',
      sourceUrl: 'https://crates.io/crates/serde',
    ),
    LibraryCreditEntry(
      name: 'zip',
      role: 'Extração de ROMs compactadas e backup de saves',
      license: 'MIT',
      sourceUrl: 'https://crates.io/crates/zip',
    ),
    LibraryCreditEntry(
      name: 'rusqlite',
      role: 'Persistência local SQLite da biblioteca',
      license: 'MIT',
      sourceUrl: 'https://crates.io/crates/rusqlite',
    ),
    LibraryCreditEntry(
      name: 'Inter / Space Grotesk / JetBrains Mono',
      role: 'Famílias tipográficas embutidas na interface',
      license: 'SIL OFL 1.1',
      sourceUrl: 'https://openfontlicense.org/',
    ),
  ];

  Future<void> _copyUrl(BuildContext context, String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          l10n?.creditsUrlCopied ??
              'Link copiado para a área de transferência.',
        ),
      ),
    );
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    try {
      if (!kIsWeb && Platform.isWindows) {
        await Process.start(
          'rundll32',
          <String>['url.dll,FileProtocolHandler', url],
          mode: ProcessStartMode.detached,
        );
        return;
      }
      if (!kIsWeb && Platform.isLinux) {
        await Process.start(
          'xdg-open',
          <String>[url],
          mode: ProcessStartMode.detached,
        );
        return;
      }
      if (!kIsWeb && Platform.isMacOS) {
        await Process.start(
          'open',
          <String>[url],
          mode: ProcessStartMode.detached,
        );
        return;
      }
    } catch (_) {}
    if (context.mounted) {
      await _copyUrl(context, url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isNarrow = MediaQuery.sizeOf(context).width < 600;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.text,
        elevation: 0,
        title: Text(
          l10n?.creditsTitle ?? 'Créditos & Licenças Open-Source',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.h3.copyWith(color: AppColors.text),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.all(isNarrow ? Spacing.md : Spacing.xl),
        children: [
          // 1. Sobre o Universal_Emu
          _SectionCard(
            icon: Icons.verified_user_outlined,
            title: l10n?.creditsAboutSectionTitle ?? 'Sobre o Universal_Emu',
            trailing: StatusBadge(
              label: 'MIT • v$appVersion',
              variant: BadgeVariant.success,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n?.creditsAboutBody ??
                      'Universal_Emu é um frontend e hub de emulação open-source (licença MIT) construído sobre a API Libretro e emuladores mantidos pela comunidade. O aplicativo não inclui, distribui ou fornece ROMs, jogos nem arquivos de BIOS.',
                  style: AppTypography.body.copyWith(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: Spacing.xs,
                  runSpacing: Spacing.xs,
                  children: const [
                    StatusBadge(
                      label: 'Frontend Open-Source (MIT)',
                      variant: BadgeVariant.info,
                    ),
                    StatusBadge(
                      label: 'Sem ROMs / Sem BIOS',
                      variant: BadgeVariant.neutral,
                    ),
                    StatusBadge(
                      label: 'Sem fins comerciais',
                      variant: BadgeVariant.success,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.lg),

          // 2. Motores de Emulação
          _SectionCard(
            icon: Icons.layers_outlined,
            title: l10n?.creditsCoresSectionTitle ??
                'Motores de Emulação (Libretro & Emuladores de Terceiros)',
            subtitle: l10n?.creditsCoresSectionSubtitle ??
                'Todos os motores abaixo pertencem aos seus respectivos autores. Os binários .so embutidos no APK Android mantêm integralmente suas licenças originais, com oferta de código-fonte nos repositórios oficiais abaixo.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(Spacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: Radii.smAll,
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.gavel_rounded,
                          size: 18,
                          color: AppColors.warning,
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Text(
                          l10n?.creditsSnes9xNotice ??
                              'Aviso de licença não-comercial (Snes9x): O motor Snes9x é licenciado estritamente para uso não-comercial. O Universal_Emu é distribuído gratuitamente e sem fins comerciais.',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.text,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.md),
                for (int i = 0; i < emulatorCredits.length; i++) ...[
                  _EmulatorCreditRow(
                    entry: emulatorCredits[i],
                    onOpen: () => _openUrl(context, emulatorCredits[i].sourceUrl),
                    onCopy: () => _copyUrl(context, emulatorCredits[i].sourceUrl),
                    openTooltip:
                        l10n?.creditsOpenRepo ?? 'Abrir código-fonte',
                    copyTooltip: l10n?.creditsCopyUrl ?? 'Copiar link',
                  ),
                  if (i < emulatorCredits.length - 1)
                    const SizedBox(height: Spacing.xs),
                ],
              ],
            ),
          ),
          const SizedBox(height: Spacing.lg),

          // 3. APIs, Bibliotecas & Fontes
          _SectionCard(
            icon: Icons.extension_outlined,
            title: l10n?.creditsLibsSectionTitle ??
                'APIs, Bibliotecas & Fontes',
            child: Column(
              children: [
                for (int i = 0; i < libraryCredits.length; i++) ...[
                  _LibraryCreditRow(
                    entry: libraryCredits[i],
                    onOpen: () => _openUrl(context, libraryCredits[i].sourceUrl),
                    onCopy: () => _copyUrl(context, libraryCredits[i].sourceUrl),
                    openTooltip:
                        l10n?.creditsOpenRepo ?? 'Abrir código-fonte',
                    copyTooltip: l10n?.creditsCopyUrl ?? 'Copiar link',
                  ),
                  if (i < libraryCredits.length - 1)
                    const SizedBox(height: Spacing.xs),
                ],
              ],
            ),
          ),
          const SizedBox(height: Spacing.lg),

          // 4. Licenças Completas do Flutter
          _SectionCard(
            icon: Icons.description_outlined,
            title: l10n?.creditsFlutterLicensesSectionTitle ??
                'Licenças Completas do Flutter',
            subtitle: l10n?.creditsFlutterLicensesSubtitle ??
                'Consulte os avisos legais completos de todos os pacotes Dart/Flutter incluídos nesta build.',
            child: OutlinedButton.icon(
              onPressed: () {
                showLicensePage(
                  context: context,
                  applicationName: 'Universal_Emu',
                  applicationVersion: 'v$appVersion',
                  applicationLegalese:
                      'Universal_Emu (MIT License) — Frontend open-source construído sobre a API Libretro.',
                );
              },
              icon: const Icon(Icons.article_outlined, size: 16),
              label: Text(
                l10n?.creditsViewPackageLicenses ?? 'Ver licenças de pacotes',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(icon, size: 18, color: AppColors.accent),
              Text(
                title,
                style: AppTypography.h3.copyWith(color: AppColors.text),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: Spacing.xs),
            Text(
              subtitle!,
              style: AppTypography.caption.copyWith(
                color: AppColors.textMuted,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: Spacing.md),
          child,
        ],
      ),
    );
  }
}

class _EmulatorCreditRow extends StatelessWidget {
  final EmulatorCreditEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onCopy;
  final String openTooltip;
  final String copyTooltip;

  const _EmulatorCreditRow({
    required this.entry,
    required this.onOpen,
    required this.onCopy,
    required this.openTooltip,
    required this.copyTooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Spacing.xs,
                  runSpacing: Spacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      entry.name,
                      style: AppTypography.title.copyWith(
                        fontSize: 13.5,
                        color: AppColors.text,
                      ),
                    ),
                    StatusBadge(
                      label: entry.license,
                      variant: entry.licenseVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  entry.system,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: onOpen,
                  child: Text(
                    entry.sourceUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono.copyWith(
                      fontSize: 11,
                      color: AppColors.accent,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: copyTooltip,
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.copy_rounded,
              size: 16,
              color: AppColors.textMuted,
            ),
            onPressed: onCopy,
          ),
          IconButton(
            tooltip: openTooltip,
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.open_in_new_rounded,
              size: 16,
              color: AppColors.accent,
            ),
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}

class _LibraryCreditRow extends StatelessWidget {
  final LibraryCreditEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onCopy;
  final String openTooltip;
  final String copyTooltip;

  const _LibraryCreditRow({
    required this.entry,
    required this.onOpen,
    required this.onCopy,
    required this.openTooltip,
    required this.copyTooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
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
                Wrap(
                  spacing: Spacing.xs,
                  runSpacing: Spacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      entry.name,
                      style: AppTypography.title.copyWith(
                        fontSize: 13,
                        color: AppColors.text,
                      ),
                    ),
                    StatusBadge(
                      label: entry.license,
                      variant: BadgeVariant.success,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  entry.role,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: copyTooltip,
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.copy_rounded,
              size: 16,
              color: AppColors.textMuted,
            ),
            onPressed: onCopy,
          ),
          IconButton(
            tooltip: openTooltip,
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.open_in_new_rounded,
              size: 16,
              color: AppColors.accent,
            ),
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}
