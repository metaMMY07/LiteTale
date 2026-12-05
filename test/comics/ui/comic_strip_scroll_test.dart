import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/widgets/comics/comic_reader_view.dart';

void main() {
  testWidgets(
    'continuous strip progress acknowledgement never snaps the scroll back to a page boundary',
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
        name: '第九话',
        size: 29,
      );
      final pages = List.generate(
        29,
        (i) => ComicImage(
          site: ComicSite.copy,
          comicId: 'book',
          chapterId: 'chapter',
          index: i,
          url: 'https://cdn/$i.png',
        ),
      );
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      final states = {
        for (var i = 0; i < 29; i++)
          i: ComicPageImageState(
            data: ComicImageBytes(
              page: pages[i],
              bytes: bytes,
              mimeType: 'image/png',
            ),
          ),
      };
      var page = 0;
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return ComicReaderView(
                  content: ComicChapterContent(chapter: chapter, pages: pages),
                  pageStates: states,
                  currentPage: page,
                  mode: ComicReaderMode.verticalStrip,
                  broker: SourceVerificationBroker(),
                  onPageChanged: (i) => setState(() => page = i),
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
    await tester.runAsync(() => precacheImage(
      MemoryImage(bytes), tester.element(find.byType(ComicReaderView))));
    await tester.pumpAndSettle();
      await tester.drag(find.byType(ComicReaderView), const Offset(0, -550));
      await tester.pumpAndSettle();
      expect(page, greaterThan(0));
      final focused = find.byKey(ValueKey('strip-chapter-$page'));
      expect(
        tester.getTopLeft(focused).dy.abs(),
        greaterThan(25),
        reason:
            'A progress echo must preserve the fractional position within an image.',
      );
      rebuild(() => page = 15);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('strip-chapter-15')),
        findsOneWidget,
        reason:
            'Explicit seeks still reach pages beyond the old five-page preview.',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
