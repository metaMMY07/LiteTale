import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/venera/browser_comic_account_service.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/baozi_source_settings_page.dart';
import 'package:wild/pages/comics/comic_detail_page.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/pages/comics/comic_reader_page.dart';
import 'package:wild/pages/comics/comic_search_page.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/settings/source_settings_page.dart';
import 'package:wild/sources/source_api.dart' as source_api;
import 'package:wild/src/rust/api/wenku8.dart' show ReadingHistory;
import 'package:wild/src/rust/frb_generated.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/source_access_recovery.dart';
import 'package:wild/widgets/source_settings.dart';

final _transparentPng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _FakePathProviderRustApi extends Fake implements RustLibApi {
  final Map<String, String> properties = {};

  @override
  Future<String> crateApiWenku8GetApiHost() async => 'https://www.wenku8.net';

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
  Future<List<ReadingHistory>> crateApiWenku8ListReadingHistory({
    required int offset,
    required int limit,
  }) async => const [];
}

class _InMemoryAccountStore implements ComicAccountStore {
  @override
  Future<void> clear() async {}

  @override
  Future<ComicAccount?> read() async => null;

  @override
  Future<void> write(ComicAccount account) async {}
}

class _InMemoryLibraryStore implements ComicLibraryStore {
  String? _raw;

  @override
  Future<String?> read() async => _raw;

  @override
  Future<void> write(String value) async {
    _raw = value;
  }
}

