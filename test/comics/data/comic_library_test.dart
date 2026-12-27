import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/domain/comic_library.dart';
import 'package:wild/comics/domain/comic_models.dart';

class _FailingWriteComicLibraryStore implements ComicLibraryStore {
  String? value;
  bool failWrite = false;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String next) async {
    if (failWrite) throw const FileSystemException('disk full');
    value = next;
  }
}

ComicSummary _comic(String id) => ComicSummary(
  site: ComicSite.copy,
  pathWord: id,
  title: '标题 $id',
  coverUrl: 'https://img/$id.jpg',
  authors: const [ComicAuthor(name: '作者')],
);

void main() {
  test('local bookmarks and progress survive a new service instance', () async {
    final store = MemoryComicLibraryStore();
    final now = DateTime.utc(2026, 12, 2, 1, 2, 3);
    final first = ComicLibraryService(store, now: () => now);
    await first.ensureLoaded();
    expect(await first.toggleBookmark(_comic('a')), isTrue);
    expect(await first.toggleBookmark(_comic('b')), isTrue);
    await first.recordProgress(
      ComicProgress(
        site: ComicSite.copy,
        comicId: 'a',
        comicTitle: '标题 a',
        coverUrl: 'https://img/a.jpg',
        chapterId: 'c1',
        chapterName: '第1话',
        groupId: 'default',
        pageIndex: 2,
        pageCount: 8,
        updatedAt: now,
      ),
    );
    await first.close();

    final restored = ComicLibraryService(store);
    await restored.ensureLoaded();
    expect(
      restored.bookmarks.map((item) => item.comic.pathWord),
      containsAll(['a', 'b']),
    );
    expect(restored.history.single.comicId, 'a');
    expect(restored.continueReading?.pageIndex, 2);
    expect(restored.continueReading?.fraction, closeTo(3 / 8, .0001));

    await restored.removeBookmark('a');
    await restored.removeHistory('a');
    await restored.close();

    final empty = ComicLibraryService(store);
    await empty.ensureLoaded();
    expect(empty.bookmarks.single.comic.pathWord, 'b');
    expect(empty.history, isEmpty);
  });

  test('corrupt library is reported and not overwritten', () async {
    final store = MemoryComicLibraryStore('{not-json');
    final service = ComicLibraryService(store);
    await expectLater(
      service.ensureLoaded(),
      throwsA(
        isA<ComicException>().having(
          (error) => error.kind,
          'kind',
          ComicFailureKind.storage,
        ),
      ),
    );
    expect(store.value, '{not-json');
  });

  test('history is sorted by latest real progress', () async {
    final store = MemoryComicLibraryStore();
    final service = ComicLibraryService(store);
    await service.ensureLoaded();
    final a = ComicProgress(
      site: ComicSite.copy,
      comicId: 'a',
      comicTitle: 'A',
      coverUrl: '',
      chapterId: 'c',
      chapterName: 'C',
      groupId: 'default',
      pageIndex: 0,
      pageCount: 1,
      updatedAt: DateTime.utc(2026, 12, 1),
    );
    final b = a.copyWith(
      chapterId: 'd',
      chapterName: 'D',
      updatedAt: DateTime.utc(2026, 12, 2),
    );
    // The newer second entry sorts before the older one.
    await service.recordProgress(a);
    await service.recordProgress(
      ComicProgress(
        site: b.site,
        comicId: 'b',
        comicTitle: 'B',
        coverUrl: '',
        chapterId: 'd',
        chapterName: 'D',
        groupId: 'default',
        pageIndex: 0,
        pageCount: 1,
        updatedAt: b.updatedAt,
      ),
    );
    await service.close();
    final restored = ComicLibraryService(store);
    await restored.ensureLoaded();
    expect(restored.history.map((item) => item.comicId), ['b', 'a']);
  });

  test('mutation failures roll back in-memory bookmarks and history', () async {
    final store = _FailingWriteComicLibraryStore();
    final baseTime = DateTime.utc(2026, 12, 1);
    final service = ComicLibraryService(store, now: () => baseTime);
    await service.ensureLoaded();

    final a = _comic('a');
    final b = _comic('b');
    await service.saveBookmark(a);
    final progressA = ComicProgress(
      site: ComicSite.copy,
      comicId: 'a',
      comicTitle: 'A',
      coverUrl: '',
      chapterId: 'c1',
      chapterName: '第1话',
      groupId: 'default',
      pageIndex: 0,
      pageCount: 5,
      updatedAt: baseTime,
    );
    await service.recordProgress(progressA);

    store.failWrite = true;
    await expectLater(
      service.toggleBookmark(b),
      throwsA(isA<FileSystemException>()),
    );
    expect(service.bookmarkFor('b'), isNull);

    await expectLater(
      service.toggleBookmark(a),
      throwsA(isA<FileSystemException>()),
    );
    expect(service.bookmarkFor('a'), isNotNull);

    await expectLater(
      service.saveBookmark(b),
      throwsA(isA<FileSystemException>()),
    );
    expect(service.bookmarkFor('b'), isNull);

    await expectLater(
      service.removeBookmark('a'),
      throwsA(isA<FileSystemException>()),
    );
    expect(service.bookmarkFor('a'), isNotNull);

    await expectLater(
      service.removeHistory('a'),
      throwsA(isA<FileSystemException>()),
    );
    expect(service.history.map((h) => h.comicId), ['a']);

    await expectLater(
      service.clearHistory(),
      throwsA(isA<FileSystemException>()),
    );
    expect(service.history.map((h) => h.comicId), ['a']);

    // Fill history to 200 items then verify eviction rollback on persist error.
    store.failWrite = false;
    for (var i = 0; i < 200; i++) {
      await service.recordProgress(
        ComicProgress(
          site: ComicSite.copy,
          comicId: 'h_$i',
          comicTitle: 'H $i',
          coverUrl: '',
          chapterId: 'c1',
          chapterName: '第1话',
          groupId: 'default',
          pageIndex: 0,
          pageCount: 1,
          updatedAt: baseTime.add(Duration(seconds: i + 1)),
        ),
      );
    }
    expect(service.history, hasLength(200));
    final previousIds = service.history.map((h) => h.comicId).toList();
    expect(previousIds, contains('h_0'));

    store.failWrite = true;
    await expectLater(
      service.recordProgress(
        ComicProgress(
          site: ComicSite.copy,
          comicId: 'h_new',
          comicTitle: 'New',
          coverUrl: '',
          chapterId: 'c1',
          chapterName: '第1话',
          groupId: 'default',
          pageIndex: 0,
          pageCount: 1,
          updatedAt: baseTime.add(const Duration(seconds: 999)),
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(service.history, hasLength(200));
    expect(service.history.map((h) => h.comicId).toList(), previousIds);
    await service.close();
  });

  test('partially corrupt library leaves in-memory state empty', () async {
    final partialCorrupt = MemoryComicLibraryStore(
      jsonEncode({
        'bookmarks': {
          'a': {
            'comic': {
              'site': 'copy',
              'pathWord': 'a',
              'title': 'Valid',
              'coverUrl': '',
              'authors': const [],
            },
            'createdAt': DateTime.utc(2026, 12, 1).toIso8601String(),
          },
          'broken': {
            'comic': 'not-a-map',
          },
        },
      }),
    );
    final service = ComicLibraryService(partialCorrupt);
    await expectLater(
      service.ensureLoaded(),
      throwsA(
        isA<ComicException>().having(
          (error) => error.kind,
          'kind',
          ComicFailureKind.storage,
        ),
      ),
    );
    expect(service.bookmarks, isEmpty);
    expect(service.history, isEmpty);
  });

  test('FileComicLibraryStore overwrites cleanly with no leftover tmp files', () async {
    final dir = await Directory.systemTemp.createTemp('comic-lib-store-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/library.json');
    final store = FileComicLibraryStore(file);
    await store.write('{"version":2,"first":true}');
    await store.write('{"version":2,"second":true}');
    expect(await store.read(), '{"version":2,"second":true}');
    final entries =
        dir
            .listSync()
            .map((entity) => entity.path.split(Platform.pathSeparator).last)
            .toList();
    expect(entries, ['library.json']);
  });

  test('ComicProgress.fromJson handles non-finite numbers and absent removals skip writes', () async {
    final parsed = ComicProgress.fromJson({
      'site': 'copy',
      'comic_id': 'c1',
      'comic_title': 'Title',
      'cover_url': '',
      'chapter_id': 'ch1',
      'chapter_name': 'Ch 1',
      'group_id': 'default',
      'page_index': double.nan,
      'page_count': double.infinity,
      'updated_at': DateTime.utc(2026, 12, 1).toIso8601String(),
    });
    expect(parsed.pageIndex, 0);
    expect(parsed.pageCount, 0);

    final store = _CountingLibraryStore();
    final service = ComicLibraryService(store);
    await service.ensureLoaded();
    await service.removeBookmark('missing');
    await service.removeHistory('missing');
    expect(store.writes, 0);
    await service.close();
  });
}

class _CountingLibraryStore implements ComicLibraryStore {
  String? _value;
  int writes = 0;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async {
    writes++;
    _value = value;
  }
}
