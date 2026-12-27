import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/cubits/comics/comic_catalog_cubit.dart';
import 'package:wild/cubits/comics/comic_comments_cubit.dart';
import 'package:wild/cubits/comics/comic_detail_cubit.dart';
import 'package:wild/cubits/comics/comic_home_cubit.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';

ComicProgress location(String chapter, int page, {String book = 'book'}) =>
    ComicProgress(
      site: ComicSite.copy,
      comicId: book,
      comicTitle: book,
      coverUrl: '',
      chapterId: chapter,
      chapterName: chapter,
      groupId: 'default',
      pageIndex: page,
      pageCount: 29,
      updatedAt: DateTime.utc(2026, 12, 5),
    );

http.Response response(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object> comments(
  String chapter,
  int start,
  int count, {
  int total = 38,
}) => {
  'code': 200,
  'results': {
    'total': total,
    'offset': start,
    'list': List.generate(
      count,
      (i) => {
        'id': start + i,
        'comment': '$chapter comment ${start + i}',
        'user_name': 'reader',
        'create_at': '2026-12-05',
      },
    ),
  },
};

ComicRepository repository(http.Client client) {
  const config = ComicSourceConfig.copy;
  final transport = ComicHttpTransport(clientFactory: () => client);
  return ComicRepository(
    config: config,
    transport: transport,
    account: ComicAccountService(
      config: config,
      transport: transport,
      store: MemoryComicAccountStore(),
    ),
    library: ComicLibraryService(MemoryComicLibraryStore()),
  );
}

class FailingStore extends MemoryComicLibraryStore {
  @override
  Future<void> write(String next) async =>
      throw const FileSystemException('disk full');
}

void main() {
  test(
    'page bookmarks persist independently by book, chapter and page without altering shelf/history',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'litetale-page-bookmarks-',
      );
      final file = File('${dir.path}/library.json');
      addTearDown(() async {
        if (await file.exists()) await file.delete();
        await dir.delete();
      });
      final old = location('chapter-a', 4);
      await file.writeAsString(
        jsonEncode({
          'version': 1,
          'bookmarks': {
            'shelf-book':
                ComicBookmark(
                  comic: const ComicSummary(
                    site: ComicSite.copy,
                    pathWord: 'shelf-book',
                    title: 'shelf',
                    coverUrl: '',
                  ),
                  createdAt: DateTime.utc(2026),
                ).toJson(),
          },
          'history': {'book': old.toJson()},
        }),
      );
      final library = ComicLibraryService(FileComicLibraryStore(file));
      await library.ensureLoaded();
      await library.togglePageBookmark(location('chapter-a', 0));
      await library.togglePageBookmark(location('chapter-a', 1));
      await library.togglePageBookmark(location('chapter-b', 0));
      await library.togglePageBookmark(
        location('chapter-a', 0, book: 'other-book'),
      );
      expect(library.pageBookmarksFor(ComicSite.copy, 'book'), hasLength(3));
      expect(library.bookmarks.single.comic.pathWord, 'shelf-book');
      expect(library.history.single.pageIndex, 4);
      await library.close();

      final reopened = ComicLibraryService(FileComicLibraryStore(file));
      await reopened.ensureLoaded();
      expect(reopened.pageBookmarksFor(ComicSite.copy, 'book'), hasLength(3));
      expect(
        reopened.pageBookmarksFor(ComicSite.copy, 'other-book'),
        hasLength(1),
      );
      expect(
        await reopened.togglePageBookmark(location('chapter-a', 0)),
        false,
      );
      expect(
        reopened.pageBookmarkFor(ComicSite.copy, 'book', 'chapter-a', 0),
        isNull,
      );
      expect(
        reopened.pageBookmarkFor(ComicSite.copy, 'book', 'chapter-a', 1),
        isNotNull,
      );
      expect(
        reopened.pageBookmarkFor(ComicSite.copy, 'book', 'chapter-b', 0),
        isNotNull,
      );
      expect(reopened.bookmarks.single.comic.pathWord, 'shelf-book');
      expect(reopened.history.single.pageIndex, old.pageIndex);
      await reopened.close();
    },
  );

  test('failed page bookmark write rolls back the icon state', () async {
    final library = ComicLibraryService(FailingStore());
    await library.ensureLoaded();
    await expectLater(
      library.togglePageBookmark(location('chapter', 2)),
      throwsA(isA<FileSystemException>()),
    );
    expect(library.pageBookmarksFor(ComicSite.copy, 'book'), isEmpty);
    await library.close();
  });

  test(
    'comments use chapter UUID and actual returned page length for pagination',
    () async {
      final offsets = <int>[];
      final repo = repository(
        MockClient((request) async {
          expect(request.url.path, '/api/v3/roasts');
          expect(request.url.queryParameters['chapter_id'], 'chapter-9');
          expect(request.headers['authorization'], isNull);
          final offset = int.parse(request.url.queryParameters['offset']!);
          offsets.add(offset);
          return response(comments('chapter-9', offset, 10));
        }),
      );
      final cubit = ComicCommentsCubit(
        repository: repo,
        comicId: 'book',
        chapterId: 'chapter-9',
      );
      await cubit.load();
      expect(cubit.state.total, 38);
      expect(cubit.state.items, hasLength(10));
      await cubit.load();
      expect(offsets, [0, 10]);
      expect(cubit.state.items, hasLength(20));
      expect(cubit.state.hasMore, true);
      await cubit.close();
      await repo.close();
    },
  );

  test(
    'duplicate comment page stops pagination and never mixes chapters',
    () async {
      final repo = repository(
        MockClient(
          (request) async => response(
            comments(request.url.queryParameters['chapter_id']!, 0, 10),
          ),
        ),
      );
      final first = ComicCommentsCubit(
        repository: repo,
        comicId: 'book',
        chapterId: 'a',
      );
      await first.load();
      await first.load();
      expect(first.state.items, hasLength(10));
      expect(first.state.hasMore, false);
      final second = ComicCommentsCubit(
        repository: repo,
        comicId: 'book',
        chapterId: 'b',
      );
      await second.load();
      expect(second.state.items.every((c) => c.text.startsWith('b ')), true);
      await first.close();
      await second.close();
      await repo.close();
    },
  );

  test(
    'leaving a chapter cancels old comments and ignores late responses',
    () async {
      final pendingResponse = Completer<http.Response>();
      final started = Completer<void>();
      final repo = repository(
        MockClient((request) {
          started.complete();
          return pendingResponse.future;
        }),
      );
      final cubit = ComicCommentsCubit(
        repository: repo,
        comicId: 'book',
        chapterId: 'old',
      );
      final states = <ComicCommentsState>[];
      final sub = cubit.stream.listen(states.add);
      final pending = cubit.load();
      await started.future;
      await cubit.close();
      final count = states.length;
      pendingResponse.complete(response(comments('old', 0, 1, total: 1)));
      await pending;
      expect(states.length, count);
      expect(cubit.state.items, isEmpty);
      await sub.cancel();
      await repo.close();
    },
  );

  test(
    'blocked comments preserve visible verification error instead of fake zero',
    () async {
      final repo = repository(
        MockClient(
          (request) async =>
              response({'code': 403, 'message': 'verification required'}),
        ),
      );
      final cubit = ComicCommentsCubit(
        repository: repo,
        comicId: 'book',
        chapterId: 'c',
      );
      await cubit.load();
      expect(cubit.state.total, isNull);
      expect(cubit.state.error, isA<SourceAccessException>());
      expect(
        (cubit.state.error as SourceAccessException)
            .issue
            .target
            .queryParameters['chapter_id'],
        'c',
      );
      await cubit.close();
      await repo.close();
    },
  );

  test('malformed comments are not reported as an empty chapter', () async {
    final api = ComicApi(
      config: ComicSourceConfig.copy,
      transport: ComicHttpTransport(
        clientFactory:
            () => MockClient(
              (_) async => response({
                'code': 200,
                'results': {'total': 10},
              }),
            ),
      ),
    );
    await expectLater(
      api.loadChapterComments('book', 'chapter'),
      throwsA(isA<ComicException>()),
    );
  });

  test(
    'an old account comment error cannot overwrite the new session',
    () async {
      final answer = Completer<http.Response>();
      final started = Completer<void>();
      final repo = repository(
        MockClient((_) {
          started.complete();
          return answer.future;
        }),
      );
      final cubit = ComicCommentsCubit(
        repository: repo,
        comicId: 'book',
        chapterId: 'chapter',
      );
      final pending = cubit.load();
      await started.future;
      await repo.account.logout();
      answer.complete(
        response({'code': 403, 'message': 'old session challenge'}),
      );
      await pending;
      expect(cubit.state.error, isNull);
      expect(cubit.state.total, isNull);
      await cubit.close();
      await repo.close();
    },
  );

  test('closed comic cubits ignore follow-up calls without throwing', () async {
    final repo = repository(MockClient((_) async => response({'code': 200})));
    final detail = ComicDetail(
      comic: const ComicSummary(
        site: ComicSite.copy,
        pathWord: 'book',
        title: 'Book',
        coverUrl: '',
      ),
    );
    final commentsCubit = ComicCommentsCubit(
      repository: repo,
      comicId: 'book',
      chapterId: 'c',
    );
    final homeCubit = ComicHomeCubit(repo);
    final categoryCubit = ComicCategoryCubit(repo);
    final rankCubit = ComicRankCubit(repo);
    final searchCubit = ComicSearchCubit(repo);
    final detailCubit = ComicDetailCubit(repository: repo, comicId: 'book');
    final readerCubit = ComicReaderCubit(
      repository: repo,
      detail: detail,
      initialChapterId: 'c',
    );

    await Future.wait([
      commentsCubit.close(),
      homeCubit.close(),
      categoryCubit.close(),
      rankCubit.close(),
      searchCubit.close(),
      detailCubit.close(),
      readerCubit.close(),
    ]);

    await commentsCubit.load();
    await homeCubit.load();
    await categoryCubit.load();
    await rankCubit.load();
    await searchCubit.search('abc');
    await searchCubit.loadMore();
    await detailCubit.selectGroup('default');
    await detailCubit.loadChaptersForGroup('default');
    detailCubit.toggleSortOrder();
    await detailCubit.cacheSelectedChapters();
    await readerCubit.loadChapter(chapterId: 'c2');

    await repo.close();
  });

  test('ComicCommentsCubit clears hasMore when a refresh fails', () async {
    var shouldFail = false;
    final repo = repository(
      MockClient((_) async {
        if (shouldFail) return response({'code': 500}, status: 500);
        return response(comments('c', 0, 10, total: 38));
      }),
    );
    final cubit = ComicCommentsCubit(
      repository: repo,
      comicId: 'book',
      chapterId: 'c',
    );
    await cubit.load();
    expect(cubit.state.hasMore, isTrue);

    shouldFail = true;
    await cubit.load(refresh: true);
    expect(cubit.state.error, isNotNull);
    expect(cubit.state.hasMore, isFalse);

    await cubit.close();
    await repo.close();
  });

  test('ComicCategoryCubit and ComicSearchCubit stop hasMore on duplicate-only page', () async {
    final duplicatePage = {
      'code': 200,
      'results': {
        'total': 50,
        'list': [
          {
            'name': 'Book 1',
            'path_word': 'book-1',
            'cover': 'https://example.org/1.png',
          },
        ],
      },
    };
    final repo = repository(
      MockClient((req) async {
        if (req.url.path.contains('h5/filter/comic/tags')) {
          return response({'code': 200, 'results': {'theme': <Object>[]}});
        }
        return response(duplicatePage);
      }),
    );

    final category = ComicCategoryCubit(repo);
    await category.load(reset: true);
    expect(category.state.items.map((e) => e.pathWord), ['book-1']);
    expect(category.state.hasMore, isTrue);
    await category.load(reset: false);
    expect(category.state.items.map((e) => e.pathWord), ['book-1']);
    expect(category.state.hasMore, isFalse);
    await category.close();

    final search = ComicSearchCubit(repo);
    await search.search('book');
    expect(search.state.items.map((e) => e.pathWord), ['book-1']);
    expect(search.state.hasMore, isTrue);
    await search.loadMore();
    expect(search.state.items.map((e) => e.pathWord), ['book-1']);
    expect(search.state.hasMore, isFalse);
    await search.close();

    await repo.close();
  });
}
