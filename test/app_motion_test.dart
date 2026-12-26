import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/services/reader_page_controller.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/page_slide_fade.dart';
import 'package:wild/widgets/novel_cover_card.dart';
import 'package:wild/widgets/book_card_ink.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/widgets/home_tab_transition.dart';
import 'package:wild/widgets/material_control_motion.dart';
import 'package:wild/widgets/press_feedback.dart';

void main() {
  testWidgets(
    'iOS book card keeps its long press action without lifting or scaling',
    (tester) async {
      var held = 0;
      var tapped = 0;
      const cover = ValueKey('pressable-cover');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: Scaffold(
            body: Center(
              child: BookCardInk(
                borderRadius: BorderRadius.circular(16),
                onTap: () => tapped++,
                onLongPress: () => held++,
                child: const SizedBox(key: cover, width: 130, height: 180),
              ),
            ),
          ),
        ),
      );
      final finder = find.byKey(cover);
      final center = tester.getCenter(finder);
      final gesture = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 550));
      expect(tester.getRect(finder).width, 130);
      final feedback = tester.widget<PressFeedbackLayer>(
        find.descendant(
          of: find.byType(BookCardInk),
          matching: find.byType(PressFeedbackLayer),
        ),
      );
      expect(feedback.active, isTrue);
      expect(feedback.origin, isNotNull);
      expect(held, 1);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tapped, 0);
      expect(tester.getRect(finder).width, 130);
      expect(
        tester
            .widget<PressFeedbackLayer>(
              find.descendant(
                of: find.byType(BookCardInk),
                matching: find.byType(PressFeedbackLayer),
              ),
            )
            .active,
        isFalse,
      );
    },
  );

  testWidgets(
    'tab fade keeps both surfaces and continues an interrupted return',
    (tester) async {
      final index = ValueNotifier(0);
      addTearDown(index.dispose);
      const first = ValueKey('first-tab');
      const second = ValueKey('second-tab');
      Widget body() => ValueListenableBuilder<int>(
        valueListenable: index,
        builder:
            (_, tab, _) => HomeTabTransition(
              index: tab,
              children: const [
                SizedBox.expand(key: first),
                SizedBox.expand(key: second),
              ],
            ),
      );
      await tester.pumpWidget(MaterialApp(home: body()));
      final firstFinder = find.byKey(first);
      final secondFinder = find.byKey(second);
      final original = tester.element(firstFinder);
      Animation<double> opacity(Finder child) =>
          tester
              .widget<FadeTransition>(
                find
                    .ancestor(of: child, matching: find.byType(FadeTransition))
                    .first,
              )
              .opacity;

      index.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(firstFinder, findsOneWidget);
      expect(opacity(firstFinder).value, 1);
      final forward = opacity(secondFinder).value;
      expect(forward, inExclusiveRange(0, 1));
      expect(
        tester
            .widget<IgnorePointer>(
              find
                  .ancestor(
                    of: firstFinder,
                    matching: find.byType(IgnorePointer),
                  )
                  .first,
            )
            .ignoring,
        isTrue,
      );

      index.value = 0;
      await tester.pump();
      expect(opacity(firstFinder).value, closeTo(1 - forward, .001));
      await tester.pumpAndSettle();
      expect(tester.element(firstFinder), same(original));
      expect(secondFinder, findsNothing);
    },
  );

  testWidgets(
    'book route flies only the matching decoded cover on push and return',
    (tester) async {
      final platform = defaultTargetPlatform;
      final apple = platform == TargetPlatform.iOS;
      final navigator = GlobalKey<NavigatorState>();
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(Colors.blue, ui.BlendMode.src);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(12, 18);
      picture.dispose();
      final tag = Object();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [if (apple) BookCoverHeroController()],
          theme: ThemeData(platform: platform),
          builder:
              apple
                  ? (_, child) => HeroControllerScope.none(child: child!)
                  : null,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomLeft,
              child: Hero(
                tag: tag,
                transitionOnUserGestures: true,
                child: const SizedBox(width: 90, height: 130),
              ),
            ),
          ),
        ),
      );
      final flight = BookCoverFlight(tag, image);
      navigator.currentState!.push(
        BookCoverRoute<void>(
          settings: const RouteSettings(name: '/novel/info'),
          flight: flight,
          builder:
              (_) => Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: flight.wrap(const SizedBox(width: 120, height: 180)),
                ),
              ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 85));
      expect(find.byType(RawImage), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(RawImage), findsNothing);

      if (apple) {
        final swipe = await tester.startGesture(const Offset(3, 250));
        await swipe.moveBy(const Offset(36, 0));
        await tester.pump();
        await swipe.moveBy(const Offset(110, 0));
        await tester.pump();
        expect(find.byType(RawImage), findsOneWidget);
        await swipe.cancel();
        await tester.pumpAndSettle();
        expect(navigator.currentState!.canPop(), isTrue);
        expect(find.byType(RawImage), findsNothing);
      }

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      expect(find.byType(RawImage), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(RawImage), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'Android reader motion keeps the tap target and does not delay actions',
    (tester) async {
      var actions = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: SizedBox.square(
                dimension: 48,
                child: MaterialReaderMotionButton(
                  motion: MaterialReaderMotion.settings,
                  label: '阅读设置',
                  onPressed: () => actions++,
                ),
              ),
            ),
          ),
        ),
      );
      final button = find.byTooltip('阅读设置');
      final bounds = tester.getRect(button);
      final buttonWidget = find.byType(FilledButton);
      final gesture = await tester.startGesture(bounds.center);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.getRect(button), bounds);
      final pressedShape = tester
          .widget<FilledButton>(buttonWidget)
          .style!
          .shape!
          .resolve({});
      expect(
        ((pressedShape as RoundedRectangleBorder).borderRadius as BorderRadius)
            .topLeft
            .x,
        inInclusiveRange(12, 18),
      );
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(actions, 0);
      final restingShape = tester
          .widget<FilledButton>(buttonWidget)
          .style!
          .shape!
          .resolve({});
      expect(
        (restingShape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(24),
      );
      await tester.tap(button);
      expect(actions, 1);
      await tester.pump(const Duration(milliseconds: 25));
      await tester.tap(button);
      expect(actions, 2);
      await tester.pumpAndSettle();
      expect(tester.getRect(button), bounds);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'book cover press is visible in place and cancel does not open it',
    (tester) async {
      var opens = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: Scaffold(
            body: Center(
              child: BookCardInk(
                borderRadius: BorderRadius.circular(16),
                onTap: () => opens++,
                child: const SizedBox(
                  width: 120,
                  height: 180,
                  child: ColoredBox(color: Colors.black),
                ),
              ),
            ),
          ),
        ),
      );
      final card = find.byType(BookCardInk);
      final rect = tester.getRect(card);
      final overlay = find.descendant(
        of: card,
        matching: find.byType(PressFeedbackLayer),
      );
      bool pressed() => tester.widget<PressFeedbackLayer>(overlay).active;
      final gesture = await tester.startGesture(rect.center);
      await tester.pump(const Duration(milliseconds: 110));
      expect(pressed(), isFalse);
      await tester.pump(const Duration(milliseconds: 450));
      expect(pressed(), isTrue);
      expect(tester.getRect(card), rect);
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(pressed(), isFalse);
      expect(opens, 0);
      await tester.tap(card);
      expect(opens, 1);
    },
  );

  testWidgets(
    'reader motion button leaves pressed shape when disabled mid-press',
    (tester) async {
      final enabled = ValueNotifier(true);
      addTearDown(enabled.dispose);
      var actions = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: ValueListenableBuilder<bool>(
                valueListenable: enabled,
                builder:
                    (context, active, _) => SizedBox.square(
                      dimension: 48,
                      child: MaterialReaderMotionButton(
                        motion: MaterialReaderMotion.settings,
                        label: '阅读设置',
                        onPressed: active ? () => actions++ : null,
                      ),
                    ),
              ),
            ),
          ),
        ),
      );
      final button = find.byTooltip('阅读设置');
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 120));
      BorderRadius radius() {
        final shape = tester
            .widget<FilledButton>(find.byType(FilledButton))
            .style!
            .shape!
            .resolve({});
        return (shape as RoundedRectangleBorder).borderRadius as BorderRadius;
      }

      expect(radius().topLeft.x, inInclusiveRange(12, 18));
      enabled.value = false;
      await tester.pump();
      expect(radius(), BorderRadius.circular(24));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(radius(), BorderRadius.circular(24));
      expect(actions, 0);
    },
  );

  testWidgets(
    'explicit mobile route fades and slides briefly under a zoom host theme',
    (tester) async {
      var exitFinished = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            platform: TargetPlatform.android,
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {TargetPlatform.android: ZoomPageTransitionsBuilder()},
            ),
          ),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: FilledButton(
                    onPressed: () async {
                      await pushAndWaitForPageExit(
                        context,
                        HorizontalCoverPageRoute<void>(
                          builder: (_) => const Scaffold(body: Text('目标页')),
                        ),
                      );
                      exitFinished = true;
                    },
                    child: const Text('打开'),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump();
      final destination =
          find
              .ancestor(of: find.text('目标页'), matching: find.byType(Scaffold))
              .first;
      final motion =
          find
              .ancestor(
                of: find.text('目标页'),
                matching: find.byType(PageSlideFadeTransition),
              )
              .first;
      final fade =
          find
              .descendant(of: motion, matching: find.byType(FadeTransition))
              .first;
      final offset = tester.getSize(find.byType(Navigator)).width / 16;
      expect(tester.getTopLeft(destination).dx, closeTo(offset, .1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<FadeTransition>(fade).opacity.value, 0);
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        tester.widget<FadeTransition>(fade).opacity.value,
        inExclusiveRange(0, 1),
      );
      expect(tester.getTopLeft(destination).dx, inExclusiveRange(0, offset));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(destination).dx, 0);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<FadeTransition>(fade).opacity.value,
        inExclusiveRange(0, 1),
      );
      expect(exitFinished, isFalse);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.widget<FadeTransition>(fade).opacity.value, 0);
      expect(exitFinished, isFalse);
      await tester.pumpAndSettle();
      expect(find.text('目标页'), findsNothing);
      expect(exitFinished, isTrue);
    },
  );

  testWidgets(
    'iOS page uses 600ms fade-through and handles rapid push/pop',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      late HorizontalCoverPageRoute<void> route;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: FilledButton(
                    onPressed: () {
                      route = HorizontalCoverPageRoute<void>(
                        builder: (_) => const Scaffold(body: Text('详情页')),
                      );
                      navigator.currentState!.push(route);
                    },
                    child: const Text('进入'),
                  ),
                ),
          ),
        ),
      );

      await tester.tap(find.text('进入'));
      await tester.pumpAndSettle();
      expect(route.animation!.value, 1);

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(route.reverseTransitionDuration, pageSlideFadeDuration);
      expect(route.animation!.value, closeTo(5 / 6, .02));
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('详情页'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('详情页'), findsNothing);

      // Rapid push then mid-flight pop smoothly reverses from current progress.
      await tester.tap(find.text('进入'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final midPush = route.animation!.value;
      expect(midPush, inExclusiveRange(0, 1));
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(route.animation!.value, inExclusiveRange(0.0, midPush));
      await tester.pumpAndSettle();
      expect(find.text('详情页'), findsNothing);
      expect(tester.takeException(), isNull);

      expect(
        horizontalPageTransitionsTheme
            .builders[TargetPlatform.android]!
            .reverseTransitionDuration,
        pageSlideFadeDuration,
      );
      expect(
        horizontalPageTransitionsTheme
            .builders[TargetPlatform.windows]!
            .reverseTransitionDuration,
        const Duration(milliseconds: 300),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Android full-screen route skips motion when reduced motion is on',
    (tester) async {
      late HorizontalCoverPageRoute<void> route;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(disableAnimations: true),
              child: child!,
            );
          },
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: FilledButton(
                    onPressed: () {
                      route = HorizontalCoverPageRoute<void>(
                        builder: (_) => const Scaffold(body: Text('目标页')),
                      );
                      Navigator.of(context).push(route);
                    },
                    child: const Text('打开'),
                  ),
                ),
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump();

      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
      final slide = find.ancestor(
        of: find.text('目标页'),
        matching: find.byType(SlideTransition),
      );
      expect(slide, findsNothing);
    },
  );

  testWidgets('book detail keeps its route arguments with short slide and fade', (
    tester,
  ) async {
    const book = NovelCover(aid: 'lns:1', title: '书籍', img: '', detailUrl: '');
    Object? arguments;
    await tester.pumpWidget(
      MaterialApp(
        theme: materialYouTheme(Brightness.light),
        routes: {
          '/novel/info': (context) {
            arguments = ModalRoute.of(context)!.settings.arguments;
            return const Scaffold(body: Text('详情'));
          },
        },
        home: const Scaffold(
          body: SizedBox(
            width: 160,
            height: 240,
            child: NovelCoverCard(novel: book),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final card = find.byType(NovelCoverCard);
    expect(
      find.descendant(of: card, matching: find.byType(AnimatedOpacity)),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.byType(AnimatedScale)),
      findsNothing,
    );
    final homePosition = tester.getTopLeft(card);
    await tester.tap(card);
    await tester.pump();
    // The route may not have built its first frame until the next scheduler tick.
    await tester.pump();
    final destination =
        find
            .ancestor(of: find.text('详情'), matching: find.byType(Scaffold))
            .first;
    final offset = tester.getSize(find.byType(Navigator)).width / 16;
    expect(tester.getTopLeft(destination).dx, closeTo(offset, .1));
    expect(tester.getTopLeft(card), homePosition);
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.byType(RawImage), findsNothing);
    expect(tester.getTopLeft(destination).dx, inExclusiveRange(0, offset));
    expect(tester.getTopLeft(card).dx, closeTo(homePosition.dx - offset, .1));
    await tester.pumpAndSettle();
    expect(arguments, 'lns:1');
    expect(find.text('详情'), findsOneWidget);
    expect(tester.getTopLeft(destination).dx, 0);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getTopLeft(destination).dx, inExclusiveRange(0, offset));
    expect(tester.getTopLeft(card).dx, closeTo(homePosition.dx - offset, .1));
    await tester.pumpAndSettle();
    expect(find.text('详情'), findsNothing);
    expect(find.byType(NovelCoverCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('direct MaterialPageRoute uses the shared mobile fade-through', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: materialYouTheme(Brightness.dark),
        home: Builder(
          builder:
              (context) => Scaffold(
                body: FilledButton(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const Scaffold(body: Text('设置页')),
                        ),
                      ),
                  child: const Text('设置'),
                ),
              ),
        ),
      ),
    );
    await tester.tap(find.text('设置'));
    await tester.pump();
    await tester.pump();
    final destination =
        find
            .ancestor(of: find.text('设置页'), matching: find.byType(Scaffold))
            .first;
    expect(
      tester.getTopLeft(destination).dx,
      closeTo(tester.getSize(find.byType(Navigator)).width / 16, .1),
    );
    expect(find.byType(PageSlideFadeTransition), findsNWidgets(2));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(destination).dx, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'landscape tablet transition stays within one sixteenth of its width',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1358);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.dark),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: FilledButton(
                    onPressed:
                        () => Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const Scaffold(body: Text('平板详情')),
                          ),
                        ),
                    child: const Text('打开'),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump();
      final destination = find.ancestor(
        of: find.text('平板详情'),
        matching: find.byType(Scaffold),
      );
      expect(tester.getTopLeft(destination).dx, closeTo(120, 0.1));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.getTopLeft(destination).dx, inInclusiveRange(0, 120));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(destination).dx, closeTo(0, 0.1));
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.getTopLeft(destination).dx, inInclusiveRange(0, 120));
      await tester.pumpAndSettle();
      expect(find.text('打开'), findsOneWidget);
    },
  );

  testWidgets('tap and volume page turns jump directly', (tester) async {
    final controller = ReaderPageController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PageView(
          controller: controller,
          children: const [Text('one'), Text('two'), Text('three')],
        ),
      ),
    );

    await controller.turn(1);
    await tester.pump();
    expect(controller.page, 1);
    expect(find.text('two'), findsOneWidget);

    await controller.turn(1);
    await tester.pump();
    expect(controller.page, 2);

    await controller.turn(-1);
    await tester.pump();
    expect(controller.page, 1);
    expect(tester.takeException(), isNull);
  });
}
