import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/settings/per_game_settings.dart';
import 'package:universal_emu/core/theme/console_branding.dart';
import 'package:universal_emu/features/player/widgets/dual_screen_viewport.dart';
import 'package:universal_emu/features/player/widgets/player_hud_overlay.dart';

void main() {
  void expectInsideBounds(Rect rect, Size bounds) {
    expect(rect.left, greaterThanOrEqualTo(-0.001));
    expect(rect.top, greaterThanOrEqualTo(-0.001));
    expect(rect.right, lessThanOrEqualTo(bounds.width + 0.001));
    expect(rect.bottom, lessThanOrEqualTo(bounds.height + 0.001));
    expect(rect.width, greaterThan(0));
    expect(rect.height, greaterThan(0));
  }

  group('DualScreenProfile.resolve', () {
    test('detects Nintendo DS and 3DS cores/systems', () {
      expect(
        DualScreenProfile.resolve(coreId: 'melonds')?.type,
        DualScreenSystemType.nds,
      );
      expect(
        DualScreenProfile.resolve(coreId: 'unknown', system: 'nds')?.type,
        DualScreenSystemType.nds,
      );
      expect(
        DualScreenProfile.resolve(coreId: 'citra')?.type,
        DualScreenSystemType.n3ds,
      );
      expect(
        DualScreenProfile.resolve(coreId: 'unknown', system: '3ds')?.type,
        DualScreenSystemType.n3ds,
      );
      expect(DualScreenProfile.resolve(coreId: 'mgba', system: 'gba'), isNull);
    });
  });

  group('computeDualScreenRects - 5 layout modes', () {
    test('hybridLandscape (800x360) leaves bottom-right quadrant free for ABXY', () {
      const size = Size(800, 360);
      final geo = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.nds,
        mode: DualScreenLayoutMode.hybridLandscape,
        primaryRatio: 0.68,
      );

      final top = geo.topRect!;
      final bottom = geo.bottomRect!;
      expectInsideBounds(top, size);
      expectInsideBounds(bottom, size);

      // Top screen is big on the left, bottom screen is smaller at top-right.
      expect(top.width, greaterThan(bottom.width));
      expect(bottom.left, greaterThanOrEqualTo(top.right));
      expect(bottom.top, closeTo(0.0, 1.0));
      // Lower-right quadrant beneath the secondary screen remains free for ABXY.
      expect(size.height - bottom.bottom, greaterThan(100.0));
      expect(top.overlaps(bottom), isFalse);
    });

    test('hybridLandscape primaryOnRight places big screen on right and small at top-left', () {
      const size = Size(800, 360);
      final geo = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.n3ds,
        mode: DualScreenLayoutMode.hybridLandscape,
        primaryOnRight: true,
      );

      final top = geo.topRect!;
      final bottom = geo.bottomRect!;
      expectInsideBounds(top, size);
      expectInsideBounds(bottom, size);
      expect(top.width, greaterThan(bottom.width));
      expect(bottom.right, lessThanOrEqualTo(top.left));
      expect(bottom.top, closeTo(0.0, 1.0));
    });

    test('topBottom (360x800 portrait) stacks screens without overflow', () {
      const size = Size(360, 800);
      final geo = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.nds,
        mode: DualScreenLayoutMode.topBottom,
      );

      final top = geo.topRect!;
      final bottom = geo.bottomRect!;
      expectInsideBounds(top, size);
      expectInsideBounds(bottom, size);
      expect(bottom.top, greaterThanOrEqualTo(top.bottom));
      // Leaves room at the bottom for portrait touch controls.
      expect(size.height - bottom.bottom, greaterThan(150.0));
    });

    test('sideBySide places screens horizontally without overlap or overflow', () {
      const size = Size(800, 360);
      final geo = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.n3ds,
        mode: DualScreenLayoutMode.sideBySide,
      );

      final top = geo.topRect!;
      final bottom = geo.bottomRect!;
      expectInsideBounds(top, size);
      expectInsideBounds(bottom, size);
      expect(top.overlaps(bottom), isFalse);
      expect(bottom.left, greaterThanOrEqualTo(top.right));
    });

    test('singleScreen shows only primary screen and swaps cleanly', () {
      const size = Size(800, 360);
      final normal = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.nds,
        mode: DualScreenLayoutMode.singleScreen,
        swapScreens: false,
      );
      expect(normal.topRect, isNotNull);
      expect(normal.bottomRect, isNull);
      expectInsideBounds(normal.topRect!, size);

      final swapped = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.nds,
        mode: DualScreenLayoutMode.singleScreen,
        swapScreens: true,
      );
      expect(swapped.topRect, isNull);
      expect(swapped.bottomRect, isNotNull);
      expectInsideBounds(swapped.bottomRect!, size);
    });

    test('custom layout respects normalized custom rects and stays clamped', () {
      const size = Size(800, 400);
      const custom = DualScreenCustomRects(
        primaryNormalized: Rect.fromLTWH(0.05, 0.10, 0.50, 0.80),
        secondaryNormalized: Rect.fromLTWH(0.60, 0.10, 0.35, 0.45),
      );
      final geo = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.nds,
        mode: DualScreenLayoutMode.custom,
        customRects: custom,
      );

      expectInsideBounds(geo.topRect!, size);
      expectInsideBounds(geo.bottomRect!, size);
      expect(geo.topRect!.overlaps(geo.bottomRect!), isFalse);
    });

    test('swapScreens swaps top and bottom screen rects in hybridLandscape', () {
      const size = Size(800, 360);
      final normal = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.nds,
        mode: DualScreenLayoutMode.hybridLandscape,
        swapScreens: false,
      );
      final swapped = computeDualScreenRects(
        containerSize: size,
        profile: DualScreenProfile.nds,
        mode: DualScreenLayoutMode.hybridLandscape,
        swapScreens: true,
      );

      expect(swapped.bottomRect!.width, closeTo(normal.topRect!.width, 0.5));
      expect(swapped.topRect!.width, closeTo(normal.bottomRect!.width, 0.5));
    });
  });

  group('mapLocalToLibretroPointer - Stylus math', () {
    test('maps melonds (4:3) corners and center accurately to -32767..+32767', () {
      const size = Size(256, 192);
      // Top-left of bottom screen -> fbX=0.0 (-32767), fbY=0.5 (0)
      final tl = mapLocalToLibretroPointer(
        localPos: Offset.zero,
        bottomScreenSize: size,
        profile: DualScreenProfile.nds,
      );
      expect(tl.x, -32767);
      expect(tl.y, 0);

      // Center of bottom screen -> fbX=0.5 (0), fbY=0.75 (+16384)
      final center = mapLocalToLibretroPointer(
        localPos: const Offset(128, 96),
        bottomScreenSize: size,
        profile: DualScreenProfile.nds,
      );
      expect(center.x, 0);
      expect(center.y, closeTo(16384, 1));

      // Bottom-right of bottom screen -> fbX=1.0 (+32767), fbY=1.0 (+32767)
      final br = mapLocalToLibretroPointer(
        localPos: const Offset(256, 192),
        bottomScreenSize: size,
        profile: DualScreenProfile.nds,
      );
      expect(br.x, 32767);
      expect(br.y, 32767);
    });

    test('maps citra (10%..90% cropped bottom 4:3) accurately', () {
      const size = Size(320, 240);
      // Left edge of 3DS bottom screen -> fbX=0.10 -> (0.20 - 1.0)*32767 = -26214
      final left = mapLocalToLibretroPointer(
        localPos: const Offset(0, 120),
        bottomScreenSize: size,
        profile: DualScreenProfile.n3ds,
      );
      expect(left.x, closeTo(-26214, 1));
      expect(left.y, closeTo(16384, 1));

      // Center -> fbX=0.50 (0), fbY=0.75 (+16384)
      final center = mapLocalToLibretroPointer(
        localPos: const Offset(160, 120),
        bottomScreenSize: size,
        profile: DualScreenProfile.n3ds,
      );
      expect(center.x, 0);
      expect(center.y, closeTo(16384, 1));

      // Right edge -> fbX=0.90 -> (1.80 - 1.0)*32767 = +26214
      final right = mapLocalToLibretroPointer(
        localPos: const Offset(320, 240),
        bottomScreenSize: size,
        profile: DualScreenProfile.n3ds,
      );
      expect(right.x, closeTo(26214, 1));
      expect(right.y, 32767);
    });
  });

  group('DualScreenViewport widget & Stylus dispatch', () {
    testWidgets('dispatches exact Stylus coordinates even when swapScreens == true', (tester) async {
      final events = <(bool, int, int)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 360,
              child: DualScreenViewport(
                profile: DualScreenProfile.n3ds,
                mode: DualScreenLayoutMode.hybridLandscape,
                swapScreens: true,
                primaryRatio: 0.68,
                primaryOnRight: false,
                customRects: const DualScreenCustomRects(),
                brand: ConsoleBranding.of('citra'),
                onPointerChanged: (pressed, x, y) =>
                    events.add((pressed, x, y)),
              ),
            ),
          ),
        ),
      );

      final bottomFinder = find.byKey(const ValueKey('dual-screen-bottom'));
      expect(bottomFinder, findsOneWidget);

      // Because swapScreens == true, the bottom (touch) screen is the BIG left screen!
      final bottomRect = tester.getRect(bottomFinder);
      final topRect = tester.getRect(find.byKey(const ValueKey('dual-screen-top')));
      expect(bottomRect.width, greaterThan(topRect.width));

      // Tap center of the bottom (touch) screen -> Citra center (0, ~16384).
      await tester.tapAt(bottomRect.center);
      await tester.pump();

      expect(events.length, greaterThanOrEqualTo(2));
      expect(events.first.$1, isTrue);
      expect(events.first.$2, closeTo(0, 50));
      expect(events.first.$3, closeTo(16384, 50));
      expect(events.last.$1, isFalse);
    });

    testWidgets('DualScreenQuickBar fires swap, layout, flip, mic, and lid callbacks', (tester) async {
      var swaps = 0;
      var layouts = 0;
      var flips = 0;
      var lids = 0;
      final micEvents = <bool>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                DualScreenQuickBar(
                  brand: ConsoleBranding.of('melonds'),
                  isMobile: false,
                  swapped: false,
                  primaryOnRight: false,
                  lidClosed: false,
                  micActive: false,
                  onSwapScreens: () => swaps++,
                  onCycleLayout: () => layouts++,
                  onTogglePrimarySide: () => flips++,
                  onMicBlowChanged: micEvents.add,
                  onToggleLid: () => lids++,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('ds-quick-swap')));
      await tester.tap(find.byKey(const ValueKey('ds-quick-layout')));
      await tester.tap(find.byKey(const ValueKey('ds-quick-flip')));
      await tester.tap(find.byKey(const ValueKey('ds-quick-lid')));
      await tester.tap(find.byKey(const ValueKey('ds-quick-mic')));
      await tester.pump();

      expect(swaps, 1);
      expect(layouts, 1);
      expect(flips, 1);
      expect(lids, 1);
      expect(micEvents, [true, false]);
    });
  });

  group('PerGameOverride Dual-Screen persistence', () {
    test('round-trips dualScreenLayout, dualScreenSwapped, dualScreenPrimaryRatio', () {
      const original = PerGameOverride(
        dualScreenLayout: 'hybridLandscape',
        dualScreenSwapped: true,
        dualScreenPrimaryRatio: 0.72,
      );
      final encoded = original.toJson();
      final decoded = PerGameOverride.fromJson(encoded);
      expect(decoded, equals(original));
      expect(decoded.hasOverrides, isTrue);
    });
  });
}