Future<ComicRepository> _buildBaoziRepo({
  BaoziComicSettings? settings,
  List<http.Request>? requests,
  bool failChaptersWith403 = false,
  bool emptyChapters = false,
  ComicProgress? initialProgress,
}) async {
  final effectiveSettings = settings ?? BaoziComicSettings();
  await effectiveSettings.ensureLoaded();
  final config = ComicSourceConfig(
    site: ComicSite.baozi,
    apiBase: effectiveSettings.baseUrl,
    webBase: effectiveSettings.baseUrl,
    userAgent: ComicSourceConfig.baozi.userAgent,
    resolveBase: () => effectiveSettings.baseUrl,
    resolveRevision: () => effectiveSettings.revision,
    sourceRevision: 1,
  );
  final transport = ComicHttpTransport(
    clientFactory:
        () => MockClient((request) async {
          requests?.add(request);
          final url = request.url;
          if (url.path.endsWith('.jpg') || url.path.endsWith('.png')) {
            return http.Response.bytes(
              _transparentPng,
              200,
              headers: const {'content-type': 'image/png'},
            );
          }
          if (url.path == '/' || url.path.isEmpty) {
            return http.Response.bytes(
              utf8.encode('''
<html><body>
  <div class="index-recommend-items">
    <div class="catalog-title">热门推荐</div>
    <div class="comics-card">
      <a class="comics-card__poster" href="/comic/baozi-book-1" title="苍穹之翼">
        <amp-img src="//s2.baozicdn.com/cover/b1.jpg"></amp-img>
      </a>
      <div class="tabs"><span class="tab">奇幻</span><span class="tab">冒险</span></div>
      <div class="comics-card__title">苍穹之翼</div>
      <div class="comics-card__info"><small>林深</small></div>
    </div>
  </div>
</body></html>
'''),
              200,
              headers: const {'content-type': 'text/html; charset=utf-8'},
            );
          }
          if (url.path == '/api/bzmhq/amp_comic_list') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'items': [
                    {
                      'comic_id': 'baozi-book-1',
                      'name': '苍穹之翼',
                      'author': '林深',
                      'topic_img': 'abc/cover1.jpg',
                      'type_names': ['奇幻', '冒险'],
                    },
                  ],
                  'next': null,
                }),
              ),
              200,
              headers: const {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (url.path == '/search') {
            return http.Response.bytes(
              utf8.encode('''
<html><body>
  <div class="comics-card">
    <a class="comics-card__poster" href="/comic/baozi-book-1" title="苍穹之翼">
      <amp-img src="https://s2.baozicdn.com/cover/b1.jpg"></amp-img>
    </a>
    <div class="comics-card__title">苍穹之翼</div>
    <div class="comics-card__info"><small>林深</small></div>
  </div>
</body></html>
'''),
              200,
              headers: const {'content-type': 'text/html; charset=utf-8'},
            );
          }
          if (url.path == '/comic/baozi-book-1') {
            if (failChaptersWith403) {
              return http.Response.bytes(
                utf8.encode('Just a moment... cf-browser-verification'),
                403,
                headers: const {'content-type': 'text/html; charset=utf-8'},
              );
            }
            final chaptersHtml =
                emptyChapters
                    ? ''
                    : '''
  <div id="chapter-items">
    <div class="comics-chapters">
      <a href="/user/page_direct?comic_id=baozi-book-1&amp;section_slot=0&amp;chapter_slot=1"><span>第1话 启程</span></a>
      <a href="/comic/chapter/baozi-book-1/0_2.html"><span>第2话 迷雾</span></a>
    </div>
  </div>
  <div id="chapters_other_list">
    <div class="comics-chapters">
      <a href="/user/page_direct?comic_id=baozi-book-1&amp;section_slot=1&amp;chapter_slot=5"><span>番外篇 终章</span></a>
    </div>
  </div>
''';
            return http.Response.bytes(
              utf8.encode('''
<html><body>
  <div class="l-content"><amp-img src="https://s2.baozicdn.com/cover/b1.jpg"></amp-img></div>
  <h1 class="comics-detail__title">苍穹之翼</h1>
  <h2 class="comics-detail__author">林深 / 白川</h2>
  <div class="tag-list"><span>连载中</span><span>奇幻</span><span>冒险</span></div>
  <div class="supporting-text"><em>第2话 迷雾</em><em>2026-12-10</em></div>
  <p class="comics-detail__desc">一段跨越云海的奇幻冒险故事。</p>
  $chaptersHtml
</body></html>
'''),
              200,
              headers: const {'content-type': 'text/html; charset=utf-8'},
            );
          }
          if (url.path == '/comic/chapter/baozi-book-1/0_1.html') {
            return http.Response.bytes(
              utf8.encode('''
<html><body>
  <span class="title">第1话 启程</span>
  <div class="comic-contain">
    <div class="comic-contain__item"><amp-img src="https://s2.baozicdn.com/scomic/b1/0_1_0.jpg"></amp-img></div>
    <div class="comic-contain__item"><amp-img height="1" src="https://s2.baozicdn.com/spacer.png"></amp-img></div>
  </div>
  <a id="next-chapter" href="/comic/chapter/baozi-book-1/0_1_2.html">下一页</a>
</body></html>
'''),
              200,
              headers: const {'content-type': 'text/html; charset=utf-8'},
            );
          }
          if (url.path == '/comic/chapter/baozi-book-1/0_1_2.html') {
            return http.Response.bytes(
              utf8.encode('''
<html><body>
  <div class="comic-contain">
    <div class="comic-contain__item"><amp-img src="https://s2.baozicdn.com/scomic/b1/0_1_1.jpg"></amp-img></div>
  </div>
  <a id="next-chapter" href="/comic/chapter/baozi-book-1/0_2.html">下一章</a>
</body></html>
'''),
              200,
              headers: const {'content-type': 'text/html; charset=utf-8'},
            );
          }
          if (url.path == '/comic/chapter/baozi-book-1/1_5.html') {
            return http.Response.bytes(
              utf8.encode('''
<html><body>
  <span class="title">番外篇 终章</span>
  <div class="comic-contain">
    <div class="comic-contain__item"><amp-img src="https://s2.baozicdn.com/scomic/b1/1_5_0.jpg"></amp-img></div>
  </div>
</body></html>
'''),
              200,
              headers: const {'content-type': 'text/html; charset=utf-8'},
            );
          }
          if (url.path == '/comic/chapter/baozi-book-1/0_9.html') {
            return http.Response.bytes(
              utf8.encode('''
<html><body>
  <span class="title">懒加载直出图测试</span>
  <div class="comic-contain">
    <img class="comic-contain__item" src="data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7" data-src="https://s2.baozicdn.com/scomic/b1/0_9_0.jpg" />
    <img class="comic-contain__item" src="https://s2.baozicdn.com/static/loading.gif" data-src="https://s2.baozicdn.com/scomic/b1/0_9_1.jpg" />
  </div>
  <a id="next-chapter" href="/comic/chapter/baozi-book-1/0_9_2.html">下一页</a>
</body></html>
'''),
              200,
              headers: const {'content-type': 'text/html; charset=utf-8'},
            );
          }
          if (url.path == '/comic/chapter/baozi-book-1/0_9_2.html') {
            return http.Response.bytes(
              utf8.encode('''
<html><body>
  <div class="comic-contain">
    <amp-img class="comic-contain__item" data-src="https://s2.baozicdn.com/scomic/b1/0_9_2.jpg"></amp-img>
  </div>
  <a id="next-chapter" href="https://evil.example/comic/chapter/baozi-book-1/0_9_3.html">下一页</a>
</body></html>
'''),
              200,
              headers: const {'content-type': 'text/html; charset=utf-8'},
            );
          }
          return http.Response('Not found', 404);
        }),
  );
  final broker = SourceVerificationBroker();
  final library = ComicLibraryService(_InMemoryLibraryStore());
  final account = BrowserComicAccountService(
    config: config,
    transport: transport,
    verification: broker,
  );
  final api = BaoziComicApi(
    config: config,
    transport: transport,
    settings: effectiveSettings,
    verification: broker,
  );
  final repo = ComicRepository(
    config: config,
    transport: transport,
    library: library,
    account: account,
    api: api,
    verification: broker,
  );
  await repo.ensureReady();
  if (initialProgress != null) {
    await repo.saveProgress(initialProgress);
  }
  return repo;
}

