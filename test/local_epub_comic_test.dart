import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/pages/local_epub_library_page.dart';
import 'package:wild/services/epub/local_epub_comic.dart';
import 'package:wild/services/epub/local_epub_library.dart';
import 'package:wild/services/reading_progress.dart';
import 'package:wild/widgets/comics/comic_reader_view.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/bookshelf_grid.dart';
import 'package:wild/widgets/bookshelf_tile.dart';

import 'support/epub_fixture.dart';

Uint8List _other() => Uint8List.fromList([...epubFixturePng(), 0]);
XFile _comic({String prose = ''}) => XFile.fromData(
  buildEpubFixture(
    title: '图画集',
    fixedLayout: true,
    chapters: [
      EpubFixtureChapter(
        path: 'Text/z.xhtml',
        title: '一',
        body: '<img src="../pic/z.png"/><p>$prose</p>',
      ),
      const EpubFixtureChapter(
        path: 'Text/a.xhtml',
        title: '二',
        body:
            '<svg xmlns:xlink="http://www.w3.org/1999/xlink"><image xlink:href="../pic/a.png"/></svg><img src="../pic/z.png"/>',
      ),
    ],
    resources: {'pic/a.png': _other(), 'pic/z.png': epubFixturePng()},
  ),
  name: '测试.epub',
);

