import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/comics/comic_detail_page.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/pages/comics/comic_search_page.dart';
import 'package:wild/pages/home/index_page.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/expressive_loading_indicator.dart';
import 'package:wild/widgets/source_settings.dart';

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

class _FilterMockEnv {
  _FilterMockEnv({Completer<void>? gate}) : gate = gate ?? (Completer<void>()..complete()) {
    late final MockClient client;
    client = MockClient((request) async {
      await this.gate.future;
      final path = request.url.path;
      if (path == '/api/v3/h5/homeIndex2') {
        return _json({
          'code': 200,
          'results': {
            'banners': [],
            'recComics': {'list': []},
            'rankDayComics': {'list': []},
            'rankWeekComics': {'list': []},
            'rankMonthComics': {'list': []},
            'hotComics': [],
            'newComics': [],
            'finishComics': {'list': []},
            'topics': {'list': []},
          },
        });
      }
      if (path == '/api/v3/h5/filter/comic/tags') {
        return _json({
          'code': 200,
          'results': {
            'theme': [
              {'name': '奇幻', 'path_word': 'fantasy', 'count': 12},
              {'name': '校园', 'path_word': 'campus', 'count': 8},
            ],
            'top': [],
            'ordering': [
              {'name': '人气', 'path_word': 'popular'},
              {'name': '更新', 'path_word': 'datetime_updated'},
            ],
          },
        });
      }
      if (path == '/api/v3/comics') {
        discoverQueries.add(request.url.queryParameters);
        return _json({
          'code': 200,
          'results': {
            'list': [
              {
                'path_word': 'book-1',
                'name': '星辰之歌',
                'author': [
                  {'name': '羽川'},
                ],
                'cover': '',
              },
            ],
            'total': 1,
            'limit': 21,
            'offset': 0,
          },
        });
      }
      if (path == '/api/v3/ranks') {
        rankQueries.add(request.url.queryParameters);
        return _json({
          'code': 200,
          'results': {
            'list': [
              {
                'comic': {
                  'path_word': 'book-2',
                  'name': '夜空旅人',
                  'author': [
                    {'name': '夏目'},
                  ],
                  'cover': '',
                },
              },
            ],
            'total': 1,
            'limit': 21,
            'offset': 0,
          },
        });
      }
      if (path == '/api/v3/comic2/book-1') {
        return _json({
          'code': 200,
          'results': {
            'is_lock': false,
            'is_login': false,
            'is_vip': false,
            'is_banned': false,
            'comic': {
              'path_word': 'book-1',
              'name': '星辰之歌',
              'author': [
                {'name': '羽川'},
              ],
              'cover': '',
              'brief': '少女在夜空中点亮星图。',
              'status': {'value': 0, 'display': '连载中'},
              'free_type': {'value': 1, 'display': '免费'},
              'datetime_updated': '2026-12-01',
              'last_chapter': {'uuid': 'ch-1', 'name': '第01话'},
              'theme': [
                {'name': '奇幻', 'path_word': 'fantasy'},
                {'name': '校园', 'path_word': 'campus'},
              ],
            },
            'groups': {
              'default': {'path_word': 'default', 'name': '连载话', 'count': 1},
            },
          },
        });
      }
      if (path == '/api/v3/comic/book-1/group/default/chapters') {
        return _json({
          'code': 200,
          'results': {
            'list': [
              {
                'uuid': 'ch-1',
                'name': '第01话',
                'index': 0,
                'size': 2,
                'ordered': 1,
                'datetime_created': '2026-12-01',
              },
            ],
            'total': 1,
            'limit': 50,
            'offset': 0,
          },
        });
      }
      if (path == '/api/v3/search/comic') {
        return _json({
          'code': 200,
          'results': {'list': [], 'total': 0, 'limit': 20, 'offset': 0},
        });
      }
      return _json({'code': 200, 'results': {}});
    });
    const config = ComicSourceConfig.copy;
    final authority = SourceSessionAuthority();
    final transport = ComicHttpTransport(
      clientFactory: () => client,
      sessionAuthority: authority,
    );
    final broker = SourceVerificationBroker(sessionAuthority: authority);
    final library = ComicLibraryService(MemoryComicLibraryStore());
    final account = ComicAccountService(
      config: config,
      transport: transport,
      store: MemoryComicAccountStore(),
      verification: broker,
    );
    repo = ComicRepository(
      config: config,
      transport: transport,
      library: library,
      account: account,
      verification: broker,
      sessionAuthority: authority,
    );
  }

