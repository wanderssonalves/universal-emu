import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/input/console_bindings.dart';

void main() {
  const defaults = <String, String>{
    'A': 'Confirmar (X)',
    'B': 'Voltar (Z)',
    'X': 'Menu (V)',
    'Y': 'Extra (C)',
    'LT': 'L (Q)',
    'RT': 'R (E)',
  };

  group('ConsoleBindingsResolver', () {
    test('resolves in priority order: console override -> global -> default',
        () {
      const globalBindings = <String, String>{
        'A': 'K',
        'B': 'J',
      };
      const consoleBindings = <String, Map<String, String>>{
        'mupen64plus_next': <String, String>{
          'A': 'SPACE',
          'LT': 'TAB',
        },
      };

      final resolved = ConsoleBindingsResolver.resolve(
        coreId: 'mupen64plus_next',
        globalBindings: globalBindings,
        consoleBindings: consoleBindings,
        defaults: defaults,
      );

      // Console override wins over global and default.
      expect(resolved['A'], 'SPACE');
      expect(resolved['LT'], 'TAB');
      // Global wins over default when console has no override.
      expect(resolved['B'], 'J');
      // Default used when neither console nor global defines the button.
      expect(resolved['X'], 'Menu (V)');
      expect(resolved['Y'], 'Extra (C)');
      expect(resolved['RT'], 'R (E)');
    });

    test('falls back to global and defaults for consoles without overrides',
        () {
      const globalBindings = <String, String>{
        'A': 'M',
      };
      const consoleBindings = <String, Map<String, String>>{
        'mupen64plus_next': <String, String>{'A': 'SPACE'},
      };

      final resolved = ConsoleBindingsResolver.resolve(
        coreId: 'mgba',
        globalBindings: globalBindings,
        consoleBindings: consoleBindings,
        defaults: defaults,
      );

      expect(resolved['A'], 'M');
      expect(resolved['B'], 'Voltar (Z)');
    });

    test('clears console overrides back to global', () {
      const globalBindings = <String, String>{
        'A': 'K',
        'B': 'J',
      };
      final consoleBindings = <String, Map<String, String>>{
        'snes9x': <String, String>{'A': 'U', 'Y': 'I'},
        'mgba': <String, String>{'B': 'O'},
      };

      expect(
        ConsoleBindingsResolver.hasOverrides(consoleBindings, 'snes9x'),
        isTrue,
      );

      final cleared = ConsoleBindingsResolver.clearOverrides(
        consoleBindings,
        'snes9x',
      );

      expect(ConsoleBindingsResolver.hasOverrides(cleared, 'snes9x'), isFalse);
      expect(ConsoleBindingsResolver.hasOverrides(cleared, 'mgba'), isTrue);

      final resolvedSnes = ConsoleBindingsResolver.resolve(
        coreId: 'snes9x',
        globalBindings: globalBindings,
        consoleBindings: cleared,
        defaults: defaults,
      );
      expect(resolvedSnes['A'], 'K');
      expect(resolvedSnes['Y'], 'Extra (C)');
    });

    test('computeOverrides keeps only entries differing from global/default',
        () {
      const globalBindings = <String, String>{
        'A': 'K',
      };
      final edited = <String, String>{
        'A': 'K', // matches global
        'B': 'Voltar (Z)', // matches default
        'X': 'L', // differs from default
      };

      final overrides = ConsoleBindingsResolver.computeOverrides(
        edited: edited,
        globalBindings: globalBindings,
        defaults: defaults,
      );

      expect(overrides, equals(const <String, String>{'X': 'L'}));
    });

    test('JSON round-trip preserves global and per-console bindings', () {
      final originalPayload = <String, dynamic>{
        'bindings': <String, String>{
          'A': 'K',
          'B': 'J',
        },
        'consoleBindings': ConsoleBindingsResolver.toJson(
          const <String, Map<String, String>>{
            'genesis_plus_gx': <String, String>{'A': 'Z', 'B': 'X', 'X': 'C'},
            'ppsspp': <String, String>{'LT': 'Q', 'RT': 'E'},
            'empty_core': <String, String>{},
          },
        ),
      };

      final encoded = jsonEncode(originalPayload);
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;

      final parsedGlobal =
          ConsoleBindingsResolver.parseGlobalBindings(decoded['bindings']);
      final parsedConsole = ConsoleBindingsResolver.parseConsoleBindings(
        decoded['consoleBindings'],
      );

      expect(parsedGlobal, equals(const <String, String>{'A': 'K', 'B': 'J'}));
      expect(parsedConsole.containsKey('empty_core'), isFalse);
      expect(
        parsedConsole['genesis_plus_gx'],
        equals(const <String, String>{'A': 'Z', 'B': 'X', 'X': 'C'}),
      );
      expect(
        parsedConsole['ppsspp'],
        equals(const <String, String>{'LT': 'Q', 'RT': 'E'}),
      );
    });
  });
}
