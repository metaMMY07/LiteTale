import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/network/comic_cover_provider.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/comics/comic_account_page.dart';
import 'package:wild/pages/comics/comic_detail_page.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/pages/comics/comic_library_tabs.dart';
import 'package:wild/pages/comics/comic_reader_page.dart';
import 'package:wild/pages/comics/comic_search_page.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home_page.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/wenku_webview.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

class _FakePresenter implements SourceVerificationPresenter {
  int calls = 0;
  bool result = true;
  VoidCallback? onPresent;

  @override
  Future<bool> present(SourceVerificationRequest request) async {
    calls++;
    onPresent?.call();
    return result;
  }
}

class _FakeSessionReader implements SourceBrowserSessionReader {
  @override
  Future<SourceBrowserSession?> read(SourceAccessIssue issue) async =>
      SourceBrowserSession(
        scope: issue.sessionScope,
        userAgent: 'Mozilla/5.0 LiteTaleTestUA',
        cookiesByOrigin: {
          for (final origin in issue.trustedOrigins)
            origin.origin: [
              SourceBrowserCookie(
                name: 'cf_clearance',
                value: 'mock-ok',
                domain: origin.host,
                secure: origin.scheme == 'https',
                httpOnly: true,
              ),
            ],
        },
        capturedAt: DateTime.now(),
      );
}

class _FakeLoginWebView extends WenkuWebView {
  String url = 'about:blank';
  String scriptResult =
      '{"cookie":"token=web-cookie-token-123","ls":{},"ss":{}}';
  VoidCallback? _loaded;
  bool Function(String)? allowNavigation;

  @override
  Future<void> initialize({
    required VoidCallback onLoaded,
    required void Function(String) onError,
    bool Function(String)? allowMainFrameNavigation,
    VoidCallback? onNavigationBlocked,
    bool normalBrowserUserAgent = false,
    bool iosBiliCompatibility = false,
    bool enableVerificationCookies = false,
  }) async {
    _loaded = onLoaded;
    allowNavigation = allowMainFrameNavigation;
  }

  @override
  Future<void> loadUrl(String url) async {
    this.url = url;
    _loaded?.call();
  }

  @override
  Future<String> currentUrl() async => url;

  @override
  Future<dynamic> executeScript(String script) async => scriptResult;

  @override
  Future<void> persistSession() async {}

  @override
  Future<void> dispose() async {}

  @override
  Widget buildTransferable() => const SizedBox(key: ValueKey('fake-webview'));
}

