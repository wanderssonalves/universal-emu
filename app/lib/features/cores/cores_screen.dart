import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/bios/bios_catalog.dart';
import '../../core/bridge/android_external_launcher.dart';
import '../../core/bridge/native_bridge.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/status_badge.dart';
import '../../l10n/app_localizations.dart';

class CoreItem {
  final String id;
  final String name;
  final String system;
  final List<String> extensions;
  final bool requiresBios;
  final String version;

  const CoreItem({
    required this.id,
    required this.name,
    required this.system,
    required this.extensions,
    required this.requiresBios,
    this.version = 'v1.0.0',
  });
}

class CoresScreen extends StatefulWidget {
  final List<CoreItem> catalog;
  final Set<String> installedIds;
  final String searchQuery;
  final Future<void> Function(String coreId) onInstallOrUpdate;
  final Future<void> Function(String coreId) onRemove;
  final VoidCallback? onOpenBiosSettings;

  /// Permite forçar o modo Android em testes de widget.
  final bool? isAndroidOverride;

  /// Permite injetar lista simulada de emuladores externos em testes de widget.
  final List<ExternalEmulatorInfo>? externalEmulatorsOverride;

  /// Permite injetar mapa de pacotes preferidos por console em testes de widget.
  final Map<String, String>? preferredExternalPackagesOverride;

  const CoresScreen({
    super.key,
    required this.catalog,
    required this.installedIds,
    this.searchQuery = '',
    required this.onInstallOrUpdate,
    required this.onRemove,
    this.onOpenBiosSettings,
    this.isAndroidOverride,
    this.externalEmulatorsOverride,
    this.preferredExternalPackagesOverride,
  });

  @override
  State<CoresScreen> createState() => _CoresScreenState();
}

class _CoresScreenState extends State<CoresScreen> with WidgetsBindingObserver {
  static const Set<String> _pcOnlyCoreIds = <String>{
    'ryujinx',
    'cemu',
    'vita3k',
    'rpcs3',
    'ue_switch',
    'ue_wiiu',
    'ue_ps3',
    'ue_vita',
  };

  static const List<String> _externalConsoleOrder = <String>[
    'ue_switch',
    'ue_vita',
    'ue_wiiu',
    'ue_ps3',
    'pcsx2',
  ];

  final Set<String> _busyIds = <String>{};
  List<ExternalEmulatorInfo> _detectedExternalEmulators =
      const <ExternalEmulatorInfo>[];
  Map<String, String> _preferredExternalPackages = <String, String>{};
  Map<String, String> _customExternalPackages = <String, String>{};
  bool _loadingExternal = false;

