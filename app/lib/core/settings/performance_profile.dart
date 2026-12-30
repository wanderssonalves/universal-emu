import '../bridge/native_bridge.dart';
import '../performance/core_performance_policy.dart';
import '../performance/device_capabilities.dart';
import '../performance/memory_thermal_managers.dart';

/// Seven real, engine-backed performance profiles for Android and Desktop.
enum PerformanceProfileId {
  automatico,
  economico,
  celularFraco,
  equilibrado,
  desempenho,
  qualidade,
  personalizado;

  String get wireName => switch (this) {
        PerformanceProfileId.automatico => 'automatico',
        PerformanceProfileId.economico => 'economico',
        PerformanceProfileId.celularFraco => 'celular_fraco',
        PerformanceProfileId.equilibrado => 'equilibrado',
        PerformanceProfileId.desempenho => 'desempenho',
        PerformanceProfileId.qualidade => 'qualidade',
        PerformanceProfileId.personalizado => 'personalizado',
      };
}

/// Resolved settings applied to Libretro cores when a [PerformanceProfileId] is active.
class PerformanceProfileSpec {
  final PerformanceProfileId id;
  final String label;
  final String description;
  final bool hwAccel;
  final int android3dScale;
  final int desktop3dScale;
  final int androidFrameskipMode;
  final int androidAudioBufferMs;
  final bool lowResourceUi;
  final bool enableRealTimeAdaptation;
  final String? preferredFilter;

  const PerformanceProfileSpec({
    required this.id,
    required this.label,
    required this.description,
    required this.hwAccel,
    required this.android3dScale,
    required this.desktop3dScale,
    this.androidFrameskipMode = 1,
    this.androidAudioBufferMs = 80,
    this.lowResourceUi = false,
    this.enableRealTimeAdaptation = true,
    this.preferredFilter,
  });

  int scaleForPlatform({required bool isAndroid}) =>
      isAndroid ? android3dScale : desktop3dScale;
}

/// Maps [PerformanceProfileId] + real [DeviceCapabilities] to concrete
/// Libretro/GPU/audio options (`setHwAccel`, `setCoreResolution`,
/// `setAutoFrameskip`, `setAudioBufferMs`) in `engine/libretro_host`.
class PerformanceProfiles {
  PerformanceProfiles._();

  static const Set<String> scaleable3dCores = <String>{
    'dolphin',
    'ppsspp',
    'citra',
    'azahar',
    'flycast',
    'mupen64plus_next',
    'pcsx_rearmed',
    'pcsx2',
    'play',
  };

  static const Map<PerformanceProfileId, PerformanceProfileSpec> all =
      <PerformanceProfileId, PerformanceProfileSpec>{
    PerformanceProfileId.automatico: PerformanceProfileSpec(
      id: PerformanceProfileId.automatico,
      label: 'Automático (Recomendado)',
      description:
          'Detecta CPU, GPU, RAM e temperatura reais do celular e escolhe automaticamente o melhor ajuste para cada motor.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 2,
      androidFrameskipMode: 1,
      androidAudioBufferMs: 80,
      lowResourceUi: false,
      enableRealTimeAdaptation: true,
    ),
    PerformanceProfileId.economico: PerformanceProfileSpec(
      id: PerformanceProfileId.economico,
      label: 'Econômico',
      description:
          'Prioriza autonomia de bateria e baixa temperatura: resolução nativa 1x, UI leve e buffer de áudio estável.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 1,
      androidFrameskipMode: 1,
      androidAudioBufferMs: 96,
      lowResourceUi: true,
      enableRealTimeAdaptation: true,
      preferredFilter: 'crisp',
    ),
    PerformanceProfileId.celularFraco: PerformanceProfileSpec(
      id: PerformanceProfileId.celularFraco,
      label: 'Celular fraco',
      description:
          'Otimizado para aparelhos de 2-4 GB de RAM: modo UI enxuto, resolução conservadora 1x, frameskip inteligente e áudio sem estalos.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 1,
      androidFrameskipMode: 2,
      androidAudioBufferMs: 120,
      lowResourceUi: true,
      enableRealTimeAdaptation: true,
      preferredFilter: 'crisp',
    ),
    PerformanceProfileId.equilibrado: PerformanceProfileSpec(
      id: PerformanceProfileId.equilibrado,
      label: 'Equilibrado',
      description:
          'Equilibra qualidade visual e estabilidade térmica em celulares intermediários e avançados.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 2,
      androidFrameskipMode: 1,
      androidAudioBufferMs: 80,
      lowResourceUi: false,
      enableRealTimeAdaptation: true,
    ),
    PerformanceProfileId.desempenho: PerformanceProfileSpec(
      id: PerformanceProfileId.desempenho,
      label: 'Desempenho',
      description:
          'Prioriza 100% da velocidade original e baixa latência em jogos 3D pesados: GPU ativa, 1x nativo e filtro nítido.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 1,
      androidFrameskipMode: 1,
      androidAudioBufferMs: 64,
      lowResourceUi: false,
      enableRealTimeAdaptation: true,
      preferredFilter: 'crisp',
    ),
    PerformanceProfileId.qualidade: PerformanceProfileSpec(
      id: PerformanceProfileId.qualidade,
      label: 'Qualidade',
      description:
          'Resolução interna 2x HD em motores 3D compatíveis (recomendado para aparelhos avançados/premium).',
      hwAccel: true,
      android3dScale: 2,
      desktop3dScale: 2,
      androidFrameskipMode: 0,
      androidAudioBufferMs: 64,
      lowResourceUi: false,
      enableRealTimeAdaptation: true,
    ),
    PerformanceProfileId.personalizado: PerformanceProfileSpec(
      id: PerformanceProfileId.personalizado,
      label: 'Personalizado',
      description:
          'Usa suas configurações manuais de resolução, filtros e opções por console sem ajustes automáticos.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 2,
      androidFrameskipMode: 1,
      androidAudioBufferMs: 80,
      lowResourceUi: false,
      enableRealTimeAdaptation: false,
    ),
  };