Future<ComicRepository> _buildCopyRepo({bool emptyChapters = false}) async {
  const config = ComicSourceConfig(
    site: ComicSite.copy,
    apiBase: 'https://api.copy2000.online',
    webBase: 'https://www.copy2000.online',
  );
  http.Response jsonUtf8(Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
  final transport = ComicHttpTransport(
    clientFactory:
        () => MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('.jpg') || path.endsWith('.png')) {
            return http.Response.bytes(
              _transparentPng,
              200,
              headers: const {'content-type': 'image/png'},
            );
          }
          if (path == '/api/v3/h5/homeIndex2') {
            return jsonUtf8({
              'code': 200,
              'results': {
                'banners': [],
                'recComics': {
                  'list': [
                    {
                      'comic': {
                        'path_word': 'copy-book-1',
                        'name': '星辰拷贝',
                        'author': [
                          {'name': '雾野'},
                        ],
                        'cover': 'https://img.copy2000.online/copy1.png',
                      },
                    },
                  ],
                },
                'hotComics': {'list': []},
                'newComics': {'list': []},
                'finishComics': {'list': []},
                'topics': {'list': []},
              },
            });
          }
          if (path == '/api/v3/search/comic') {
            return jsonUtf8({
              'code': 200,
              'results': {
                'list': [
                  {
                    'path_word': 'copy-book-1',
                    'name': '星辰拷贝',
                    'author': [
                      {'name': '雾野'},
                    ],
                    'cover': 'https://img.copy2000.online/copy1.png',
                  },
                ],
                'total': 1,
                'limit': 20,
                'offset': 0,
              },
            });
          }
          if (path == '/api/v3/comic2/copy-book-1') {
            return jsonUtf8({
              'code': 200,
              'results': {
                'comic': {
                  'path_word': 'copy-book-1',
                  'name': '星辰拷贝',
                  'cover': 'https://img.copy2000.online/copy1.png',
                  'author': [
                    {'name': '雾野', 'path_word': 'wuye'},
                  ],
                  'theme': [
                    {'name': '科幻', 'path_word': 'scifi'},
                  ],
                  'status': {'value': 0, 'display': '连载中'},
                  'brief': '来自拷贝漫画的统一详情验证作品。',
                },
                'groups': {
                  'default': {'name': '默认', 'count': emptyChapters ? 0 : 1},
                },
              },
            });
          }
          if (path.endsWith('/chapters')) {
            return jsonUtf8({
              'code': 200,
              'results': {
                'list':
                    emptyChapters
                        ? <dynamic>[]
                        : [
                          {
                            'uuid': 'c-1',
                            'name': '第1话',
                            'index': 0,
                            'size': 1,
                          },
                        ],
                'total': emptyChapters ? 0 : 1,
                'limit': 100,
                'offset': 0,
              },
            });
          }
          if (path.contains('/chapter/')) {
            return jsonUtf8({
              'code': 200,
              'results': {
                'chapter': {
                  'uuid': 'c-1',
                  'name': '第1话',
                  'index': 0,
                  'size': 1,
                  'contents': [
                    {'url': 'https://img.copy2000.online/p1.png'},
                  ],
                  'words': [0],
                },
              },
            });
          }
          return http.Response('Not found', 404);
        }),
  );
  final repo = ComicRepository(
    config: config,
    transport: transport,
    library: ComicLibraryService(_InMemoryLibraryStore()),
    account: ComicAccountService(
      config: config,
      transport: transport,
      store: _InMemoryAccountStore(),
    ),
  );
  await repo.ensureReady();
  return repo;
}