  bool get _isAndroid =>
      widget.isAndroidOverride ?? (!kIsWeb && Platform.isAndroid);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.preferredExternalPackagesOverride != null) {
      _preferredExternalPackages =
          Map<String, String>.from(widget.preferredExternalPackagesOverride!);
    }
    if (_isAndroid && widget.externalEmulatorsOverride == null) {
      _detectedExternalEmulators = AndroidExternalLauncher.catalogDefaults();
      _refreshExternalEmulators();
    }
  }

  @override
  void didUpdateWidget(covariant CoresScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.preferredExternalPackagesOverride !=
            oldWidget.preferredExternalPackagesOverride &&
        widget.preferredExternalPackagesOverride != null) {
      _preferredExternalPackages =
          Map<String, String>.from(widget.preferredExternalPackagesOverride!);
    }
    if (_isAndroid &&
        widget.externalEmulatorsOverride == null &&
        oldWidget.externalEmulatorsOverride != null) {
      _refreshExternalEmulators();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _isAndroid &&
        widget.externalEmulatorsOverride == null) {
      _refreshExternalEmulators();
    }
  }

  Future<void> _refreshExternalEmulators() async {
    if (_loadingExternal) return;
    _loadingExternal = true;
    try {
      final preferred = await AndroidExternalLauncher.loadPreferredPackages();
      final custom = await AndroidExternalLauncher.loadCustomPackages();
      final detected = await AndroidExternalLauncher.detect(
        customPackages: custom,
      );
      if (!mounted) return;
      setState(() {
        _preferredExternalPackages = preferred;
        _customExternalPackages = custom;
        _detectedExternalEmulators = detected.isNotEmpty
            ? detected
            : AndroidExternalLauncher.catalogDefaults();
      });
    } catch (_) {
      if (!mounted) return;
      if (_detectedExternalEmulators.isEmpty) {
        setState(() {
          _detectedExternalEmulators =
              AndroidExternalLauncher.catalogDefaults();
        });
      }
    } finally {
      _loadingExternal = false;
    }
  }

  Future<void> _selectPreferredExternal(
    String coreId,
    String packageName,
  ) async {
    setState(() {
      _preferredExternalPackages[coreId] = packageName;
    });
    if (widget.externalEmulatorsOverride == null) {
      await AndroidExternalLauncher.savePreferredPackage(coreId, packageName);
    }
  }

  Future<void> _openCustomPackageDialog(
    BuildContext context,
    String coreId,
    String consoleName,
  ) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(
      text: _customExternalPackages[coreId] ?? '',
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          l10n?.externalLauncherCustomPackage ?? 'Definir pacote customizado',
          style: AppTypography.title.copyWith(color: AppColors.text),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              consoleName,
              style: AppTypography.caption.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: Spacing.sm),
            TextField(
              controller: controller,
              autofocus: true,
              style: AppTypography.mono.copyWith(color: AppColors.text),
              decoration: InputDecoration(
                hintText: l10n?.externalLauncherCustomPackageHint ??
                    'Ex.: dev.eden.eden_emulator',
                hintStyle: AppTypography.mono.copyWith(
                  color: AppColors.textMuted,
                ),
                filled: true,
                fillColor: AppColors.bg,
                border: OutlineInputBorder(
                  borderRadius: Radii.smAll,
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || !mounted) return;
    setState(() {
      if (saved.isEmpty) {
        _customExternalPackages.remove(coreId);
      } else {
        _customExternalPackages[coreId] = saved;
      }
    });
    if (widget.externalEmulatorsOverride == null) {
      await AndroidExternalLauncher.saveCustomPackage(coreId, saved);
      await _refreshExternalEmulators();
    }
  }

  Future<void> _launchExternalApp(ExternalEmulatorInfo app) async {
    final result = await AndroidExternalLauncher.launch(
      packageName: app.packageName,
      coreId: app.coreId,
    );
    if (!mounted) return;
    if (!result.launched) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            result.error ?? 'Não foi possível abrir ${app.displayName}.',
          ),
        ),
      );
    }
  }

  Future<void> _runBusy(String coreId, Future<void> Function() action) async {
    if (_busyIds.contains(coreId)) return;
    setState(() => _busyIds.add(coreId));
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(coreId));
      }
    }
  }

  static (String title, Color signalColor) _platformVisual(
      CoreItem core, ConsoleBrand brand) {
    switch (core.id) {
      case 'fceumm':
        return ('8-Bit Retro (NES)', brand.primary);
      case 'snes9x':
        return ('16-Bit Super (SNES)', brand.primary);
      case 'mgba':
        return ('Advance Handheld (GBA)', brand.primary);
      case 'mupen64plus_next':
        return ('3D 64-Bit (N64)', brand.primary);
      case 'melonds':
        return ('Dual Screen (NDS)', brand.primary);
      default:
        return (brand.deviceName, brand.primary);
    }
  }

  bool _matchesQuery(CoreItem c, String q) {
    if (q.isEmpty) return true;
    final brand = ConsoleBranding.of(c.id);
    return c.system.toLowerCase().contains(q) ||
        c.name.toLowerCase().contains(q) ||
        brand.deviceName.toLowerCase().contains(q) ||
        brand.deviceCode.toLowerCase().contains(q);
  }

  bool _matchesExternalQuery(
    String coreId,
    List<ExternalEmulatorInfo> apps,
    String q,
  ) {
    if (q.isEmpty) return true;
    final brand = ConsoleBranding.of(coreId);
    if (brand.deviceName.toLowerCase().contains(q) ||
        brand.deviceCode.toLowerCase().contains(q) ||
        coreId.toLowerCase().contains(q)) {
      return true;
    }
    return apps.any(
      (a) =>
          a.displayName.toLowerCase().contains(q) ||
          a.packageName.toLowerCase().contains(q),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = _isAndroid;
    final l10n = AppLocalizations.of(context);
    final q = widget.searchQuery.trim().toLowerCase();
    final matching = widget.catalog.where((c) => _matchesQuery(c, q)).toList();

    final primaryCores = isAndroid
        ? matching
            .where((c) => !_pcOnlyCoreIds.contains(c.id.toLowerCase()))
            .toList()
        : matching;

    final externalList = widget.externalEmulatorsOverride ??
        (_detectedExternalEmulators.isNotEmpty
            ? _detectedExternalEmulators
            : AndroidExternalLauncher.catalogDefaults());

    final externalByCore = <String, List<ExternalEmulatorInfo>>{};
    if (isAndroid) {
      for (final coreId in _externalConsoleOrder) {
        final apps = externalList
            .where((e) => e.coreId == coreId)
            .toList(growable: false);
        if (apps.isNotEmpty && _matchesExternalQuery(coreId, apps, q)) {
          externalByCore[coreId] = apps;
        }
      }
    }

    final biosDir = kIsWeb ? 'bios' : NativeBridge.instance.biosDir;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
          Spacing.xl, Spacing.lg, Spacing.xl, Spacing.xl),
      children: [
        // Header
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: Radii.smAll,
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.45),
                ),
              ),
              child: const Icon(
                Icons.layers_rounded,
                color: AppColors.accent,
                size: 20,
              ),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Central de Emulação e Motores',
                    style: AppTypography.h3.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: Spacing.xxs),
                  Text(
                    isAndroid
                        ? 'Motores Libretro otimizados já integrados ao APK Android (arm64-v8a).'
                        : 'Gerencie os sistemas, motores (núcleos) e componentes do emulador.',
                    style: AppTypography.caption.copyWith(
                      fontSize: 13,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.lg),

        // Horizontal platform cards
        for (final core in primaryCores) ...[
          EmulatorCard(
            core: core,
            brand: ConsoleBranding.of(core.id),
            displayTitle:
                _platformVisual(core, ConsoleBranding.of(core.id)).$1,
            signalColor:
                _platformVisual(core, ConsoleBranding.of(core.id)).$2,
            installed: widget.installedIds.contains(core.id),
            busy: _busyIds.contains(core.id),
            isAndroid: isAndroid,
            biosTier: BiosCatalog.tierForCore(core.id, isAndroid: isAndroid),
            biosMissing: BiosCatalog.isRequiredBiosMissing(
              core.id,
              biosDir,
              isAndroid: isAndroid,
            ),
            onOpenBiosSettings: widget.onOpenBiosSettings,
            onInstallOrUpdate: () =>
                _runBusy(core.id, () => widget.onInstallOrUpdate(core.id)),
            onRemove: () => _runBusy(core.id, () => widget.onRemove(core.id)),
          ),
          const SizedBox(height: Spacing.md),
        ],

        if (isAndroid && externalByCore.isNotEmpty) ...[
          const SizedBox(height: Spacing.lg),
          Row(
            children: [
              const Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: AppColors.accent,
              ),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Text(
                  l10n?.externalLauncherSectionTitle ??
                      'Emuladores Externos Android (App Launcher)',
                  style: AppTypography.title.copyWith(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.xxs),
          Text(
            l10n?.externalLauncherSectionSubtitle ??
                'Abra jogos de consoles modernos diretamente em emuladores Android instalados. O Universal_Emu registra tempo de jogo e XP ao retornar.',
            style: AppTypography.caption.copyWith(
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: Spacing.md),
          for (final entry in externalByCore.entries) ...[
            _ExternalEmulatorCard(
              coreId: entry.key,
              brand: ConsoleBranding.of(entry.key),
              emulators: entry.value,
              preferredPackageName: _preferredExternalPackages[entry.key],
              onSelectPreferred: (pkg) =>
                  _selectPreferredExternal(entry.key, pkg),
              onOpenApp: _launchExternalApp,
              onDownloadOfficial: (url) =>
                  AndroidExternalLauncher.openOfficialUrl(url),
              onConfigureCustomPackage: () => _openCustomPackageDialog(
                context,
                entry.key,
                ConsoleBranding.of(entry.key).deviceName,
              ),
            ),
            const SizedBox(height: Spacing.sm),
          ],
        ],
      ],
    );
  }
}

