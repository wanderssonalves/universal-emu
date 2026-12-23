import 'dart:io';
import 'dart:typed_data';

/// Nível de exigência de BIOS/firmware de um sistema.
enum BiosRequirementTier {
  /// Console não inicia sem BIOS ou firmware oficial.
  required,

  /// Funciona sem BIOS (HLE); opcional para tela de boot original ou maior fidelidade.
  optional,

  /// Não precisa de BIOS.
  none,
}

/// Especificação de um arquivo de BIOS/firmware conhecido pelo Universal Emu.
class BiosFileSpec {
  final String fileName;

  /// Caminho relativo dentro da pasta `bios/` (ex.: `mpr-17933.bin`, `dc/dc_boot.bin`, `pcsx2/bios/SCPH-70012.bin`).
  final String relativeTargetPath;
  final String coreId;
  final String system;
  final String expectedMd5;
  final BiosRequirementTier tier;
  final bool desktopOnly;
  final String note;

  /// Prefixos/aliases aceitos no auto-roteamento por nome (lowercase).
  final List<String> matchFileNames;

  const BiosFileSpec({
    required this.fileName,
    required this.relativeTargetPath,
    required this.coreId,
    required this.system,
    required this.expectedMd5,
    required this.tier,
    this.desktopOnly = false,
    this.note = '',
    this.matchFileNames = const <String>[],
  });

  bool get hasFixedMd5 => expectedMd5.trim().isNotEmpty;
}

/// Console que não precisa de nenhum arquivo de BIOS.
class NoBiosSystemInfo {
  final String coreId;
  final String system;

  const NoBiosSystemInfo({required this.coreId, required this.system});
}

/// Resultado de uma tentativa de importação com auto-roteamento de BIOS.
enum BiosImportOutcome {
  /// Instalada no caminho correto e validada (MD5 OK ou firmware sem hash fixo não-vazio).
  installedValid,

  /// Copiada para o caminho correto, mas o hash MD5 difere do esperado.
  installedMd5Mismatch,

  /// Arquivo não reconhecido automaticamente.
  unrecognized,

  /// Erro de I/O ao copiar/ler o arquivo.
  error,
}

class BiosImportResult {
  final String sourcePath;
  final BiosFileSpec? matchedSpec;
  final String? destinationPath;
  final String? actualMd5;
  final BiosImportOutcome outcome;
  final String message;

  const BiosImportResult({
    required this.sourcePath,
    required this.matchedSpec,
    required this.destinationPath,
    required this.actualMd5,
    required this.outcome,
    required this.message,
  });
}

/// Catálogo unificado de 3 níveis (Obrigatória / Opcional / Sem BIOS) e roteador automático.
class BiosCatalog {
  BiosCatalog._();

  static const String optionalHint =
      'Funciona sem BIOS · Opcional para tela de boot original';

