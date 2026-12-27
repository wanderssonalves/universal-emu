import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/console_branding.dart';

class GameItem {
  final String id;
  final String title;
  final String system;
  final String coreId;
  final String coreName;
  final String? romPath;
  final String? coverPath;
  final String genre;
  final int playSeconds;
  final List<String> discs;
  final Color accent;
  final bool favorite;

  const GameItem({
    required this.id,
    required this.title,
    required this.system,
    required this.coreId,
    required this.coreName,
    this.romPath,
    this.coverPath,
    this.genre = 'Clássico',
    this.playSeconds = 0,
    this.discs = const <String>['Disco 1'],
    this.accent = AppColors.accent,
    this.favorite = false,
  });

  String get shortSystem {
    switch (coreId) {
      case 'mgba':
        return 'GBA';
      case 'snes9x':
        return 'SNES';
      case 'mupen64plus_next':
        return 'N64';
      case 'pcsx_rearmed':
      case 'swanstation':
        return 'PS1';
      case 'melonds':
        return 'NDS';
      case 'fceumm':
        return 'NES';
      case 'gambatte':
        return 'GBC';
      case 'ppsspp':
        return 'PSP';
      case 'ue_switch':
      case 'ryujinx':
        return 'Switch';
      default:
        return ConsoleBranding.of(coreId).deviceCode.replaceFirst('UE-', '');
    }
  }

  String get playTime {
    if (playSeconds <= 0) return romPath != null ? 'Novo jogo' : 'Pronto';
    final mins = playSeconds ~/ 60;
    if (mins < 60) return 'Jogados ${mins.clamp(1, 59)}m';
    final h = mins ~/ 60;
    return 'Jogados ${h}h';
  }

  GameItem copyWith({
    String? coverPath,
    int? playSeconds,
    bool? favorite,
  }) {
    return GameItem(
      id: id,
      title: title,
      system: system,
      coreId: coreId,
      coreName: coreName,
      romPath: romPath,
      coverPath: coverPath ?? this.coverPath,
      genre: genre,
      playSeconds: playSeconds ?? this.playSeconds,
      discs: discs,
      accent: accent,
      favorite: favorite ?? this.favorite,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'system': system,
        'coreId': coreId,
        'coreName': coreName,
        'romPath': romPath,
        'coverPath': coverPath,
        'genre': genre,
        'playSeconds': playSeconds,
        'discs': discs,
        'favorite': favorite,
      };

  factory GameItem.fromJson(Map<String, dynamic> m) {
    final savedId = (m['coreId'] as String?) ?? 'mgba';
    final coreId = switch (savedId) {
      'cemu' => 'ue_wiiu',
      'vita3k' => 'ue_vita',
      'rpcs3' => 'ue_ps3',
      'ryujinx' => 'ue_switch',
      _ => savedId,
    };
    final brand = ConsoleBranding.of(coreId);
    return GameItem(
      id: (m['id'] as String?) ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      title: (m['title'] as String?) ?? 'Jogo',
      system: (m['system'] as String?) ?? brand.deviceName,
      coreId: coreId,
      coreName: savedId == 'ryujinx'
          ? 'Ryujinx (Launcher externo)'
          : (m['coreName'] as String? ?? coreId).replaceFirst(' (Launcher)', ''),
      romPath: m['romPath'] as String?,
      coverPath: m['coverPath'] as String?,
      genre: (m['genre'] as String?) ?? brand.deviceCode,
      playSeconds: (m['playSeconds'] as int?) ?? 0,
      discs: (m['discs'] as List<dynamic>?)?.cast<String>() ?? const ['Disco 1'],
      accent: brand.primary,
      favorite: (m['favorite'] as bool?) ?? false,
    );
  }
}
