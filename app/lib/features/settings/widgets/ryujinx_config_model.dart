/// Modelo de configuração de controle no estilo Ryujinx, incluindo padrões e
/// serialização JSON para persistência de perfis.
class RyujinxStickConfig {
  final bool invertX;
  final bool invertY;
  final bool rotate90;
  final double deadzone;
  final double range;

  const RyujinxStickConfig({
    this.invertX = false,
    this.invertY = false,
    this.rotate90 = false,
    this.deadzone = 0.10,
    this.range = 1.00,
  });

  RyujinxStickConfig copyWith({
    bool? invertX,
    bool? invertY,
    bool? rotate90,
    double? deadzone,
    double? range,
  }) {
    return RyujinxStickConfig(
      invertX: invertX ?? this.invertX,
      invertY: invertY ?? this.invertY,
      rotate90: rotate90 ?? this.rotate90,
      deadzone: deadzone ?? this.deadzone,
      range: range ?? this.range,
    );
  }

  Map<String, dynamic> toJson() => {
        'invertX': invertX,
        'invertY': invertY,
        'rotate90': rotate90,
        'deadzone': deadzone,
        'range': range,
      };

  factory RyujinxStickConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const RyujinxStickConfig();
    return RyujinxStickConfig(
      invertX: (json['invertX'] as bool?) ?? false,
      invertY: (json['invertY'] as bool?) ?? false,
      rotate90: (json['rotate90'] as bool?) ?? false,
      deadzone: (json['deadzone'] as num?)?.toDouble() ?? 0.10,
      range: (json['range'] as num?)?.toDouble() ?? 1.00,
    );
  }
}

class RyujinxConfigModel {
  static const List<String> players = [
    'Jogador 1',
    'Jogador 2',
    'Jogador 3',
    'Jogador 4',
  ];

  static const List<String> profiles = [
    'Padrão',
    'Portátil',
    'Arcade',
  ];

  static const List<String> controllerTypes = [
    'Pro Controller',
    'Gamepad Clássico',
    'Portátil (GBA/PSP)',
  ];

  static const Map<String, String> defaultBindings = {
    'ZL': 'Left Trigger (Q)',
    'L': 'Left Shoulder (Q)',
    '-': 'Select (Shift)',
    'ZR': 'Right Trigger (E)',
    'R': 'Right Shoulder (E)',
    '+': 'Start (Enter)',
    'L Stick Button': 'L3',
    'Left Stick': 'WASD / Left Stick',
    'R Stick Button': 'R3',
    'Right Stick': 'Right Stick',
    'Up': 'Up / W',
    'Down': 'Down / S',
    'Left': 'Left / A',
    'Right': 'Right / D',
    'A': 'X / Botão A',
    'B': 'Z / Botão B',
    'X': 'V / Botão X',
    'Y': 'C / Botão Y',
  };

  static const Map<int, String> gamepadBitNames = {
    0: 'Pad B / Cruz',
    1: 'Pad Y / Quadrado',
    2: 'Pad Select / Share',
    3: 'Pad Start / Options',
    4: 'D-Pad Cima',
    5: 'D-Pad Baixo',
    6: 'D-Pad Esquerda',
    7: 'D-Pad Direita',
    8: 'Pad A / Círculo',
    9: 'Pad X / Triângulo',
    10: 'Pad L1',
    11: 'Pad R1',
    12: 'Pad L2',
    13: 'Pad R2',
  };

  final String player;
  final String profile;
  final String inputDevice;
  final String controllerType;
  final Map<String, String> bindings;
  final RyujinxStickConfig leftStick;
  final RyujinxStickConfig rightStick;
  final double triggerThreshold;
  final bool motion;
  final bool rumble;
  final bool led;

  const RyujinxConfigModel({
    this.player = 'Jogador 1',
    this.profile = 'Padrão',
    this.inputDevice = 'Teclado',
    this.controllerType = 'Pro Controller',
    this.bindings = defaultBindings,
    this.leftStick = const RyujinxStickConfig(),
    this.rightStick = const RyujinxStickConfig(),
    this.triggerThreshold = 0.50,
    this.motion = true,
    this.rumble = false,
    this.led = false,
  });

  Map<String, dynamic> toJson() => {
        'player': player,
        'profile': profile,
        'inputDevice': inputDevice,
        'controllerType': controllerType,
        'bindings': bindings,
        'leftStick': leftStick.toJson(),
        'rightStick': rightStick.toJson(),
        'triggerThreshold': triggerThreshold,
        'motion': motion,
        'rumble': rumble,
        'led': led,
      };

  factory RyujinxConfigModel.fromJson(Map<String, dynamic> json) {
    final rawBindings = json['bindings'];
    final parsedBindings = Map<String, String>.from(defaultBindings);
    if (rawBindings is Map) {
      rawBindings.forEach((k, v) {
        parsedBindings[k.toString()] = v.toString();
      });
    }
    return RyujinxConfigModel(
      player: (json['player'] as String?) ?? 'Jogador 1',
      profile: (json['profile'] as String?) ?? 'Padrão',
      inputDevice: (json['inputDevice'] as String?) ?? 'Teclado',
      controllerType: (json['controllerType'] as String?) ?? 'Pro Controller',
      bindings: parsedBindings,
      leftStick: RyujinxStickConfig.fromJson(
        json['leftStick'] as Map<String, dynamic>?,
      ),
      rightStick: RyujinxStickConfig.fromJson(
        json['rightStick'] as Map<String, dynamic>?,
      ),
      triggerThreshold:
          (json['triggerThreshold'] as num?)?.toDouble() ?? 0.50,
      motion: (json['motion'] as bool?) ?? true,
      rumble: (json['rumble'] as bool?) ?? false,
      led: (json['led'] as bool?) ?? false,
    );
  }
}
