import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/bridge/native_bridge.dart';
import 'package:universal_emu/core/theme/app_theme.dart';
import 'package:universal_emu/features/player/player_screen.dart';
import 'package:universal_emu/features/player/player_session_controller.dart';

void main() {
  testWidgets('desabilita save/load state e explica save interno quando core não suporta serialização', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const PlayerScreen(
          gameTitle: 'Pokemon Scarlet',
          system: 'Nintendo Switch',
          coreId: 'ue_switch',
          initialCanSaveState: false,
          initialShowMenu: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('save interno do jogo continua funcionando'),
      findsOneWidget,
    );

    final saveBtn = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Salvar 1'),
    );
    final loadBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Carregar 1'),
    );
    expect(saveBtn.onPressed, isNull);
    expect(loadBtn.onPressed, isNull);
  });

  testWidgets('nunca exibe sucesso falso quando o motor retorna falha ao salvar', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: PlayerScreen(
          gameTitle: 'Metroid Fusion',
          system: 'Game Boy Advance',
          coreId: 'mgba',
          initialCanSaveState: true,
          initialShowMenu: true,
          onSaveStateOverride: (_, __) async => const SaveStateResult(
            status: SaveStateStatus.diskError,
            sessionId: 0,
            opId: 1,
            message: 'disk full',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Salvar 1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('Save state salvo'), findsNothing);
    expect(find.textContaining('Erro de disco'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('exibe confirmação apenas após o motor confirmar SaveStateStatus.ok', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: PlayerScreen(
          gameTitle: 'Metroid Fusion',
          system: 'Game Boy Advance',
          coreId: 'mgba',
          initialCanSaveState: true,
          initialShowMenu: true,
          onSaveStateOverride: (_, __) async => const SaveStateResult(
            status: SaveStateStatus.ok,
            sessionId: 0,
            opId: 2,
            message: '',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Salvar 1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Save state salvo no Slot 1'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
  });

  test('fallbackBootErrorMessage nunca culpa BIOS para mgba ou citra', () {
    expect(coreRequiresMandatoryBios('mgba'), isFalse);
    expect(coreRequiresMandatoryBios('citra'), isFalse);
    expect(coreRequiresMandatoryBios('pcsx2'), isTrue);

    final gbaMsg = fallbackBootErrorMessage(
      coreId: 'mgba',
      code: -1,
      biosDir: '/data/bios',
    );
    expect(gbaMsg.toLowerCase().contains('bios'), isFalse);

    final citraMsg = fallbackBootErrorMessage(
      coreId: 'citra',
      code: -1,
      biosDir: '/data/bios',
    );
    expect(citraMsg.toLowerCase().contains('bios'), isFalse);
    expect(citraMsg, contains('OpenGL ES 3.0'));

    final ps2Msg = fallbackBootErrorMessage(
      coreId: 'pcsx2',
      code: -1,
      biosDir: '/data/bios',
    );
    expect(ps2Msg.toLowerCase().contains('bios'), isTrue);
  });
}
