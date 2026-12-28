import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/bios/bios_catalog.dart';
import '../../core/bridge/android_external_launcher.dart';
import '../../core/bridge/native_bridge.dart';
import '../../core/models/core_item.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import 'widgets/android_external_emulators_section.dart';
import 'widgets/emulator_card.dart';

export '../../core/models/core_item.dart';
export 'widgets/emulator_card.dart';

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
    'citra',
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
      if (packageName.isEmpty) {
        _preferredExternalPackages.remove(coreId);
      } else {
        _preferredExternalPackages[coreId] = packageName;
      }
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
    final saved = await showCustomExternalPackageDialog(
      context,
      consoleName: consoleName,
      initialValue: _customExternalPackages[coreId] ?? '',
    );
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
          AndroidExternalEmulatorsSection(
            externalByCore: externalByCore,
            preferredExternalPackages: _preferredExternalPackages,
            onSelectPreferred: _selectPreferredExternal,
            onOpenApp: _launchExternalApp,
            onDownloadOfficial: (url) =>
                AndroidExternalLauncher.openOfficialUrl(url),
            onConfigureCustomPackage: (coreId, consoleName) =>
                _openCustomPackageDialog(context, coreId, consoleName),
          ),
        ],
      ],
    );
  }
}
