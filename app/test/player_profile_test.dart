import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/profile/player_profile.dart';

void main() {
  group('PlayerProfileStore.computeLevel', () {
    test('handles negative and zero XP at level 1', () {
      final neg = PlayerProfileStore.computeLevel(-50);
      expect(neg.level, 1);
      expect(neg.totalXp, -50);
      expect(neg.xpIntoLevel, 0);
      expect(neg.xpForNextLevel, 100);
      expect(neg.fraction, 0.0);

      final zero = PlayerProfileStore.computeLevel(0);
      expect(zero.level, 1);
      expect(zero.totalXp, 0);
      expect(zero.xpIntoLevel, 0);
      expect(zero.xpForNextLevel, 100);
      expect(zero.fraction, 0.0);
    });

    test('handles exact level boundaries and just-below boundaries', () {
      final belowL2 = PlayerProfileStore.computeLevel(99);
      expect(belowL2.level, 1);
      expect(belowL2.xpIntoLevel, 99);
      expect(belowL2.xpForNextLevel, 100);
      expect(belowL2.fraction, closeTo(0.99, 1e-9));

      final atL2 = PlayerProfileStore.computeLevel(100);
      expect(atL2.level, 2);
      expect(atL2.xpIntoLevel, 0);
      expect(atL2.xpForNextLevel, 150);
      expect(atL2.fraction, 0.0);

      final belowL3 = PlayerProfileStore.computeLevel(249);
      expect(belowL3.level, 2);
      expect(belowL3.xpIntoLevel, 149);
      expect(belowL3.xpForNextLevel, 150);

      final atL3 = PlayerProfileStore.computeLevel(250);
      expect(atL3.level, 3);
      expect(atL3.xpIntoLevel, 0);
      expect(atL3.xpForNextLevel, 200);
    });

    test('computes high XP levels accurately', () {
      // L1: 100, L2: 150, L3: 200, L4: 250, L5: 300 => total 1000 reaches L6 (0/350)
      final atL6 = PlayerProfileStore.computeLevel(1000);
      expect(atL6.level, 6);
      expect(atL6.xpIntoLevel, 0);
      expect(atL6.xpForNextLevel, 350);

      final midL6 = PlayerProfileStore.computeLevel(1175);
      expect(midL6.level, 6);
      expect(midL6.xpIntoLevel, 175);
      expect(midL6.xpForNextLevel, 350);
      expect(midL6.fraction, closeTo(0.5, 1e-9));
    });
  });

  group('PlayerProfileStore defaults, serialization & RA token isolation', () {
    late Directory tempDir;
    late File profileFile;
    late File credsFile;

    PlayerProfileStore createStore({
      Future<({Map<String, dynamic>? user, String? error})> Function(
        String username,
        String token,
      )? raLoginToken,
      RaCredentialStore? credentialStore,
    }) {
      return PlayerProfileStore.forTesting(
        loadProfileJson: () async =>
            profileFile.existsSync() ? profileFile.readAsString() : null,
        saveProfileJson: (json) async => profileFile.writeAsString(json),
        credentialStore: credentialStore ??
            RaCredentialStore(
              dirProvider: () => tempDir.path,
              protectSecret: (_) async => null,
              unprotectSecret: (_) async => null,
            ),
        raLoginToken: raLoginToken,
      );
    }

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('ue_profile_test_');
      profileFile = File('${tempDir.path}${Platform.pathSeparator}profile.json');
      credsFile = File(
        '${tempDir.path}${Platform.pathSeparator}${RaCredentialStore.fileName}',
      );
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('uses Jogador as default displayName without overwriting saved profiles', () async {
      final fresh = createStore();
      expect(fresh.displayName, 'Jogador');
      await fresh.load();
      expect(fresh.displayName, 'Jogador');

      // Existing user-saved profile must be preserved as-is.
      await profileFile.writeAsString(jsonEncode(<String, dynamic>{
        'displayName': 'Wandersson',
        'bio': 'Perfil antigo',
      }));
      final existing = createStore();
      await existing.load();
      expect(existing.displayName, 'Wandersson');
      expect(existing.bio, 'Perfil antigo');
    });

    test('serializes profile without raToken and isolates token in ra_credentials.dat', () async {
      const secretToken = 'ra-super-secret-token-98765';
      final store = createStore();
      store.displayName = 'Alex';
      store.bio = 'Speedrunner';
      store.favoriteSystem = 'Super Nintendo';
      store.totalXp = 420;
      store.pendingPlaySeconds = 35;
      store.raUsername = 'alex_ra';
      store.raToken = secretToken;
      store.raHardcore = false;
      store.unlockedRaIds.addAll([101, 202]);
      store.unlockedMilestones.add('first_play');
      store.recentLog.add(XpLogEntry(
        title: 'Marco: Primeira Partida',
        xp: 50,
        kind: 'milestone',
        timestamp: DateTime.utc(2026, 1, 15, 12, 0),
      ));
      store.unlockedAchievements.add(UnlockedAchievementRecord(
        id: 101,
        title: 'First Clear',
        description: 'Beat stage 1',
        points: 10,
        hardcore: false,
        gameTitle: 'Super Mario World',
        unlockedAt: DateTime.utc(2026, 1, 15, 12, 5),
      ));

      await store.save();

      expect(profileFile.existsSync(), isTrue);
      expect(credsFile.existsSync(), isTrue);

      final profileRaw = await profileFile.readAsString();
      final profileMap = jsonDecode(profileRaw) as Map<String, dynamic>;
      expect(profileMap.containsKey('raToken'), isFalse);
      expect(profileRaw.contains(secretToken), isFalse);

      final credsRaw = await credsFile.readAsString();
      final credsEnvelope = jsonDecode(credsRaw) as Map<String, dynamic>;
      expect(credsEnvelope['v'], RaCredentialStore.envelopeVersion);
      expect(credsEnvelope['alg'], RaCredentialStore.algorithm);
      expect(credsRaw.contains(secretToken), isFalse);

      // Reload into a brand-new store and verify round-trip fidelity.
      String? reconnectedUser;
      String? reconnectedToken;
      final reloaded = createStore(
        raLoginToken: (u, t) async {
          reconnectedUser = u;
          reconnectedToken = t;
          return (user: null, error: 'offline');
        },
      );
      await reloaded.load();

      expect(reloaded.displayName, 'Alex');
      expect(reloaded.bio, 'Speedrunner');
      expect(reloaded.favoriteSystem, 'Super Nintendo');
      expect(reloaded.totalXp, 420);
      expect(reloaded.pendingPlaySeconds, 35);
      expect(reloaded.raUsername, 'alex_ra');
      expect(reloaded.raToken, secretToken);
      expect(reloaded.raHardcore, isFalse);
      expect(reloaded.unlockedRaIds, containsAll([101, 202]));
      expect(reloaded.unlockedMilestones, contains('first_play'));
      expect(reloaded.recentLog.length, 1);
      expect(reloaded.recentLog.first.title, 'Marco: Primeira Partida');
      expect(reloaded.unlockedAchievements.length, 1);
      expect(reloaded.unlockedAchievements.first.title, 'First Clear');
      expect(reconnectedUser, 'alex_ra');
      expect(reconnectedToken, secretToken);

      // Logout removes ra_credentials.dat and clears token.
      await reloaded.logoutRetroAchievements();
      expect(reloaded.raToken, isNull);
      expect(credsFile.existsSync(), isFalse);
    });

    test('migrates legacy raToken out of profile.json on first load', () async {
      const legacyToken = 'legacy-plain-token-abc123';
      await profileFile.writeAsString(jsonEncode(<String, dynamic>{
        'displayName': 'RetroPlayer',
        'totalXp': 150,
        'raUsername': 'retro_user',
        'raToken': legacyToken,
      }));
      expect(credsFile.existsSync(), isFalse);

      String? reconnectedToken;
      final store = createStore(
        raLoginToken: (u, t) async {
          reconnectedToken = t;
          return (user: null, error: 'offline');
        },
      );
      await store.load();

      // Token loaded in memory & passed to reconnect.
      expect(store.raUsername, 'retro_user');
      expect(store.raToken, legacyToken);
      expect(reconnectedToken, legacyToken);

      // Token migrated into ra_credentials.dat and stripped from profile.json.
      expect(credsFile.existsSync(), isTrue);
      final migratedProfileRaw = await profileFile.readAsString();
      final migratedProfile =
          jsonDecode(migratedProfileRaw) as Map<String, dynamic>;
      expect(migratedProfile.containsKey('raToken'), isFalse);
      expect(migratedProfileRaw.contains(legacyToken), isFalse);
      expect(migratedProfile['displayName'], 'RetroPlayer');

      final credsRaw = await credsFile.readAsString();
      expect(credsRaw.contains(legacyToken), isFalse);

      // Subsequent load continues to restore token from ra_credentials.dat.
      final secondStore = createStore();
      await secondStore.load();
      expect(secondStore.raToken, legacyToken);
    });

    test('RaCredentialStore uses fresh salt per write and handles corrupt files', () async {
      final creds = RaCredentialStore(dirProvider: () => tempDir.path);
      final e1 = RaCredentialStore.encodeEnvelope(
        username: 'u',
        token: 'same-token',
      );
      final e2 = RaCredentialStore.encodeEnvelope(
        username: 'u',
        token: 'same-token',
      );
      expect(e1, isNot(e2));
      expect(RaCredentialStore.decodeEnvelope(e1)?.token, 'same-token');
      expect(RaCredentialStore.decodeEnvelope(e2)?.token, 'same-token');

      await credsFile.writeAsString('{not-valid-json');
      expect(await creds.read(), isNull);
    });

    test('RaCredentialStore persists v2 envelopes for dpapi-v2 and android-keystore-aesgcm-v2', () async {
      String fakeProtect(String plain) =>
          base64Encode(utf8.encode('ENC::$plain'));
      String? fakeUnprotect(String cipher) {
        final decoded = utf8.decode(base64Decode(cipher));
        if (!decoded.startsWith('ENC::')) return null;
        return decoded.substring(5);
      }

      for (final alg in <String>[
        RaCredentialStore.algorithmWindowsV2,
        RaCredentialStore.algorithmAndroidV2,
      ]) {
        final creds = RaCredentialStore(
          dirProvider: () => tempDir.path,
          protectSecret: (plain) async => fakeProtect(plain),
          unprotectSecret: (cipher) async => fakeUnprotect(cipher),
          v2AlgorithmProvider: () => alg,
        );

        const secretToken = 'ra-v2-secret-token-xyz';
        await creds.write(username: 'player_v2', token: secretToken);

        final raw = await credsFile.readAsString();
        expect(raw.contains(secretToken), isFalse);
        final envelope = jsonDecode(raw) as Map<String, dynamic>;
        expect(envelope['v'], RaCredentialStore.envelopeVersionV2);
        expect(envelope['alg'], alg);
        expect(envelope['payload'], isA<String>());
        expect((envelope['payload'] as String).isNotEmpty, isTrue);

        final restored = await creds.read();
        expect(restored, isNotNull);
        expect(restored!.username, 'player_v2');
        expect(restored.token, secretToken);
      }
    });

    test('RaCredentialStore transparently migrates legacy v1 file to v2 on read', () async {
      const token = 'ra-legacy-v1-token-migrate-me';
      final v1Raw = RaCredentialStore.encodeEnvelope(
        username: 'legacy_user',
        token: token,
      );
      await credsFile.writeAsString(v1Raw);

      var protectCalls = 0;
      var unprotectCalls = 0;
      final creds = RaCredentialStore(
        dirProvider: () => tempDir.path,
        protectSecret: (plain) async {
          protectCalls++;
          return base64Encode(utf8.encode('DPAPI::$plain'));
        },
        unprotectSecret: (cipher) async {
          unprotectCalls++;
          final decoded = utf8.decode(base64Decode(cipher));
          return decoded.startsWith('DPAPI::') ? decoded.substring(7) : null;
        },
        v2AlgorithmProvider: () => RaCredentialStore.algorithmWindowsV2,
      );

      // First read decodes v1 and transparently rewrites disk file as v2.
      final firstRead = await creds.read();
      expect(firstRead, isNotNull);
      expect(firstRead!.username, 'legacy_user');
      expect(firstRead.token, token);
      expect(protectCalls, 1);
      expect(unprotectCalls, 0);

      final upgradedRaw = await credsFile.readAsString();
      final upgradedEnvelope = jsonDecode(upgradedRaw) as Map<String, dynamic>;
      expect(upgradedEnvelope['v'], RaCredentialStore.envelopeVersionV2);
      expect(upgradedEnvelope['alg'], RaCredentialStore.algorithmWindowsV2);
      expect(upgradedRaw.contains(token), isFalse);

      // Second read uses v2 unprotectSecret directly.
      final secondRead = await creds.read();
      expect(secondRead, isNotNull);
      expect(secondRead!.username, 'legacy_user');
      expect(secondRead.token, token);
      expect(unprotectCalls, 1);
    });

    test('RaCredentialStore rejects corrupt and unsupported v2 payloads', () async {
      final creds = RaCredentialStore(
        dirProvider: () => tempDir.path,
        protectSecret: (plain) async => base64Encode(utf8.encode(plain)),
        unprotectSecret: (cipher) async {
          if (cipher == 'fail-decrypt') return null;
          if (cipher == 'bad-inner-json') return '{not-json';
          if (cipher == 'empty-token') return jsonEncode(<String, dynamic>{'username': 'u', 'token': ''});
          return utf8.decode(base64Decode(cipher));
        },
        v2AlgorithmProvider: () => RaCredentialStore.algorithmWindowsV2,
      );

      // Unknown version
      await credsFile.writeAsString(jsonEncode(<String, dynamic>{
        'v': 99,
        'alg': RaCredentialStore.algorithmWindowsV2,
        'payload': 'abc',
      }));
      expect(await creds.read(), isNull);

      // Unknown algorithm
      await credsFile.writeAsString(jsonEncode(<String, dynamic>{
        'v': RaCredentialStore.envelopeVersionV2,
        'alg': 'unknown-alg',
        'payload': 'abc',
      }));
      expect(await creds.read(), isNull);

      // Missing/empty payload
      await credsFile.writeAsString(jsonEncode(<String, dynamic>{
        'v': RaCredentialStore.envelopeVersionV2,
        'alg': RaCredentialStore.algorithmWindowsV2,
        'payload': '',
      }));
      expect(await creds.read(), isNull);

      // Decryption returns null
      await credsFile.writeAsString(jsonEncode(<String, dynamic>{
        'v': RaCredentialStore.envelopeVersionV2,
        'alg': RaCredentialStore.algorithmWindowsV2,
        'payload': 'fail-decrypt',
      }));
      expect(await creds.read(), isNull);

      // Decrypted JSON is malformed
      await credsFile.writeAsString(jsonEncode(<String, dynamic>{
        'v': RaCredentialStore.envelopeVersionV2,
        'alg': RaCredentialStore.algorithmWindowsV2,
        'payload': 'bad-inner-json',
      }));
      expect(await creds.read(), isNull);

      // Decrypted JSON has empty token
      await credsFile.writeAsString(jsonEncode(<String, dynamic>{
        'v': RaCredentialStore.envelopeVersionV2,
        'alg': RaCredentialStore.algorithmWindowsV2,
        'payload': 'empty-token',
      }));
      expect(await creds.read(), isNull);
    });
  });
}