Widget _wrapApp(Widget home, {required TargetPlatform platform}) {
  return MultiRepositoryProvider(
    providers: [RepositoryProvider.value(value: _FakePathProviderRustApi())],
    child: MaterialApp(
      theme:
          platform == TargetPlatform.iOS
              ? iosGlassTheme(Brightness.light)
              : materialYouTheme(Brightness.light),
      home: home,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
    await ComicWorkspaceController.instance.dispose();
  });

  group('Built-in Baozi Manga connector', () {
    test('parses home, 27 categories + region/state options, search, detail & chapter pagination', () async {
      final settings = BaoziComicSettings();
      final requests = <http.Request>[];
      final repo = await _buildBaoziRepo(
        settings: settings,
        requests: requests,
      );

      final home = await repo.home();
      expect(home.sections, hasLength(1));
      expect(home.sections.first.title, '热门推荐');
      expect(home.sections.first.items.single.site, ComicSite.baozi);
      expect(home.sections.first.items.single.pathWord, 'baozi-book-1');
      expect(
        home.sections.first.items.single.coverUrl,
        'https://s2.baozicdn.com/cover/b1.jpg',
      );
      expect(home.sections.first.items.single.authors.single.name, '林深');

      final filters = await repo.filters();
      expect(filters.themes.length, 27);
      expect(
        filters.sourceOptions.map((g) => g.id).toList(),
        ['region', 'state'],
      );

      final discover = await repo.api.discover(
        const ComicDiscoverQuery(
          theme: 'qihuan',
          sourceOptions: {'region': 'cn', 'state': 'serial'},
          pageSize: 20,
        ),
      );
      expect(discover.items.single.pathWord, 'baozi-book-1');
      expect(
        discover.items.single.coverUrl,
        'https://static-tw.baozimh.com/cover/abc/cover1.jpg',
      );

      final searched = await repo.search('苍穹');
      expect(searched.items.single.title, '苍穹之翼');
      expect((await repo.search('苍穹', page: 1)).items, isEmpty);

      final detail = await repo.detail('baozi-book-1');
      expect(detail.comic.site, ComicSite.baozi);
      expect(detail.comic.title, '苍穹之翼');
      expect(detail.comic.status, '连载中');
      expect(detail.comic.themes.map((t) => t.name).toList(), ['奇幻', '冒险']);
      expect(detail.brief, '一段跨越云海的奇幻冒险故事。');

      final chapters = await repo.chapters('baozi-book-1');
      expect(
        chapters.items.map((c) => c.id).toList(),
        ['1', '2', '1_5'],
      );
      expect(chapters.items.first.groupId, 'default');

      // Single-digit slot chapter with subpage pagination (skips height=1 & stops before next chapter).
      final ch1 = await repo.chapter('baozi-book-1', '1');
      expect(
        ch1.pages.map((p) => p.url).toList(),
        [
          'https://s2.baozicdn.com/scomic/b1/0_1_0.jpg',
          'https://s2.baozicdn.com/scomic/b1/0_1_1.jpg',
        ],
      );
      expect(ch1.pages.first.headers['Referer'], '${settings.baseUrl}/');

      // Multi-group slot legacy id ('1_5' -> 1_5.html) + CDN & w640 settings.
      await settings.update(
        cdnDomain: 's1.baozicdn.com',
        imageQuality: '/w640',
      );
      final chExtra = await repo.chapter('baozi-book-1', '1_5');
      expect(
        chExtra.pages.single.url,
        'https://s1.baozicdn.com/scomic/b1/1_5_0.jpg/w640',
      );

      // Direct img/amp-img .comic-contain__item, data-URI placeholder skipping, and same-origin subpage guard.
      await settings.resetToDefaults();
      final chLazy = await repo.chapter('baozi-book-1', '9');
      expect(
        chLazy.pages.map((p) => p.url).toList(),
        [
          'https://s2.baozicdn.com/scomic/b1/0_9_0.jpg',
          'https://s2.baozicdn.com/scomic/b1/0_9_1.jpg',
          'https://s2.baozicdn.com/scomic/b1/0_9_2.jpg',
        ],
      );
    });

    test('classifies HTTP 403 challenge as SourceAccessException targeting Baozi web page', () async {
      final repo = await _buildBaoziRepo(failChaptersWith403: true);
      expect(
        () => repo.detail('baozi-book-1'),
        throwsA(
          isA<SourceAccessException>().having(
            (e) => e.issue.verificationUri.toString(),
            'verificationUri',
            contains('/comic/baozi-book-1'),
          ),
        ),
      );
    });

    test('domain/language change bumps sourceRevision, cancels stale verification, and _chapterCache is bounded', () async {
      final settings = BaoziComicSettings();
      await settings.ensureLoaded();
      final repo = await _buildBaoziRepo(settings: settings);
      ComicWorkspaceController.instance.attachRepository(repo);

      // Simulate old-domain verification presenter rejection after domain/language change.
      final oldRev = settings.revision;
      await settings.update(domain: 'twmanga.com', language: 'tw');
      expect(settings.revision, greaterThan(oldRev));
      expect(settings.baseUrl, 'https://tw.twmanga.com');
      final staleIssue = SourceAccessIssue(
        kind: SourceAccessKind.verificationRequired,
        sourceId: ComicSite.baozi.id,
        sourceRevision: oldRev,
        accountGeneration: repo.account.generation,
        resource: SourceAccessResource.detail,
        target: Uri.parse('https://cn.webmota.com/comic/baozi-book-1'),
        verificationUri: Uri.parse('https://cn.webmota.com/comic/baozi-book-1'),
        statusCode: 403,
        message: '验证已过期',
      );
      final presenter =
          repo.verification.presenter as NavigatorSourceVerificationPresenter?;
      expect(presenter, isNotNull);
      expect(presenter!.isStillValid?.call(staleIssue), isFalse);

      // Verify _chapterCache enforces bounded LRU capacity (maxEntries = 24).
      final transport = ComicHttpTransport(
        clientFactory:
            () => MockClient((request) async {
              final id = request.url.pathSegments.last;
              return http.Response.bytes(
                utf8.encode('''
<html><body>
  <h1 class="comics-detail__title">Book $id</h1>
  <div id="chapter-items"><div class="comics-chapters">
    <a href="/comic/chapter/$id/0_1.html">第1话</a>
  </div></div>
</body></html>
'''),
                200,
                headers: const {'content-type': 'text/html; charset=utf-8'},
              );
            }),
      );
      final boundedApi = BaoziComicApi(
        config: ComicSourceConfig(
          site: ComicSite.baozi,
          apiBase: settings.baseUrl,
          webBase: settings.baseUrl,
          resolveBase: () => settings.baseUrl,
          resolveRevision: () => settings.revision,
          sourceRevision: 1,
        ),
        transport: transport,
        settings: settings,
      );
      for (var i = 0; i < 26; i++) {
        await boundedApi.loadDetail('book-$i');
      }
      expect(boundedApi.cachedChapterEntriesCount, 24);
      boundedApi.clearCachedChapters();
      expect(boundedApi.cachedChapterEntriesCount, 0);
    });
  });

  group('Legacy venera_baozi continuity and zero duplication', () {
    test('identity mapping, registry filtering, saved tab/history restoration, and no deletable manager row', () async {
      final tempDir = await Directory.systemTemp.createTemp('litetale_baozi_');
      addTearDown(() => tempDir.delete(recursive: true));

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, (call) async {
            if (call.method == 'getApplicationSupportDirectory') {
              return tempDir.path;
            }
            return null;
          });

      expect(ComicSite.fromName('venera_baozi'), ComicSite.baozi);
      expect(ComicSite.baozi.displayName, '包子漫画');
      expect(
        ComicSourceConfig.forSite(ComicSite.baozi).site,
        ComicSite.baozi,
      );

      // Seed legacy venera_baozi library file + legacy registry index containing venera_baozi.
      final libDir = Directory('${tempDir.path}/litetale_comics');
      final regDir = Directory('${libDir.path}/sources');
      await regDir.create(recursive: true);

      final baoziLibFile = File('${libDir.path}/library_venera_baozi.json');
      final legacyLib = ComicLibraryService(
        FileComicLibraryStore(baoziLibFile),
      );
      await legacyLib.ensureLoaded();
      const legacyComic = ComicSummary(
        site: ComicSite.baozi,
        pathWord: 'baozi-legacy-1',
        title: '旧版收藏漫',
        coverUrl: 'https://s2.baozicdn.com/cover/legacy.jpg',
      );
      await legacyLib.saveBookmark(legacyComic);
      await legacyLib.recordProgress(
        ComicProgress(
          site: ComicSite.baozi,
          comicId: 'baozi-legacy-1',
          comicTitle: '旧版收藏漫',
          coverUrl: 'https://s2.baozicdn.com/cover/legacy.jpg',
          chapterId: '1_5',
          chapterName: '番外篇 终章',
          groupId: 'default',
          pageIndex: 4,
          pageCount: 12,
          updatedAt: DateTime.utc(2026, 12, 10),
        ),
      );

      await File('${regDir.path}/index.json').writeAsString(
        jsonEncode([
          {
            'key': 'baozi',
            'name': '包子漫画',
            'version': '1.1.7',
            'kind': 'venera',
            'digest': '0123456789abcdef',
          },
        ]),
      );

      final registry = ComicSourceRegistry(directory: regDir);
      await registry.ensureLoaded();
      expect(registry.entries, isEmpty);
      expect(registry.externalEntries, isEmpty);

      // Re-importing baozi.js via ComicSourceRegistry is rejected cleanly.
      const baoziStubScript = '''
class Baozi extends ComicSource {
  name = "包子漫画";
  key = "baozi";
  version = "1.1.7";
  minAppVersion = "1.0.0";
  url = "https://cn.webmota.com";
}
''';
      await expectLater(
        () => registry.importText(baoziStubScript),
        throwsA(isA<FormatException>()),
      );

      // Built-in Baozi bookmarks & history load cleanly without duplicating entries.
      final bookmarks =
          await ComicWorkspaceController.instance.loadAllBookmarks();
      expect(bookmarks, hasLength(1));
      expect(bookmarks.single.sourceValue, 'comics:venera_baozi');
      expect(bookmarks.single.sourceLabel, '包子漫画');
      expect(bookmarks.single.bookmark.comic.title, '旧版收藏漫');

      final history = await ComicWorkspaceController.instance.loadAllHistory();
      expect(history, hasLength(1));
      expect(history.single.progress.chapterId, '1_5');
      expect(history.single.progress.pageIndex, 4);

      // Saved active/tab source 'comics:venera_baozi' restores seamlessly.
      final fakeDb = _FakePathProviderRustApi()
        ..properties['litetale.active_source'] = 'comics:venera_baozi'
        ..properties['litetale.bookshelf_source'] = 'comics:venera_baozi'
        ..properties['litetale.history_source'] = 'comics:venera_baozi';
      RustLib.initMock(api: fakeDb);
      await source_api.loadSourceSelection();
      expect(
        ComicWorkspaceController.instance.selectedSource.value,
        'comics:venera_baozi',
      );
      expect(
        source_api.bookshelfSelectedSource.value,
        'comics:venera_baozi',
      );
      expect(
        source_api.historySelectedSource.value,
        'comics:venera_baozi',
      );
      expect(ComicWorkspaceController.instance.comicModeActive.value, isTrue);

      // Discovery entries list Baozi once and dedupe any duplicate provider.
      final previousProvider = comicDiscoverySourceProvider;
      comicDiscoverySourceProvider =
          () => const [
            DiscoverySourceEntry(
              value: 'comics:venera_baozi',
              label: '包子漫画（漫画）',
              isComic: true,
              isImported: true,
            ),
          ];
      addTearDown(() => comicDiscoverySourceProvider = previousProvider);
      final discovery = comicDiscoveryEntries();
      expect(
        discovery.where((e) => e.value == 'comics:venera_baozi').length,
        1,
      );
      expect(discovery.where((e) => e.value == 'comics:copy').length, 1);
    });

    testWidgets('ComicSourceManagerPage has no deletable Baozi row and SourceSettingsPage opens Baozi settings', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('litetale_mgr_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final regDir = Directory('${tempDir.path}/sources');
      regDir.createSync(recursive: true);
      File('${regDir.path}/index.json').writeAsStringSync(
        jsonEncode([
          {
            'key': 'baozi',
            'name': '包子漫画',
            'version': '1.1.7',
            'kind': 'venera',
            'digest': 'deadbeef0000',
          },
        ]),
      );
      final registry = ComicSourceRegistry(directory: regDir);
      await tester.runAsync(() => registry.ensureLoaded());
      await tester.pumpWidget(
        _wrapApp(
          ComicSourceManagerPage(registry: registry),
          platform: TargetPlatform.android,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byKey(const ValueKey('comic-source-row-venera_baozi')),
        findsNothing,
      );
      expect(find.text('已导入漫画源'), findsNothing);

      // Now verify SourceSettingsPage -> BaoziSourceSettingsPage (no delete action).
      final settings = BaoziComicSettings(
        file: File('${tempDir.path}/baozi_settings.json'),
      );
      await tester.runAsync(() => settings.ensureLoaded());
      await tester.pumpWidget(
        _wrapApp(
          const SourceSettingsPage(),
          platform: TargetPlatform.android,
        ),
      );
      await tester.pump();
      final baoziRow = find.byKey(const ValueKey('source-card-baozi-settings'));
      expect(baoziRow, findsOneWidget);

      await tester.pumpWidget(
        _wrapApp(
          BaoziSourceSettingsPage(settings: settings),
          platform: TargetPlatform.android,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('包子漫画'), findsWidgets);
      expect(find.text('移除此漫画源'), findsNothing);
      expect(find.text('https://cn.webmota.com'), findsOneWidget);
    });
  });

  group('Dual-platform UI unity across Copy & Baozi', () {
    for (final platform in const [TargetPlatform.iOS, TargetPlatform.android]) {
      final label = platform == TargetPlatform.iOS ? 'iOS' : 'Android';

      testWidgets(
        '$label: Baozi home -> search -> detail -> reader parity',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final repo = (await tester.runAsync(() => _buildBaoziRepo()))!;
          ComicWorkspaceController.instance.attachRepository(
            repo,
            attachDefaultPresenter: false,
          );

          await tester.pumpWidget(
            _wrapApp(
              ComicHomePage(repository: repo),
              platform: platform,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.text('热门推荐'), findsOneWidget);
          expect(find.text('苍穹之翼'), findsOneWidget);
          expect(find.byType(ComicCoverCard), findsWidgets);

          // Open detail directly via ComicCoverCard tap inside ComicHomePage.
          await tester.tap(find.text('苍穹之翼').first);
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }

          expect(find.byType(ComicDetailPage), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(ComicDetailPage),
              matching: find.text('包子漫画 · 连载中'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byType(ComicDetailPage),
              matching: find.text('林深 / 白川'),
            ),
            findsOneWidget,
          );
          expect(find.text('一段跨越云海的奇幻冒险故事。'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('comic-detail-bookmark')),
            findsOneWidget,
          );
          expect(find.text('开始阅读'), findsOneWidget);
          expect(find.text('第1话 启程'), findsOneWidget);
          expect(find.text('番外篇 终章'), findsOneWidget);

          await tester.tap(find.text('番外篇 终章'));
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.byType(ComicReaderPage), findsOneWidget);
        },
        variant: TargetPlatformVariant.only(platform),
      );

      testWidgets(
        '$label: Copy search -> detail & empty/error parity',
        (tester) async {
          final repo = (await tester.runAsync(() => _buildCopyRepo()))!;
          ComicWorkspaceController.instance.attachRepository(
            repo,
            attachDefaultPresenter: false,
          );

          await tester.pumpWidget(
            _wrapApp(
              ComicSearchPage(repository: repo),
              platform: platform,
            ),
          );
          await tester.pump();
          await tester.enterText(find.byType(EditableText).first, '星辰');
          await tester.testTextInput.receiveAction(TextInputAction.search);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.text('星辰拷贝'), findsOneWidget);
          await tester.tap(find.text('星辰拷贝'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));

          expect(find.byType(ComicDetailPage), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(ComicDetailPage),
              matching: find.text('拷贝漫画 · 连载中'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byType(ComicDetailPage),
              matching: find.text('雾野'),
            ),
            findsOneWidget,
          );
          expect(find.text('开始阅读'), findsOneWidget);
          expect(find.text('第1话'), findsOneWidget);
        },
        variant: TargetPlatformVariant.only(platform),
      );

      testWidgets(
        '$label: Baozi empty chapters displays clear notice',
        (tester) async {
          final repo = (await tester.runAsync(
            () => _buildBaoziRepo(emptyChapters: true),
          ))!;
          await tester.pumpWidget(
            _wrapApp(
              ComicDetailPage(
                repository: repo,
                comicId: 'baozi-book-1',
              ),
              platform: platform,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 150));

          expect(find.text('暂无可阅读章节'), findsOneWidget);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }
  });
}