  /// Todas as especificações de BIOS (Obrigatórias + Opcionais) conhecidas.
  static const List<BiosFileSpec> specs = <BiosFileSpec>[
    // --- 🔴 Obrigatória (Mobile + Desktop) ---
    BiosFileSpec(
      fileName: 'mpr-17933.bin',
      relativeTargetPath: 'mpr-17933.bin',
      coreId: 'mednafen_saturn',
      system: 'Sega Saturn (EUA / Europa)',
      expectedMd5: '3240872c70984b6cbfda1586cab68dbe',
      tier: BiosRequirementTier.required,
      note: 'Obrigatória para jogos de Sega Saturn (região EUA/PAL).',
      matchFileNames: <String>['mpr-17933.bin', 'saturn_bios.bin'],
    ),
    BiosFileSpec(
      fileName: 'sega_101.bin',
      relativeTargetPath: 'sega_101.bin',
      coreId: 'mednafen_saturn',
      system: 'Sega Saturn (Japão)',
      expectedMd5: '85ec9ca47d8f6807718156cbcca8b964',
      tier: BiosRequirementTier.required,
      note: 'Obrigatória para jogos japoneses de Sega Saturn.',
      matchFileNames: <String>['sega_101.bin'],
    ),

    // --- 🔴 Obrigatória (Somente Desktop) ---
    BiosFileSpec(
      fileName: 'SCPH-70012.bin',
      relativeTargetPath: 'pcsx2/bios/SCPH-70012.bin',
      coreId: 'pcsx2',
      system: 'PlayStation 2 (LRPS2 / PCSX2)',
      expectedMd5: '',
      tier: BiosRequirementTier.required,
      desktopOnly: true,
      note: 'Dump de 4 MiB do PS2 em bios/pcsx2/bios/ (Desktop).',
      matchFileNames: <String>[
        'scph-70012.bin',
        'scph-39001.bin',
        'scph-70004.bin',
        'scph-77001.bin',
        'scph-90001.bin',
        'ps2_bios.bin',
      ],
    ),
    BiosFileSpec(
      fileName: 'PS3UPDAT.PUP',
      relativeTargetPath: 'PS3UPDAT.PUP',
      coreId: 'ue_ps3',
      system: 'PlayStation 3 (RPCS3)',
      expectedMd5: '',
      tier: BiosRequirementTier.required,
      desktopOnly: true,
      note: 'Firmware oficial PS3 necessário para o RPCS3 no PC.',
      matchFileNames: <String>['ps3updat.pup'],
    ),
    BiosFileSpec(
      fileName: 'PSP2UPDAT.PUP',
      relativeTargetPath: 'PSP2UPDAT.PUP',
      coreId: 'ue_vita',
      system: 'PlayStation Vita (Vita3K)',
      expectedMd5: '',
      tier: BiosRequirementTier.required,
      desktopOnly: true,
      note: 'Firmware oficial PS Vita necessário para o Vita3K no PC.',
      matchFileNames: <String>['psp2updat.pup', 'psvupdat.pup'],
    ),
    BiosFileSpec(
      fileName: 'prod.keys',
      relativeTargetPath: 'switch/prod.keys',
      coreId: 'ue_switch',
      system: 'Nintendo Switch (Ryujinx)',
      expectedMd5: '',
      tier: BiosRequirementTier.required,
      desktopOnly: true,
      note: 'Chaves do Switch necessárias para o Ryujinx no PC.',
      matchFileNames: <String>['prod.keys', 'title.keys'],
    ),

    // --- 🟡 Opcional (Já funciona sem BIOS) ---
    BiosFileSpec(
      fileName: 'gba_bios.bin',
      relativeTargetPath: 'gba_bios.bin',
      coreId: 'mgba',
      system: 'Game Boy Advance',
      expectedMd5: 'a860e8c0b6d573d191e4ec7db1b1e4f6',
      tier: BiosRequirementTier.optional,
      note: optionalHint,
      matchFileNames: <String>['gba_bios.bin'],
    ),
    BiosFileSpec(
      fileName: 'scph5501.bin',
      relativeTargetPath: 'scph5501.bin',
      coreId: 'pcsx_rearmed',
      system: 'PlayStation 1 (NTSC-U)',
      expectedMd5: '490f666e1afb15b7362b406ed1cea246',
      tier: BiosRequirementTier.optional,
      note: optionalHint,
      matchFileNames: <String>['scph5501.bin', 'scph1001.bin'],
    ),
    BiosFileSpec(
      fileName: 'scph5500.bin',
      relativeTargetPath: 'scph5500.bin',
      coreId: 'pcsx_rearmed',
      system: 'PlayStation 1 (NTSC-J)',
      expectedMd5: '8dd7d5296a650fac7319bce665a6a53c',
      tier: BiosRequirementTier.optional,
      note: optionalHint,
      matchFileNames: <String>['scph5500.bin'],
    ),
    BiosFileSpec(
      fileName: 'scph5502.bin',
      relativeTargetPath: 'scph5502.bin',
      coreId: 'pcsx_rearmed',
      system: 'PlayStation 1 (PAL)',
      expectedMd5: '32736f17079d0b2b7024407c39bd3050',
      tier: BiosRequirementTier.optional,
      note: optionalHint,
      matchFileNames: <String>['scph5502.bin'],
    ),
    BiosFileSpec(
      fileName: 'bios7.bin',
      relativeTargetPath: 'bios7.bin',
      coreId: 'melonds',
      system: 'Nintendo DS (ARM7)',
      expectedMd5: 'df692a80a5b1bc90728bc3dfc76cd948',
      tier: BiosRequirementTier.optional,
      note: optionalHint,
      matchFileNames: <String>['bios7.bin'],
    ),
    BiosFileSpec(
      fileName: 'bios9.bin',
      relativeTargetPath: 'bios9.bin',
      coreId: 'melonds',
      system: 'Nintendo DS (ARM9)',
      expectedMd5: 'a392174eb3e572fed6447e956bde4b25',
      tier: BiosRequirementTier.optional,
      note: optionalHint,
      matchFileNames: <String>['bios9.bin'],
    ),
    BiosFileSpec(
      fileName: 'dc_boot.bin',
      relativeTargetPath: 'dc/dc_boot.bin',
      coreId: 'flycast',
      system: 'Sega Dreamcast',
      expectedMd5: 'e10c53c2f8b90bab96ead2d368858623',
      tier: BiosRequirementTier.optional,
      note: optionalHint,
      matchFileNames: <String>['dc_boot.bin', 'dc_flash.bin'],
    ),
  ];