({
  ComicRepository repo,
  _FakePresenter presenter,
  void Function(bool locked) setPage2Gate,
})
_buildMockEnv({int chapterCount = 2, List<int>? chapterOffsets}) {
  var page2Locked = true;
  final presenter =
      _FakePresenter()
        ..onPresent = () {
          page2Locked = false;
        };
  final client = MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/v3/roasts') {
      final second = request.url.queryParameters['chapter_id'] == 'ch-2';
      return _json({
        'code': 200,
        'results': {
          'total': second ? 1 : 2,
          'offset': 0,
          'list': List.generate(
            second ? 1 : 2,
            (i) => {
              'id': '${second ? 'b' : 'a'}$i',
              'user_name': '读者',
              'create_at': '2026-12-05',
              'comment': '${second ? '第二话' : '第一话'}的评论$i',
            },
          ),
        },
      });
    }
    final qp = request.url.queryParameters;
    if (path == '/api/v3/recs') {
      expect(qp['pos'], '3200102');
      expect(qp['offset'], '0');
      return _json({
        'code': 200,
        'results': {
          'total': 1,
          'list': [
            {
              'comic': {'path_word': 'book-rec', 'name': '更多推荐作品'},
            },
          ],
        },
      });
    }
    if (path == '/api/v3/h5/homeIndex2') {
      return _json({
        'code': 200,
        'results': {
          'banners': const [],
          'recComics': {
            'list': [
              {
                'comic': {
                  'path_word': 'book-1',
                  'name': '星辰之歌',
                  'cover': 'https://cdn/cover1.png',
                  'author': [
                    {'name': '作者A'},
                  ],
                },
              },
            ],
          },
          'rankDayComics': {'list': const []},
          'rankWeekComics': {'list': const []},
          'rankMonthComics': {'list': const []},
          'hotComics': {
            'list': [
              {
                'comic': {
                  'path_word': 'book-2',
                  'name': '夜空旅人',
                  'cover': 'https://cdn/cover2.png',
                },
              },
            ],
          },
          'newComics': {'list': const []},
          'finishComics': {'list': const []},
          'topics': {
            'list': [
              {
                'path_word': 'topic-1',
                'title': '科幻精选',
                'cover': 'https://cdn/topic1.png',
                'brief': '精选合集',
              },
            ],
          },
        },
      });
    }
    if (path == '/api/v3/h5/filter/comic/tags') {
      return _json({
        'code': 200,
        'results': {
          'theme': [
            {'name': '科幻', 'path_word': 'kehuan', 'count': 12},
          ],
          'top': [
            {'name': '连载中', 'path_word': 'serial'},
          ],
          'ordering': [
            {'name': '人气优先', 'path_word': '-popular'},
            {'name': '最近更新', 'path_word': '-datetime_updated'},
          ],
        },
      });
    }
    if (path == '/api/v3/comics') {
      return _json({
        'code': 200,
        'results': {
          'total': 1,
          'list': [
            {
              'path_word': 'book-1',
              'name': '星辰之歌',
              'cover': 'https://cdn/cover1.png',
            },
          ],
        },
      });
    }
    if (path == '/api/v3/ranks') {
      return _json({
        'code': 200,
        'results': {
          'list': [
            {
              'comic': {
                'path_word': 'book-2',
                'name': '夜空旅人',
                'cover': 'https://cdn/cover2.png',
              },
            },
          ],
        },
      });
    }
    if (path == '/api/v3/topics') {
      return _json({
        'code': 200,
        'results': {
          'list': [
            {
              'path_word': 'topic-1',
              'title': '科幻精选',
              'cover': 'https://cdn/topic1.png',
              'brief': '精选合集',
            },
          ],
        },
      });
    }
    if (path == '/api/v3/search/comic') {
      final offset = int.tryParse(qp['offset'] ?? '0') ?? 0;
      if (offset == 0) {
        return _json({
          'code': 200,
          'results': {
            'total': 21,
            'list': [
              {
                'path_word': 'book-1',
                'name': '星辰之歌',
                'cover': 'https://cdn/cover1.png',
              },
            ],
          },
        });
      }
      return _json({
        'code': 200,
        'results': {
          'total': 21,
          'list': [
            {
              'path_word': 'book-3',
              'name': '第二页漫画',
              'cover': 'https://cdn/cover2.png',
            },
          ],
        },
      });
    }
    if (path == '/api/v3/comic2/book-1') {
      return _json({
        'code': 200,
        'results': {
          'comic': {
            'path_word': 'book-1',
            'name': '星辰之歌',
            'cover': 'https://cdn/cover1.png',
            'brief': '一部跨越光年的作品简介',
            'popular': 9900,
            'status': {'value': 0, 'display': '连载中'},
            'author': [
              {'name': '作者A'},
            ],
            'theme': [
              {'name': '科幻', 'path_word': 'kehuan'},
            ],
          },
          'groups': {
            'default': {
              'path_word': 'default',
              'name': '连载话',
              'count': chapterCount,
            },
            'tankobon': {'path_word': 'tankobon', 'name': '单行本', 'count': 1},
          },
        },
      });
    }
    if (path == '/api/v3/comic/book-1/group/default/chapters') {
      final offset = int.parse(qp['offset']!);
      chapterOffsets?.add(offset);
      return _json({
        'code': 200,
        'results': {
          'total': chapterCount,
          'offset': offset,
          'list': [
            for (
              var i = offset + 1;
              i <= chapterCount && i <= offset + 100;
              i++
            )
              {
                'uuid': 'ch-$i',
                'name': switch (i) {
                  1 => '第01话 启程',
                  2 => '第02话 航线',
                  _ => '第$i话',
                },
              },
          ],
        },
      });
    }
    if (path == '/api/v3/comic/book-1/group/tankobon/chapters') {
      return _json({
        'code': 200,
        'results': {
          'total': 1,
          'list': [
            {'uuid': 'vol-1', 'name': '第01卷 典藏'},
          ],
        },
      });
    }
    if (path == '/api/v3/comic/book-1/chapter/ch-1') {
      return _json({
        'code': 200,
        'results': {
          'chapter': {
            'uuid': 'ch-1',
            'name': '第01话 启程',
            'comic_path_word': 'book-1',
            'prev': null,
            'next': 'ch-2',
            'contents': [
              {'url': 'https://cdn/p1.png'},
              {'url': 'https://cdn/p2_gate.png'},
              {'url': 'https://cdn/p3.png'},
            ],
            'words': [0, 1, 2],
          },
        },
      });
    }
    if (path == '/api/v3/comic/book-1/chapter/ch-2') {
      return _json({
        'code': 200,
        'results': {
          'chapter': {
            'uuid': 'ch-2',
            'name': '第02话 航线',
            'comic_path_word': 'book-1',
            'prev': 'ch-1',
            'next': null,
            'contents': [
              {'url': 'https://cdn/p1.png'},
            ],
            'words': [0],
          },
        },
      });
    }
    if (path == '/api/kb/web/login' && request.method == 'POST') {
      return _json({
        'code': 200,
        'results': {
          'token': 'pw-token-999',
          'user_id': 'u-999',
          'username': 'reader01',
          'nickname': '读者一号',
        },
      });
    }
    if (path == '/api/v3/member/info') {
      final auth = (request.headers['authorization'] ?? '').toLowerCase();
      if (!auth.contains('token')) {
        return http.Response('{"code":401,"message":"unauthorized"}', 401);
      }
      return _json({
        'code': 200,
        'results': {
          'user_id': 'u-999',
          'username': 'reader01',
          'nickname': '读者一号',
        },
      });
    }
    if (path == '/api/v3/member/collect/comics') {
      return http.Response('{"code":401,"message":"login required"}', 401);
    }
    if (path == '/p2_gate.png' && page2Locked) {
      return http.Response(
        '<html><title>Just a moment...</title></html>',
        403,
        headers: const {'content-type': 'text/html; charset=utf-8'},
      );
    }
    if (path.endsWith('.png')) {
      return http.Response.bytes(
        base64Decode(_pngBase64),
        200,
        headers: const {'content-type': 'image/png'},
      );
    }
    return http.Response('missing $path', 404);
  });

  final config = ComicSourceConfig.copy;
  final authority = SourceSessionAuthority(
    reader: _FakeSessionReader(),
    probe: HttpSourceSessionProbe(clientFactory: () => client),
  );
  final transport = ComicHttpTransport(
    clientFactory: () => client,
    sessionAuthority: authority,
  );
  final broker = SourceVerificationBroker(
    presenter: presenter,
    sessionAuthority: authority,
  );
  final library = ComicLibraryService(MemoryComicLibraryStore());
  final account = ComicAccountService(
    config: config,
    transport: transport,
    store: MemoryComicAccountStore(),
    verification: broker,
  );
  final repo = ComicRepository(
    config: config,
    transport: transport,
    library: library,
    account: account,
    verification: broker,
    sessionAuthority: authority,
  );
  return (
    repo: repo,
    presenter: presenter,
    setPage2Gate: (locked) => page2Locked = locked,
  );
}

