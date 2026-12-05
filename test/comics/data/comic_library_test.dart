import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/domain/comic_library.dart';
import 'package:wild/comics/domain/comic_models.dart';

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
}
