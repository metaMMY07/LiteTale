import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/widgets/app_motion.dart';
import 'package:wild/widgets/damped_slider.dart';
import 'package:wild/widgets/reader_content_reveal.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_cover_view.dart';
import 'package:wild/widgets/reader_raster_readiness.dart';

void main() {
  testWidgets(
    'reader menu opens gradually with less than half a pixel of recoil',
    (tester) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ValueListenableBuilder<bool>(
                valueListenable: visible,
                builder:
                    (context, show, _) => ReaderMenuMotion(
                      visible: show,
                      fromBottom: true,
                      child: const SizedBox(
                        key: ValueKey('slow-reader-menu'),
                        width: 180,
                        height: 120,
                      ),
                    ),
              ),
            ),
          ),
        ),
      );
      final menu = find.byKey(const ValueKey('slow-reader-menu'));
      final rest = tester.getTopLeft(menu).dy;
      final height = tester.getSize(menu).height;
      final original = tester.element(menu);
      visible.value = false;
      await tester.pump();
      await tester.pumpAndSettle();
      visible.value = true;
      await tester.pump();
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final remainingTravel = (tester.getTopLeft(menu).dy - rest) / height;
      expect(remainingTravel, inInclusiveRange(.35, .75));
      var minimumTop = tester.getTopLeft(menu).dy;
      for (var frame = 0; frame < 60; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        final top = tester.getTopLeft(menu).dy;
        if (top < minimumTop) minimumTop = top;
      }
      await tester.pumpAndSettle();
      expect(minimumTop, greaterThanOrEqualTo(rest - .5));
      expect(tester.getTopLeft(menu).dy, closeTo(rest, .001));
      expect(tester.element(menu), same(original));
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'page areas are equal, labels follow boundaries, and release stays continuous',
    (tester) async {
      final index = ValueNotifier(0);
      addTearDown(index.dispose);
      final commits = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: index,
              builder:
                  (context, current, _) => ReaderPageScrubber(
                    index: current,
                    count: 4,
                    revision: 'four-pages',
                    onSeek: (page) {
                      commits.add(page);
                      index.value = page;
                    },
                  ),
            ),
          ),
        ),
      );
      AppSlider slider() => tester.widget<AppSlider>(find.byType(AppSlider));
      expect(slider().max, 4);
      expect(slider().divisions, isNull);
      slider().onChangeStart!(0);
      slider().onChanged!(.99);
      await tester.pump();
      expect(find.text('本章 1/4'), findsOneWidget);
      slider().onChanged!(1.01);
      await tester.pump();
      expect(find.text('本章 2/4'), findsOneWidget);
      slider().onChangeEnd!(1.37);
      expect(commits, [1]);
      await tester.pumpAndSettle();
      expect(slider().value, 1.37);
      slider().onChangeStart!(1.37);
      slider().onChanged!(4);
      await tester.pump();
      expect(find.text('本章 4/4'), findsOneWidget);
      slider().onChangeEnd!(4);
      await tester.pumpAndSettle();
      expect(commits, [1, 3]);
      expect(slider().value, 4);
      index.value = 2;
      await tester.pumpAndSettle();
      expect(find.text('本章 3/4'), findsOneWidget);
      expect(slider().value, 2.5);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'failed seek restores actual page, and spread acknowledgement retains its fraction',
    (tester) async {
      Widget app(Future<void> Function(int) seek, {int spread = 1}) =>
          MaterialApp(
            home: Scaffold(
              body: ReaderPageScrubber(
                index: 0,
                count: 8,
                revision: 'pages',
                pagesPerView: spread,
                onSeek: seek,
              ),
            ),
          );
      await tester.pumpWidget(app((_) async => throw StateError('failed')));
      AppSlider slider() => tester.widget<AppSlider>(find.byType(AppSlider));
      slider().onChangeStart!(0);
      slider().onChanged!(3.5);
      slider().onChangeEnd!(3.5);
      await tester.pumpAndSettle();
      expect(slider().value, 0);
      expect(find.text('本章 1/8'), findsOneWidget);
      await tester.pumpWidget(app((_) async {}, spread: 2));
      slider().onChangeStart!(0);
      slider().onChangeEnd!(1.7);
      await tester.pumpAndSettle();
      expect(slider().value, 1.7);
      expect(find.text('本章 2/8'), findsOneWidget);
    },
  );

  testWidgets('spring reversal carries position and velocity, then settles', (
    tester,
  ) async {
    final value = ValueNotifier(0.0);
    addTearDown(value.dispose);
    var current = 0.0;
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<double>(
          valueListenable: value,
          builder:
              (context, target, _) => AppSpringBuilder(
                value: target,
                builder: (context, progress, _) {
                  current = progress;
                  return const SizedBox();
                },
              ),
        ),
      ),
    );
    value.value = 1;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final interrupted = current;
    expect(interrupted, inExclusiveRange(0, 1));
    value.value = 0;
    await tester.pump();
    expect(current, closeTo(interrupted, .00001));
    await tester.pump(const Duration(milliseconds: 5));
    expect(current, greaterThan(interrupted));
    await tester.pumpAndSettle();
    expect(current, 0);
  });

  testWidgets('enabling reduced motion settles a running spring immediately', (
    tester,
  ) async {
    final state = ValueNotifier((value: 0.0, reduce: false));
    addTearDown(state.dispose);
    var current = 0.0;
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder(
          valueListenable: state,
          builder:
              (context, state, _) => MediaQuery(
                data: MediaQueryData(disableAnimations: state.reduce),
                child: AppSpringBuilder(
                  value: state.value,
                  builder: (context, value, _) {
                    current = value;
                    return const SizedBox();
                  },
                ),
              ),
        ),
      ),
    );
    state.value = (value: 1, reduce: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(current, inExclusiveRange(0, 1));
    state.value = (value: 1, reduce: true);
    await tester.pump();
    expect(current, 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
    'reader bars reverse without remounting live controls',
    (tester) async {
      final visible = ValueNotifier(false);
      addTearDown(visible.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: visible,
              builder:
                  (context, show, _) => ReaderMenuMotion(
                    visible: show,
                    fromBottom: true,
                    child: const SizedBox(
                      key: ValueKey('live-control'),
                      width: 180,
                      height: 48,
                    ),
                  ),
            ),
          ),
        ),
      );
      visible.value = true;
      await tester.pump();
      final control = find.byKey(const ValueKey('live-control'));
      final element = tester.element(control);
      await tester.pump(const Duration(milliseconds: 75));
      final before = tester.getTopLeft(control);
      visible.value = false;
      await tester.pump();
      expect(tester.getTopLeft(control), before);
      await tester.pump(const Duration(milliseconds: 20));
      visible.value = true;
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.element(control), same(element));
      visible.value = false;
      await tester.pump();
      await tester.pumpAndSettle();
      expect(control, findsNothing);
      expect(
        find.byKey(const ValueKey('live-control'), skipOffstage: false),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets('slider commits immediately once and rejects a stale drag end', (
    tester,
  ) async {
    final revision = ValueNotifier(0);
    addTearDown(revision.dispose);
    final commits = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: revision,
            builder:
                (context, revision, _) => DampedSlider(
                  value: .5,
                  min: 0,
                  max: 1,
                  interactionRevision: revision,
                  onChanged: (_) {},
                  onChangeEnd: commits.add,
                ),
          ),
        ),
      ),
    );
    var slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChangeStart!(.5);
    slider.onChanged!(.7);
    slider.onChangeEnd!(.7);
    slider.onChangeEnd!(.7);
    expect(commits, [.7]);
    await tester.pump();
    slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChangeStart!(.5);
    revision.value++;
    await tester.pump();
    slider.onChangeEnd!(.2);
    expect(commits, [.7]);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'paper fade waits for visible page resources and does not replay on seek',
    (tester) async {
      final ready = ValueNotifier(false);
      final index = ValueNotifier(0);
      addTearDown(ready.dispose);
      addTearDown(index.dispose);
      final controller = ReaderCoverController();
      addTearDown(controller.dispose);
      var reports = 0;
      final resource = Object();
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderContentRevealScope(
            child: Builder(
              builder:
                  (context) => ReaderContentFade(
                    child: ValueListenableBuilder(
                      valueListenable: index,
                      builder:
                          (context, index, _) => ReaderCoverView(
                            controller: controller,
                            index: index,
                            pageCount: 2,
                            onPageChanged: (_) {},
                            paperDecoration: const BoxDecoration(
                              color: Colors.white,
                            ),
                            onReady: () {
                              reports++;
                              ReaderContentRevealScope.ready(context);
                            },
                            pageBuilder:
                                (context, index) => ValueListenableBuilder(
                                  valueListenable: ready,
                                  builder: (context, ready, _) {
                                    final readiness =
                                        ReaderRasterScope.maybeOf(context)!;
                                    if (ready) {
                                      readiness.complete(resource);
                                    } else {
                                      readiness.waitFor(resource);
                                    }
                                    return Text('正文 $index');
                                  },
                                ),
                          ),
                    ),
                  ),
            ),
          ),
        ),
      );
      final fade =
          find
              .descendant(
                of: find.byType(ReaderContentFade),
                matching: find.byType(FadeTransition),
              )
              .first;
      double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
      await tester.pump(const Duration(milliseconds: 500));
      expect(reports, 0);
      expect(opacity(), lessThan(.01));
      ready.value = true;
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacity(), inExclusiveRange(.01, 1));
      await tester.pumpAndSettle();
      expect(opacity(), 1);
      expect(reports, 1);
      index.value = 1;
      await tester.pump();
      expect(opacity(), 1);
      expect(reports, 1);
    },
  );
}