  static PerformanceProfileId fromWire(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'automatico':
      case 'auto':
        return PerformanceProfileId.automatico;
      case 'economico':
        return PerformanceProfileId.economico;
      case 'celular_fraco':
      case 'celularfraco':
      case 'low_end':
        return PerformanceProfileId.celularFraco;
      case 'equilibrado':
        return PerformanceProfileId.equilibrado;
      case 'desempenho':
        return PerformanceProfileId.desempenho;
      case 'qualidade':
        return PerformanceProfileId.qualidade;
      case 'personalizado':
      case 'custom':
        return PerformanceProfileId.personalizado;
      default:
        return PerformanceProfileId.automatico;
    }
  }

  static PerformanceProfileSpec specFor(PerformanceProfileId id) =>
      all[id] ?? all[PerformanceProfileId.automatico]!;

  /// Resolves effective `(scale, frameskipMode, audioBufferMs, hwAccel)` for a
  /// `(profile, coreId, capabilities)` tuple — universal across all games.
  static ({
    int scale,
    int frameskipMode,
    int audioBufferMs,
    bool hwAccel,
    bool lowResourceUi,
  }) resolveForCore({
    required PerformanceProfileId profile,
    required String coreId,
    required DeviceCapabilities capabilities,
    int? explicitScaleOverride,
  }) {
    final spec = specFor(profile);
    final policy = CorePerformancePolicies.of(coreId);
    final tier = capabilities.classifyTier();
    final backend = CorePerformancePolicies.selectBackend(
      coreId: coreId,
      capabilities: capabilities,
    );
    final hwAccel = spec.hwAccel &&
        (!policy.supportsHwAccel || backend != CoreBackendPreference.software);

    int scale;
    int frameskip;
    int audioMs;
    bool lowUi = spec.lowResourceUi || tier.isLowEnd;

    if (profile == PerformanceProfileId.automatico) {
      scale = capabilities.isAndroid
          ? policy.recommendedAndroidScale(tier)
          : (tier == PerformanceTier.muitoAlto ? 2 : 2);
      frameskip = capabilities.isAndroid
          ? policy.recommendedFrameskipMode(tier)
          : 0;
      audioMs = capabilities.isAndroid
          ? policy.recommendedAudioBufferMs(tier)
          : 64;
    } else if (profile == PerformanceProfileId.celularFraco) {
      scale = 1;
      frameskip = policy.supportsControlledFrameskip ? 2 : 0;
      audioMs = policy.is3d ? 128 : 96;
      lowUi = true;
    } else {
      scale = spec.scaleForPlatform(isAndroid: capabilities.isAndroid);
      // Protect entry-level hardware from accidental 2x/3x OOM on Qualidade.
      if (capabilities.isAndroid && tier.isLowEnd && scale > 1) {
        scale = 1;
      }
      frameskip = capabilities.isAndroid
          ? (policy.supportsControlledFrameskip ? spec.androidFrameskipMode : 0)
          : 0;
      audioMs = capabilities.isAndroid ? spec.androidAudioBufferMs : 64;
    }

    if (explicitScaleOverride != null) {
      scale = explicitScaleOverride.clamp(1, 3);
    }

    return (
      scale: scale.clamp(1, 3),
      frameskipMode: frameskip.clamp(0, 2),
      audioBufferMs: audioMs.clamp(32, 180),
      hwAccel: hwAccel,
      lowResourceUi: lowUi,
    );
  }

  /// Applies the resolved adaptive/profile settings directly to the Rust
  /// Libretro bridge and updates [LowResourceUiMode].
  static ({
    int scale,
    int frameskipMode,
    int audioBufferMs,
    bool hwAccel,
    bool lowResourceUi,
  }) applyToBridge({
    required PerformanceProfileId profile,
    required String coreId,
    required bool isAndroid,
    DeviceCapabilities? capabilities,
    int? explicitScaleOverride,
  }) {
    final caps = capabilities ?? HardwareDetector.instance.current;
    final resolved = resolveForCore(
      profile: profile,
      coreId: coreId,
      capabilities: caps,
      explicitScaleOverride: explicitScaleOverride,
    );
    LowResourceUiMode.evaluate(
      capabilities: caps,
      forceLowResourceProfile: resolved.lowResourceUi,
    );
    NativeBridge.instance.setHwAccel(resolved.hwAccel);
    NativeBridge.instance.setAutoFrameskip(resolved.frameskipMode);
    NativeBridge.instance.setAudioBufferMs(resolved.audioBufferMs);
    final normCore = coreId.trim().toLowerCase();
    if (scaleable3dCores.contains(normCore)) {
      NativeBridge.instance.setCoreResolution(normCore, resolved.scale);
    }
    return resolved;
  }
}
