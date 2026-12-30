import '../bridge/native_bridge.dart';

/// Four real, engine-backed performance profiles for Android and Desktop.
enum PerformanceProfileId {
  economico,
  equilibrado,
  desempenho,
  qualidade,
}

/// Resolved settings applied to Libretro cores when a [PerformanceProfileId] is active.
class PerformanceProfileSpec {
  final PerformanceProfileId id;
  final String label;
  final String description;
  final bool hwAccel;
  final int android3dScale;
  final int desktop3dScale;
  final String? preferredFilter;

  const PerformanceProfileSpec({
    required this.id,
    required this.label,
    required this.description,
    required this.hwAccel,
    required this.android3dScale,
    required this.desktop3dScale,
    this.preferredFilter,
  });

  int scaleForPlatform({required bool isAndroid}) =>
      isAndroid ? android3dScale : desktop3dScale;
}

/// Maps [PerformanceProfileId] to concrete Libretro/GPU options (`setHwAccel`,
/// `setCoreResolution`) that have verified effect in `engine/libretro_host`.
class PerformanceProfiles {
  PerformanceProfiles._();

  static const Set<String> scaleable3dCores = <String>{
    'dolphin',
    'ppsspp',
    'citra',
    'azahar',
    'flycast',
    'mupen64plus_next',
    'pcsx2',
    'play',
  };

  static const Map<PerformanceProfileId, PerformanceProfileSpec> all =
      <PerformanceProfileId, PerformanceProfileSpec>{
    PerformanceProfileId.economico: PerformanceProfileSpec(
      id: PerformanceProfileId.economico,
      label: 'Econômico',
      description:
          'Menor consumo de bateria e aquecimento; resolução nativa 1x e shaders leves.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 1,
      preferredFilter: 'crisp',
    ),
    PerformanceProfileId.equilibrado: PerformanceProfileSpec(
      id: PerformanceProfileId.equilibrado,
      label: 'Equilibrado',
      description:
          'Padrão recomendado: aceleração GPU, 1x no celular e 2x no PC com boa estabilidade térmica.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 2,
    ),
    PerformanceProfileId.desempenho: PerformanceProfileSpec(
      id: PerformanceProfileId.desempenho,
      label: 'Desempenho',
      description:
          'Prioriza 100% da velocidade em jogos 3D pesados: GPU ativa, 1x nativo e filtro nítido.',
      hwAccel: true,
      android3dScale: 1,
      desktop3dScale: 1,
      preferredFilter: 'crisp',
    ),
    PerformanceProfileId.qualidade: PerformanceProfileSpec(
      id: PerformanceProfileId.qualidade,
      label: 'Qualidade',
      description:
          'Resolução interna 2x HD em motores 3D compatíveis (maior uso de GPU e temperatura).',
      hwAccel: true,
      android3dScale: 2,
      desktop3dScale: 2,
    ),
  };

  static PerformanceProfileId fromWire(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'economico':
        return PerformanceProfileId.economico;
      case 'desempenho':
        return PerformanceProfileId.desempenho;
      case 'qualidade':
        return PerformanceProfileId.qualidade;
      case 'equilibrado':
      default:
        return PerformanceProfileId.equilibrado;
    }
  }

  static PerformanceProfileSpec specFor(PerformanceProfileId id) =>
      all[id] ?? all[PerformanceProfileId.equilibrado]!;

  /// Applies the profile's real `hwAccel` and 3D `coreResolution` settings
  /// directly to the Rust Libretro bridge for [coreId].
  static void applyToBridge({
    required PerformanceProfileId profile,
    required String coreId,
    required bool isAndroid,
    int? explicitScaleOverride,
  }) {
    final spec = specFor(profile);
    NativeBridge.instance.setHwAccel(spec.hwAccel);
    final normCore = coreId.trim().toLowerCase();
    if (scaleable3dCores.contains(normCore)) {
      final scale = (explicitScaleOverride ??
              spec.scaleForPlatform(isAndroid: isAndroid))
          .clamp(1, 3);
      NativeBridge.instance.setCoreResolution(normCore, scale);
    }
  }
}
