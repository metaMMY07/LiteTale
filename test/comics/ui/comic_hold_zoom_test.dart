import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/widgets/comics/comic_reader_view.dart';

Future<Uint8List> _createTallPngBytes({int width = 20, int height = 35}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF336699),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  for (final mode in ComicReaderMode.values) {
    testWidgets('hold and double-tap share the zoom effect in ${mode.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final chapter = ComicChapter(
        site: ComicSite.copy,
        comicId: 'book',
        id: 'chapter',
        groupId: 'default',
        index: 0,
        name: '第一话',
        size: 3,
      );
      final pages = List.generate(
        3,
        (index) => ComicImage(
          site: ComicSite.copy,
          comicId: chapter.comicId,
          chapterId: chapter.id,
          index: index,
          url: 'https://cdn/$index.png',
        ),
      );
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      final states = {
        for (final page in pages)
          page.index: ComicPageImageState(
            data: ComicImageBytes(
              page: page,
              bytes: bytes,
              mimeType: 'image/png',
            ),
          ),
      };
      final content = ComicChapterContent(chapter: chapter, pages: pages);
      final broker = SourceVerificationBroker();
      var pageIndex = 0;
      var menuToggles = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder:
                  (context, setState) => ComicReaderView(
                    content: content,
                    pageStates: states,
                    currentPage: pageIndex,
                    mode: mode,
                    broker: broker,
                    onPageChanged: (index) => setState(() => pageIndex = index),
                    onRetryPage: (_) async {},
                    onToggleMenu: () => menuToggles++,
                    onPreviousChapter: () {},
                    onNextChapter: () {},
                  ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          MemoryImage(bytes),
          tester.element(find.byType(ComicReaderView)),
        ),
      );
      await tester.pumpAndSettle();

      final viewer = find.byType(InteractiveViewer).hitTestable();
      final controller =
          tester.widget<InteractiveViewer>(viewer).transformationController!;
      Matrix4 transform() => controller.value;
      double scale() => transform().getMaxScaleOnAxis();
      final origin = tester.getTopLeft(viewer);
      final touch = origin + const Offset(180, 250);
      Future<void> doubleTap() async {
        await tester.tapAt(touch);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tapAt(touch);
        await tester.pump();
      }

      final gesture = await tester.startGesture(touch);
      await tester.pump(kLongPressTimeout);
      expect(scale(), 1);
      await tester.pump(const Duration(milliseconds: 80));
      final holdScale = scale();
      expect(holdScale, inExclusiveRange(1, 2));
      expect(
        transform().getTranslation().x,
        closeTo(-180 * (scale() - 1), 0.001),
      );
      expect(
        transform().getTranslation().y,
        closeTo(-250 * (scale() - 1), 0.001),
      );
      await tester.pumpAndSettle();
      expect(scale(), 2);
      expect(transform().getTranslation().x, -180);
      expect(transform().getTranslation().y, -250);

      await gesture.moveBy(const Offset(80, -60));
      await tester.pump();
      expect(transform().getTranslation().x, -100);
      expect(transform().getTranslation().y, -310);
      expect(pageIndex, 0);
      expect(menuToggles, 0);

      await gesture.moveBy(const Offset(800, -900));
      await tester.pump();
      expect(transform().getTranslation().x, 0);
      expect(transform().getTranslation().y, -700);
      await gesture.moveBy(const Offset(-25, 30));
      await tester.pump();
      expect(transform().getTranslation().x, -25);
      expect(transform().getTranslation().y, -670);

      await gesture.up();
      await tester.pump();
      expect(scale(), 2);
      await tester.pump(const Duration(milliseconds: 80));
      expect(scale(), inExclusiveRange(1, 2));
      expect(
        transform().getTranslation().y,
        closeTo(-670 * (scale() - 1), 0.001),
      );
      await tester.pumpAndSettle();
      expect(transform().isIdentity(), isTrue);
      expect(tester.getTopLeft(viewer), origin);
      expect(pageIndex, 0);
      expect(menuToggles, 0);

      final cancelled = await tester.startGesture(touch);
      await tester.pump(kLongPressTimeout);
      await tester.pump(const Duration(milliseconds: 50));
      final interruptedScale = scale();
      expect(interruptedScale, inExclusiveRange(1, 2));
      await cancelled.cancel();
      await tester.pump();
      expect(scale(), interruptedScale);
      await tester.pumpAndSettle();
      expect(transform().isIdentity(), isTrue);
      expect(menuToggles, 0);

      await doubleTap();
      expect(scale(), 1);
      await tester.pump(const Duration(milliseconds: 80));
      expect(scale(), closeTo(holdScale, 0.001));
      await tester.pumpAndSettle();
      expect(scale(), 2);
      expect(transform().getTranslation().x, -180);
      expect(transform().getTranslation().y, -250);

      final pan = await tester.startGesture(touch);
      await pan.moveBy(const Offset(30, -30));
      await pan.moveBy(const Offset(60, -60));
      await tester.pump(const Duration(milliseconds: 200));
      await pan.up();
      await tester.pumpAndSettle();
      expect(transform().getTranslation().x, greaterThan(-180));
      expect(transform().getTranslation().y, lessThan(-250));
      expect(pageIndex, 0);

      final zoomedTransform = transform().clone();
      await doubleTap();
      expect(transform(), zoomedTransform);
      await tester.pump(const Duration(milliseconds: 80));
      expect(scale(), inExclusiveRange(1, 2));
      await tester.pumpAndSettle();
      expect(transform().isIdentity(), isTrue);
      expect(menuToggles, 0);

      await doubleTap();
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(touch);
      await tester.pump(const Duration(milliseconds: 60));
      final reversingScale = scale();
      expect(reversingScale, inExclusiveRange(1, 2));
      await tester.tapAt(touch);
      await tester.pump();
      expect(scale(), reversingScale);
      await tester.pump(const Duration(milliseconds: 80));
      expect(scale(), inExclusiveRange(1, reversingScale));
      await tester.pumpAndSettle();
      expect(transform().isIdentity(), isTrue);

      final left = await tester.startGesture(touch - const Offset(40, 40));
      final right = await tester.startGesture(touch + const Offset(40, 40));
      for (var step = 0; step < 4; step++) {
        await left.moveBy(const Offset(-8, -8));
        await right.moveBy(const Offset(8, 8));
      }
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      expect(scale(), greaterThan(1));
      expect(pageIndex, 0);
      await doubleTap();
      await tester.pumpAndSettle();
      expect(transform().isIdentity(), isTrue);
      expect(menuToggles, 0);

      await tester.tapAt(touch);
      await tester.pump(const Duration(milliseconds: 450));
      expect(menuToggles, 1);
      if (mode == ComicReaderMode.verticalStrip) {
        await tester.drag(viewer, const Offset(0, -530));
      } else {
        final x = mode == ComicReaderMode.singlePageRtl ? 65.0 : 335.0;
        await tester.tapAt(origin + Offset(x, 250));
        await tester.pump(const Duration(milliseconds: 450));
      }
      await tester.pumpAndSettle();
      expect(pageIndex, greaterThan(0));
    });
  }

  for (final mode in [
    ComicReaderMode.singlePageLtr,
    ComicReaderMode.singlePageRtl,
  ]) {
    testWidgets(
      'programmatic jumpToPage clears zoomed state so swipe and edge tap stay unlocked in ${mode.name}',
      (tester) async {
        tester.view.physicalSize = const Size(400, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final chapter = ComicChapter(
          site: ComicSite.copy,
          comicId: 'book',
          id: 'chapter',
          groupId: 'default',
          index: 0,
          name: '第一话',
          size: 4,
        );
        final pages = List.generate(
          4,
          (index) => ComicImage(
            site: ComicSite.copy,
            comicId: chapter.comicId,
            chapterId: chapter.id,
            index: index,
            url: 'https://cdn/$index.png',
          ),
        );
        final bytes = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        );
        final states = {
          for (final page in pages)
            page.index: ComicPageImageState(
              data: ComicImageBytes(
                page: page,
                bytes: bytes,
                mimeType: 'image/png',
              ),
            ),
        };
        final content = ComicChapterContent(chapter: chapter, pages: pages);
        final broker = SourceVerificationBroker();
        final viewKey = GlobalKey<ComicReaderViewState>();
        var pageIndex = 0;
        var menuToggles = 0;
        late StateSetter hostSetState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  hostSetState = setState;
                  return ComicReaderView(
                    key: viewKey,
                    content: content,
                    pageStates: states,
                    currentPage: pageIndex,
                    mode: mode,
                    broker: broker,
                    onPageChanged: (index) => setState(() => pageIndex = index),
                    onRetryPage: (_) async {},
                    onToggleMenu: () => menuToggles++,
                    onPreviousChapter: () {},
                    onNextChapter: () {},
                  );
                },
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => precacheImage(
            MemoryImage(bytes),
            tester.element(find.byType(ComicReaderView)),
          ),
        );
        await tester.pumpAndSettle();

        final viewer = find.byType(InteractiveViewer).hitTestable();
        final origin = tester.getTopLeft(viewer);
        final center = origin + const Offset(200, 350);

        // Double-tap Page 0 to lock zoom.
        await tester.tapAt(center);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tapAt(center);
        await tester.pumpAndSettle();
        final zoomedController =
            tester.widget<InteractiveViewer>(viewer).transformationController!;
        expect(zoomedController.value.getMaxScaleOnAxis(), 2);

        // Simulate catalog / slider programmatic jump to Page 2 while zoomed.
        viewKey.currentState!.jumpToPage(2);
        hostSetState(() => pageIndex = 2);
        await tester.pumpAndSettle();

        final jumpedController =
            tester.widget<InteractiveViewer>(viewer).transformationController!;
        expect(jumpedController.value.isIdentity(), isTrue);

        // Edge tap next must advance Page 2 -> 3 rather than toggling menu.
        final nextEdgeX = mode == ComicReaderMode.singlePageRtl ? 65.0 : 335.0;
        await tester.tapAt(origin + Offset(nextEdgeX, 350));
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(pageIndex, 3);
        expect(menuToggles, 0);

        // Horizontal swipe must still turn pages back to Page 2.
        final swipeDelta =
            mode == ComicReaderMode.singlePageRtl
                ? const Offset(-300, 0)
                : const Offset(300, 0);
        await tester.drag(find.byType(PageView), swipeDelta);
        await tester.pumpAndSettle();
        expect(pageIndex, 2);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }

  testWidgets(
    'verticalStrip hold-zoom does not freeze when visible page shifts and rebound lets subsequent drag scroll',
    (tester) async {
      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final chapter = ComicChapter(
        site: ComicSite.copy,
        comicId: 'book',
        id: 'chapter',
        groupId: 'default',
        index: 0,
        name: '第一话',
        size: 5,
      );
      final pages = List.generate(
        5,
        (index) => ComicImage(
          site: ComicSite.copy,
          comicId: chapter.comicId,
          chapterId: chapter.id,
          index: index,
          url: 'https://cdn/$index.png',
        ),
      );
      final tallBytes = await tester.runAsync(
        () => _createTallPngBytes(width: 40, height: 50),
      );
      final shortBytes = await tester.runAsync(
        () => _createTallPngBytes(width: 40, height: 10),
      );
      final states = {
        for (final page in pages)
          page.index: ComicPageImageState(
            data: ComicImageBytes(
              page: page,
              bytes: tallBytes!,
              mimeType: 'image/png',
            ),
          ),
      };
      final content = ComicChapterContent(chapter: chapter, pages: pages);
      final broker = SourceVerificationBroker();
      var pageIndex = 0;
      late StateSetter hostSetState;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                hostSetState = setState;
                return ComicReaderView(
                  content: content,
                  pageStates: states,
                  currentPage: pageIndex,
                  mode: ComicReaderMode.verticalStrip,
                  broker: broker,
                  onPageChanged: (index) => setState(() => pageIndex = index),
                  onRetryPage: (_) async {},
                  onToggleMenu: () {},
                  onPreviousChapter: () {},
                  onNextChapter: () {},
                );
              },
            ),
          ),
        ),
      );
      final viewContext = tester.element(find.byType(ComicReaderView));
      await tester.runAsync(() async {
        await precacheImage(MemoryImage(tallBytes!), viewContext);
        await precacheImage(MemoryImage(shortBytes!), viewContext);
      });
      await tester.pumpAndSettle();

      final viewer = find.byType(InteractiveViewer).hitTestable();
      final controller =
          tester.widget<InteractiveViewer>(viewer).transformationController!;
      double scale() => controller.value.getMaxScaleOnAxis();
      final touch = tester.getTopLeft(viewer) + const Offset(180, 250);

      // Scroll slightly so Page 0 trailing edge (~250px/700px > 0.3) is just above threshold.
      await tester.drag(viewer, const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(pageIndex, 0);

      // Part A: hold-zoom while layout shift updates visible page naturally via _onStripPositionsChanged.
      final hold = await tester.startGesture(touch);
      await tester.pump(kLongPressTimeout);
      await tester.pump(const Duration(milliseconds: 90));
      expect(scale(), inExclusiveRange(1, 2));

      hostSetState(() {
        states[0] = ComicPageImageState(
          data: ComicImageBytes(
            page: pages[0],
            bytes: shortBytes!,
            mimeType: 'image/png',
          ),
        );
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(pageIndex, 1);

      // Releasing hold must rebound to identity instead of freezing zoomed.
      await hold.up();
      await tester.pumpAndSettle();
      expect(controller.value.isIdentity(), isTrue, reason: controller.value.toString());

      // Part B: 1-finger drag immediately during 200ms hold-release rebound
      // must finish rebounding AND scroll the strip cleanly.
      final hold2 = await tester.startGesture(touch);
      await tester.pump(kLongPressTimeout);
      await tester.pumpAndSettle();
      expect(scale(), 2);

      await hold2.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(scale(), inExclusiveRange(1, 2));

      await tester.drag(viewer, const Offset(0, -530));
      await tester.pumpAndSettle();
      expect(controller.value.isIdentity(), isTrue, reason: controller.value.toString());
      expect(pageIndex, greaterThan(1));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