  final Completer<void> gate;
  late final ComicRepository repo;
  final List<Map<String, String>> discoverQueries = [];
  final List<Map<String, String>> rankQueries = [];
}

void main() {
  testWidgets(
    'Android ComicDetailPage uses transparent extended AppBar, top-right tags sheet, and AppLoadingIndicator',
    (tester) async {
      final gate = Completer<void>();
      final env = _FilterMockEnv(gate: gate);
      await env.repo.ensureReady();

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ComicDetailPage(
            repository: env.repo,
            comicId: 'book-1',
            initialComic: const ComicSummary(
              site: ComicSite.copy,
              pathWord: 'book-1',
              title: '星辰之歌',
              coverUrl: '',
            ),
          ),
        ),
      );
      await tester.pump();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.extendBodyBehindAppBar, isTrue);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.backgroundColor, Colors.transparent);
      expect(find.byType(ExpressiveLoadingIndicator), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();

      // Body no longer renders duplicate ActionChip tags; top-right button opens sheet.
      expect(find.byType(ActionChip), findsNothing);
      final tagsBtn = find.byKey(const ValueKey('comic-detail-tags'));
      expect(tagsBtn, findsOneWidget);
      await tester.tap(tagsBtn);
      await tester.pumpAndSettle();
      expect(find.text('书籍标签'), findsOneWidget);
      expect(find.text('校园'), findsOneWidget);

      await tester.tap(find.text('校园'));
      await tester.pumpAndSettle();
      expect(find.byType(ComicCategoryPage), findsOneWidget);
      expect(
        env.discoverQueries.any((q) => q['theme'] == 'campus'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Android IndexPage and ComicHomePage share unified source bottom sheet and support extensible comic entries',
    (tester) async {
      final env = _FilterMockEnv();
      await env.repo.ensureReady();
      final auth = AuthCubit();
      final host = ApiHostCubit(read: () async => '', write: (_) async {});
      await host.initialized;
      String? customSelected;
      final prevProvider = comicDiscoverySourceProvider;
      final prevHandler = comicDiscoverySourceHandler;
      comicDiscoverySourceProvider =
          () => const [
            DiscoverySourceEntry(
              value: 'comics:custom_js',
              label: '扩展漫画源（导入）',
              isComic: true,
              isImported: true,
            ),
          ];
      comicDiscoverySourceHandler = (context, value) {
        if (value == 'comics:custom_js') {
          customSelected = value;
          return true;
        }
        return false;
      };
      addTearDown(() {
        comicDiscoverySourceProvider = prevProvider;
        comicDiscoverySourceHandler = prevHandler;
        auth.close();
        host.close();
      });

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: auth),
            BlocProvider<ApiHostCubit>.value(value: host),
            BlocProvider<ThemeCubit>(create: (_) => ThemeCubit()),
          ],
          child: MaterialApp(
            theme: materialYouTheme(Brightness.light),
            home: const IndexPage(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('discovery-comic-switch')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('discovery-source-switch')));
      await tester.pumpAndSettle();

      final customTile = find.byKey(
        const ValueKey('discovery-source-option-comics:custom_js'),
      );
      await tester.ensureVisible(customTile);
      await tester.tap(customTile);
      await tester.pumpAndSettle();
      expect(customSelected, 'comics:custom_js');

      // ComicHomePage uses the same shared sheet & resolves custom source short label.
      String? pickedInComic;
      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: materialYouTheme(Brightness.light),
            home: ComicHomePage(
              repository: env.repo,
              sourceItems: sourcePickerMenuItems(includeComics: true),
              sourceSelected: 'comics:custom_js',
              onSelectSource: (v) => pickedInComic = v,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('扩展漫画源'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('discovery-source-switch')));
      await tester.pumpAndSettle();
      final copyTile = find.byKey(
        const ValueKey('discovery-source-option-comics:copy'),
      );
      await tester.ensureVisible(copyTile);
      await tester.tap(copyTile);
      await tester.pumpAndSettle();
      expect(pickedInComic, 'comics:copy');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'ComicCategoryTab & ComicRankTab replace ChoiceChips on Android with grouped dropdown without overflow on small/large-text/landscape',
    (tester) async {
      final env = _FilterMockEnv();
      await env.repo.ensureReady();
      addTearDown(tester.view.reset);

      for (final config in const [
        (size: Size(320, 568), scale: 1.4),
        (size: Size(844, 390), scale: 1.0),
      ]) {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = config.size;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: config.size,
              textScaler: TextScaler.linear(config.scale),
            ),
            child: BlocProvider<ThemeCubit>(
              create: (_) => ThemeCubit(),
              child: MaterialApp(
                theme: materialYouTheme(Brightness.light),
                home: ComicHomePage(repository: env.repo),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('分类'));
        await tester.pumpAndSettle();
        expect(find.byType(ChoiceChip), findsNothing);
        final catMenu = find.byKey(const ValueKey('comic-category-filter-menu'));
        expect(catMenu, findsOneWidget);
        await tester.tap(catMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('更新').last);
        await tester.pumpAndSettle();
        expect(
          env.discoverQueries.any((q) => q['ordering'] == 'datetime_updated'),
          isTrue,
        );

        await tester.tap(find.text('排行'));
        await tester.pumpAndSettle();
        expect(find.byType(ChoiceChip), findsNothing);
        final rankMenu = find.byKey(const ValueKey('comic-rank-filter-menu'));
        expect(rankMenu, findsOneWidget);
        await tester.tap(rankMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('周榜').last);
        await tester.pumpAndSettle();
        await tester.tap(rankMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('女频').last);
        await tester.pumpAndSettle();
        expect(
          env.rankQueries.any(
            (q) => q['date_type'] == 'week' && q['audience_type'] == 'female',
          ),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'iOS ComicHomePage uses AppleGlassMenu for Category/Rank filters and CupertinoActivityIndicator while loading',
    (tester) async {
      final gate = Completer<void>();
      final env = _FilterMockEnv(gate: gate);
      await env.repo.ensureReady();

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: ComicSearchPage(repository: env.repo),
        ),
      );
      await tester.enterText(find.byType(CupertinoTextField), 'test');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      expect(find.byType(ExpressiveLoadingIndicator), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: ComicHomePage(repository: env.repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('分类').first);
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsNothing);
      final sortMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-category-sort-menu')),
      );
      final themeMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-category-theme-menu')),
      );
      sortMenu.onSelect('datetime_updated');
      await tester.pumpAndSettle();
      themeMenu.onSelect('campus');
      await tester.pumpAndSettle();
      expect(
        env.discoverQueries.any(
          (q) => q['ordering'] == 'datetime_updated' && q['theme'] == 'campus',
        ),
        isTrue,
      );

      await tester.tap(find.text('排行').first);
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsNothing);
      final dateMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-rank-date-menu')),
      );
      final audienceMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-rank-audience-menu')),
      );
      dateMenu.onSelect('month');
      await tester.pumpAndSettle();
      audienceMenu.onSelect('female');
      await tester.pumpAndSettle();
      expect(
        env.rankQueries.any(
          (q) => q['date_type'] == 'month' && q['audience_type'] == 'female',
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
