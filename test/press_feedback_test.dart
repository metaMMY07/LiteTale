import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/bookshelf_tile.dart';
import 'package:wild/widgets/press_feedback.dart';

Future<double> _luminanceAt(
  WidgetTester tester,
  GlobalKey boundaryKey,
  int x,
  int y,
) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final result = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final offset = (y * image.width + x) * 4;
    final color = Color.fromARGB(
      bytes!.getUint8(offset + 3),
      bytes.getUint8(offset),
      bytes.getUint8(offset + 1),
      bytes.getUint8(offset + 2),
    );
    image.dispose();
    return color.computeLuminance();
  });
  return result!;
}

void main() {
  testWidgets(
    'radial layer grows from the touch point, clips to radius, then fades',
    (tester) async {
      final boundaryKey = GlobalKey();
      Widget app({required bool active, bool reduceMotion = false}) =>
          MaterialApp(
            theme: ThemeData(platform: TargetPlatform.iOS),
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(disableAnimations: reduceMotion),
                  child: child!,
                ),
            home: Scaffold(
              backgroundColor: Colors.white,
              body: Center(
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: SizedBox(
                    width: 200,
                    height: 80,
                    child: PressFeedbackLayer(
                      active: active,
                      origin: const Offset(190, 40),
                      color: const Color(0x80000000),
                      borderRadius: BorderRadius.circular(16),
                      child: const ColoredBox(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          );

      await tester.pumpWidget(app(active: false));
      expect(await _luminanceAt(tester, boundaryKey, 10, 40), greaterThan(.9));

      await tester.pumpWidget(app(active: true));
      await tester.pump(const Duration(milliseconds: 120));
      final nearTouch = await _luminanceAt(tester, boundaryKey, 180, 40);
      final farSideEarly = await _luminanceAt(tester, boundaryKey, 10, 40);
      final middleEarly = await _luminanceAt(tester, boundaryKey, 60, 40);
      expect(nearTouch, lessThan(.8));
      expect(farSideEarly, greaterThan(.9));
      expect(middleEarly, greaterThan(.9));

      await tester.pump(const Duration(milliseconds: 520));
      expect(await _luminanceAt(tester, boundaryKey, 10, 40), lessThan(.8));
      expect(await _luminanceAt(tester, boundaryKey, 60, 40), lessThan(.8));
      // The clipped rounded corner stays untouched.
      expect(await _luminanceAt(tester, boundaryKey, 2, 2), greaterThan(.9));

      await tester.pumpWidget(app(active: false));
      await tester.pump(const Duration(milliseconds: 250));
      expect(await _luminanceAt(tester, boundaryKey, 180, 40), greaterThan(.9));
      expect(await _luminanceAt(tester, boundaryKey, 10, 40), greaterThan(.9));
    },
  );

  testWidgets(
    'reduced motion shows the settled layer immediately and clears it',
    (tester) async {
      final boundaryKey = GlobalKey();
      Widget app({required bool active}) => MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
        home: Scaffold(
          backgroundColor: Colors.white,
          body: Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: SizedBox(
                width: 200,
                height: 80,
                child: PressFeedbackLayer(
                  active: active,
                  origin: const Offset(190, 40),
                  color: const Color(0x80000000),
                  borderRadius: BorderRadius.circular(16),
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(app(active: true));
      expect(await _luminanceAt(tester, boundaryKey, 10, 40), lessThan(.8));

      await tester.pumpWidget(app(active: false));
      expect(await _luminanceAt(tester, boundaryKey, 10, 40), greaterThan(.9));
    },
  );

  testWidgets(
    'long press fires once without a tap, and rapid taps remain independent',
    (tester) async {
      var taps = 0;
      var longs = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: Scaffold(
            body: Center(
              child: PressableSurface(
                onTap: () => taps++,
                onLongPress: () => longs++,
                borderRadius: BorderRadius.circular(12),
                child: const SizedBox(width: 160, height: 64),
              ),
            ),
          ),
        ),
      );

      PressFeedbackLayer layer() =>
          tester.widget<PressFeedbackLayer>(find.byType(PressFeedbackLayer));

      // Short hold stays on standard InkWell feedback without activating the
      // Kira-style radial expansion layer, and releases as a normal tap.
      final shortTap = await tester.startGesture(
        tester.getCenter(find.byType(PressableSurface)),
      );
      await tester.pump(const Duration(milliseconds: 140));
      expect(layer().active, isFalse);
      await shortTap.up();
      await tester.pumpAndSettle();
      expect(layer().active, isFalse);
      expect(taps, 1);
      expect(longs, 0);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressableSurface)),
      );
      await tester.pump(const Duration(milliseconds: 560));
      expect(layer().active, isTrue);
      expect(longs, 1);
      expect(taps, 1);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(layer().active, isFalse);
      expect(taps, 1);

      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byType(PressableSurface));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pumpAndSettle();
      expect(taps, 3);
      expect(layer().active, isFalse);
    },
  );

  testWidgets(
    'tap-only card activates visual long-press feedback without firing tap on release',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: Scaffold(
            body: Center(
              child: PressableSurface(
                onTap: () => taps++,
                borderRadius: BorderRadius.circular(12),
                child: const SizedBox(width: 160, height: 64),
              ),
            ),
          ),
        ),
      );

      PressFeedbackLayer layer() =>
          tester.widget<PressFeedbackLayer>(find.byType(PressFeedbackLayer));

      await tester.tap(find.byType(PressableSurface));
      await tester.pumpAndSettle();
      expect(layer().active, isFalse);
      expect(taps, 1);

      final hold = await tester.startGesture(
        tester.getCenter(find.byType(PressableSurface)),
      );
      await tester.pump(const Duration(milliseconds: 140));
      expect(layer().active, isFalse);
      await tester.pump(const Duration(milliseconds: 450));
      expect(layer().active, isTrue);
      await hold.up();
      await tester.pumpAndSettle();
      expect(layer().active, isFalse);
      expect(taps, 1);
    },
  );

  testWidgets(
    'settings row keeps hold feedback without a long-press menu and taps once',
    (tester) async {
      var taps = 0;
      final rowKey = ValueKey('settings-row-${defaultTargetPlatform.name}');
      final row =
          usesAppleGlass
              ? IosSettingsRow(
                key: rowKey,
                icon: Icons.bookmark_outline_rounded,
                title: '书签',
                onTap: () => taps++,
              )
              : MaterialSettingsRow(
                key: rowKey,
                icon: Icons.bookmark_outline_rounded,
                title: '书签',
                onTap: () => taps++,
              );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: defaultTargetPlatform),
          home: Scaffold(
            body:
                usesAppleGlass
                    ? IosSettingsSection(title: '', rows: [row])
                    : MaterialSettingsSection(rows: [row]),
          ),
        ),
      );

      final rowFinder = find.byKey(rowKey);
      final layerFinder = find.descendant(
        of: rowFinder,
        matching: find.byType(PressFeedbackLayer),
      );
      final shortFinder =
          find
              .descendant(
                of: rowFinder,
                matching: find.byType(AnimatedOpacity),
              )
              .first;
      bool active() => tester.widget<PressFeedbackLayer>(layerFinder).active;
      double shortOpacity() => tester.widget<AnimatedOpacity>(shortFinder).opacity;

      // Short tap keeps light uniform highlight only and fires onTap cleanly.
      final shortTap = await tester.startGesture(tester.getCenter(rowFinder));
      await tester.pump(const Duration(milliseconds: 120));
      expect(shortOpacity(), 1);
      expect(active(), isFalse);
      await shortTap.up();
      await tester.pumpAndSettle();
      expect(shortOpacity(), 0);
      expect(active(), isFalse);
      expect(taps, 1);

      // Long hold activates radial layer cleanly after kLongPressTimeout and
      // never fires an extra onTap on release.
      final gesture = await tester.startGesture(tester.getCenter(rowFinder));
      await tester.pump(const Duration(milliseconds: 120));
      expect(shortOpacity(), 1);
      expect(active(), isFalse);
      await tester.pump(const Duration(milliseconds: 480));
      expect(active(), isTrue);
      expect(taps, 1);
      expect(find.byType(PopupMenuItem<String>), findsNothing);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(active(), isFalse);
      expect(shortOpacity(), 0);
      expect(taps, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Material settings row keeps short tap normal and activates radial layer on long press',
    (tester) async {
      var taps = 0;
      const rowKey = ValueKey('material-settings-row');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: Scaffold(
            body: MaterialSettingsSection(
              rows: [
                MaterialSettingsRow(
                  key: rowKey,
                  icon: Icons.bookmark_outline_rounded,
                  title: '书签',
                  onTap: () => taps++,
                ),
              ],
            ),
          ),
        ),
      );

      final rowFinder = find.byKey(rowKey);
      final layerFinder = find.descendant(
        of: rowFinder,
        matching: find.byType(PressFeedbackLayer),
      );
      bool active() => tester.widget<PressFeedbackLayer>(layerFinder).active;

      final shortTap = await tester.startGesture(tester.getCenter(rowFinder));
      await tester.pump(const Duration(milliseconds: 120));
      expect(active(), isFalse);
      await shortTap.up();
      await tester.pumpAndSettle();
      expect(active(), isFalse);
      expect(taps, 1);

      final gesture = await tester.startGesture(tester.getCenter(rowFinder));
      await tester.pump(const Duration(milliseconds: 120));
      expect(active(), isFalse);
      await tester.pump(const Duration(milliseconds: 500));
      expect(active(), isTrue);
      expect(taps, 1);
      expect(find.byType(PopupMenuItem<String>), findsNothing);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(active(), isFalse);
      expect(taps, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'shelf tile forwards one long press into multi-select without opening the book',
    (tester) async {
      var taps = 0;
      var longs = 0;
      const tileKey = ValueKey('shelf-press-tile');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 140,
                height: 220,
                child: BookshelfTile(
                  key: tileKey,
                  title: '书签',
                  cover: const ColoredBox(color: Color(0xff235b4a)),
                  onTap: () => taps++,
                  onLongPress: () => longs++,
                ),
              ),
            ),
          ),
        ),
      );

      final tile = find.byKey(tileKey);
      final feedback = find.descendant(
        of: tile,
        matching: find.byType(PressFeedbackLayer),
      );
      final gesture = await tester.startGesture(tester.getCenter(tile));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(longs, 1);
      expect(taps, 0);
      expect(tester.widget<PressFeedbackLayer>(feedback).active, isTrue);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.widget<PressFeedbackLayer>(feedback).active, isFalse);
      expect(taps, 0);

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(taps, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('a route covering the card clears the pressed layer', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: Scaffold(
          body: Center(
            child: PressableSurface(
              onTap: () {},
              borderRadius: BorderRadius.circular(12),
              child: const SizedBox(width: 160, height: 64),
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PressableSurface)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final layer = find.byType(PressFeedbackLayer, skipOffstage: false);
    expect(tester.widget<PressFeedbackLayer>(layer).active, isFalse);
    await tester.pump(const Duration(milliseconds: 480));
    expect(tester.widget<PressFeedbackLayer>(layer).active, isTrue);

    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('covered')),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<PressFeedbackLayer>(layer).active, isFalse);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<PressFeedbackLayer>(layer).active, isFalse);
  });
}
