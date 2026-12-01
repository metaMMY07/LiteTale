import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/pages/novel/novel_info_cubit.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/reader_chapter_prefetch.dart';
import 'package:wild/services/reader_images.dart';
import 'package:wild/services/source_cache_store.dart';
import 'package:wild/settings/source_settings_page.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as api;
import 'package:wild/src/rust/api/wenku8.dart'
    show PageStatsNovelCover, ReadingHistory;
import 'package:wild/src/rust/frb_generated.dart';
import 'package:wild/src/rust/wenku8/models.dart';

import 'support/epub_fixture.dart';

class _MockRustApi extends Fake implements RustLibApi {
  final Map<String, String> properties = {};

  @override
  Future<String> crateApiDatabaseLoadProperty({required String key}) async =>
      properties[key] ?? '';

  @override
  Future<void> crateApiDatabaseSaveProperty({
    required String key,
    required String value,
  }) async {
    properties[key] = value;
  }

  @override
  Future<ReadingHistory?> crateApiWenku8NovelHistoryById({
    required String novelId,
  }) async => null;

  @override
  Future<void> crateApiWenku8DeleteHistoryByNovelId({
    required String novelId,
  }) async {}

  @override
  Future<void> crateApiWenku8CleanAllWebCache() async {}
}

class _FakeBookSource extends Fake implements BookSource {
  _FakeBookSource(this.id, {required this.detailBuilder, this.chapterBuilder});

  @override
  final SourceId id;
  SourceBookDetail Function(String bookId) detailBuilder;
  Future<SourceChapter> Function(String bookId, String chapterId)?
  chapterBuilder;
  int detailCalls = 0;
  int chapterCalls = 0;
  final List<String> fetchedChapters = [];

  @override
  Future<SourceBookDetail> detail(String bookId) async {
    detailCalls++;
    return detailBuilder(bookId);
  }

  @override
  Future<SourceChapter> chapter(String bookId, String chapterId) async {
    chapterCalls++;
    fetchedChapters.add(chapterId);
    if (chapterBuilder != null) return chapterBuilder!(bookId, chapterId);
    return SourceChapter('正文:$chapterId');
  }

  @override
  Future<List<HomeBlock>> discover() async => const [];

  @override
  Future<PageStatsNovelCover> search(String keyword, String type, int page) =>
      throw UnimplementedError();
}

