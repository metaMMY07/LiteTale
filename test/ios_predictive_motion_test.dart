import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/page_slide_fade.dart';

void main() {
  testWidgets(
    'iOS edge return seeks the short fade-through and cancels without remounting',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final navigator = GlobalKey<NavigatorState>();
      const pageKey = ValueKey('reading-page');
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          navigatorKey: navigator,
          home: const Scaffold(body: Text('上一页')),
        ),
      );
      final route = HorizontalCoverPageRoute<void>(
        cachePageDuringTransition: true,
        builder:
            (_) => const Scaffold(
              key: pageKey,
              backgroundColor: Color(0xff403b30),
              body: Text('阅读页'),
            ),
      );
      navigator.currentState!.push(route);
      await tester.pumpAndSettle();
      final page = find.byKey(pageKey);
      final retained = tester.element(page);
      FadeTransition outerFade(Finder leaf) => tester.widget<FadeTransition>(
        find
            .descendant(
              of:
                  find
                      .ancestor(
                        of: leaf,
                        matching: find.byType(PageSlideFadeTransition),
                      )
                      .first,
              matching: find.byType(FadeTransition),
            )
            .first,
      );

      final drag = await tester.startGesture(const Offset(2, 400));
      await drag.moveBy(const Offset(110, 0));
      await tester.pump();
      expect(route.popGestureInProgress, isTrue);
      expect(tester.getRect(page).left, inExclusiveRange(0, 390 / 16));
      expect(outerFade(page).opacity.value, inExclusiveRange(0, 1));
      expect(tester.element(page), same(retained));

      // Hold before release so the SDK chooses cancellation by distance.
      await tester.pump(const Duration(seconds: 1));
      await drag.up();
      await tester.pumpAndSettle();
      expect(route.animation!.value, 1);
      expect(outerFade(page).opacity.value, 1);
      expect(tester.getRect(page).left, 0);
      expect(tester.element(page), same(retained));

      final finish = await tester.startGesture(const Offset(2, 400));
      await finish.moveBy(const Offset(280, 0));
      await tester.pump();
      expect(outerFade(page).opacity.value, 0);
      expect(outerFade(find.text('上一页')).opacity.value, 1);
      await tester.pump(const Duration(seconds: 1));
      await finish.up();
      await tester.pumpAndSettle();
      expect(find.byKey(pageKey), findsNothing);
      expect(find.text('上一页'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'the moving page clips background paint out of both left corners',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final progress = AnimationController(
        vsync: tester,
        value: .9,
        duration: pageSlideFadeDuration,
      );
      addTearDown(progress.dispose);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(scaffoldBackgroundColor: Colors.green),
          home: RepaintBoundary(
            key: boundary,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xff0000ff)),
                PageSlideFadeTransition(
                  animation: progress,
                  secondaryAnimation: kAlwaysDismissedAnimation,
                  interactiveBack: true,
                  slidingBorderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(64),
                  ),
                  child: const ColoredBox(color: Color(0xffff0000)),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final bytes = await tester.runAsync(() async {
        final image = await (boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 1);
        try {
          return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        } finally {
          image.dispose();
        }
      });
      List<int> pixel(int x, int y) => List.generate(
        4,
        (channel) => bytes!.getUint8((y * 320 + x) * 4 + channel),
      );
      expect(pixel(8, 8), [0, 0, 255, 255]);
      expect(pixel(8, 632), [0, 0, 255, 255]);
      expect(pixel(160, 320)[0], greaterThan(0));
      expect(pixel(160, 320)[1], 0);
    },
  );
}
