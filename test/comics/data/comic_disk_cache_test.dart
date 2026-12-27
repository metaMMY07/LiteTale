import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_detail_cubit.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/services/source_cache_store.dart';
import 'package:wild/settings/source_settings_page.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/src/rust/frb_generated.dart';
import 'package:wild/src/rust/wenku8/models.dart';

class _MockRustApi extends Fake implements RustLibApi {
  @override
  Future<void> crateApiWenku8CleanAllWebCache() async {}
}

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
const _gifBase64 = 'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';

Uint8List get _pngBytes => Uint8List.fromList(base64Decode(_pngBase64));
Uint8List get _gifBytes => Uint8List.fromList(base64Decode(_gifBase64));

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

class _RecordingPresenter implements SourceVerificationPresenter {
  int calls = 0;

  @override
  Future<bool> present(SourceVerificationRequest request) async {
    calls++;
    return false;
  }
}

ComicRepository _makeRepo({
  required SourceCacheStore store,
  required Future<http.Response> Function(http.Request request) handler,
  ComicSite site = ComicSite.copy,
  ComicAccountStore? accountStore,
  ComicLibraryStore? libraryStore,
  SourceVerificationPresenter? presenter,
  Future<ComicImageBytes> Function(ComicImage page)? customImageLoader,
  Future<ComicImageBytes> Function(ComicImageBytes value)? imageTransform,
}) {
  final config =
      site == ComicSite.copy
          ? ComicSourceConfig.copy
          : ComicSourceConfig.copy.copyWith();
  final effectiveConfig =
      site == ComicSite.copy
          ? config
          : ComicSourceConfig(
            site: site,
            apiBase: 'https://api.${site.id}.example',
            webBase: 'https://www.${site.id}.example',
          );
  final client = MockClient(handler);
  final transport = ComicHttpTransport(clientFactory: () => client);
  final broker = SourceVerificationBroker(presenter: presenter);
  final account = ComicAccountService(
    config: effectiveConfig,
    transport: transport,
    store: accountStore ?? MemoryComicAccountStore(),
    verification: broker,
  );
  final library = ComicLibraryService(
    libraryStore ?? MemoryComicLibraryStore(),
  );
  late final ComicRepository repo;
  final images = ComicImageRepository(
    config: effectiveConfig,
    transport: transport,
    refreshPage: (page) => repo.refreshImagePage(page),
    accountGeneration: () => account.generation,
    loader: customImageLoader,
    transform: imageTransform,
    diskCache: store,
    diskScope: () => repo.diskCacheScope,
  );
  repo = ComicRepository(
    config: effectiveConfig,
    transport: transport,
    library: library,
    account: account,
    images: images,
    verification: broker,
    diskCache: store,
  );
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  RustLib.initMock(api: _MockRustApi());

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('litetale_comic_cache_');
  });

  tearDown(() async {
    await SourceCacheStore.instance.flush().timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
    // ignore: invalid_use_of_visible_for_testing_member
    SourceCacheStore.instance.debugReset();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('large image indices survive background encoding and restart', () async {
    final store = SourceCacheStore();
    addTearDown(store.dispose);
    await store.initialize(tempDir.path);
    Future<void> write(String key) => store.writeComicImage(
      siteId: 'jm',
      scope: 'test',
      imageKey: key,
      bytes: _pngBytes,
    );
    await write('cover');
    final file = File('${tempDir.path}/source_cache/index.json');
    final index = jsonDecode(await file.readAsString()) as Map;
    final images = index['images'] as Map;
    final sample = images.values.single as Map;
    for (var i = 0; i < 256; i++) {
      images['comic:jm|test|page-$i'] = {...sample, 'url': 'page-$i'};
    }
    await file.writeAsString(jsonEncode(index));
    await store.initialize(tempDir.path);
    await write('第九话');
    await store.initialize(tempDir.path);
    expect(store.stats().imageCount, 258);
    for (final key in ['cover', 'page-255', '第九话']) {
      expect(
        await store.readComicImage(siteId: 'jm', scope: 'test', imageKey: key),
        _pngBytes,
      );
    }
  });

  test(
    'persists comic detail + paginated catalog across store reloads and hydrates ComicDetailCubit synchronously',
    () async {
      final store1 = SourceCacheStore();
      await store1.initialize(tempDir.path);
      var detailRequests = 0;
      var chapterListRequests = 0;

      final repo1 = _makeRepo(
        store: store1,
        handler: (req) async {
          if (req.url.path == '/api/v3/comic2/book-1') {
            detailRequests++;
            return _json({
              'code': 200,
              'results': {
                'comic': {
                  'path_word': 'book-1',
                  'name': '星辰之歌',
                  'cover': 'https://cdn/cover1.png',
                  'brief': '一部跨越光年的作品',
                  'author': [
                    {'name': '羽川'},
                  ],
                },
                'groups': {
                  'default': {'path_word': 'default', 'name': '连载话', 'count': 2},
                },
              },
            });
          }
          if (req.url.path == '/api/v3/comic/book-1/group/default/chapters') {
            chapterListRequests++;
            return _json({
              'code': 200,
              'results': {
                'total': 2,
                'list': [
                  {'uuid': 'ch-1', 'name': '第01话'},
                  {'uuid': 'ch-2', 'name': '第02话'},
                ],
              },
            });
          }
          return http.Response('not found', 404);
        },
      );
      await repo1.ensureReady();
      final d1 = await repo1.detail('book-1');
      final p1 = await repo1.chapters('book-1', group: 'default', page: 0);
      expect(d1.comic.title, '星辰之歌');
      expect(p1.items.map((c) => c.id), ['ch-1', 'ch-2']);
      expect(detailRequests, 1);
      expect(chapterListRequests, 1);

      await store1.flush();
      await repo1.close();
      store1.dispose();

      // Reopen a fresh store and fresh repository whose network always fails.
      final store2 = SourceCacheStore();
      await store2.initialize(tempDir.path);
      var repo2NetworkCalls = 0;
      final repo2 = _makeRepo(
        store: store2,
        handler: (req) async {
          repo2NetworkCalls++;
          return http.Response('offline', 503);
        },
      );
      await repo2.ensureReady();

      final bundle = repo2.peekDetailBundle('book-1');
      expect(bundle, isNotNull);
      expect(bundle!.detail.comic.title, '星辰之歌');
      expect(bundle.detail.brief, '一部跨越光年的作品');
      expect(bundle.chapterPages, isNotEmpty);

      final cubit = ComicDetailCubit(repository: repo2, comicId: 'book-1');
      // Frame 1: synchronously hydrated detail AND catalog items!
      expect(cubit.state.loading, isFalse);
      expect(cubit.state.detail?.comic.title, '星辰之歌');
      expect(
        cubit.state.activeGroup.items.map((c) => c.id),
        ['ch-1', 'ch-2'],
      );

      await cubit.load();
      expect(repo2NetworkCalls, 0);
      expect(cubit.state.detail?.comic.title, '星辰之歌');
      expect(cubit.state.activeGroup.items, hasLength(2));

      await cubit.close();
      await repo2.close();
      await store2.flush();
      store2.dispose();
    },
  );

  test(
    'ComicDetailCubit.refreshDetail updates in place on success and preserves cached data on failure',
    () async {
      final store = SourceCacheStore();
      await store.initialize(tempDir.path);
      var version = 1;
      var failNext = false;

      final repo = _makeRepo(
        store: store,
        handler: (req) async {
          if (failNext) return http.Response('boom', 500);
          if (req.url.path == '/api/v3/comic2/book-1') {
            return _json({
              'code': 200,
              'results': {
                'comic': {
                  'path_word': 'book-1',
                  'name': '作品 v$version',
                  'cover': 'https://cdn/c$version.png',
                  'brief': '简介 v$version',
                },
                'groups': {
                  'default': {
                    'path_word': 'default',
                    'name': '连载话',
                    'count': version,
                  },
                },
              },
            });
          }
          if (req.url.path == '/api/v3/comic/book-1/group/default/chapters') {
            return _json({
              'code': 200,
              'results': {
                'total': version,
                'list': [
                  for (var i = 1; i <= version; i++)
                    {'uuid': 'ch-$i', 'name': '第$i话'},
                ],
              },
            });
          }
          return http.Response('missing', 404);
        },
      );
      await repo.ensureReady();

      final cubit = ComicDetailCubit(repository: repo, comicId: 'book-1');
      await cubit.load();
      expect(cubit.state.detail?.comic.title, '作品 v1');
      expect(cubit.state.activeGroup.items.map((e) => e.id), ['ch-1']);

      version = 2;
      final err1 = await cubit.refreshDetail();
      expect(err1, isNull);
      expect(cubit.state.refreshing, isFalse);
      expect(cubit.state.detail?.comic.title, '作品 v2');
      expect(cubit.state.activeGroup.items.map((e) => e.id), ['ch-1', 'ch-2']);

      // Now simulate refresh failure: existing cached detail/catalog stay intact.
      failNext = true;
      final err2 = await cubit.refreshDetail();
      expect(err2, isNotNull);
      expect(cubit.state.refreshing, isFalse);
      expect(cubit.state.detail?.comic.title, '作品 v2');
      expect(cubit.state.activeGroup.items.map((e) => e.id), ['ch-1', 'ch-2']);

      await cubit.close();
      await repo.close();
      await store.flush();
      store.dispose();
    },
  );

  test(
    'persists comic chapters and page images by stable page index, strips sensitive headers, and supports refresh invalidation',
    () async {
      final store1 = SourceCacheStore();
      await store1.initialize(tempDir.path);
      var chapterCalls = 0;
      var imageCalls = 0;

      final repo1 = _makeRepo(
        store: store1,
        handler: (req) async {
          if (req.url.path == '/api/v3/comic/book-1/chapter/ch-1') {
            chapterCalls++;
            return _json({
              'code': 200,
              'results': {
                'chapter': {
                  'uuid': 'ch-1',
                  'name': '第01话',
                  'comic_path_word': 'book-1',
                  'size': 2,
                  'contents': [
                    {'url': 'https://cdn/signed-v1-0.png'},
                    {'url': 'https://cdn/signed-v1-1.gif'},
                  ],
                  'words': [0, 1],
                },
              },
            });
          }
          if (req.url.path == '/signed-v1-0.png' ||
              req.url.path == '/signed-v2-0.png') {
            imageCalls++;
            return http.Response.bytes(
              _pngBytes,
              200,
              headers: const {'content-type': 'image/png'},
            );
          }
          if (req.url.path == '/signed-v1-1.gif') {
            imageCalls++;
            return http.Response.bytes(
              _gifBytes,
              200,
              headers: const {'content-type': 'image/gif'},
            );
          }
          return http.Response('missing', 404);
        },
      );
      await repo1.ensureReady();

      final loadedChapter = await repo1.chapter('book-1', 'ch-1');
      final loadedPage0 = await repo1.image(
        loadedChapter.pages[0].copyWith(
          headers: const {
            'Referer': 'https://www.copy4000.com/',
            'Cookie': 'secret=1',
            'Authorization': 'Bearer tok',
            'X-Auth-Token': 'secret2',
          },
        ),
      );
      expect(loadedPage0.fromCache, isFalse);
      expect(chapterCalls, 1);
      expect(imageCalls, 1);

      // Verify chapter JSON written to disk does not leak sensitive headers.
      await store1.flush();
      final chaptersDir = Directory('${tempDir.path}/source_cache/chapters');
      final chapterFiles = await chaptersDir.list().where((e) => e is File).toList();
      expect(chapterFiles, hasLength(1));
      final rawJson = await (chapterFiles.single as File).readAsString();
      expect(rawJson, isNot(contains('secret=')));
      expect(rawJson, isNot(contains('Bearer tok')));

      await repo1.close();
      store1.dispose();

      // Reopen fresh store & repo; image URL rotated, network throws on chapter & old image URL.
      final store2 = SourceCacheStore();
      await store2.initialize(tempDir.path);
      var offlineNetworkHits = 0;
      var refreshedV2Hits = 0;
      final repo2 = _makeRepo(
        store: store2,
        handler: (req) async {
          if (req.url.path == '/signed-v2-0.png') {
            refreshedV2Hits++;
            return http.Response.bytes(
              _gifBytes,
              200,
              headers: const {'content-type': 'image/gif'},
            );
          }
          offlineNetworkHits++;
          return http.Response('offline', 503);
        },
      );
      await repo2.ensureReady();

      expect(repo2.hasCachedChapter('book-1', 'ch-1'), isTrue);
      final cachedChapter = await repo2.chapter('book-1', 'ch-1');
      expect(cachedChapter.pages, hasLength(2));
      expect(offlineNetworkHits, 0);

      // Signed URL rotation still hits disk cache via stable page index key!
      final rotatedPage0 = cachedChapter.pages[0].copyWith(
        url: 'https://cdn/signed-v2-0.png',
      );
      expect(repo2.images.hasCached(rotatedPage0), isTrue);
      final cachedImg = await repo2.image(rotatedPage0);
      expect(cachedImg.fromCache, isTrue);
      expect(cachedImg.mimeType, 'image/png');
      expect(offlineNetworkHits, 0);

      // forceRefresh invalidates disk entry and fetches fresh image.
      final refreshedImg = await repo2.image(rotatedPage0, forceRefresh: true);
      expect(refreshedImg.fromCache, isFalse);
      expect(refreshedImg.mimeType, 'image/gif');
      expect(refreshedV2Hits, 1);

      await repo2.close();
      await store2.flush();
      store2.dispose();
    },
  );

  test(
    'persists custom loader/transformed images and rejects corrupt HTML disk payloads',
    () async {
      final store1 = SourceCacheStore();
      await store1.initialize(tempDir.path);
      var customLoaderCalls = 0;
      var transformCalls = 0;

      final repo1 = _makeRepo(
        store: store1,
        site: const ComicSite('venera_demo', label: 'Demo'),
        handler: (_) async => http.Response('unused', 404),
        customImageLoader: (page) async {
          customLoaderCalls++;
          return ComicImageBytes(
            page: page,
            bytes: _pngBytes,
            mimeType: 'image/png',
          );
        },
        imageTransform: (value) async {
          transformCalls++;
          return ComicImageBytes(
            page: value.page,
            bytes: _gifBytes,
            mimeType: 'image/gif',
          );
        },
      );
      await repo1.ensureReady();
      const page = ComicImage(
        site: ComicSite('venera_demo', label: 'Demo'),
        comicId: 'c1',
        chapterId: 'ep1',
        index: 0,
        url: 'https://img.example/0.png',
      );
      final first = await repo1.image(page);
      expect(first.mimeType, 'image/gif');
      expect(customLoaderCalls, 1);
      expect(transformCalls, 1);
      await store1.flush();
      await repo1.close();
      store1.dispose();

      // Reopen: serves transformed GIF directly from disk without calling loader or transform!
      final store2 = SourceCacheStore();
      await store2.initialize(tempDir.path);
      var loader2Calls = 0;
      final repo2 = _makeRepo(
        store: store2,
        site: const ComicSite('venera_demo', label: 'Demo'),
        handler: (_) async => http.Response('unused', 404),
        customImageLoader: (p) async {
          loader2Calls++;
          return ComicImageBytes(
            page: p,
            bytes: _pngBytes,
            mimeType: 'image/png',
          );
        },
      );
      await repo2.ensureReady();
      final cached = await repo2.image(page);
      expect(cached.fromCache, isTrue);
      expect(cached.mimeType, 'image/gif');
      expect(loader2Calls, 0);

      // Corrupt the cached image file with HTML and verify self-healing recovery.
      repo2.images.clear();
      final imagesDir = Directory('${tempDir.path}/source_cache/images');
      await for (final entity in imagesDir.list()) {
        if (entity is File && entity.path.endsWith('.bin')) {
          await entity.writeAsBytes(utf8.encode('<html>blocked</html>'));
        }
      }
      final recovered = await repo2.image(page);
      expect(recovered.fromCache, isFalse);
      expect(recovered.mimeType, 'image/png');
      expect(loader2Calls, 1);

      await repo2.close();
      await store2.flush();
      store2.dispose();
    },
  );

  test(
    'reading window and shelf bookmarks protect current/next chapter images from byte-quota eviction',
    () async {
      final pngLen = _pngBytes.length;
      final store = SourceCacheStore(defaultMaxImageBytes: pngLen * 2 + 10);
      await store.initialize(tempDir.path);

      final repo = _makeRepo(
        store: store,
        handler: (req) async {
          if (req.url.path == '/api/v3/comic2/book-1') {
            return _json({
              'code': 200,
              'results': {
                'comic': {'path_word': 'book-1', 'name': 'Book 1'},
                'groups': {
                  'default': {'path_word': 'default', 'name': '默认', 'count': 2},
                },
              },
            });
          }
          if (req.url.path.contains('/chapter/')) {
            final segments = req.url.pathSegments;
            final comicSeg = segments[segments.length - 3];
            final cid = segments.last;
            return _json({
              'code': 200,
              'results': {
                'chapter': {
                  'uuid': cid,
                  'name': cid,
                  'comic_path_word': comicSeg,
                  'size': 1,
                  'contents': [
                    {'url': 'https://cdn/$comicSeg-$cid-0.png'},
                  ],
                  'words': [0],
                },
              },
            });
          }
          return http.Response.bytes(
            _pngBytes,
            200,
            headers: const {'content-type': 'image/png'},
          );
        },
      );
      await repo.ensureReady();
      final detail = await repo.detail('book-1');
      await repo.toggleBookmark(detail);
      repo.updateReadingWindow('book-1', ['ch-1', 'ch-2']);

      final ch1 = await repo.chapter('book-1', 'ch-1');
      final ch2 = await repo.chapter('book-1', 'ch-2');
      final chOther = await repo.chapter('other-book', 'ch-x');
      await repo.image(chOther.pages.single);
      await repo.image(ch1.pages.single);
      // Writing ch2 image exceeds 2-image budget, so unpinned other-book image must be evicted first.
      await repo.image(ch2.pages.single);
      await store.flush();

      repo.images.clear();
      expect(repo.images.hasCached(ch1.pages.single), isTrue);
      expect(repo.images.hasCached(ch2.pages.single), isTrue);
      expect(repo.images.hasCached(chOther.pages.single), isFalse);

      // Removing bookmark unpins from shelf; removing history drops recent pin too.
      final bookKey = SourceCacheStore.comicBookKey('copy', 'book-1');
      expect(store.pinnedShelfBooks, contains(bookKey));
      await repo.removeBookmark('book-1');
      await store.flush();
      expect(store.pinnedShelfBooks, isNot(contains(bookKey)));
      await repo.removeHistory('book-1');
      await store.flush();
      expect(store.isBookPinned(bookKey), isFalse);

      await repo.close();
      await store.flush();
      store.dispose();
    },
  );

  test(
    'ComicReaderCubit prefetches next chapter metadata & first 2 pages, cancels on close, and ignores challenges silently',
    () async {
      final store = SourceCacheStore();
      await store.initialize(tempDir.path);
      final presenter = _RecordingPresenter();
      final requestedUrls = <String>[];
      var challengeNextChapter = false;

      final repo = _makeRepo(
        store: store,
        presenter: presenter,
        handler: (req) async {
          requestedUrls.add(req.url.path);
          if (req.url.path == '/api/v3/comic/book-1/chapter/ch-1') {
            return _json({
              'code': 200,
              'results': {
                'chapter': {
                  'uuid': 'ch-1',
                  'name': '第1话',
                  'comic_path_word': 'book-1',
                  'next': 'ch-2',
                  'size': 1,
                  'contents': [
                    {'url': 'https://cdn/ch1-0.png'},
                  ],
                  'words': [0],
                },
              },
            });
          }
          if (req.url.path == '/api/v3/comic/book-1/chapter/ch-2') {
            if (challengeNextChapter) {
              return http.Response(
                '<html><title>Just a moment...</title></html>',
                403,
                headers: const {'content-type': 'text/html'},
              );
            }
            return _json({
              'code': 200,
              'results': {
                'chapter': {
                  'uuid': 'ch-2',
                  'name': '第2话',
                  'comic_path_word': 'book-1',
                  'prev': 'ch-1',
                  'size': 3,
                  'contents': [
                    {'url': 'https://cdn/ch2-0.png'},
                    {'url': 'https://cdn/ch2-1.png'},
                    {'url': 'https://cdn/ch2-2.png'},
                  ],
                  'words': [0, 1, 2],
                },
              },
            });
          }
          return http.Response.bytes(
            _pngBytes,
            200,
            headers: const {'content-type': 'image/png'},
          );
        },
      );
      await repo.ensureReady();
      const detail = ComicDetail(
        comic: ComicSummary(
          site: ComicSite.copy,
          pathWord: 'book-1',
          title: 'Book 1',
          coverUrl: '',
        ),
      );
      const chapters = [
        ComicChapter(
          site: ComicSite.copy,
          comicId: 'book-1',
          id: 'ch-1',
          groupId: 'default',
          index: 0,
          name: '第1话',
        ),
        ComicChapter(
          site: ComicSite.copy,
          comicId: 'book-1',
          id: 'ch-2',
          groupId: 'default',
          index: 1,
          name: '第2话',
        ),
      ];

      final cubit = ComicReaderCubit(
        repository: repo,
        detail: detail,
        initialChapterId: 'ch-1',
        chaptersFallback: chapters,
        nextChapterPrefetchDelay: const Duration(milliseconds: 20),
        nextChapterPrefetchStepDelay: Duration.zero,
        nextChapterPrefetchPages: 2,
      );
      await cubit.loadChapter();
      for (var i = 0; i < 100; i++) {
        if (repo.hasCachedChapter('book-1', 'ch-2') &&
            requestedUrls.contains('/ch2-1.png')) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      expect(repo.hasCachedChapter('book-1', 'ch-2'), isTrue);
      expect(requestedUrls, contains('/ch2-0.png'));
      expect(requestedUrls, contains('/ch2-1.png'));
      expect(requestedUrls, isNot(contains('/ch2-2.png')));

      // Refreshing current chapter invalidates both chapter metadata and its disk images.
      await cubit.loadChapter(refresh: true);
      await cubit.close();

      // Now test challenge silence and immediate close cancellation.
      await store.clearChapters();
      await store.clearImages();
      requestedUrls.clear();
      challengeNextChapter = true;

      final cubit2 = ComicReaderCubit(
        repository: repo,
        detail: detail,
        initialChapterId: 'ch-1',
        chaptersFallback: chapters,
        nextChapterPrefetchDelay: const Duration(milliseconds: 20),
        nextChapterPrefetchStepDelay: Duration.zero,
        nextChapterPrefetchPages: 2,
      );
      await cubit2.loadChapter();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(cubit2.state.error, isNull);
      expect(cubit2.state.prefetchPausedIssue, isNull);
      expect(presenter.calls, 0);
      await cubit2.close();

      // Closing before timer fires cancels prefetch without making network calls.
      requestedUrls.clear();
      challengeNextChapter = false;
      final cubit3 = ComicReaderCubit(
        repository: repo,
        detail: detail,
        initialChapterId: 'ch-1',
        chaptersFallback: chapters,
        nextChapterPrefetchDelay: const Duration(milliseconds: 80),
        nextChapterPrefetchStepDelay: Duration.zero,
      );
      await cubit3.loadChapter();
      await cubit3.close();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(requestedUrls, isNot(contains('/api/v3/comic/book-1/chapter/ch-2')));

      await repo.close();
      await store.flush();
      store.dispose();
    },
  );

  test(
    'isolates novels vs comics, account scopes, and live RAM invalidation on disk clear',
    () async {
      final store = SourceCacheStore();
      await store.initialize(tempDir.path);

      final repo = _makeRepo(
        store: store,
        handler: (req) async {
          if (req.url.path == '/api/v3/comic2/1') {
            return _json({
              'code': 200,
              'results': {
                'comic': {'path_word': '1', 'name': '漫画一号'},
                'groups': {
                  'default': {'path_word': 'default', 'name': '默认', 'count': 1},
                },
              },
            });
          }
          if (req.url.path == '/api/v3/comic/1/chapter/c1') {
            return _json({
              'code': 200,
              'results': {
                'chapter': {
                  'uuid': 'c1',
                  'name': '第1话',
                  'comic_path_word': '1',
                  'size': 1,
                  'contents': [
                    {'url': 'https://cdn/1.png'},
                  ],
                  'words': [0],
                },
              },
            });
          }
          return http.Response.bytes(
            _pngBytes,
            200,
            headers: const {'content-type': 'image/png'},
          );
        },
      );
      await repo.ensureReady();
      // Write a novel entry with the same raw IDs ('1', 'c1') into SourceCacheStore.
      await store.writeDetail(
        source: SourceId.bili,
        scope: 'public',
        bookId: '1',
        detail: const SourceBookDetail(
          NovelInfo(
            title: '轻小说一号',
            author: '作者',
            status: '',
            finUpdate: '',
            imgUrl: '',
            introduce: '',
            tags: [],
            heat: '',
            trending: '',
            isAnimated: false,
          ),
          [],
        ),
      );
      await repo.detail('1');
      final ch = await repo.chapter('1', 'c1');
      await repo.image(ch.pages.single);
      await store.flush();

      final novelDetail = await store.readDetail(
        source: SourceId.bili,
        scope: 'public',
        bookId: '1',
      );
      expect(novelDetail?.info.title, '轻小说一号');
      expect(repo.peekDetail('1')?.comic.title, '漫画一号');

      // Clearing details/chapters/images propagates to live ComicRepository RAM caches.
      await store.clearDetails();
      expect(repo.peekDetail('1'), isNull);
      await store.clearChapters();
      expect(repo.peekChapter('1', 'c1'), isNull);
      await store.clearImages();
      final reloadedCh = await repo.chapter('1', 'c1');
      expect(repo.images.peek(reloadedCh.pages.single), isNull);

      // Account logout synchronously invalidates peekDetail and clears source disk scope.
      await repo.detail('1');
      await store.flush();
      expect(repo.peekDetail('1'), isNotNull);
      await repo.account.logout();
      expect(repo.peekDetail('1'), isNull);
      await store.flush();
      expect(store.stats().detailCount, 0);

      await repo.close();
      await store.flush();
      store.dispose();
    },
  );

  testWidgets(
    'CacheSettingsPage reflects comic stats and clears comic caches',
    timeout: const Timeout(Duration(seconds: 30)),
    (tester) async {
      final store = SourceCacheStore.instance;
      late ComicRepository repo;
      await tester.runAsync(() async {
        await store.initialize(tempDir.path);
        repo = _makeRepo(
          store: store,
          handler: (req) async {
            if (req.url.path == '/api/v3/comic2/1') {
              return _json({
                'code': 200,
                'results': {
                  'comic': {'path_word': '1', 'name': '漫画一号'},
                  'groups': {
                    'default': {
                      'path_word': 'default',
                      'name': '默认',
                      'count': 1,
                    },
                  },
                },
              });
            }
            if (req.url.path == '/api/v3/comic/1/chapter/c1') {
              return _json({
                'code': 200,
                'results': {
                  'chapter': {
                    'uuid': 'c1',
                    'name': '第1话',
                    'comic_path_word': '1',
                    'size': 1,
                    'contents': [
                      {'url': 'https://cdn/1.png'},
                    ],
                    'words': [0],
                  },
                },
              });
            }
            return http.Response.bytes(
              _pngBytes,
              200,
              headers: const {'content-type': 'image/png'},
            );
          },
        );
        await repo.ensureReady();
        final d = await repo.detail('1');
        await repo.toggleBookmark(d);
        final c = await repo.chapter('1', 'c1');
        await repo.image(c.pages.single);
        await store.flush();
      });

      await tester.pumpWidget(const MaterialApp(home: CacheSettingsPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(store.stats().detailCount, 1);
      expect(store.stats().chapterCount, 1);
      expect(store.stats().imageCount, 1);
      expect(store.stats().pinnedBookCount, 1);

      await tester.ensureVisible(find.text('清除全部缓存'));
      await tester.tap(find.text('清除全部缓存'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('清除'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 50; i++) {
        if (store.stats().totalBytes == 0) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 5));

      expect(tester.takeException(), isNull);
      expect(store.stats().detailCount, 0);
      expect(store.stats().chapterCount, 0);
      expect(store.stats().imageCount, 0);
      expect(repo.peekDetail('1'), isNull);

      await tester.runAsync(() => repo.close());
    },
  );

  test(
    'ComicRepository keeps 70-page and multiple 30-page chapters cached in memory',
    () async {
      final store = SourceCacheStore();
      var calls = 0;
      http.Response chapterPayload(String id, int pageCount) => _json({
        'code': 200,
        'results': {
          'chapter': {
            'uuid': id,
            'name': id,
            'comic_path_word': 'long-book',
            'size': pageCount,
            'contents': [
              for (var i = 0; i < pageCount; i++)
                {'url': 'https://cdn/$id-$i.png'},
            ],
            'words': [for (var i = 0; i < pageCount; i++) i],
          },
        },
      });
      final repo = _makeRepo(
        store: store,
        handler: (req) async {
          calls++;
          if (req.url.path.endsWith('/ch-70')) {
            return chapterPayload('ch-70', 70);
          }
          final id = req.url.pathSegments.last;
          return chapterPayload(id, 30);
        },
      );
      await repo.ensureReady();

      await repo.chapter('long-book', 'ch-70');
      await repo.chapter('long-book', 'ch-a');
      await repo.chapter('long-book', 'ch-b');
      await repo.chapter('long-book', 'ch-c');
      expect(calls, 4);

      await repo.chapter('long-book', 'ch-70');
      await repo.chapter('long-book', 'ch-a');
      await repo.chapter('long-book', 'ch-b');
      await repo.chapter('long-book', 'ch-c');
      expect(calls, 4);

      await repo.close();
      store.dispose();
    },
  );

  test('a stale image stays invalid after 129 page invalidations', () async {
    final store = SourceCacheStore();
    await store.initialize(tempDir.path);
    addTearDown(store.dispose);
    final started = Completer<void>();
    final gate = Completer<void>();
    final repo = _makeRepo(
      store: store,
      customImageLoader: (page) async {
        if (!started.isCompleted) {
          started.complete();
          await gate.future;
        }
        return ComicImageBytes(
          page: page,
          bytes: _pngBytes,
          mimeType: 'image/png',
          fromCache: false,
        );
      },
      handler: (_) async => http.Response('unused', 404),
    );
    addTearDown(repo.close);
    await repo.ensureReady();
    ComicImage page(int index) => ComicImage(
      site: ComicSite.copy,
      comicId: 'book',
      chapterId: 'ch',
      index: index,
      url: 'https://cdn/$index.png',
    );

    final old = repo.images.load(page(0));
    await started.future;
    await repo.images.load(page(0), forceRefresh: true);
    for (var i = 0; i < 129; i++) {
      repo.images.invalidate(page(i));
    }
    await store.flush();
    gate.complete();
    await old;
    await store.flush();
    expect(repo.images.peek(page(0)), isNull);
    expect(repo.images.hasCached(page(0)), isFalse);
  });

  test(
    'forceRefresh on pageA does not block concurrent pageB from caching, and invalidateChapter blocks stale writes',
    () async {
      final store = SourceCacheStore();
      await store.initialize(tempDir.path);
      final pageBGate = Completer<void>();
      final pageBStarted = Completer<void>();
      final staleGate = Completer<void>();
      final staleStarted = Completer<void>();
      var pageBLoads = 0;
      var staleLoads = 0;

      final repo = _makeRepo(
        store: store,
        customImageLoader: (page) async {
          if (page.index == 1 && page.chapterId == 'ch-1') {
            pageBLoads++;
            if (!pageBStarted.isCompleted) pageBStarted.complete();
            await pageBGate.future;
          }
          if (page.chapterId == 'ch-stale') {
            staleLoads++;
            if (!staleStarted.isCompleted) staleStarted.complete();
            await staleGate.future;
          }
          return ComicImageBytes(
            page: page,
            bytes: _pngBytes,
            mimeType: 'image/png',
            fromCache: false,
          );
        },
        handler: (_) async => http.Response('unused', 404),
      );
      await repo.ensureReady();

      const pageA = ComicImage(
        site: ComicSite.copy,
        comicId: 'c1',
        chapterId: 'ch-1',
        index: 0,
        url: 'https://cdn/a.png',
      );
      const pageB = ComicImage(
        site: ComicSite.copy,
        comicId: 'c1',
        chapterId: 'ch-1',
        index: 1,
        url: 'https://cdn/b.png',
      );
      const stalePage = ComicImage(
        site: ComicSite.copy,
        comicId: 'c1',
        chapterId: 'ch-stale',
        index: 0,
        url: 'https://cdn/stale.png',
      );

      // Start pageB load, then forceRefresh pageA while pageB is still in flight.
      final futureB = repo.images.load(pageB);
      await pageBStarted.future;
      await repo.images.load(pageA, forceRefresh: true);
      pageBGate.complete();
      await futureB;
      await store.flush();

      expect(repo.images.peek(pageB), isNotNull);
      expect(repo.images.hasCached(pageB), isTrue);
      expect(
        store.hasComicImageSync(
          siteId: ComicSite.copy.id,
          scope: repo.diskCacheScope,
          imageKey: SourceCacheStore.comicPageImageKey('c1', 'ch-1', 1),
        ),
        isTrue,
      );
      expect(pageBLoads, 1);

      // Start a load in ch-stale, invalidate ch-stale mid-flight, then finish it.
      final futureStale = repo.images.load(stalePage);
      await staleStarted.future;
      await repo.images.invalidateChapter('c1', 'ch-stale');
      for (var i = 0; i < 128; i++) {
        await repo.images.invalidateChapter('c1', 'other-$i');
      }
      staleGate.complete();
      await futureStale;
      await store.flush();

      expect(staleLoads, 1);
      expect(repo.images.peek(stalePage), isNull);
      expect(
        store.hasComicImageSync(
          siteId: ComicSite.copy.id,
          scope: repo.diskCacheScope,
          imageKey: SourceCacheStore.comicPageImageKey('c1', 'ch-stale', 0),
        ),
        isFalse,
      );

      await repo.close();
      store.dispose();
    },
  );

  test(
    'account switch mid-load keeps valid disk cache intact and skips stale RAM/disk writes',
    () async {
      final readGate = Completer<Uint8List?>();
      var reads = 0;
      var writes = 0;
      var removals = 0;
      final store = _GatedComicImageStore(
        onRead: () => readGate.future,
        onWrite: () => writes++,
        onRemove: () => removals++,
      );
      addTearDown(store.dispose);

      var generation = 0;
      final netGate = Completer<void>();
      final client = MockClient((request) async {
        await netGate.future;
        return http.Response.bytes(
          _pngBytes,
          200,
          headers: const {'content-type': 'image/png'},
        );
      });
      final images = ComicImageRepository(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(clientFactory: () => client),
        accountGeneration: () => generation,
        diskCache: store,
        diskScope: () => 'scope-$generation',
      );
      final page = const ComicImage(
        site: ComicSite.copy,
        comicId: 'c1',
        chapterId: 'ch1',
        index: 0,
        url: 'https://img.example/0.png',
      );

      // 1) Disk hit completed after accountGeneration changed: must NOT delete disk entry or populate RAM.
      final diskLoad = images.load(page);
      generation = 1;
      reads++;
      readGate.complete(_pngBytes);
      final diskResult = await diskLoad;
      expect(diskResult.fromCache, isTrue);
      expect(reads, 1);
      expect(removals, 0);
      expect(images.peek(page), isNull);

      // 2) Network load completed after accountGeneration changed: must NOT write disk or RAM.
      final netLoad = images.load(page);
      generation = 2;
      netGate.complete();
      await netLoad;
      expect(writes, 0);
      expect(images.peek(page), isNull);
    },
  );

  test(
    'clearDetails/clearChapters block stale writes and catalogForResume stops at safety cap',
    () async {
      final store = SourceCacheStore();
      await store.initialize(tempDir.path);
      addTearDown(store.dispose);

      final detailGate = Completer<void>();
      final chapterGate = Completer<void>();
      final detailStarted = Completer<void>();
      final chapterStarted = Completer<void>();
      var catalogRequests = 0;

      final repo = _makeRepo(
        store: store,
        handler: (request) async {
          final path = request.url.path;
          if (path.endsWith('/comic2/c-epoch')) {
            if (!detailStarted.isCompleted) detailStarted.complete();
            await detailGate.future;
            return _json({
              'code': 200,
              'results': {
                'comic': {
                  'uuid': 'c-epoch-id',
                  'path_word': 'c-epoch',
                  'name': 'Epoch Comic',
                  'cover': 'https://img.example/cover.png',
                },
                'groups': {
                  'default': {'name': '默认', 'path_word': 'default', 'count': 1},
                },
              },
            });
          }
          if (path.contains('/chapter/ch-epoch') ||
              path.contains('/chapter2/ch-epoch')) {
            if (!chapterStarted.isCompleted) chapterStarted.complete();
            await chapterGate.future;
            return _json({
              'code': 200,
              'results': {
                'chapter': {
                  'uuid': 'ch-epoch',
                  'name': '第1话',
                  'comic_path_word': 'c-epoch',
                  'size': 1,
                  'contents': [
                    {'url': 'https://img.example/p0.png'},
                  ],
                  'words': [0],
                },
              },
            });
          }
          if (path.contains('/group/default/chapters')) {
            catalogRequests++;
            final offset =
                int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;
            return _json({
              'code': 200,
              'results': {
                'total': 999999,
                'limit': 1,
                'offset': offset,
                'list': [
                  {
                    'uuid': 'ch-$offset',
                    'name': '第${offset + 1}话',
                    'size': 1,
                    'index': offset,
                  },
                ],
              },
            });
          }
          return _json({'code': 200, 'results': {}});
        },
      );
      addTearDown(repo.close);

      final detailFuture = repo.detail('c-epoch');
      await detailStarted.future;
      await store.clearDetails();
      detailGate.complete();
      await detailFuture;
      await store.flush();
      expect(
        store.readComicDetailBundleSync(
          siteId: ComicSite.copy.id,
          scope: repo.diskCacheScope,
          comicId: 'c-epoch',
          site: ComicSite.copy,
        ),
        isNull,
      );

      final chapterFuture = repo.chapter('c-epoch', 'ch-epoch');
      await chapterStarted.future;
      await store.clearChapters();
      chapterGate.complete();
      await chapterFuture;
      await store.flush();
      expect(
        store.hasComicChapterSync(
          siteId: ComicSite.copy.id,
          scope: repo.diskCacheScope,
          comicId: 'c-epoch',
          chapterId: 'ch-epoch',
        ),
        isFalse,
      );

      await expectLater(
        repo.catalogForResume('c-cap', chapterId: 'never-found'),
        throwsA(isA<ComicException>()),
      );
      expect(catalogRequests, 200);
    },
  );
}

class _GatedComicImageStore extends SourceCacheStore {
  _GatedComicImageStore({
    required this.onRead,
    required this.onWrite,
    required this.onRemove,
  });

  final Future<Uint8List?> Function() onRead;
  final VoidCallback onWrite;
  final VoidCallback onRemove;
  var _firstRead = true;

  @override
  bool get isInitialized => true;

  @override
  Future<Uint8List?> readComicImage({
    required String siteId,
    required String scope,
    required String imageKey,
  }) async {
    if (_firstRead) {
      _firstRead = false;
      return onRead();
    }
    return null;
  }

  @override
  Future<void> writeComicImage({
    required String siteId,
    required String scope,
    required String imageKey,
    required Uint8List bytes,
  }) async {
    onWrite();
  }

  @override
  Future<void> removeComicImage({
    required String siteId,
    required String scope,
    required String imageKey,
  }) async {
    onRemove();
  }
}