class _ExternalEmulatorCard extends StatelessWidget {
  final String coreId;
  final ConsoleBrand brand;
  final List<ExternalEmulatorInfo> emulators;
  final String? preferredPackageName;
  final ValueChanged<String> onSelectPreferred;
  final ValueChanged<ExternalEmulatorInfo> onOpenApp;
  final ValueChanged<String> onDownloadOfficial;
  final VoidCallback onConfigureCustomPackage;

  const _ExternalEmulatorCard({
    required this.coreId,
    required this.brand,
    required this.emulators,
    required this.preferredPackageName,
    required this.onSelectPreferred,
    required this.onOpenApp,
    required this.onDownloadOfficial,
    required this.onConfigureCustomPackage,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final installedApps =
        emulators.where((e) => e.installed).toList(growable: false);

    ExternalEmulatorInfo? activeApp;
    if (installedApps.isNotEmpty) {
      if (preferredPackageName != null && preferredPackageName!.isNotEmpty) {
        for (final app in installedApps) {
          if (app.packageName == preferredPackageName) {
            activeApp = app;
            break;
          }
        }
      }
      activeApp ??= installedApps.first;
    }

    final primaryCatalogApp = emulators.first;
    final isInstalled = activeApp != null;
    final isOptionalPs2 = coreId == 'pcsx2';
    final title = isOptionalPs2
        ? '${brand.deviceName} (NetherSX2 / AetherSX2)'
        : brand.deviceName;
    final connectedPrefix =
        l10n?.externalLauncherConnectedPrefix ?? 'Conectado';
    final externalBadge = l10n?.externalLauncherExternalBadge ?? 'App Externo';
    final openAppLabel = l10n?.externalLauncherOpenApp ?? 'Abrir App';
    final downloadLabel = l10n?.externalLauncherDownloadOfficial ??
        'Baixar no GitHub/Site Oficial';
    final customPackageLabel =
        l10n?.externalLauncherCustomPackage ?? 'Definir pacote customizado';
    final preferredLabel =
        l10n?.externalLauncherPreferredApp ?? 'App preferido';
    final compatibleNames = emulators
        .map((e) => e.displayName)
        .toSet()
        .join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.md,
      ),
      decoration: AppTheme.cardDecoration(
        radius: Radii.md,
        backgroundColor: AppColors.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 3,
                height: 36,
                decoration: BoxDecoration(
                  color: brand.primary,
                  borderRadius: Radii.xsAll,
                ),
              ),
              const SizedBox(width: Spacing.sm),
              ConsoleLogo(brand: brand, size: 40),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.title.copyWith(
                        fontSize: 14,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: Spacing.xs),
                    Wrap(
                      spacing: Spacing.xs,
                      runSpacing: Spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (isInstalled)
                          StatusBadge(
                            label: '$connectedPrefix · ${activeApp.displayName}',
                            variant: BadgeVariant.success,
                            icon: Icons.check_circle_rounded,
                          )
                        else
                          StatusBadge(
                            label: externalBadge,
                            variant: BadgeVariant.info,
                            icon: Icons.open_in_new_rounded,
                          ),
                        if (isInstalled &&
                            activeApp.versionName != null &&
                            activeApp.versionName!.isNotEmpty)
                          StatusBadge(
                            label: 'v${activeApp.versionName}',
                            variant: BadgeVariant.neutral,
                          ),
                      ],
                    ),
                    const SizedBox(height: Spacing.xs),
                    Text(
                      isOptionalPs2
                          ? (l10n?.externalLauncherPs2OptionalNote ??
                              'Opcional · Alternativa externa ao Play! integrado')
                          : compatibleNames,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (installedApps.length > 1) ...[
            const SizedBox(height: Spacing.sm),
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '$preferredLabel:',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: Radii.smAll,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: activeApp!.packageName,
                      isDense: true,
                      dropdownColor: AppColors.surfaceAlt,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                      items: [
                        for (final app in installedApps)
                          DropdownMenuItem<String>(
                            value: app.packageName,
                            child: Text(
                              app.displayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          onSelectPreferred(value);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.xs,
            children: [
              if (isInstalled)
                FocusableButton(
                  onPressed: () => onOpenApp(activeApp!),
                  backgroundColor: AppColors.accent,
                  borderColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.launch_rounded,
                        size: 15,
                        color: AppColors.onAccent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          openAppLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                FocusableButton(
                  onPressed: () =>
                      onDownloadOfficial(primaryCatalogApp.officialUrl),
                  backgroundColor: AppColors.accent,
                  borderColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.download_rounded,
                        size: 15,
                        color: AppColors.onAccent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          downloadLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              FocusableButton(
                onPressed: onConfigureCustomPackage,
                backgroundColor: AppColors.surfaceAlt,
                borderColor: AppColors.border,
                foregroundColor: AppColors.text,
                borderRadius: Radii.sm,
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: Spacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.edit_rounded,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        customPackageLabel,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class EmulatorCard extends StatefulWidget {
  final CoreItem core;
  final ConsoleBrand brand;
  final String displayTitle;
  final Color signalColor;
  final bool installed;
  final bool busy;
  final bool isAndroid;
  final BiosRequirementTier biosTier;
  final bool biosMissing;
  final VoidCallback? onOpenBiosSettings;
  final VoidCallback onInstallOrUpdate;
  final VoidCallback onRemove;

  const EmulatorCard({
    super.key,
    required this.core,
    required this.brand,
    required this.displayTitle,
    required this.signalColor,
    required this.installed,
    required this.busy,
    this.isAndroid = false,
    this.biosTier = BiosRequirementTier.none,
    this.biosMissing = false,
    this.onOpenBiosSettings,
    required this.onInstallOrUpdate,
    required this.onRemove,
  });

  @override
  State<EmulatorCard> createState() => _EmulatorCardState();
}

class _EmulatorCardState extends State<EmulatorCard> {
  bool _hovered = false;

  Widget _buildBiosBadge() {
    switch (widget.biosTier) {
      case BiosRequirementTier.none:
        return const StatusBadge(
          label: 'Sem BIOS',
          variant: BadgeVariant.success,
        );
      case BiosRequirementTier.optional:
        return const StatusBadge(
          label: 'BIOS Opcional',
          variant: BadgeVariant.warning,
        );
      case BiosRequirementTier.required:
        return const StatusBadge(
          label: 'Requer BIOS',
          variant: BadgeVariant.danger,
          icon: Icons.memory_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 760;
    final isNarrow = MediaQuery.sizeOf(context).width < 520;
    final engineName = (widget.isAndroid && widget.core.id == 'pcsx2')
        ? 'Play! (PS2 Android)'
        : widget.core.name;

    final biosShortcut = widget.biosMissing && widget.onOpenBiosSettings != null
        ? FocusableButton(
            onPressed: widget.onOpenBiosSettings,
            backgroundColor: AppColors.warning.withValues(alpha: 0.16),
            borderColor: AppColors.warning.withValues(alpha: 0.55),
            foregroundColor: AppColors.warning,
            borderRadius: Radii.sm,
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm,
              vertical: 5,
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.upload_file_rounded,
                    size: 14, color: AppColors.warning),
                SizedBox(width: 4),
                Text(
                  'Importar BIOS',
                  style: TextStyle(fontSize: 11.5, color: AppColors.warning),
                ),
              ],
            ),
          )
        : null;

    final androidBundledBadge = widget.isAndroid && widget.installed
        ? const StatusBadge(
            label: 'Integrado no APK · Pronto',
            variant: BadgeVariant.success,
            icon: Icons.verified_rounded,
          )
        : null;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.standard,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        decoration: AppTheme.cardDecoration(
          focused: _hovered,
          radius: Radii.md,
          backgroundColor: _hovered ? AppColors.surfaceAlt : AppColors.surface,
        ),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 36,
              decoration: BoxDecoration(
                color: widget.signalColor,
                borderRadius: Radii.xsAll,
              ),
            ),
            const SizedBox(width: Spacing.md),
            ConsoleLogo(brand: widget.brand, size: 44),
            const SizedBox(width: Spacing.lg),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.title.copyWith(
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    '$engineName • ${widget.core.extensions.join(", ")}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Wrap(
                    spacing: Spacing.xs,
                    runSpacing: Spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (androidBundledBadge != null && !isWide)
                        androidBundledBadge,
                      _buildBiosBadge(),
                      if (biosShortcut != null) biosShortcut,
                    ],
                  ),
                  if (isNarrow && androidBundledBadge == null) ...[
                    const SizedBox(height: Spacing.sm),
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.xs,
                      children: [
                        if (widget.installed) ...[
                          FocusableButton(
                            onPressed:
                                widget.busy ? null : widget.onInstallOrUpdate,
                            backgroundColor: AppColors.surfaceAlt,
                            borderColor: AppColors.border,
                            foregroundColor: AppColors.text,
                            borderRadius: Radii.sm,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.md,
                              vertical: Spacing.xs,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.refresh_rounded,
                                    size: 15, color: AppColors.text),
                                SizedBox(width: 5),
                                Text('Atualizar',
                                    style: TextStyle(fontSize: 12)),
                              ],
                            ),
                          ),
                          FocusableButton(
                            onPressed: widget.busy ? null : widget.onRemove,
                            backgroundColor:
                                AppColors.danger.withValues(alpha: 0.14),
                            borderColor:
                                AppColors.danger.withValues(alpha: 0.55),
                            foregroundColor: AppColors.danger,
                            borderRadius: Radii.sm,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.md,
                              vertical: Spacing.xs,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.delete_outline_rounded,
                                    size: 15, color: AppColors.danger),
                                SizedBox(width: 5),
                                Text('Remover',
                                    style: TextStyle(
                                        fontSize: 12, color: AppColors.danger)),
                              ],
                            ),
                          ),
                        ] else
                          FocusableButton(
                            onPressed:
                                widget.busy ? null : widget.onInstallOrUpdate,
                            backgroundColor: AppColors.accent,
                            borderColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                            borderRadius: Radii.sm,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.md,
                              vertical: Spacing.xs,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.download_rounded,
                                    size: 16, color: AppColors.onAccent),
                                SizedBox(width: 5),
                                Text('Instalar',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.onAccent)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (isWide) ...[
              const SizedBox(width: Spacing.lg),
              Expanded(
                flex: 2,
                child: Row(
                  children: [
                    if (widget.busy) ...[
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        'Processando...',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else if (androidBundledBadge != null) ...[
                      androidBundledBadge,
                    ] else if (widget.installed) ...[
                      StatusBadge(
                        label: 'Instalado • ${widget.core.version}',
                        variant: BadgeVariant.success,
                        icon: Icons.check_circle_outline_rounded,
                      ),
                    ] else ...[
                      const StatusBadge(
                        label: 'Não instalado',
                        variant: BadgeVariant.neutral,
                        icon: Icons.schedule_rounded,
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (!isNarrow && androidBundledBadge == null) ...[
              const SizedBox(width: Spacing.md),
              if (widget.installed) ...[
                FocusableButton(
                  onPressed: widget.busy ? null : widget.onInstallOrUpdate,
                  backgroundColor: AppColors.surfaceAlt,
                  borderColor: AppColors.border,
                  foregroundColor: AppColors.text,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.sm,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded,
                          size: 16, color: AppColors.text),
                      SizedBox(width: 6),
                      Text('Atualizar'),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                FocusableButton(
                  onPressed: widget.busy ? null : widget.onRemove,
                  backgroundColor: AppColors.danger.withValues(alpha: 0.14),
                  borderColor: AppColors.danger.withValues(alpha: 0.55),
                  foregroundColor: AppColors.danger,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.sm,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.delete_outline_rounded,
                          size: 16, color: AppColors.danger),
                      SizedBox(width: 6),
                      Text('Remover',
                          style: TextStyle(color: AppColors.danger)),
                    ],
                  ),
                ),
              ] else
                FocusableButton(
                  onPressed: widget.busy ? null : widget.onInstallOrUpdate,
                  backgroundColor: AppColors.accent,
                  borderColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.lg,
                    vertical: Spacing.sm,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.download_rounded,
                          size: 17, color: AppColors.onAccent),
                      SizedBox(width: 6),
                      Text('Instalar',
                          style: TextStyle(color: AppColors.onAccent)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