  /// Sistemas que não precisam de BIOS (🟢 Sem BIOS).
  static const List<NoBiosSystemInfo> noBiosSystems = <NoBiosSystemInfo>[
    NoBiosSystemInfo(coreId: 'fceumm', system: 'NES'),
    NoBiosSystemInfo(coreId: 'snes9x', system: 'Super Nintendo'),
    NoBiosSystemInfo(coreId: 'gambatte', system: 'Game Boy / Color'),
    NoBiosSystemInfo(coreId: 'mupen64plus_next', system: 'Nintendo 64'),
    NoBiosSystemInfo(coreId: 'citra', system: 'Nintendo 3DS'),
    NoBiosSystemInfo(coreId: 'dolphin', system: 'GameCube / Wii'),
    NoBiosSystemInfo(
      coreId: 'genesis_plus_gx',
      system: 'Mega Drive / Master System / Game Gear',
    ),
    NoBiosSystemInfo(coreId: 'picodrive', system: 'Sega 32X'),
    NoBiosSystemInfo(coreId: 'ppsspp', system: 'PlayStation Portable (PSP)'),
    NoBiosSystemInfo(coreId: 'stella', system: 'Atari 2600'),
    NoBiosSystemInfo(coreId: 'prosystem', system: 'Atari 7800'),
    NoBiosSystemInfo(coreId: 'mednafen_ngp', system: 'Neo Geo Pocket / Color'),
    NoBiosSystemInfo(coreId: 'mednafen_vb', system: 'Virtual Boy'),
  ];

  /// Retorna as especificações de BIOS visíveis para a plataforma atual.
  /// No Android, oculta sistemas exclusivos de Desktop (PS2 LRPS2, PS3, Vita, Switch).
  static List<BiosFileSpec> specsForPlatform({required bool isAndroid}) {
    if (!isAndroid) return specs;
    return specs.where((s) => !s.desktopOnly).toList(growable: false);
  }

  /// Classifica um `coreId` nos 3 níveis (`required`, `optional`, `none`).
  static BiosRequirementTier tierForCore(
    String coreId, {
    required bool isAndroid,
  }) {
    final normalized = coreId.trim().toLowerCase();
    // No Android, PS2 usa o motor Play! (HLE) e não exige BIOS do PCSX2.
    if (isAndroid && normalized == 'pcsx2') {
      return BiosRequirementTier.none;
    }
    final matching = specs.where(
      (s) => s.coreId == normalized && (!isAndroid || !s.desktopOnly),
    );
    if (matching.any((s) => s.tier == BiosRequirementTier.required)) {
      return BiosRequirementTier.required;
    }
    if (matching.any((s) => s.tier == BiosRequirementTier.optional)) {
      return BiosRequirementTier.optional;
    }
    return BiosRequirementTier.none;
  }

  /// Verifica se há alguma BIOS obrigatória ausente para o `coreId` no `biosDir`.
  static bool isRequiredBiosMissing(
    String coreId,
    String biosDir, {
    required bool isAndroid,
  }) {
    if (tierForCore(coreId, isAndroid: isAndroid) !=
        BiosRequirementTier.required) {
      return false;
    }
    final reqSpecs = specsForPlatform(isAndroid: isAndroid).where(
      (s) => s.coreId == coreId && s.tier == BiosRequirementTier.required,
    );
    if (reqSpecs.isEmpty) return false;
    for (final spec in reqSpecs) {
      final path = resolveTargetPath(biosDir, spec.relativeTargetPath);
      if (File(path).existsSync()) {
        return false;
      }
    }
    return true;
  }

  /// Resolve o caminho absoluto de destino dentro de `biosDir`.
  static String resolveTargetPath(String biosDir, String relativeTargetPath) {
    final sep = Platform.pathSeparator;
    final normRel = relativeTargetPath
        .replaceAll('/', sep)
        .replaceAll('\\', sep);
    final cleanBase =
        biosDir.endsWith(sep) ? biosDir.substring(0, biosDir.length - 1) : biosDir;
    return '$cleanBase$sep$normRel';
  }
}

