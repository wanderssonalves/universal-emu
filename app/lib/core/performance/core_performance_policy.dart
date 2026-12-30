import 'device_capabilities.dart';

/// Rendering backend preference for a core.
enum CoreBackendPreference {
  software,
  openGlEs,
  vulkanExternal,
}

/// Adaptive capability & tuning policy for an individual Libretro / external core.
/// Keyed strictly by `coreId` and hardware tier — NEVER by game name or ROM path.
class CorePerformancePolicy {
  final String coreId;
  final String systemLabel;
  final PerformanceTier minimumTier;
  final bool is3d;
  final bool supportsHwAccel;
  final bool supportsInternalScale;
  final bool supportsControlledFrameskip;
  final CoreBackendPreference preferredAndroidBackend;
  final CoreBackendPreference fallbackAndroidBackend;
  final int maxScaleOnLowEnd;
  final int maxScaleOnMid;
  final int maxScaleOnHigh;
  final int maxScaleOnVeryHigh;
  final bool isExternalOnlyOnAndroid;

  const CorePerformancePolicy({
    required this.coreId,
    required this.systemLabel,
    required this.minimumTier,
    required this.is3d,
    required this.supportsHwAccel,
    required this.supportsInternalScale,
    required this.supportsControlledFrameskip,
    required this.preferredAndroidBackend,
    required this.fallbackAndroidBackend,
    this.maxScaleOnLowEnd = 1,
    this.maxScaleOnMid = 1,
    this.maxScaleOnHigh = 2,
    this.maxScaleOnVeryHigh = 2,
    this.isExternalOnlyOnAndroid = false,
  });

  /// Recommended internal resolution scale for [tier] on Android.
  /// Caps heavy 3D readback cores at 2x HD on `muitoAlto` so sharpness is 4x
  /// higher than 1x without triggering the 3x `glReadPixels` bandwidth cliff.
  int recommendedAndroidScale(PerformanceTier tier) {
    if (!supportsInternalScale) return 1;
    switch (tier) {
      case PerformanceTier.muitoBaixo:
      case PerformanceTier.baixo:
        return maxScaleOnLowEnd;
      case PerformanceTier.intermediario:
        return maxScaleOnMid;
      case PerformanceTier.alto:
        return maxScaleOnHigh;
      case PerformanceTier.muitoAlto:
        return maxScaleOnVeryHigh.clamp(1, 3);
    }
  }

  /// Recommended audio ring buffer target (ms) for [tier] to prevent crackles
  /// on entry-level devices without muting audio.
  int recommendedAudioBufferMs(PerformanceTier tier) {
    switch (tier) {
      case PerformanceTier.muitoBaixo:
        return is3d ? 128 : 96;
      case PerformanceTier.baixo:
        return is3d ? 112 : 80;
      case PerformanceTier.intermediario:
        return is3d ? 80 : 64;
      case PerformanceTier.alto:
      case PerformanceTier.muitoAlto:
        return 64;
    }
  }

  /// Recommended auto-frameskip/readback-skip mode (`0=off`, `1=smart`, `2=aggressive`).
  int recommendedFrameskipMode(PerformanceTier tier) {
    if (!supportsControlledFrameskip) return 0;
    switch (tier) {
      case PerformanceTier.muitoBaixo:
        return is3d ? 2 : 1;
      case PerformanceTier.baixo:
        return is3d ? 2 : 0;
      case PerformanceTier.intermediario:
        return is3d ? 1 : 0;
      case PerformanceTier.alto:
      case PerformanceTier.muitoAlto:
        return is3d ? 1 : 0;
    }
  }

  bool isBelowMinimumHardware(PerformanceTier tier) =>
      tier.rank < minimumTier.rank;
}

/// Registry of universal adaptive policies for all 27 cataloged cores + backend
/// failure fallback tracking (keyed by `coreId + hardwareFingerprint`, never game).
class CorePerformancePolicies {
  CorePerformancePolicies._();

