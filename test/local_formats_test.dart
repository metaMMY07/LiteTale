import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:enough_convert/enough_convert.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/services/bookshelf_organization.dart';
import 'package:wild/services/epub/epub_models.dart';
import 'package:wild/services/epub/local_epub_library.dart';
import 'package:wild/services/epub/local_epub_comic.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/local_epub_source.dart';

import 'support/epub_fixture.dart';

Uint8List zip(Map<String, List<int>> files) {
  final archive = Archive();
  for (final file in files.entries) {
    archive.addFile(ArchiveFile(file.key, file.value.length, file.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late LocalEpubLibrary library;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('reading-formats-');
    library = LocalEpubLibrary();
    await library.initialize(root.path);
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    library.dispose();
    await root.delete(recursive: true);
  });
  Future<LocalEpubBook> add(String name, List<int> data) async =>
      (await library.importFile(
        XFile.fromData(Uint8List.fromList(data), path: name),
      )).book;

  test('TXT UTF8 GBK UTF16, heading detection and chapter storage', () async {
    for (final bytes in [
      utf8.encode('第一章 春\n花开\n第二章 夏\n蝉鸣'),
      const GbkCodec().encode('第一章 春\n花开\n第二章 夏\n蝉鸣'),
      [
        255,
        254,
        ...Uint16List.fromList(
          '第一章 春\n花开\n第二章 夏\n蝉鸣'.codeUnits,
        ).buffer.asUint8List(),
      ],
    ]) {
      final book = await add('四季.TXT', bytes);
      expect(book.title, '四季');
      expect(book.hasPublication, isFalse);
      expect(book.chapters.map((c) => c.title), ['第一章 春', '第二章 夏']);
      await library.initialize(root.path);
      final source = LocalEpubSource(library: library);
      expect(
        (await source.detail(book.id)).volumes.single.chapters,
        hasLength(2),
      );
      expect(await library.chapter(book.id, book.chapterId(1)), contains('蝉鸣'));
      expect(library.book(book.id)!.hasPublication, isFalse);
      expect((await add('副本.txt', bytes)).id, book.id);
    }
  });

  test('rejects dotless filenames and strips leading UTF-8 BOM cleanly', () async {
    await expectLater(
      add('README', utf8.encode('正文')),
      throwsA(isA<EpubImportException>()),
    );
    await expectLater(
      add('.txt', utf8.encode('正文')),
      throwsA(isA<EpubImportException>()),
    );
    final bom = [0xEF, 0xBB, 0xBF];
    final txt = await add(
      '序幕.txt',
      [...bom, ...utf8.encode('第1章 序幕\n正文内容')],
    );
    expect(txt.chapters.single.title, '第1章 序幕');
    expect(
      await library.chapter(txt.id, txt.chapterId(0)),
      isNot(contains('\uFEFF')),
    );
    final md = await add('笔记.md', [...bom, ...utf8.encode('# 标题\n正文')]);
    expect(md.chapters.single.title, '标题');
    final fb2 = await add(
      '小说.fb2',
      [
        ...bom,
        ...utf8.encode(
          '<FictionBook><body><section><title><p>章节</p></title><p>内容</p></section></body></FictionBook>',
        ),
      ],
    );
    expect(await library.chapter(fb2.id, fb2.chapterId(0)), contains('内容'));

    var pdfChannelCalled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('methods'), (call) async {
          if (call.method == 'localPdf') pdfChannelCalled = true;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('methods'), null),
    );
    await expectLater(
      add('pdf', utf8.encode('not a pdf')),
      throwsA(isA<EpubImportException>()),
    );
    expect(pdfChannelCalled, isFalse);
  });
  test(
    'standalone structured documents keep readable text and discard active elements',
    () async {
      for (final item
          in {
            'web.html': utf8.encode(
              '<h1>小节</h1><p>正文</p><script>不要显示</script>',
            ),
            'notes.md': utf8.encode('# 小节\n**正文**'),
            'book.fb2': utf8.encode(
              '<FictionBook><body><section><title><p>小节</p></title><p>正文</p></section></body></FictionBook>',
            ),
            'word.docx': zip({
              'word/document.xml': utf8.encode(
                '<w:document xmlns:w="urn:w"><w:body><w:p><w:r><w:t>正文</w:t></w:r></w:p></w:body></w:document>',
              ),
            }),
          }.entries) {
        final book = await add(item.key, item.value);
        final content = await library.chapter(book.id, book.chapterId(0));
        expect(content, contains('正文'));
        expect(content, isNot(contains('不要显示')));
        expect(content, isNot(contains('**')));
      }
    },
  );
  test(
    'iOS reads CBZ and ZIP in natural order, skipping metadata and retaining duplicates',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final first = epubFixturePng(),
          second = Uint8List.fromList([...first, 0]);
      final book = await add(
        '画册.cbz',
        zip({
          '卷/10.png': first,
          '卷/2.png': second,
          '__MACOSX/1.png': second,
          '卷/1.png': first,
        }),
      );
      await library.initialize(root.path);
      final comic = LocalEpubComic(
        library,
        library.book(book.id)!,
        library.comicIndex(book.id)!,
      );
      expect(comic.content.pages, hasLength(3));
      expect((await comic.image(comic.content.pages[1])).bytes, second);
      expect((await comic.image(comic.content.pages[2])).bytes, first);
      expect(
        library.isComic((await add('单页.zip', zip({'page.png': first}))).id),
        isTrue,
      );
      final text = await add('无图.txt', utf8.encode('正文'));
      final prose = await add(
        '无图.epub',
        buildEpubFixture(
          chapters: const [
            EpubFixtureChapter(path: 'a.xhtml', title: '正文', body: '<p>正文</p>'),
          ],
        ),
      );
      await library.initialize(root.path);
      for (final novel in [text, prose]) {
        expect(library.isComic(novel.id), isFalse);
        expect(
          await library.chapter(novel.id, novel.chapterId(0)),
          contains('正文'),
        );
      }
      await expectLater(
        add('无效.cbz', zip({'../page.png': first})),
        throwsA(isA<EpubImportException>()),
      );
      expect(library.books, hasLength(4));
    },
  );
  test(
    'PDF stores only a preview and asks native renderer for the selected page after restart',
    () async {
      const channel = MethodChannel('methods');
      final requests = <int?>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'localPdf');
        final file = File('${root.path}/local_epub/${call.arguments["file"]}');
        expect(await file.readAsString(), '%PDF-1.7');
        requests.add(call.arguments['page'] as int?);
        return {
          'count': 7,
          'image': Uint8List.fromList([255, 216, 255, 0]),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final book = await add('画册.pdf', utf8.encode('%PDF-1.7'));
      expect(book.assetNames, hasLength(1));
      expect(requests, [null]);
      await library.initialize(root.path);
      final comic = LocalEpubComic(
        library,
        library.book(book.id)!,
        library.comicIndex(book.id)!,
      );
      expect(comic.content.pages, hasLength(7));
      await comic.image(comic.content.pages.last);
      expect(requests, [null, 6]);
      await library.remove(book.id);
      await expectLater(
        comic.image(comic.content.pages.first),
        throwsA(isA<EpubImportException>()),
      );
    },
  );
  test(
    'comic-only folders restore membership without mixing sites or hiding books in all sources',
    () async {
      var saved = '';
      BookshelfOrganization open() => BookshelfOrganization(
        read: () async => saved,
        write: (s) async {
          saved = s;
        },
      );
      final store = open();
      await store.load();
      await store.createFolder('漫画集', comicSource: 'comics:copy');
      final folder = store.folders.single;
      await store.moveBooks({'comic:copy:one'}, folderId: folder.id);
      expect(folder.accepts('comic:other:one'), isFalse);
      expect(folder.accepts('bili:one'), isFalse);
      final restored = open();
      await restored.load();
      expect(
        restored.rootKeys(['comic:copy:one'], comicSource: 'comics:copy'),
        [folder.id],
      );
      expect(restored.rootKeys([], source: SourceId.bili), isEmpty);
      expect(restored.rootKeys(['comic:copy:one', 'comic:other:one']), [
        folder.id,
        'comic:other:one',
      ]);
      expect(restored.folder(folder.id)!.books, ['comic:copy:one']);
      await restored.moveBooks({'comic:copy:one'}, folderId: null);
      expect(restored.rootKeys(['comic:copy:one']), [
        folder.id,
        'comic:copy:one',
      ]);
      store.dispose();
      restored.dispose();
    },
  );

  test(
    'malformed fb2/docx XML and invalid non-UTF8/GBK text fail with EpubImportException',
    () async {
      await expectLater(
        add('broken.fb2', utf8.encode('<FictionBook><unclosed>')),
        throwsA(isA<EpubImportException>()),
      );
      await expectLater(
        add(
          'broken.docx',
          zip({'word/document.xml': utf8.encode('<w:document><unclosed>')}),
        ),
        throwsA(isA<EpubImportException>()),
      );
      await expectLater(
        add('bad_gbk.txt', [0x81, 0x20]),
        throwsA(isA<EpubImportException>()),
      );
    },
  );
}