/// Auto-roteador inteligente de BIOS: identifica o console por MD5 ou nome,
/// copia para a subpasta correta (`bios/`, `bios/dc/`, `bios/pcsx2/bios/`, etc.)
/// e retorna feedback estruturado imediato.
class BiosAutoRouter {
  BiosAutoRouter._();

  /// Identifica a qual `BiosFileSpec` um arquivo pertence (MD5 primeiro, depois nome).
  static BiosFileSpec? identifySpec({
    required String fileName,
    String? actualMd5,
    bool isAndroid = false,
  }) {
    final lowerName = fileName.trim().toLowerCase();
    final normMd5 = actualMd5?.trim().toLowerCase() ?? '';
    final candidates = BiosCatalog.specsForPlatform(isAndroid: isAndroid);

    // 1) Correspondência exata por MD5 (funciona mesmo se o usuário renomeou o arquivo).
    if (normMd5.isNotEmpty) {
      for (final spec in candidates) {
        if (spec.hasFixedMd5 && spec.expectedMd5.toLowerCase() == normMd5) {
          return spec;
        }
      }
    }

    // 2) Correspondência por nome exato / aliases conhecidos.
    for (final spec in candidates) {
      if (spec.fileName.toLowerCase() == lowerName ||
          spec.matchFileNames.contains(lowerName)) {
        return spec;
      }
    }

    // 3) Padrão de dump PS2 (ex.: scph-70012.bin, scph39001.bin) no Desktop.
    if (!isAndroid &&
        RegExp(r'^scph[-_]?\d{5}.*\.bin$').hasMatch(lowerName) &&
        !lowerName.startsWith('scph550') &&
        !lowerName.startsWith('scph100')) {
      return candidates.firstWhere(
        (s) => s.coreId == 'pcsx2',
        orElse: () => BiosCatalog.specs.firstWhere((s) => s.coreId == 'pcsx2'),
      );
    }

    return null;
  }

  /// Importa um arquivo para um `spec` específico (botão "Importar BIOS" de um card)
  /// ou com detecção automática quando `forcedSpec == null`.
  static Future<BiosImportResult> importAndRoute({
    required String sourcePath,
    required String biosDir,
    BiosFileSpec? forcedSpec,
    bool isAndroid = false,
  }) async {
    final sourceFile = File(sourcePath);
    if (!sourceFile.existsSync()) {
      return BiosImportResult(
        sourcePath: sourcePath,
        matchedSpec: forcedSpec,
        destinationPath: null,
        actualMd5: null,
        outcome: BiosImportOutcome.error,
        message: 'Arquivo não encontrado: $sourcePath',
      );
    }

    try {
      final baseName = sourcePath.split('/').last.split('\\').last;
      final bytes = await sourceFile.readAsBytes();
      final actualMd5 = computeMd5Hex(bytes);

      final spec = forcedSpec ??
          identifySpec(
            fileName: baseName,
            actualMd5: actualMd5,
            isAndroid: isAndroid,
          );

      if (spec == null) {
        return BiosImportResult(
          sourcePath: sourcePath,
          matchedSpec: null,
          destinationPath: null,
          actualMd5: actualMd5,
          outcome: BiosImportOutcome.unrecognized,
          message:
              'Não foi possível identificar automaticamente "$baseName". Use o botão "Importar BIOS" do console desejado.',
        );
      }

      // Para PS2 no Desktop ou `dc_flash.bin`, preserva o nome original na subpasta certa.
      String targetRel = spec.relativeTargetPath;
      if (spec.coreId == 'pcsx2' && baseName.toLowerCase().endsWith('.bin')) {
        targetRel = 'pcsx2/bios/$baseName';
      } else if (baseName.toLowerCase() == 'dc_flash.bin') {
        targetRel = 'dc/dc_flash.bin';
      } else if (baseName.toLowerCase() == 'title.keys') {
        targetRel = 'switch/title.keys';
      }

      final destPath = BiosCatalog.resolveTargetPath(biosDir, targetRel);
      final destFile = File(destPath);
      if (!destFile.parent.existsSync()) {
        destFile.parent.createSync(recursive: true);
      }
      await sourceFile.copy(destPath);

      if (!spec.hasFixedMd5) {
        final ok = destFile.existsSync() && destFile.lengthSync() > 0;
        return BiosImportResult(
          sourcePath: sourcePath,
          matchedSpec: spec,
          destinationPath: destPath,
          actualMd5: actualMd5,
          outcome: ok ? BiosImportOutcome.installedValid : BiosImportOutcome.error,
          message: ok
              ? '✓ BIOS de ${spec.system} instalada em $targetRel'
              : 'Falha ao copiar BIOS de ${spec.system}.',
        );
      }

      final md5Match =
          actualMd5.toLowerCase() == spec.expectedMd5.trim().toLowerCase();
      if (md5Match) {
        return BiosImportResult(
          sourcePath: sourcePath,
          matchedSpec: spec,
          destinationPath: destPath,
          actualMd5: actualMd5,
          outcome: BiosImportOutcome.installedValid,
          message: '✓ BIOS de ${spec.system} instalada e validada (MD5 OK)',
        );
      }
      return BiosImportResult(
        sourcePath: sourcePath,
        matchedSpec: spec,
        destinationPath: destPath,
        actualMd5: actualMd5,
        outcome: BiosImportOutcome.installedMd5Mismatch,
        message:
            '⚠ ${spec.fileName} copiada para $targetRel, mas MD5 diferente do esperado',
      );
    } catch (e) {
      return BiosImportResult(
        sourcePath: sourcePath,
        matchedSpec: forcedSpec,
        destinationPath: null,
        actualMd5: null,
        outcome: BiosImportOutcome.error,
        message: 'Erro ao importar BIOS: $e',
      );
    }
  }