  static const Map<String, CorePerformancePolicy> all =
      <String, CorePerformancePolicy>{
    // Classic 8-bit / 16-bit / handhelds (entry-level friendly)
    'fceumm': CorePerformancePolicy(
      coreId: 'fceumm',
      systemLabel: 'NES',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'snes9x': CorePerformancePolicy(
      coreId: 'snes9x',
      systemLabel: 'Super Nintendo',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'gambatte': CorePerformancePolicy(
      coreId: 'gambatte',
      systemLabel: 'Game Boy / Color',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'mgba': CorePerformancePolicy(
      coreId: 'mgba',
      systemLabel: 'Game Boy Advance',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'mednafen_vb': CorePerformancePolicy(
      coreId: 'mednafen_vb',
      systemLabel: 'Virtual Boy',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'genesis_plus_gx': CorePerformancePolicy(
      coreId: 'genesis_plus_gx',
      systemLabel: 'Mega Drive / SMS / GG',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'picodrive': CorePerformancePolicy(
      coreId: 'picodrive',
      systemLabel: 'Sega 32X / Mega Drive',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'stella': CorePerformancePolicy(
      coreId: 'stella',
      systemLabel: 'Atari 2600',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'prosystem': CorePerformancePolicy(
      coreId: 'prosystem',
      systemLabel: 'Atari 7800',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'mednafen_ngp': CorePerformancePolicy(
      coreId: 'mednafen_ngp',
      systemLabel: 'Neo Geo Pocket',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'handy': CorePerformancePolicy(
      coreId: 'handy',
      systemLabel: 'Atari Lynx',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'mednafen_pce_fast': CorePerformancePolicy(
      coreId: 'mednafen_pce_fast',
      systemLabel: 'PC Engine',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'mednafen_wswan': CorePerformancePolicy(
      coreId: 'mednafen_wswan',
      systemLabel: 'WonderSwan',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'fbneo': CorePerformancePolicy(
      coreId: 'fbneo',
      systemLabel: 'Arcade (FBNeo)',
      minimumTier: PerformanceTier.baixo,
      is3d: false,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),

    // 32-bit / Dual-Screen / Mid-tier 3D
    'pcsx_rearmed': CorePerformancePolicy(
      coreId: 'pcsx_rearmed',
      systemLabel: 'PlayStation 1',
      minimumTier: PerformanceTier.muitoBaixo,
      is3d: true,
      supportsHwAccel: false,
      supportsInternalScale: true,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
      maxScaleOnLowEnd: 1,
      maxScaleOnMid: 1,
      maxScaleOnHigh: 2,
      maxScaleOnVeryHigh: 2,
    ),
    'melonds': CorePerformancePolicy(
      coreId: 'melonds',
      systemLabel: 'Nintendo DS',
      minimumTier: PerformanceTier.baixo,
      is3d: true,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),
    'mupen64plus_next': CorePerformancePolicy(
      coreId: 'mupen64plus_next',
      systemLabel: 'Nintendo 64',
      minimumTier: PerformanceTier.baixo,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: true,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.openGlEs,
      fallbackAndroidBackend: CoreBackendPreference.software,
      maxScaleOnLowEnd: 1,
      maxScaleOnMid: 1,
      maxScaleOnHigh: 2,
    ),
    'ppsspp': CorePerformancePolicy(
      coreId: 'ppsspp',
      systemLabel: 'PSP',
      minimumTier: PerformanceTier.baixo,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: true,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.openGlEs,
      fallbackAndroidBackend: CoreBackendPreference.software,
      maxScaleOnLowEnd: 1,
      maxScaleOnMid: 1,
      maxScaleOnHigh: 2,
    ),
    'flycast': CorePerformancePolicy(
      coreId: 'flycast',
      systemLabel: 'Sega Dreamcast',
      minimumTier: PerformanceTier.baixo,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: true,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.openGlEs,
      fallbackAndroidBackend: CoreBackendPreference.software,
      maxScaleOnLowEnd: 1,
      maxScaleOnMid: 1,
      maxScaleOnHigh: 2,
    ),
    'mednafen_saturn': CorePerformancePolicy(
      coreId: 'mednafen_saturn',
      systemLabel: 'Sega Saturn',
      minimumTier: PerformanceTier.intermediario,
      is3d: true,
      supportsHwAccel: false,
      supportsInternalScale: false,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.software,
      fallbackAndroidBackend: CoreBackendPreference.software,
    ),

    // Heavy 3D consoles
    'citra': CorePerformancePolicy(
      coreId: 'citra',
      systemLabel: 'Nintendo 3DS',
      minimumTier: PerformanceTier.intermediario,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: true,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.openGlEs,
      fallbackAndroidBackend: CoreBackendPreference.vulkanExternal,
      maxScaleOnLowEnd: 1,
      maxScaleOnMid: 1,
      maxScaleOnHigh: 2,
    ),
    'dolphin': CorePerformancePolicy(
      coreId: 'dolphin',
      systemLabel: 'GameCube / Wii',
      minimumTier: PerformanceTier.intermediario,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: true,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.openGlEs,
      fallbackAndroidBackend: CoreBackendPreference.software,
      maxScaleOnLowEnd: 1,
      maxScaleOnMid: 1,
      maxScaleOnHigh: 2,
    ),
    'pcsx2': CorePerformancePolicy(
      coreId: 'pcsx2',
      systemLabel: 'PlayStation 2',
      minimumTier: PerformanceTier.intermediario,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: true,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.openGlEs,
      fallbackAndroidBackend: CoreBackendPreference.vulkanExternal,
      maxScaleOnLowEnd: 1,
      maxScaleOnMid: 1,
      maxScaleOnHigh: 2,
    ),
    'play': CorePerformancePolicy(
      coreId: 'play',
      systemLabel: 'PlayStation 2 (Play!)',
      minimumTier: PerformanceTier.intermediario,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: true,
      supportsControlledFrameskip: true,
      preferredAndroidBackend: CoreBackendPreference.openGlEs,
      fallbackAndroidBackend: CoreBackendPreference.software,
      maxScaleOnLowEnd: 1,
      maxScaleOnMid: 1,
      maxScaleOnHigh: 1,
    ),

    // Next-Gen Android External Launchers
    'ue_wiiu': CorePerformancePolicy(
      coreId: 'ue_wiiu',
      systemLabel: 'Wii U (Cemu)',
      minimumTier: PerformanceTier.alto,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.vulkanExternal,
      fallbackAndroidBackend: CoreBackendPreference.vulkanExternal,
      isExternalOnlyOnAndroid: true,
    ),
    'ue_vita': CorePerformancePolicy(
      coreId: 'ue_vita',
      systemLabel: 'PS Vita (Vita3K)',
      minimumTier: PerformanceTier.intermediario,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.vulkanExternal,
      fallbackAndroidBackend: CoreBackendPreference.vulkanExternal,
      isExternalOnlyOnAndroid: true,
    ),
    'ue_ps3': CorePerformancePolicy(
      coreId: 'ue_ps3',
      systemLabel: 'PlayStation 3 (RPCSX)',
      minimumTier: PerformanceTier.muitoAlto,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.vulkanExternal,
      fallbackAndroidBackend: CoreBackendPreference.vulkanExternal,
      isExternalOnlyOnAndroid: true,
    ),
    'ue_switch': CorePerformancePolicy(
      coreId: 'ue_switch',
      systemLabel: 'Nintendo Switch (Eden / Kenji-NX)',
      minimumTier: PerformanceTier.alto,
      is3d: true,
      supportsHwAccel: true,
      supportsInternalScale: false,
      supportsControlledFrameskip: false,
      preferredAndroidBackend: CoreBackendPreference.vulkanExternal,
      fallbackAndroidBackend: CoreBackendPreference.vulkanExternal,
      isExternalOnlyOnAndroid: true,
    ),
  };

  static final Map<String, int> _backendFailureCounts = <String, int>{};

  static CorePerformancePolicy of(String coreId) {
    final norm = _normalizeCoreId(coreId);
    return all[norm] ??
        CorePerformancePolicy(
          coreId: norm,
          systemLabel: norm,
          minimumTier: PerformanceTier.baixo,
          is3d: false,
          supportsHwAccel: false,
          supportsInternalScale: false,
          supportsControlledFrameskip: false,
          preferredAndroidBackend: CoreBackendPreference.software,
          fallbackAndroidBackend: CoreBackendPreference.software,
        );
  }

  /// Records a backend failure for `(coreId, hardwareFingerprint)` to enable
  /// safe automatic fallback without infinite restart loops.
  static void recordBackendFailure(String coreId, String hardwareFingerprint) {
    final key = '${_normalizeCoreId(coreId)}::$hardwareFingerprint';
    _backendFailureCounts[key] = (_backendFailureCounts[key] ?? 0) + 1;
  }

  static void clearBackendFailures(String coreId, String hardwareFingerprint) {
    _backendFailureCounts.remove('${_normalizeCoreId(coreId)}::$hardwareFingerprint');
  }

  /// Selects the safest backend considering GPU capabilities and failure history.
  static CoreBackendPreference selectBackend({
    required String coreId,
    required DeviceCapabilities capabilities,
  }) {
    final policy = of(coreId);
    if (policy.isExternalOnlyOnAndroid && capabilities.isAndroid) {
      return CoreBackendPreference.vulkanExternal;
    }
    final key = '${policy.coreId}::${capabilities.fingerprint}';
    final failures = _backendFailureCounts[key] ?? 0;
    if (failures >= 2) {
      return policy.fallbackAndroidBackend;
    }
    if (policy.preferredAndroidBackend == CoreBackendPreference.openGlEs &&
        !capabilities.hasGles3 &&
        policy.fallbackAndroidBackend == CoreBackendPreference.software) {
      return CoreBackendPreference.software;
    }
    return policy.preferredAndroidBackend;
  }

  /// Suggests the best core when multiple cores support the same console,
  /// never silently switching if incompatible saves already exist.
  static String suggestCoreForExtension({
    required String extension,
    required PerformanceTier tier,
    required String currentCoreId,
    bool hasExistingSavesForCurrent = false,
  }) {
    if (hasExistingSavesForCurrent) return currentCoreId;
    final ext = extension.trim().toLowerCase().replaceAll('.', '');
    if (ext == 'gb' || ext == 'gbc') {
      return tier.isLowEnd ? 'gambatte' : currentCoreId;
    }
    if (ext == 'md' || ext == 'gen' || ext == 'bin') {
      if (tier == PerformanceTier.muitoBaixo) return 'picodrive';
    }
    return currentCoreId;
  }

  static String _normalizeCoreId(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.contains('mupen64')) return 'mupen64plus_next';
    if (lower.contains('citra') || lower.contains('azahar')) return 'citra';
    if (lower.contains('melonds')) return 'melonds';
    if (lower.contains('ppsspp')) return 'ppsspp';
    if (lower.contains('dolphin')) return 'dolphin';
    if (lower.contains('flycast') || lower.contains('reicast')) {
      return 'flycast';
    }
    if (lower.contains('pcsx_rearmed')) return 'pcsx_rearmed';
    if (lower.contains('pcsx2') || lower.contains('lrps2')) return 'pcsx2';
    if (lower == 'play') return 'play';
    return lower;
  }
}
