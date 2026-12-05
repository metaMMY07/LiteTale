import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/widgets/comics/comic_reader_view.dart';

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
}