void main() {
  late Directory root;
  late LocalEpubLibrary library;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('litetale_local_comics_');
    library = LocalEpubLibrary(useIsolates: false);
    await library.initialize(root.path);
  });
  tearDown(() async {
    library.dispose();
    await root.delete(recursive: true);
  });
  test(
    'ordered strip keeps multiple and repeated pictures and maps old chapter progress',
    () async {
      final book = (await library.importFile(_comic())).book;
      expect(library.isComic(book.id), isTrue);
      final index = library.comicIndex(book.id)!;
      expect(index.chapters, [0, 1, 1]);
      expect(index.resumePage(book, book.chapterId(1), 0, fromComic: false), 1);
      expect(index.resumePage(book, book.chapterId(1), 2, fromComic: true), 2);
      ReadingProgress? saved;
      final queue = ReadingProgressQueue(
        write: (value) async {
          saved = value;
        },
      );
      final source = LocalEpubComic(library, book, index, progress: queue);
      final cubit = ComicReaderCubit(
        repository: source,
        detail: source.detail,
        initialChapterId: book.id,
        chaptersFallback: [source.content.chapter],
      );
      addTearDown(cubit.close);
      await cubit.loadChapter();
      expect(cubit.state.content!.pages, hasLength(3));
      for (final image in source.content.pages) {
        expect(
          (await source.image(image)).bytes,
          image.index == 1 ? _other() : epubFixturePng(),
        );
      }
      await cubit.setPageIndex(2);
      await queue.flush();
      expect(saved!.volumeId, LocalEpubComic.volume);
      expect(saved!.chapterId, book.chapterId(1));
      expect(saved!.page, 2);
      final mark = source.progressFor(
        detail: source.detail,
        content: source.content,
        pageIndex: 2,
      );
      expect(await source.togglePageBookmark(mark), isTrue);
      final restarted = LocalEpubLibrary(useIsolates: false);
      addTearDown(restarted.dispose);
      await restarted.initialize(root.path);
      final again = LocalEpubComic(
        restarted,
        restarted.book(book.id)!,
        restarted.comicIndex(book.id)!,
      );
      expect(again.pageBookmarks(book.id).single.location.pageIndex, 2);
      expect((await again.image(again.content.pages[1])).bytes, _other());
      await library.remove(book.id);
      await expectLater(
        source.image(source.content.pages.first),
        throwsA(anything),
      );
      expect(library.organization.comicBookmarks(book.id), isEmpty);
    },
  );
  test(
    'long volumes retain a bounded window when jumping forward and back',
    () async {
      final bytes = buildEpubFixture(
        chapters: [
          EpubFixtureChapter(
            path: 'pages.xhtml',
            title: '卷一',
            body: '<img src="page.png"/>' * 300,
          ),
        ],
        resources: {'page.png': epubFixturePng()},
      );
      final book =
          (await library.importFile(
            XFile.fromData(bytes, name: '长卷.epub'),
          )).book;
      final queue = ReadingProgressQueue(write: (_) async {});
      final source = LocalEpubComic(
        library,
        book,
        library.comicIndex(book.id)!,
        progress: queue,
      );
      final cubit = ComicReaderCubit(
        repository: source,
        detail: source.detail,
        initialChapterId: book.id,
      );
      addTearDown(cubit.close);
      addTearDown(queue.flush);
      await cubit.loadChapter();
      expect(cubit.state.pageCount, 300);
      for (final page in [120, 298, 299, 5]) {
        await cubit.setPageIndex(page);
        expect(cubit.state.pageIndex, page);
        expect(
          cubit.state.pages.keys,
          everyElement(inInclusiveRange(page - 10, page + 10)),
        );
      }
      expect(cubit.resolvePrevChapterId(), isEmpty);
      expect(cubit.resolveNextChapterId(), isEmpty);
      await source.image(source.content.pages[5]);
    },
  );
  test('illustrated prose stays a novel and manual type persists', () async {
    final book = (await library.importFile(_comic(prose: '这是正文内容。' * 50))).book;
    expect(library.isComic(book.id), isFalse);
    await library.organization.setComicType(book.id, true);
    final restarted = LocalEpubLibrary(useIsolates: false);
    addTearDown(restarted.dispose);
    await restarted.initialize(root.path);
    expect(restarted.isComic(book.id), isTrue);
    await restarted.organization.setComicType(book.id, false);
    expect(restarted.isComic(book.id), isFalse);
    expect(
      await restarted.chapter(book.id, book.chapterId(0)),
      contains('这是正文内容'),
    );
  });
  test(
    'old manifests are indexed from owned chapters without reimport',
    () async {
      final book = (await library.importFile(_comic())).book;
      final file = File('${root.path}/local_epub/${book.digest}/book.json');
      final json = jsonDecode(await file.readAsString()) as Map;
      json.remove('comicIndex');
      await file.writeAsString(jsonEncode(json));
      final restarted = LocalEpubLibrary();
      addTearDown(restarted.dispose);
      await restarted.initialize(root.path);
      expect(restarted.comicIndex(book.id), isNull);
      expect((await restarted.ensureComicIndex(book.id)).chapters, [0, 1, 1]);
      expect(restarted.isComic(book.id), isTrue);
    },
  );
  test(
    'raw image spine follows OPF order including repeated image references',
    () async {
      final data = encodeEpubFixtureEntries({
        'mimetype': utf8.encode('application/epub+zip'),
        'META-INF/container.xml': utf8.encode(
          '<container><rootfiles><rootfile full-path="book.opf"/></rootfiles></container>',
        ),
        'book.opf': utf8.encode(
          '<package version="3.0"><metadata><title>测试</title></metadata><manifest><item id="a" href="a.png" media-type="image/png"/><item id="b" href="b.png" media-type="image/png"/></manifest><spine><itemref idref="b"/><itemref idref="a"/><itemref idref="b"/></spine></package>',
        ),
        'a.png': _other(),
        'b.png': epubFixturePng(),
      });
      final book =
          (await library.importFile(
            XFile.fromData(data, name: '原图.epub'),
          )).book;
      final index = library.comicIndex(book.id)!;
      expect(index.chapters, [0, 1, 2]);
      expect(index.assets.first, index.assets.last);
      expect(index.assets[1], isNot(index.assets.first));
      expect(await library.readAsset(index.url(book, 0)), epubFixturePng());
    },
  );
  test(
    'local moves and custom order survive restart without copying books',
    () async {
      final id = (await library.importFile(_comic())).book.id;
      final org = library.organization;
      final a = await org.createCollection('单行本');
      final b = await org.createCollection('合集');
      await org.moveBooks(a.id, [id]);
      await org.moveBooks(b.id, [id]);
      await org.saveShelfOrder('comics/all', [b.id, a.id]);
      await library.initialize(root.path);
      expect(org.contains(a.id, id), isFalse);
      expect(org.contains(b.id, id), isTrue);
      expect(org.orderedShelf('comics/all', [a.id, b.id]), [b.id, a.id]);
      await org.moveBooks(null, [id]);
      expect(org.isUnfiled(id), isTrue);
      expect(library.books.single.id, id);
    },
  );

  test('saveProgress clamps out-of-range page indexes safely', () async {
    final book = (await library.importFile(_comic())).book;
    final index = library.comicIndex(book.id)!;
    ReadingProgress? saved;
    final queue = ReadingProgressQueue(
      write: (value) async {
        saved = value;
      },
    );
    final source = LocalEpubComic(library, book, index, progress: queue);
    await source.saveProgress(
      ComicProgress(
        site: LocalEpubComic.site,
        comicId: book.id,
        comicTitle: book.title,
        coverUrl: book.coverUrl,
        chapterId: book.id,
        chapterName: book.title,
        groupId: LocalEpubComic.volume,
        pageIndex: 99,
        pageCount: 100,
        updatedAt: DateTime(2026, 12, 1),
      ),
    );
    await queue.flush();
    expect(saved, isNotNull);
    expect(saved!.page, source.content.pages.length - 1);
    expect(saved!.chapterId, book.chapterId(index.chapters.last));
  });

  testWidgets(
    'iOS local shelf keeps folders and covers aligned and shows failures inline',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 680);
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        final id = (await library.importFile(_comic())).book.id;
        final folder = await library.organization.createCollection('单行本');
        await library.organization.moveBooks(folder.id, [id]);
        await library.imports.start([
          XFile.fromData(Uint8List(0), name: 'invalid.epub'),
        ]);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: LocalEpubLibraryPage(library: library, startInComics: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('单行本'), findsOneWidget);
      expect(find.text('图画集'), findsNothing);
      expect(find.byType(BookshelfFolderCover), findsOneWidget);
      expect(find.text('详情'), findsNothing);
      expect(find.text('失败 1'), findsOneWidget);
      expect(find.bySemanticsLabel('重试失败项'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(
        find.byKey(const ValueKey('bookshelf-search')),
        '图画集',
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(BookshelfTile, '图画集'), findsOneWidget);
      final size = tester.getSize(find.byType(BookshelfBookCover));
      expect(size.height, closeTo(size.width * 1.5, 0.1));
      await tester.longPress(find.byType(BookshelfBookCover));
      await tester.pumpAndSettle();
      expect(
        tester.widget<BookshelfTile>(find.byType(BookshelfTile)).selected,
        isTrue,
      );
      await tester.tap(find.byTooltip('移动所选书籍'));
      await tester.pumpAndSettle();
      expect(find.text('移回本地书架'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('comic shelf shortcut starts in local comics', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LocalEpubLibraryPage(library: library, startInComics: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('还没有本地漫画'), findsOneWidget);
    expect(find.text('导入书籍'), findsOneWidget);
  });
  testWidgets(
    'local comics open a full strip in the shared reader',
    (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await library.importFile(_comic());
        await library.importFile(
          XFile.fromData(buildEpubFixture(), name: '小说.epub'),
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: LocalEpubLibraryPage(
            library: library,
            startInComics: defaultTargetPlatform == TargetPlatform.iOS,
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        expect(find.text('本地阅读'), findsOneWidget);
        expect(find.byTooltip('导入文件'), findsOneWidget);
        expect(find.byType(BookshelfGrid), findsOneWidget);
        expect(find.byType(BookshelfTile), findsOneWidget);
        expect(find.text('分类书架'), findsNothing);
        expect(find.text('漫画 · 3 页'), findsNothing);
        expect(find.text('本地测试小说'), findsNothing);
        final picker = find.byKey(const ValueKey('local-shelf-section'));
        tester.widget<AppleGlassMenu>(picker).onSelect('novels');
        await tester.pumpAndSettle();
        expect(find.text('本地测试小说'), findsOneWidget);
        expect(find.text('图画集'), findsNothing);
        tester.widget<AppleGlassMenu>(picker).onSelect('comics');
        await tester.pumpAndSettle();
      } else {
        await tester.tap(find.text('小说'));
        await tester.pumpAndSettle();
        expect(find.text('本地测试小说'), findsOneWidget);
        expect(find.text('图画集'), findsNothing);
        await tester.tap(find.text('漫画'));
        await tester.pumpAndSettle();
        expect(find.text('本地测试小说'), findsNothing);
        expect(find.text('漫画 · 3 页'), findsOneWidget);
        final image = tester.widget<BookCoverImage>(
          find.byType(BookCoverImage),
        );
        expect(image.fit, BoxFit.cover);
        expect(image.borderRadius, BorderRadius.circular(24));
        expect(image.preferPaintedSize, isTrue);
      }
      await tester.tap(find.text('图画集'));
      var recorded = false;
      library.organization.flush().then((_) => recorded = true);
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 30));
        if (recorded &&
            find.byType(ComicReaderView).evaluate().isNotEmpty &&
            tester
                    .widget<ComicReaderView>(find.byType(ComicReaderView))
                    .pageStates[2]
                    ?.data !=
                null) {
          break;
        }
      }
      final view = tester.widget<ComicReaderView>(find.byType(ComicReaderView));
      expect(view.content.pages, hasLength(3));
      expect(view.mode, ComicReaderMode.verticalStrip);
      expect(view.pageStates[0]?.data, isNotNull);
      await tester.pump(const Duration(milliseconds: 600));
      expect(recorded, isTrue);
      await tester.drag(find.byType(ComicReaderView), const Offset(0, -380));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ComicReaderView>(find.byType(ComicReaderView))
            .currentPage,
        greaterThan(0),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('图画集'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await ReadingProgressQueue.instance.discard(library.books.first.id);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