  /// Calcula MD5 (hex minúsculo, RFC 1321) em Dart puro sem dependências externas.
  static String computeMd5Hex(Uint8List data) {
    const k = <int>[
      0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
      0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
      0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
      0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
      0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
      0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
      0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
      0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
      0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
      0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
      0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
      0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
      0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
      0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
      0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
      0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
    ];
    const s = <int>[
      7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
      5,  9, 14, 20, 5,  9, 14, 20, 5,  9, 14, 20, 5,  9, 14, 20,
      4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
      6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
    ];

    final origLen = data.length;
    final bitLen = origLen * 8;
    final padLen = ((56 - (origLen + 1) % 64) + 64) % 64;
    final totalLen = origLen + 1 + padLen + 8;
    final buf = Uint8List(totalLen);
    buf.setRange(0, origLen, data);
    buf[origLen] = 0x80;
    final bd = ByteData.sublistView(buf);
    bd.setUint32(totalLen - 8, bitLen & 0xffffffff, Endian.little);
    bd.setUint32(totalLen - 4, (bitLen >> 32) & 0xffffffff, Endian.little);

    int a0 = 0x67452301;
    int b0 = 0xefcdab89;
    int c0 = 0x98badcfe;
    int d0 = 0x10325476;

    final m = Uint32List(16);
    for (int offset = 0; offset < totalLen; offset += 64) {
      for (int j = 0; j < 16; j++) {
        m[j] = bd.getUint32(offset + j * 4, Endian.little);
      }
      int a = a0;
      int b = b0;
      int c = c0;
      int d = d0;
      for (int i = 0; i < 64; i++) {
        int f;
        int g;
        if (i < 16) {
          f = (b & c) | ((~b) & d);
          g = i;
        } else if (i < 32) {
          f = (d & b) | ((~d) & c);
          g = (5 * i + 1) % 16;
        } else if (i < 48) {
          f = b ^ c ^ d;
          g = (3 * i + 5) % 16;
        } else {
          f = c ^ (b | (~d));
          g = (7 * i) % 16;
        }
        f = (f + a + k[i] + m[g]) & 0xffffffff;
        a = d;
        d = c;
        c = b;
        final rot = ((f << s[i]) | (f >>> (32 - s[i]))) & 0xffffffff;
        b = (b + rot) & 0xffffffff;
      }
      a0 = (a0 + a) & 0xffffffff;
      b0 = (b0 + b) & 0xffffffff;
      c0 = (c0 + c) & 0xffffffff;
      d0 = (d0 + d) & 0xffffffff;
    }

    final out = Uint8List(16);
    final outBd = ByteData.sublistView(out);
    outBd.setUint32(0, a0, Endian.little);
    outBd.setUint32(4, b0, Endian.little);
    outBd.setUint32(8, c0, Endian.little);
    outBd.setUint32(12, d0, Endian.little);
    final sb = StringBuffer();
    for (final byte in out) {
      sb.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }
}
