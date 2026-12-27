import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
import 'package:wild/sources/rule_book_source.dart';
import 'package:wild/sources/rule_source_registry.dart';
import 'package:wild/sources/rules/rule_source.dart';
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

class _FakeRuleTransport implements RuleSourceTransport {
  _FakeRuleTransport(this.pages);

  final Map<String, String> pages;
  final List<String> visitedPaths = [];

  @override
  Future<RuleSourceHttpResponse> get(
    Uri uri, {
    required Duration timeout,
    required int maxBytes,
  }) async {
    visitedPaths.add(uri.path);
    final body = pages[uri.path] ?? '';
    return RuleSourceHttpResponse(
      statusCode: 200,
      headers: const {'content-type': 'text/html; charset=utf-8'},
      bytes: Uint8List.fromList(utf8.encode(body)),
    );
  }
}

RuleSourceDefinition _ruleDef({
  required String name,
  required String chapterSelector,
}) => RuleSourceDefinition.fromJson({
  'schema': 'litetale-rule-source',
  'schemaVersion': 1,
  'source': {
    'id': 'rule-cache-test',
    'name': name,
    'baseUrl': 'https://rule.example.test',
    'version': '1.0.0',
    'charset': 'utf-8',
  },
  'rules': {
    'detail': {
      'url': '{{bookUrl}}',
      'fields': {
        'title': {'selector': 'css:.title', 'value': 'text'},
        'author': {'selector': 'css:.author', 'value': 'text'},
        'catalogUrl': {
          'selector': 'css:.toc',
          'value': 'attr',
          'attribute': 'href',
        },
      },
    },
    'catalog': {
      'url': '{{tocUrl}}',
      'items': {
        'selector': 'css:$chapterSelector',
        'fields': {
          'title': {'selector': 'css::scope', 'value': 'text'},
          'url': {
            'selector': 'css::scope',
            'value': 'attr',
            'attribute': 'href',
          },
        },
      },
    },
    'content': {
      'url': '{{chapterUrl}}',
      'fields': {
        'content': {'selector': 'css:#content', 'value': 'html'},
      },
    },
  },
});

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

    test(
      'loadBookDetail, readerChapter, and image read succeed when cache directories are unwritable',
      () async {
        final original = api.bookSources[SourceId.bili]!;
        final fake = _FakeBookSource(
          SourceId.bili,
          detailBuilder: (id) => _sampleDetail(id, chapterCount: 2),
        );
        api.bookSources[SourceId.bili] = fake;
        addTearDown(() => api.bookSources[SourceId.bili] = original);

        for (final name in ['details', 'chapters', 'images']) {
          final dir = Directory(
            '${tempDir.path}${Platform.pathSeparator}source_cache${Platform.pathSeparator}$name',
          );
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
          await File(dir.path).writeAsString('unwritable');
        }

        final detail = await api.loadBookDetail(aid: 'bili:901', reuse: true);
        expect(detail.volumes.single.chapters.length, 2);

        final chapter = await api.readerChapter(
          aid: 'bili:901',
          cid: 'bili:901:1',
        );
        expect(chapter.content, '正文:bili:901:1');

        final repo = ReaderImageRepository(
          diskCache: SourceCacheStore.instance,
          client: MockClient(
            (_) async => http.Response.bytes(epubFixturePng(), 200),
          ),
        );
        final image = await repo.read(
          const ReaderImageRef(
            source: SourceId.bili,
            url: 'https://example.org/unwritable.png',
          ),
        );
        expect(image.bytes, epubFixturePng());

        await SourceCacheStore.instance.flush();
        final stats = SourceCacheStore.instance.stats();
        expect(stats.detailCount, 0);
        expect(stats.chapterCount, 0);
        expect(stats.imageCount, 0);
      },
    );

    test(
      'replacing a rule source invalidates stale RAM and disk caches',
      () async {
        final v1 = _ruleDef(name: '规则源', chapterSelector: '.ch-v1 a');
        final v1Renamed = v1.withIdentity(name: '改名不改规则');
        final v2 = _ruleDef(name: '规则源', chapterSelector: '.ch-v2 a');

        expect(v1Renamed.ruleFingerprint, v1.ruleFingerprint);
        expect(v2.ruleFingerprint, isNot(v1.ruleFingerprint));

        final transport = _FakeRuleTransport({
          '/book/1':
              '<h1 class="title">测试书</h1><p class="author">作者</p><a class="toc" href="/catalog/1">目录</a>',
          '/catalog/1':
              '<ul class="ch-v1"><li><a href="/c/1">第1章</a></li><li><a href="/c/2">第2章</a></li><li><a href="/c/3">第3章</a></li></ul>'
              '<ul class="ch-v2"><li><a href="/c/1">第1章</a></li><li><a href="/c/2">第2章</a></li><li><a href="/c/3">第3章</a></li><li><a href="/c/4">第4章</a></li></ul>',
        });

        final ruleSourceId = SourceId.rule(v1.id, label: v1.name);
        SourceId.registerRules([ruleSourceId]);
        api.bookSources[ruleSourceId] = RuleBookSource(
          v1,
          engine: RuleSourceEngine(v1, transport: transport),
        );
        addTearDown(() => api.bookSources.remove(ruleSourceId));

        final bookId = ruleBookId(v1.id, 'https://rule.example.test/book/1');
        final first = await api.loadBookDetail(aid: bookId, reuse: true);
        expect(first.volumes.single.chapters.length, 3);
        expect(transport.visitedPaths, ['/book/1', '/catalog/1']);

        // Second open with same rule reuses cached detail without new requests.
        final cached = await api.loadBookDetail(aid: bookId, reuse: true);
        expect(cached.volumes.single.chapters.length, 3);
        expect(transport.visitedPaths.length, 2);

        // Replacing rule with different catalog selector changes disk scope and skips stale 3-chapter disk entry.
        final scopeV1 = api.sourceDiskScope(ruleSourceId);
        await SourceCacheStore.instance.flush();
        api.debugResetSourceReadCaches();
        await SourceCacheStore.instance.initialize(tempDir.path);
        api.bookSources[ruleSourceId] = RuleBookSource(
          v2,
          engine: RuleSourceEngine(v2, transport: transport),
        );
        expect(api.sourceDiskScope(ruleSourceId), isNot(scopeV1));

        final afterSwap = await api.loadBookDetail(aid: bookId, reuse: true);
        expect(afterSwap.volumes.single.chapters.length, 4);
        expect(transport.visitedPaths.length, 4);

        // Live replacement through RuleSourceRegistry clears old source disk cache too.
        final prevSource = activeSource.value;
        addTearDown(() => activeSource.value = prevSource);
        await api.loadSourceSelection();
        await RuleSourceRegistry.instance.install([v1], replace: true);
        addTearDown(() => RuleSourceRegistry.instance.remove(v1.id));

        await SourceCacheStore.instance.writeDetail(
          source: ruleSourceId,
          scope: api.sourceDiskScope(ruleSourceId),
          bookId: bookId,
          detail: _sampleDetail(bookId, chapterCount: 3),
        );
        await SourceCacheStore.instance.flush();
        expect(
          await SourceCacheStore.instance.readDetail(
            source: ruleSourceId,
            scope: scopeV1,
            bookId: bookId,
          ),
          isNotNull,
        );

        await RuleSourceRegistry.instance.install([v2], replace: true);
        await SourceCacheStore.instance.flush();
        expect(
          await SourceCacheStore.instance.readDetail(
            source: ruleSourceId,
            scope: scopeV1,
            bookId: bookId,
          ),
          isNull,
        );
        expect(SourceCacheStore.instance.stats().detailCount, 0);
      },
    );

    test(
      'readDetailSync enforces actual file byte budget, scope, TTL, and non-positive cap without deleting oversized cache',
      () async {
        var now = DateTime.utc(2026, 12, 3, 9, 0);
        final localDir = await Directory.systemTemp.createTemp(
          'litetale_sync_bound_',
        );
        final store = SourceCacheStore(now: () => now);
        try {
          await store.initialize(localDir.path);
          await store.writeDetail(
            source: SourceId.huanmeng,
            scope: 'public',
            bookId: 'hm:1',
            detail: _sampleDetail('hm:1'),
          );

          // Non-positive budget skips without reading or removing.
          expect(
            store.readDetailSync(
              source: SourceId.huanmeng,
              scope: 'public',
              bookId: 'hm:1',
              maxSyncBytes: 0,
            ),
            isNull,
          );
          expect(
            store.readDetailSync(
              source: SourceId.huanmeng,
              scope: 'public',
              bookId: 'hm:1',
              maxSyncBytes: -1,
            ),
            isNull,
          );

          // Scope isolation holds on sync fast path.
          expect(
            store.readDetailSync(
              source: SourceId.huanmeng,
              scope: 'other-scope',
              bookId: 'hm:1',
            ),
            isNull,
          );

          // Actual file grows beyond maxSyncBytes even if index meta.bytes is smaller.
          final detailFiles =
              await localDir
                  .list(recursive: true)
                  .where(
                    (e) =>
                        e is File &&
                        e.path.endsWith('.json') &&
                        !e.path.endsWith('index.json'),
                  )
                  .cast<File>()
                  .toList();
          await detailFiles.single.writeAsString(
            ' ' * 8192,
            mode: FileMode.append,
          );

          expect(
            store.readDetailSync(
              source: SourceId.huanmeng,
              scope: 'public',
              bookId: 'hm:1',
              maxSyncBytes: 1024,
            ),
            isNull,
          );
          // Valid oversized cache remains intact for the async read path.
          expect(
            (await store.readDetail(
              source: SourceId.huanmeng,
              scope: 'public',
              bookId: 'hm:1',
            ))?.info.title,
            '无职转生-hm:1',
          );

          // TTL expiration evicts stale detail on sync read as well.
          now = now.add(store.unpinnedDetailTtl + const Duration(seconds: 1));
          expect(
            store.readDetailSync(
              source: SourceId.huanmeng,
              scope: 'public',
              bookId: 'hm:1',
            ),
            isNull,
          );
          await store.flush();
          expect(store.stats().detailCount, 0);
        } finally {
          await store.flush();
          store.dispose();
          if (await localDir.exists()) {
            await localDir.delete(recursive: true);
          }
        }
      },
    );

    test(
      'reading expired entries notifies listeners and persists removal to index.json',
      () async {
        var now = DateTime(2026, 12, 1);
        final dir = await Directory.systemTemp.createTemp('litetale_purge_');
        addTearDown(() => dir.delete(recursive: true));
        final store = SourceCacheStore(
          now: () => now,
          unpinnedDetailTtl: const Duration(hours: 1),
          unpinnedChapterTtl: const Duration(hours: 1),
        );
        addTearDown(store.dispose);
        await store.initialize(dir.path);
        await store.writeDetail(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:99',
          detail: _sampleDetail('bili:99'),
        );
        await store.writeChapter(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:99',
          chapterId: 'bili:99:1',
          chapter: const SourceChapter('正文'),
        );
        expect(store.stats().detailCount, 1);
        expect(store.stats().chapterCount, 1);

        var notifications = 0;
        store.addListener(() => notifications++);
        now = now.add(const Duration(hours: 2));

        expect(
          await store.readDetail(
            source: SourceId.bili,
            scope: 'public',
            bookId: 'bili:99',
          ),
          isNull,
        );
        expect(
          await store.readChapter(
            source: SourceId.bili,
            scope: 'public',
            bookId: 'bili:99',
            chapterId: 'bili:99:1',
          ),
          isNull,
        );
        expect(notifications, 2);
        expect(store.stats().detailCount, 0);
        expect(store.stats().chapterCount, 0);

        final indexFile = File('${dir.path}/source_cache/index.json');
        final rawIndex =
            jsonDecode(await indexFile.readAsString()) as Map<String, dynamic>;
        expect(rawIndex['details'] as Map, isEmpty);
        expect(rawIndex['chapters'] as Map, isEmpty);
      },
    );

    test(
      'drops corrupt index entries with path-traversal filenames or negative bytes',
      () async {
        final dir = await Directory.systemTemp.createTemp('litetale_idx_safe_');
        addTearDown(() => dir.delete(recursive: true));
        final cacheRoot = Directory('${dir.path}/source_cache');
        await cacheRoot.create(recursive: true);
        final outsideFile = File('${cacheRoot.path}/outside.txt');
        await outsideFile.writeAsString('keep-me');
        final nowMs = DateTime(2026, 12, 1).millisecondsSinceEpoch;
        final indexFile = File('${cacheRoot.path}/index.json');
        await indexFile.writeAsString(
          jsonEncode({
            'schema': 1,
            'maxImageBytes': 1024 * 1024,
            'pinnedShelfBooks': <String>[],
            'recentBooks': <String>[],
            'windows': <String, Object>{},
            'details': {
              'bili|public|bili:1': {
                'file': '../outside.txt',
                'source': 'bili',
                'scope': 'public',
                'bookId': 'bili:1',
                'coverUrl': '',
                'bytes': 7,
                'cachedAtMs': nowMs,
                'lastAccessedAtMs': nowMs,
              },
              'bili|public|bili:2': {
                'file': 'neg.json',
                'source': 'bili',
                'scope': 'public',
                'bookId': 'bili:2',
                'coverUrl': '',
                'bytes': -1,
                'cachedAtMs': nowMs,
                'lastAccessedAtMs': nowMs,
              },
            },
            'chapters': <String, Object>{},
            'images': <String, Object>{},
          }),
        );

        final store = SourceCacheStore(now: () => DateTime(2026, 12, 1));
        addTearDown(store.dispose);
        await store.initialize(dir.path);

        expect(store.stats().detailCount, 0);
        expect(await outsideFile.exists(), isTrue);
        expect(await outsideFile.readAsString(), 'keep-me');
      },
    );

    test(
      'expired readDetailSync purge does not delete a concurrent fresh writeDetail',
      () async {
        var now = DateTime(2026, 12, 1, 10, 0);
        final dir = await Directory.systemTemp.createTemp('litetale_purge_rc_');
        addTearDown(() => dir.delete(recursive: true));
        final store = SourceCacheStore(
          now: () => now,
          unpinnedDetailTtl: const Duration(hours: 1),
        );
        addTearDown(store.dispose);
        await store.initialize(dir.path);

        await store.writeDetail(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:77',
          detail: _sampleDetail('bili:77', chapterCount: 2),
        );
        await store.flush();

        // Advance past TTL, trigger sync read (queues purge for old meta), and
        // immediately queue a fresh writeDetail before the purge runs.
        now = now.add(const Duration(hours: 2));
        expect(
          store.readDetailSync(
            source: SourceId.bili,
            scope: 'public',
            bookId: 'bili:77',
          ),
          isNull,
        );
        final writeFuture = store.writeDetail(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:77',
          detail: _sampleDetail('bili:77', chapterCount: 5),
        );
        await writeFuture;
        await store.flush();

        final restored = await store.readDetail(
          source: SourceId.bili,
          scope: 'public',
          bookId: 'bili:77',
        );
        expect(restored, isNotNull);
        expect(restored!.volumes.single.chapters.length, 5);
      },
    );

    testWidgets(
      'CacheSettingsPage renders minimalist single-line rows and puts details in dialog',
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

      expect(find.text('缓存清理'), findsOneWidget);
      expect(find.text('缓存策略'), findsOneWidget);
      expect(find.text('清除接口与详情缓存'), findsOneWidget);
      expect(find.text('清除章节正文缓存'), findsOneWidget);
      expect(find.text('清除封面与插图缓存'), findsOneWidget);
      expect(find.text('清除全部缓存'), findsOneWidget);
      expect(find.text('图片缓存上限'), findsOneWidget);
      expect(find.text('200 MB'), findsOneWidget);
      expect(find.text('常驻保护书籍'), findsOneWidget);

      // Minimalist main list keeps explanatory sentences out of row subtitles.
      expect(find.textContaining('不含离线下载'), findsNothing);
      expect(find.textContaining('按最近阅读顺序'), findsNothing);
      expect(find.textContaining('书架收藏与最近阅读'), findsNothing);

      await tester.tap(find.text('清除章节正文缓存'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('已缓存 1 章正文'), findsOneWidget);
      expect(find.textContaining('保留离线下载'), findsOneWidget);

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

    test('source_api handles disabled comment feeds, corrupt JSON, history bounds, and clear epochs', () async {
      expect(api.sourceCommentFeeds('src:removed_rule:123'), isEmpty);

      addTearDown(() {
        rustApi.properties.remove('litetale.bili.search_history');
        rustApi.properties.remove('litetale.bili.local_shelf');
      });
      rustApi.properties['litetale.bili.search_history'] = '{bad-json';
      rustApi.properties['litetale.bili.local_shelf'] = 'not-a-list';
      final previousSource = activeSource.value;
      activeSource.value = SourceId.bili;
      addTearDown(() => activeSource.value = previousSource);
      expect(await api.searchHistories(), isEmpty);
      expect(await api.loadLocalShelf(SourceId.bili), isEmpty);

      rustApi.properties['litetale.bili.search_history'] = jsonEncode([
        {'type': 123, 'key': 'bad', 'time': 1},
        {'type': 'title', 'key': 'valid', 'time': 42},
      ]);
      final history = await api.searchHistories();
      expect(history.map((h) => h.searchKey), ['valid']);

      expect(
        await api.listReadingHistory(offset: -5, limit: 0, source: SourceId.bili),
        isEmpty,
      );

      final originalBili = api.bookSources[SourceId.bili]!;
      final detailGate = Completer<void>();
      final detailStarted = Completer<void>();
      final chapterGate = Completer<void>();
      final chapterStarted = Completer<void>();
      api.bookSources[SourceId.bili] = _AsyncBookSource(
        SourceId.bili,
        detailFn: (aid) async {
          if (!detailStarted.isCompleted) detailStarted.complete();
          await detailGate.future;
          return _sampleDetail(aid);
        },
        chapterFn: (aid, cid) async {
          if (!chapterStarted.isCompleted) chapterStarted.complete();
          await chapterGate.future;
          return const SourceChapter('late chapter');
        },
      );
      addTearDown(() => api.bookSources[SourceId.bili] = originalBili);

      final detailFuture = api.loadBookDetail(aid: 'bili:777');
      await detailStarted.future;
      await api.cleanAllWebCache();
      detailGate.complete();
      await detailFuture;
      await SourceCacheStore.instance.flush();
      expect(
        SourceCacheStore.instance.readDetailSync(
          source: SourceId.bili,
          scope: api.sourceDiskScope(SourceId.bili),
          bookId: 'bili:777',
        ),
        isNull,
      );

      final chapterFuture = api.readerChapter(aid: 'bili:777', cid: 'bili:777:1');
      await chapterStarted.future;
      await api.clearChapterCache();
      chapterGate.complete();
      await chapterFuture;
      await SourceCacheStore.instance.flush();
      expect(
        SourceCacheStore.instance.hasChapterSync(
          source: SourceId.bili,
          scope: api.sourceDiskScope(SourceId.bili),
          bookId: 'bili:777',
          chapterId: 'bili:777:1',
        ),
        isFalse,
      );
    });

    test(
      'loadIndex survives malformed fields, caps windows, and rejects colon/control filenames',
      () async {
        final dir = await Directory.systemTemp.createTemp('litetale_idx_res_');
        addTearDown(() => dir.delete(recursive: true));
        final cacheRoot = Directory('${dir.path}/source_cache');
        final detailsDir = Directory('${cacheRoot.path}/details');
        await detailsDir.create(recursive: true);
        final validBytes = utf8.encode(
          jsonEncode({
            'v': 1,
            'info': {'title': 'Valid'},
            'volumes': const [],
          }),
        );
        await File('${detailsDir.path}/ok.json').writeAsBytes(validBytes);
        final nowMs = DateTime(2026, 12, 1).millisecondsSinceEpoch;
        await File('${cacheRoot.path}/index.json').writeAsString(
          jsonEncode({
            'schema': 1,
            'pinnedShelfBooks': 'not-a-list',
            'recentBooks': 42,
            'windows': {
              'bili:1': [for (var i = 0; i < 20; i++) 'c$i'],
            },
            'details': {
              'bili|public|bili:badcolon': {
                'file': 'C:evil.json',
                'source': 'bili',
                'scope': 'public',
                'bookId': 'bili:badcolon',
                'coverUrl': 123,
                'bytes': 10,
                'cachedAtMs': nowMs,
                'lastAccessedAtMs': nowMs,
              },
              'bili|public|bili:badctl': {
                'file': 'bad\nname.json',
                'source': 'bili',
                'scope': 'public',
                'bookId': 'bili:badctl',
                'coverUrl': '',
                'bytes': 10,
                'cachedAtMs': nowMs,
                'lastAccessedAtMs': nowMs,
              },
              'bili|public|bili:ok': {
                'file': 'ok.json',
                'source': 'bili',
                'scope': 'public',
                'bookId': 'bili:ok',
                'coverUrl': 999,
                'bytes': validBytes.length,
                'cachedAtMs': nowMs,
                'lastAccessedAtMs': nowMs,
              },
            },
            'chapters': {
              'bili|public|bili:ok|c1': {
                'file': 'ch.json',
                'source': 'bili',
                'scope': 'public',
                'bookId': 'bili:ok',
                'chapterId': 'c1',
                'bytes': 10,
                'cachedAtMs': nowMs,
                'lastAccessedAtMs': nowMs,
                'imageUrls': 'not-a-list',
              },
            },
          }),
        );
        final store = SourceCacheStore(now: () => DateTime(2026, 12, 1));
        addTearDown(store.dispose);
        await store.initialize(dir.path);
        expect(store.stats().detailCount, 1);
        expect(store.stats().chapterCount, 1);
        expect(
          (await store.readDetail(
            source: SourceId.bili,
            scope: 'public',
            bookId: 'bili:ok',
          ))?.info.title,
          'Valid',
        );
      },
    );
  });
}

class _AsyncBookSource extends Fake implements BookSource {
  _AsyncBookSource(this.id, {required this.detailFn, required this.chapterFn});

  @override
  final SourceId id;
  final Future<SourceBookDetail> Function(String aid) detailFn;
  final Future<SourceChapter> Function(String aid, String cid) chapterFn;

  @override
  Future<SourceBookDetail> detail(String bookId) => detailFn(bookId);

  @override
  Future<SourceChapter> chapter(String bookId, String chapterId) =>
      chapterFn(bookId, chapterId);
}