SourceBookDetail _sampleDetail(String bookId, {int chapterCount = 6}) =>
    SourceBookDetail(
      NovelInfo(
        title: '无职转生-$bookId',
        author: '理不尽な孫の手',
        status: '连载中',
        finUpdate: '2026-12-01',
        imgUrl: 'https://example.org/cover/$bookId.png',
        introduce: '简介内容',
        tags: const ['奇幻'],
        heat: '100',
        trending: '50',
        isAnimated: true,
      ),
      [
        Volume(
          id: '$bookId:v1',
          title: '第一卷',
          chapters: [
            for (var i = 1; i <= chapterCount; i++)
              Chapter(
                title: '第$i章',
                url: 'https://example.org/$bookId/$i.html',
                aid: bookId,
                cid: '$bookId:$i',
              ),
          ],
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SourceCacheStore persistence & eviction', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('litetale_cache_test_');
    });

    tearDown(() async {
      await SourceCacheStore.instance.flush().timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
      api.debugResetSourceReadCaches();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('persists detail across store restarts and expires unpinned after 7d', () async {
      var now = DateTime(2026, 12, 1, 10, 0);
      final store1 = SourceCacheStore(now: () => now);
      await store1.initialize(tempDir.path);
      final detail = _sampleDetail('bili:101');
      await store1.writeDetail(
        source: SourceId.bili,
        scope: 'public',
        bookId: 'bili:101',
        detail: detail,
      );
      await store1.flush();

      // Reopen store at same root (simulates cold restart).
      final store2 = SourceCacheStore(now: () => now);
      await store2.initialize(tempDir.path);
      final restored = await store2.readDetail(
        source: SourceId.bili,
        scope: 'public',
        bookId: 'bili:101',
      );
      expect(restored?.info.title, '无职转生-bili:101');
      expect(restored?.volumes.single.chapters.length, 6);

      // Pin another book on the shelf; advance 8 days -> unpinned expires, pinned survives.
      await store2.writeDetail(
        source: SourceId.huanmeng,
        scope: 'public',
        bookId: 'hm:202',
        detail: _sampleDetail('hm:202'),
      );
      await store2.pinShelfBook('hm:202');
      now = now.add(const Duration(days: 8));
      final store3 = SourceCacheStore(now: () => now);
      await store3.initialize(tempDir.path);
      expect(
        await store3.readDetail(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:101',
        ),
        isNull,
      );
      expect(
        (await store3.readDetail(
          source: SourceId.huanmeng,
          scope: 'public',
          bookId: 'hm:202',
        ))?.info.title,
        '无职转生-hm:202',
      );
    });

    test('protects sliding window chapters and evicts old unpinned chapters by LRU', () async {
      var now = DateTime(2026, 12, 1, 10, 0);
      final store = SourceCacheStore(
        now: () => now,
        maxChapterBytes: 400,
      );
      await store.initialize(tempDir.path);
      await store.pinShelfBook('bili:1');
      await store.updateReadingWindow('bili:1', ['bili:1:2', 'bili:1:3']);

      // Write protected chapter first (older timestamp), then unpinned chapters.
      await store.writeChapter(
        source: SourceId.bili,
        scope: 'public',
        bookId: 'bili:1',
        chapterId: 'bili:1:2',
        chapter: SourceChapter('A' * 60),
      );
      now = now.add(const Duration(minutes: 1));
      await store.writeChapter(
        source: SourceId.bili,
        scope: 'public',
        bookId: 'bili:1',
        chapterId: 'bili:1:1', // outside window
        chapter: SourceChapter('B' * 120),
      );
      now = now.add(const Duration(minutes: 1));
      await store.writeChapter(
        source: SourceId.huanmeng,
        scope: 'public',
        bookId: 'hm:99', // unpinned
        chapterId: 'hm:99:1',
        chapter: SourceChapter('C' * 180),
      );
      now = now.add(const Duration(minutes: 1));
      // Writing another large chapter pushes total > maxChapterBytes (400).
      // Oldest unpinned/out-of-window ('bili:1:1') must be evicted before protected 'bili:1:2'.
      await store.writeChapter(
        source: SourceId.bili,
        scope: 'public',
        bookId: 'bili:1',
        chapterId: 'bili:1:3',
        chapter: SourceChapter('D' * 120),
      );

      expect(
        (await store.readChapter(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:1',
          chapterId: 'bili:1:2',
        ))?.content,
        'A' * 60,
      );
      expect(
        (await store.readChapter(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:1',
          chapterId: 'bili:1:3',
        ))?.content,
        'D' * 120,
      );
      expect(
        await store.readChapter(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:1',
          chapterId: 'bili:1:1',
        ),
        isNull,
      );
      expect(
        await store.readChapter(
          source: SourceId.huanmeng,
          scope: 'public',
          bookId: 'hm:99',
          chapterId: 'hm:99:1',
        ),
        isNull,
      );
    });

    test('forgetting un-shelved recent book purges its chapters immediately', () async {
      final store = SourceCacheStore();
      await store.initialize(tempDir.path);
      await store.touchRecentBook('hm:55');
      await store.writeChapter(
        source: SourceId.huanmeng,
        scope: 'public',
        bookId: 'hm:55',
        chapterId: 'hm:55:1',
        chapter: const SourceChapter('第1章正文'),
      );
      expect(store.isBookPinned('hm:55'), isTrue);
      await store.forgetRecentBook('hm:55');
      expect(store.isBookPinned('hm:55'), isFalse);
      expect(
        await store.readChapter(
          source: SourceId.huanmeng,
          scope: 'public',
          bookId: 'hm:55',
          chapterId: 'hm:55:1',
        ),
        isNull,
      );
    });

    test('ReaderImageRepository caches valid images on disk and removes on invalidate', () async {
      final store = SourceCacheStore();
      await store.initialize(tempDir.path);
      var requests = 0;
      final repo = ReaderImageRepository(
        diskCache: store,
        client: MockClient((_) async {
          requests++;
          return http.Response.bytes(epubFixturePng(), 200);
        }),
      );
      const ref = ReaderImageRef(
        source: SourceId.bili,
        url: 'https://example.org/illust1.png',
      );

      final first = await repo.read(ref);
      expect(requests, 1);

      // Fresh memory repository still hits disk without network.
      final repo2 = ReaderImageRepository(
        diskCache: store,
        client: MockClient((_) async {
          requests++;
          return http.Response('unexpected', 500);
        }),
      );
      final fromDisk = await repo2.read(ref);
      expect(fromDisk.bytes, first.bytes);
      expect(requests, 1);

      // Explicit invalidate drops both memory and disk cache.
      repo2.invalidate(ref);
      await store.flush();
      expect(
        await store.readImage(
          source: SourceId.bili,
          scope: 'public',
          url: ref.url,
        ),
        isNull,
      );
    });
  });

  group('Detail reuse, bookshelf pin, and window prefetch integration', () {
    late Directory tempDir;
    final rustApi = _MockRustApi();

    setUpAll(() => RustLib.initMock(api: rustApi));
    tearDownAll(RustLib.dispose);

    setUp(() async {
      rustApi.properties.clear();
      tempDir = await Directory.systemTemp.createTemp('litetale_api_cache_');
      await SourceCacheStore.instance.initialize(tempDir.path);
    });

    tearDown(() async {
      await SourceCacheStore.instance.flush().timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
      api.debugResetSourceReadCaches();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('NovelInfoCubit opens cached detail immediately and supports manual refresh', () async {
      final prevSource = activeSource.value;
      activeSource.value = SourceId.bili;
      addTearDown(() => activeSource.value = prevSource);
      final original = api.bookSources[SourceId.bili]!;
      var version = 1;
      final fake = _FakeBookSource(
        SourceId.bili,
        detailBuilder: (id) {
          final base = _sampleDetail(id, chapterCount: version == 1 ? 3 : 4);
          return base;
        },
      );
      api.bookSources[SourceId.bili] = fake;
      addTearDown(() => api.bookSources[SourceId.bili] = original);

      final cubit1 = NovelInfoCubit('bili:77');
      addTearDown(cubit1.close);
      await cubit1.load();
      expect(fake.detailCalls, 1);
      expect((cubit1.state as NovelInfoLoaded).volumes.single.chapters.length, 3);

      // Second open reuses cached detail without calling source.detail again.
      final cubit2 = NovelInfoCubit('bili:77');
      addTearDown(cubit2.close);
      await cubit2.load();
      expect(fake.detailCalls, 1);
      expect((cubit2.state as NovelInfoLoaded).volumes.single.chapters.length, 3);

      // Manual refresh fetches updated catalog while keeping book loaded.
      version = 2;
      final error = await cubit2.refreshDetail();
      expect(error, isNull);
      expect(fake.detailCalls, 2);
      expect((cubit2.state as NovelInfoLoaded).volumes.single.chapters.length, 4);
    });

    test('addBookshelf caches & pins detail only without fetching chapters', () async {
      final original = api.bookSources[SourceId.huanmeng]!;
      final fake = _FakeBookSource(
        SourceId.huanmeng,
        detailBuilder: (id) => _sampleDetail(id, chapterCount: 5),
      );
      api.bookSources[SourceId.huanmeng] = fake;
      addTearDown(() => api.bookSources[SourceId.huanmeng] = original);

      await api.addBookshelf(aid: 'hm:88');
      expect(fake.detailCalls, 1);
      expect(fake.chapterCalls, 0);
      expect(SourceCacheStore.instance.isBookPinned('hm:88'), isTrue);
      expect(SourceCacheStore.instance.stats().chapterCount, 0);

      await api.deleteBookcase(bid: 'hm:88');
      expect(SourceCacheStore.instance.isBookPinned('hm:88'), isFalse);
    });

    testWidgets('ReaderChapterPrefetch serially preloads window and skips cached chapters', (
      tester,
    ) async {
      final cached = <String>{'hm:1:2'};
      final fetched = <String>[];
      final windows = <List<String>>[];
      final p = ReaderChapterPrefetch(
        ({required aid, required cid, required isCurrent}) async {
          fetched.add(cid);
          cached.add(cid);
        },
        windowAhead: 3,
        windowBehind: 2,
        stepDelay: const Duration(milliseconds: 500),
        isCached: (_, cid) => cached.contains(cid),
        onWindowPlanned: (_, window) => windows.add(window),
      );
      final volumes = _sampleDetail('hm:1', chapterCount: 6).volumes;

      p.schedule(aid: 'hm:1', cid: 'hm:1:1', volumes: volumes, isCurrent: () => true);
      expect(windows.single, ['hm:1:1', 'hm:1:2', 'hm:1:3', 'hm:1:4']);

      await tester.pump(const Duration(milliseconds: 900));
      expect(fetched, ['hm:1:3']); // skipped cached hm:1:2 immediately
      await tester.pump(const Duration(milliseconds: 500));
      expect(fetched, ['hm:1:3', 'hm:1:4']);

      // Advancing to chapter 2 keeps [1, 2, 3, 4, 5] and only fetches hm:1:5.
      p.schedule(aid: 'hm:1', cid: 'hm:1:2', volumes: volumes, isCurrent: () => true);
      expect(windows.last, ['hm:1:1', 'hm:1:2', 'hm:1:3', 'hm:1:4', 'hm:1:5']);
      await tester.pump(const Duration(milliseconds: 900));
      expect(fetched, ['hm:1:3', 'hm:1:4', 'hm:1:5']);
      p.cancel();
    });

    test('foreground read cancels in-flight background prefetch', () async {
      final original = api.bookSources[SourceId.bili]!;
      final gate = Completer<SourceChapter>();
      var cancelledDuringPrefetch = false;
      final fake = _FakeBookSource(
        SourceId.bili,
        detailBuilder: (id) => _sampleDetail(id),
        chapterBuilder: (aid, cid) async {
          if (cid == 'bili:30:2') {
            final req = ReadRequest.current;
            req?.onCancel((_) => cancelledDuringPrefetch = true);
            return gate.future;
          }
          return const SourceChapter('章节3正文');
        },
      );
      api.bookSources[SourceId.bili] = fake;
      addTearDown(() => api.bookSources[SourceId.bili] = original);

      final prefetchFuture = api.prefetchReaderChapter(
        aid: 'bili:30',
        cid: 'bili:30:2',
        isCurrent: () => true,
      );
      final prefetchError = prefetchFuture.then<Object?>(
        (_) => null,
        onError: (Object error) => error,
      );
      await Future<void>.delayed(Duration.zero);

      final fg = await api.readerChapter(aid: 'bili:30', cid: 'bili:30:3');
      expect(fg.content, '章节3正文');
      expect(cancelledDuringPrefetch, isTrue);

      gate.complete(const SourceChapter('late'));
      expect(await prefetchError, isNotNull);
    });

    testWidgets(
      'CacheSettingsPage renders live stats and clears selected category',
      timeout: const Timeout(Duration(seconds: 30)),
      (tester) async {
      await tester.runAsync(() async {
        await SourceCacheStore.instance.writeDetail(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:5',
          detail: _sampleDetail('bili:5'),
        );
        await SourceCacheStore.instance.writeChapter(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:5',
          chapterId: 'bili:5:1',
          chapter: const SourceChapter('一些正文内容'),
        );
        await SourceCacheStore.instance.flush();
      });

      await tester.pumpWidget(const MaterialApp(home: CacheSettingsPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('清除接口与详情缓存'), findsOneWidget);
      expect(find.text('清除章节正文缓存'), findsOneWidget);
      expect(find.text('清除封面与插图缓存'), findsOneWidget);
      expect(find.text('图片缓存上限'), findsOneWidget);
      expect(find.text('200 MB'), findsOneWidget);

      await tester.tap(find.text('清除章节正文缓存'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('清除'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 50; i++) {
        if (SourceCacheStore.instance.stats().chapterCount == 0) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 5));

      expect(tester.takeException(), isNull);
      expect(SourceCacheStore.instance.stats().chapterCount, 0);
      expect(SourceCacheStore.instance.stats().detailCount, 1);
    });
  });
}
