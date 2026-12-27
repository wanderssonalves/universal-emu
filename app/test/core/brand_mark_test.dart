import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/widgets/brand_mark.dart';

void main() {
  testWidgets(
      'BrandMark and BrandLockup render Gamepad Orbital SVGs without parser errors',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 48),
              const BrandMark(size: 48, mono: true),
              SvgPicture.asset(
                'assets/brand/ue_appicon.svg',
                width: 48,
                height: 48,
              ),
              const BrandLockup(markSize: 36, tagline: 'Console Archive'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(BrandMark), findsNWidgets(3));
    expect(find.byType(SvgPicture), findsNWidgets(4));
    expect(find.text('CONSOLE ARCHIVE'), findsOneWidget);
  });
}