void main() {
  tearDown(() async {
    ComicWorkspaceController.instance.setComicMode(false);
    ComicWorkspaceController.instance.updateReaderSettings(
      const ComicReaderSettings(),
    );
  });

  testWidgets(
    'iOS Copy keeps the tapped recommendation on cancelled swipe and pop',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);
      final env = _buildMockEnv();
      await env.repo.ensureReady();
      addTearDown(env.repo.close);
      Future<Uint8List> loader(String _) async => base64Decode(_pngBase64);
      final site = ComicSite.copy.id;
      ComicCoverSources.register(site, loader, revision: () => 1);
      addTearDown(() => ComicCoverSources.unregister(site, loader));
      await tester.pumpWidget(
        BlocProvider(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: ComicHomePage(repository: env.repo),
          ),
        ),
      );
      final card = find.byType(ComicCoverCard).first;
      final reveal = find.descendant(
        of: card,
        matching: find.byKey(const ValueKey('cover-reveal')),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 20 && reveal.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      final initial = tester.element(reveal);
      for (var visit = 0; visit < 2; visit++) {
        await tester.tap(card);
        await tester.pumpAndSettle();
        final detail = find.byType(AppleDetailGlass);
        final route = ModalRoute.of(tester.element(detail))!;
        expect(route, isA<BookCoverRoute<void>>());
        expect(find.text('开始阅读'), findsOneWidget);
        if (visit == 0) {
          final gesture = await tester.startGesture(const Offset(1, 320));
          await gesture.moveBy(const Offset(30, 0));
          await tester.pump();
          await gesture.moveBy(const Offset(52, 0));
          await tester.pump(const Duration(milliseconds: 180));
          expect(route.popGestureInProgress, isTrue);
          await gesture.up();
          await tester.pumpAndSettle();
          expect(route.isCurrent, isTrue);
          expect(initial.mounted, isTrue);
        }
        Navigator.of(tester.element(detail)).pop();
        await tester.pumpAndSettle();
        expect(tester.element(reveal), same(initial));
        expect(tester.widget<FadeTransition>(reveal).opacity.value, 1);
        expect(tester.takeException(), isNull);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'COPY 编辑推荐更多 opens the real recommendation list',
    (tester) async {
      final env = _buildMockEnv();
      await env.repo.ensureReady();
      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(home: ComicHomePage(repository: env.repo)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('更多').first);
      await tester.pumpAndSettle();
      expect(find.text('更多推荐作品'), findsOneWidget);
      expect(find.text('编辑推荐'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'ComicHomePage renders Discover, Category, Rank, Topics and ComicSearchPage pagination',
    (tester) async {
      final env = _buildMockEnv();
      await env.repo.ensureReady();

      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: materialYouTheme(Brightness.light),
            home: ComicHomePage(repository: env.repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('星辰之歌'), findsWidgets);
      expect(find.text('夜空旅人'), findsWidgets);

      await tester.tap(find.text('分类'));
      await tester.pumpAndSettle();
      expect(find.text('星辰之歌'), findsWidgets);

      await tester.tap(find.text('排行'));
      await tester.pumpAndSettle();
      expect(find.text('夜空旅人'), findsWidgets);

      await tester.tap(find.text('专题'));
      await tester.pumpAndSettle();
      expect(find.text('科幻精选'), findsWidgets);

      // Verify Search & Pagination
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ComicSearchPage(repository: env.repo),
        ),
      );
      await tester.enterText(find.byType(TextField), '星辰');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('星辰之歌'), findsOneWidget);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(find.text('第二页漫画'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'ComicDetailPage jumps to a paginated chapter range and selects only that range',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);
      final offsets = <int>[];
      final env = _buildMockEnv(chapterCount: 255, chapterOffsets: offsets);
      await env.repo.ensureReady();

      await tester.pumpWidget(
        MaterialApp(
          theme:
              defaultTargetPlatform == TargetPlatform.iOS
                  ? iosGlassTheme(Brightness.light)
                  : materialYouTheme(Brightness.light),
          home: ComicDetailPage(repository: env.repo, comicId: 'book-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(offsets, [0]);
      expect(find.text('1-100'), findsOneWidget);
      expect(find.text('101-200'), findsOneWidget);
      expect(find.text('201-255'), findsOneWidget);
      expect(find.text('第01话 启程'), findsOneWidget);

      await tester.tap(find.text('201-255'));
      await tester.pumpAndSettle();
      expect(offsets, [0, 100, 200]);
      expect(find.text('第201话'), findsOneWidget);
      expect(find.text('第01话 启程'), findsNothing);

      await tester.tap(find.text('正序'));
      await tester.pumpAndSettle();
      expect(find.text('第255话'), findsOneWidget);
      await tester.tap(find.text('101-200'));
      await tester.pumpAndSettle();
      expect(find.text('第200话'), findsOneWidget);
      await tester.longPress(find.text('第200话'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      expect(find.text('预加载(100)'), findsOneWidget);
      expect(offsets, [0, 100, 200]);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'ComicDetailPage supports group tabs, sort toggle, batch cache, bookmark, and explicit remote shelf error',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);
      final env = _buildMockEnv();
      await env.repo.ensureReady();
      env.setPage2Gate(false);

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: ComicDetailPage(
            repository: env.repo,
            comicId: 'book-1',
            initialComic: const ComicSummary(
              site: ComicSite.copy,
              pathWord: 'book-1',
              title: '星辰之歌',
              coverUrl: 'https://cdn/cover1.png',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('第01话 启程'), findsOneWidget);
      expect(find.text('第02话 航线'), findsOneWidget);
      expect(find.textContaining('一部跨越光年的作品简介'), findsOneWidget);

      // Group switch to real `detail.groups` via iOS AppleGlassMenu (no ChoiceChip)
      expect(find.byType(ChoiceChip), findsNothing);
      final groupMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-detail-group-menu')),
      );
      expect(
        groupMenu.items.map((e) => e['value']).toList(),
        equals(['default', 'tankobon']),
      );
      groupMenu.onSelect('tankobon');
      await tester.pumpAndSettle();
      expect(find.text('第01卷 典藏'), findsOneWidget);

      // Switch back & toggle reverse sort
      tester
          .widget<AppleGlassMenu>(
            find.byKey(const ValueKey('comic-detail-group-menu')),
          )
          .onSelect('default');
      await tester.pumpAndSettle();
      await tester.tap(find.text('正序'));
      await tester.pumpAndSettle();
      expect(find.text('倒序'), findsOneWidget);

      // Bookmark toggles into local library without remote write
      await tester.tap(find.bySemanticsLabel('加入书架'));
      await tester.pumpAndSettle();
      expect(await env.repo.isBookmarked('book-1'), isTrue);

      // Multi-select + batch cache
      await tester.ensureVisible(find.text('第01话 启程'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('第01话 启程'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('预加载(1)'));
      await tester.pumpAndSettle();
      expect(find.text('全选'), findsNothing);
      final cachedChapter = await env.repo.chapter('book-1', 'ch-1');
      final cachedImage = await env.repo.image(cachedChapter.pages.first);
      expect(cachedImage.fromCache, isTrue);

      // Bookshelf renders local collection without segmented remote toggle, while
      // remote bookshelf lives under ComicAccountPage and reports login notice cleanly.
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(body: ComicBookshelfView(repository: env.repo)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('星辰之歌'), findsOneWidget);
      expect(find.text('远端书架'), findsNothing);

      await env.repo.account.acceptWebToken(
        token: 'expired-tok',
        userId: 'u-999',
        username: 'reader01',
        nickname: '读者一号',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: ComicAccountPage(repository: env.repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('拷贝远端书架'));
      await tester.pumpAndSettle();
      expect(find.textContaining('登录已失效'), findsOneWidget);
      expect(find.text('原站验证'), findsOneWidget);
      expect(await env.repo.isBookmarked('book-1'), isTrue);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'ComicReaderPage supports RTL/LTR/vertical modes, zoom drag lock, inline verification recovery keeping page position, and prev/next chapters',
    (tester) async {
      final env = _buildMockEnv();
      await env.repo.ensureReady();
      ComicWorkspaceController.instance.updateReaderSettings(
        const ComicReaderSettings(mode: ComicReaderMode.singlePageRtl),
      );

      final detail = await env.repo.detail('book-1');
      final chapters = await env.repo.chapters('book-1');

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ComicReaderPage(
            repository: env.repo,
            detail: detail,
            initialChapterId: 'ch-1',
            initialPageIndex: 1,
            chapters: chapters.items,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // RTL PageView renders page 2 at initialPageIndex: 1 and reveals challenge recovery
      final pageView = tester.widget<PageView>(find.byType(PageView));
      expect(pageView.reverse, isTrue);
      expect(find.text('第 2 / 3 页'), findsOneWidget);
      expect(find.textContaining('单页右→左'), findsNothing);
      expect(find.text('原站验证'), findsOneWidget);
      expect(find.byTooltip('重新加载'), findsOneWidget);

      // Complete challenge via visible button -> retries cleanly at page index 1
      await tester.tap(find.text('原站验证'));
      await tester.pumpAndSettle();
      expect(env.presenter.calls, 1);
      expect(find.text('原站验证'), findsNothing);
      expect(find.text('第 2 / 3 页'), findsOneWidget);

      // Double-tap zoom locks PageView drag (NeverScrollableScrollPhysics)
      expect(find.byType(InteractiveViewer), findsWidgets);
      final viewer = find.byType(InteractiveViewer).first;
      final center = tester.getCenter(viewer);
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      final zoomedPageView = tester.widget<PageView>(find.byType(PageView));
      expect(zoomedPageView.physics, isA<NeverScrollableScrollPhysics>());

      // Switch to next chapter preserves reading session transitions cleanly
      await tester.tap(find.byTooltip('下一话'));
      await tester.pumpAndSettle();
      expect(find.text('第02话 航线'), findsWidgets);
      expect(find.text('第 1 / 1 页'), findsOneWidget);
      expect(find.textContaining('单页右→左'), findsNothing);

      // Switch reading mode via settings sheet to vertical strip
      ComicWorkspaceController.instance.updateReaderSettings(
        const ComicReaderSettings(mode: ComicReaderMode.verticalStrip),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PageView), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'ComicAccountPage handles password login, logout and ComicWebLoginPage acceptWebToken extraction',
    (tester) async {
      final env = _buildMockEnv();
      await env.repo.ensureReady();

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ComicAccountPage(repository: env.repo),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'reader01');
      await tester.enterText(find.byType(TextField).at(1), 'secret');
      await tester.tap(find.widgetWithText(FilledButton, '账号密码登录'));
      await tester.pumpAndSettle();
      expect(env.repo.account.isLoggedIn, isTrue);
      expect(find.textContaining('读者一号'), findsOneWidget);

      await tester.tap(find.text('退出登录'));
      await tester.pumpAndSettle();
      expect(env.repo.account.isLoggedIn, isFalse);

      bool? webResult;
      final loginWeb = _FakeLoginWebView();
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () async {
                      webResult = await Navigator.of(context).push<bool>(
                        MaterialPageRoute<bool>(
                          builder:
                              (_) => ComicWebLoginPage(
                                repository: env.repo,
                                webViewFactory: () => loginWeb,
                              ),
                        ),
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        loginWeb.allowNavigation?.call(
          'https://www.copy4000.com/web/login/loginByAccount',
        ),
        isTrue,
      );
      expect(
        loginWeb.allowNavigation?.call('https://api.copy4000.com/member/info'),
        isFalse,
      );
      expect(
        loginWeb.allowNavigation?.call('https://unapproved.copy4000.com/login'),
        isFalse,
      );
      expect(
        loginWeb.allowNavigation?.call('http://www.copy4000.com/login'),
        isFalse,
      );
      expect(
        loginWeb.allowNavigation?.call('https://reader@www.copy4000.com/login'),
        isFalse,
      );
      await tester.tap(find.text('已完成登录，校验账号'));
      await tester.pumpAndSettle();
      expect(webResult, isTrue);
      expect(env.repo.account.isLoggedIn, isTrue);
      expect(env.repo.account.account?.token, 'web-cookie-token-123');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'HomePage preserves 4 main tabs across ComicMode on and off transitions',
    (tester) async {
      final env = _buildMockEnv();
      await env.repo.ensureReady();
      ComicWorkspaceController.instance.attachRepository(env.repo);
      final auth = AuthCubit();
      final shelf = BookshelfCubit();
      final updates = UpdateCubit();
      addTearDown(auth.close);
      addTearDown(shelf.close);
      addTearDown(updates.close);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: auth),
            BlocProvider<BookshelfCubit>.value(value: shelf),
            BlocProvider<UpdateCubit>.value(value: updates),
            BlocProvider<ThemeCubit>(create: (_) => ThemeCubit()),
          ],
          child: MaterialApp(
            theme: materialYouTheme(Brightness.light),
            home: const HomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ComicHomePage), findsNothing);
      expect(find.text('发现'), findsWidgets);
      expect(find.text('书架'), findsWidgets);
      expect(find.text('历史'), findsWidgets);
      expect(find.text('我的'), findsWidgets);

      expect(
        find.byKey(const ValueKey('discovery-comic-switch')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('discovery-source-switch')));
      await tester.pumpAndSettle();
      final copyOption = find.byKey(
        const ValueKey('discovery-source-option-comics:copy'),
      );
      await tester.ensureVisible(copyOption);
      await tester.tap(copyOption);
      await tester.pumpAndSettle();
      expect(find.byType(ComicHomePage), findsOneWidget);
      expect(find.text('星辰之歌'), findsWidgets);

      ComicWorkspaceController.instance.setComicMode(false);
      await tester.pumpAndSettle();
      expect(find.byType(ComicHomePage), findsNothing);
      expect(activeSource.value, SourceId.wenku8);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'reader comments follow the current chapter and page bookmarks can return to a saved page',
    (tester) async {
      final env = _buildMockEnv();
      env.setPage2Gate(false);
      await env.repo.ensureReady();
      final detail = await env.repo.detail('book-1');
      final chapters = await env.repo.chapters('book-1');
      ComicWorkspaceController.instance.updateReaderSettings(
        const ComicReaderSettings(mode: ComicReaderMode.singlePageLtr),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ComicReaderPage(
            repository: env.repo,
            detail: detail,
            initialChapterId: 'ch-1',
            chapters: chapters.items,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ComicReaderBottomBar>(find.byType(ComicReaderBottomBar))
            .commentCount,
        2,
      );
      await tester.tap(find.byTooltip('添加本页书签'));
      await tester.pumpAndSettle();
      expect(env.repo.isPageBookmarked('book-1', 'ch-1', 0), true);
      expect(env.repo.bookmarks, isEmpty);
      expect(
        tester
            .widget<ComicReaderTopBar>(find.byType(ComicReaderTopBar))
            .bookmarked,
        true,
      );

      tester
          .widget<ComicReaderBottomBar>(find.byType(ComicReaderBottomBar))
          .onSeekPage(1);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ComicReaderTopBar>(find.byType(ComicReaderTopBar))
            .bookmarked,
        false,
      );
      await tester.tap(find.byTooltip('添加本页书签'));
      await tester.pumpAndSettle();
      expect(env.repo.pageBookmarks('book-1'), hasLength(2));

      await tester.tap(find.byTooltip('本话评论'));
      await tester.pumpAndSettle();
      expect(find.text('第01话 启程 · 评论 2'), findsOneWidget);
      expect(find.text('第一话的评论0'), findsOneWidget);
      expect(find.text('第二话的评论0'), findsNothing);
      await tester.tap(find.byTooltip('关闭评论'));
      await tester.pumpAndSettle();
      expect(find.text('第 2 / 3 页'), findsOneWidget);

      await tester.tap(find.byTooltip('下一话'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ComicReaderTopBar>(find.byType(ComicReaderTopBar))
            .bookmarked,
        false,
      );
      expect(
        tester
            .widget<ComicReaderBottomBar>(find.byType(ComicReaderBottomBar))
            .commentCount,
        1,
      );
      await tester.tap(find.byTooltip('本话评论'));
      await tester.pumpAndSettle();
      expect(find.text('第02话 航线 · 评论 1'), findsOneWidget);
      expect(find.text('第二话的评论0'), findsOneWidget);
      expect(find.text('第一话的评论0'), findsNothing);
      await tester.tap(find.byTooltip('关闭评论'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('目录'));
      await tester.pumpAndSettle();
      expect(find.text('目录与书签'), findsOneWidget);
      await tester.tap(find.text('第01话 启程 · 第 2 页'));
      await tester.pumpAndSettle();
      expect(find.text('第 2 / 3 页'), findsOneWidget);
      expect(
        tester
            .widget<ComicReaderTopBar>(find.byType(ComicReaderTopBar))
            .bookmarked,
        true,
      );
      expect(
        tester
            .widget<ComicReaderBottomBar>(find.byType(ComicReaderBottomBar))
            .commentCount,
        2,
      );
      await tester.tap(find.byTooltip('移除本页书签'));
      await tester.pumpAndSettle();
      expect(env.repo.isPageBookmarked('book-1', 'ch-1', 1), false);
      expect(env.repo.isPageBookmarked('book-1', 'ch-1', 0), true);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
