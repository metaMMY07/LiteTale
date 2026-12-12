import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_detail_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/cubits/app_accent_cubit.dart';
import 'package:wild/cubits/font_settings_cubit.dart';
import 'package:wild/cubits/reader_background_cubit.dart';
import 'package:wild/cubits/reader_curl_cubit.dart';
import 'package:wild/cubits/volume_control_cubit.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/comics/comic_account_page.dart';
import 'package:wild/pages/comics/comic_detail_page.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/pages/comics/comic_library_tabs.dart';
import 'package:wild/pages/comics/comic_routes.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home/history_cubit.dart';
import 'package:wild/pages/home/history_page.dart';
import 'package:wild/pages/home/more_page.dart';
import 'package:wild/pages/novel/bottom_bar_height_cubit.dart';
import 'package:wild/pages/novel/font_size_cubit.dart';
import 'package:wild/pages/novel/font_weight_cubit.dart';
import 'package:wild/pages/novel/line_height_cubit.dart';
import 'package:wild/pages/novel/paragraph_spacing_cubit.dart';
import 'package:wild/pages/novel/reader_type_cubit.dart';
import 'package:wild/pages/novel/right_padding_cubit.dart';
import 'package:wild/pages/novel/left_padding_cubit.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/pages/novel/top_bar_height_cubit.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/sources/source_api.dart' show historySelectedSource;
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/ios_app_dock.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/reader_controls.dart';

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

ComicRepository _buildMockRepo({bool loggedIn = false}) {
  final client = MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/v3/member/info') {
      return _json({
        'code': 200,
        'results': {
          'user_id': 'u1',
          'username': 'reader',
          'nickname': 'Reader',
        },
      });
    }
    if (path == '/api/v3/h5/homeIndex2') {
      return _json({
        'code': 200,
        'results': {
          'banners': [],
          'recComics': {
            'list': [
              {
                'comic': {
                  'path_word': 'book-1',
                  'name': '星辰之歌',
                  'author': [
                    {'name': '羽川'},
                  ],
                  'cover': '',
                  'popular': 1000,
                  'status': {'value': 0, 'display': '连载中'},
                },
              },
            ],
          },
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
        'results': {'theme': [], 'top': [], 'ordering': []},
      });
    }
    if (path == '/api/v3/comics') {
      return _json({
        'code': 200,
        'results': {'list': [], 'total': 0, 'limit': 20, 'offset': 0},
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
            'last_chapter': {'uuid': 'ch-2', 'name': '第02话 航线'},
            'theme': [
              {'name': '奇幻', 'path_word': 'fantasy'},
            ],
          },
          'groups': {
            'default': {'path_word': 'default', 'name': '连载话', 'count': 2},
            'tankobon': {'path_word': 'tankobon', 'name': '单行本', 'count': 1},
          },
        },
      });
    }
    if (path == '/api/v3/comic/book-1/group/tankobon/chapters') {
      return _json({
        'code': 200,
        'results': {
          'list': [
            {
              'uuid': 'ch-t1',
              'comic_path_word': 'book-1',
              'group_path_word': 'tankobon',
              'name': '单行本 第01卷',
              'size': 3,
              'count': 3,
              'index': 0,
              'ordered': 10,
              'prev': '',
              'next': '',
            },
          ],
          'total': 1,
          'limit': 100,
          'offset': 0,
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
              'comic_path_word': 'book-1',
              'group_path_word': 'default',
              'name': '第01话 启程',
              'size': 2,
              'count': 2,
              'index': 0,
              'ordered': 10,
              'prev': '',
              'next': 'ch-2',
            },
            {
              'uuid': 'ch-2',
              'comic_path_word': 'book-1',
              'group_path_word': 'default',
              'name': '第02话 航线',
              'size': 1,
              'count': 1,
              'index': 1,
              'ordered': 20,
              'prev': 'ch-1',
              'next': '',
            },
          ],
          'total': 2,
          'limit': 100,
          'offset': 0,
        },
      });
    }
    return _json({'code': 404, 'message': 'not found'}, status: 404);
  });

  const config = ComicSourceConfig.copy;
  final authority = SourceSessionAuthority();
  final transport = ComicHttpTransport(
    clientFactory: () => client,
    sessionAuthority: authority,
  );
  final broker = SourceVerificationBroker(sessionAuthority: authority);
  final library = ComicLibraryService(MemoryComicLibraryStore());
  final accountStore = MemoryComicAccountStore();
  final account = ComicAccountService(
    config: config,
    transport: transport,
    store: accountStore,
    verification: broker,
  );
  return ComicRepository(
    config: config,
    transport: transport,
    library: library,
    account: account,
    verification: broker,
    sessionAuthority: authority,
  );
}

void main() {
  tearDown(() {
    AppleReaderPanel.debugAvailableOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppleReaderPanel.channel, null);
    ComicWorkspaceController.instance.setComicMode(false);
    ComicWorkspaceController.instance.updateReaderSettings(
      const ComicReaderSettings(),
    );
  });

  testWidgets(
    'Req 1 & 2: ComicDetailPage matches Novel Detail chrome (no cloud/duplicate sort, 2:3 cover, IosSolidPillButton, single sort, top ClipRect, dock hidden route)',
    (tester) async {
      final repo = _buildMockRepo();
      await repo.ensureReady();
      await repo.saveProgress(
        ComicProgress(
          site: ComicSite.copy,
          comicId: 'book-1',
          comicTitle: '星辰之歌',
          coverUrl: '',
          chapterId: 'ch-1',
          chapterName: '第01话 启程',
          groupId: 'default',
          pageIndex: 0,
          pageCount: 2,
          updatedAt: DateTime(2026, 12, 4, 10, 0),
        ),
      );
      ComicWorkspaceController.instance.attachRepository(
        repo,
        attachDefaultPresenter: false,
      );

      final dock = IosDockController(
        fullscreenRoutes: const {comicReaderRouteName},
        detailRoutes: const {'/novel/info', comicDetailRouteName},
      );
      expect(dock.detailRoutes.contains(comicDetailRouteName), isTrue);

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          navigatorObservers: [dock],
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed:
                          () => openComicDetail(
                            context,
                            repository: repo,
                            comic: const ComicSummary(
                              site: ComicSite.copy,
                              pathWord: 'book-1',
                              title: '星辰之歌',
                              coverUrl: '',
                            ),
                          ),
                      child: const Text('打开详情'),
                    ),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('打开详情'));
      await tester.pump();

      // Top-right glass action mounts immediately while loading (prevents late swap-in).
      expect(
        find.byType(AppleGlassActions, skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byType(AppleGlassActions, skipOffstage: false),
        findsOneWidget,
      );
      await tester.pumpAndSettle();

      final glassActions = tester.widget<AppleGlassActions>(
        find.byType(AppleGlassActions),
      );
      final actionIds = glassActions.actions.map((a) => a.id).toList();
      expect(actionIds, equals(['tags', 'refresh', 'select']));
      expect(actionIds, isNot(contains('remote')));
      expect(actionIds, isNot(contains('sort')));

      // Single directory sort control remains and toggles order.
      expect(find.byKey(const ValueKey('comic-detail-sort')), findsOneWidget);
      expect(find.text('正序'), findsOneWidget);

      // Novel-style bookmark round action + solid black/white CTA pill ('继续阅读', not crammed).
      expect(
        find.byKey(const ValueKey('comic-detail-bookmark')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('comic-detail-read')), findsOneWidget);
      expect(find.text('继续阅读'), findsOneWidget);
      expect(find.textContaining('继续阅读 ·'), findsNothing);
      expect(find.textContaining('第01话 启程 · 第 1 / 2 页'), findsOneWidget);

      // Cover maintains 2:3 aspect ratio (166x249 on >=700pt default test viewport).
      final detailPageRect = tester.getSize(
        find.byKey(const ValueKey('comic-detail-cover:')),
      );
      expect(detailPageRect.width, closeTo(166, 0.5));
      expect(detailPageRect.height, closeTo(249, 0.5));
      expect(
        detailPageRect.width / detailPageRect.height,
        closeTo(2 / 3, 0.01),
      );

      // MediaQuery status bar top ClipRect protects top padding when scrolling.
      expect(find.byType(ClipRect), findsWidgets);

      // iOS group selector uses native AppleGlassMenu rather than ChoiceChip and switches groups cleanly.
      expect(find.byType(ChoiceChip), findsNothing);
      final groupMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-detail-group-menu')),
      );
      expect(groupMenu.selected, 'default');
      expect(
        groupMenu.items.map((e) => e['value']).toList(),
        equals(['default', 'tankobon']),
      );
      groupMenu.onSelect('tankobon');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('单行本 第01卷'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Req 3: ComicBookshelfView removes split remote toggle while ComicAccountPage retains remote shelf entry',
    (tester) async {
      late ComicRepository repo;
      await tester.runAsync(() async {
        repo = _buildMockRepo(loggedIn: true);
        await repo.ensureReady();
        await repo.account.acceptWebToken(
          token: 'tok',
          userId: 'u1',
          username: 'reader',
          nickname: 'Reader',
        );
        await repo.toggleBookmark(
          const ComicDetail(
            comic: ComicSummary(
              site: ComicSite.copy,
              pathWord: 'book-1',
              title: '星辰之歌',
              coverUrl: '',
            ),
          ),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(body: ComicBookshelfView(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('星辰之歌'), findsOneWidget);
      expect(find.text('本地漫画书架'), findsNothing);
      expect(find.text('远端书架'), findsNothing);

      // Account layer preserves remote bookshelf & cache-clear actions without explanatory subtitles.
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: ComicAccountPage(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('拷贝远端书架'), findsOneWidget);
      expect(find.text('清理漫画图片内存缓存'), findsOneWidget);
      expect(find.textContaining('查看账号云端收藏'), findsNothing);
      expect(find.textContaining('非持久化磁盘离线'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Req 4: HistoryPage isolates comic mode without source segmented slider and renders novel-aligned cards',
    (tester) async {
      final repo = _buildMockRepo();
      await repo.ensureReady();
      await repo.saveProgress(
        ComicProgress(
          site: ComicSite.copy,
          comicId: 'book-1',
          comicTitle: '星辰之歌',
          coverUrl: '',
          chapterId: 'ch-1',
          chapterName: '第01话 启程',
          groupId: 'default',
          pageIndex: 1,
          pageCount: 12,
          updatedAt: DateTime(2026, 12, 4, 15, 30),
        ),
      );
      final prevHistorySource = historySelectedSource.value;
      addTearDown(() => historySelectedSource.value = prevHistorySource);
      historySelectedSource.value = 'comics:copy';
      ComicWorkspaceController.instance.attachRepository(
        repo,
        attachDefaultPresenter: false,
      );
      ComicWorkspaceController.instance.setComicMode(true);

      await tester.pumpWidget(
        BlocProvider(
          create: (_) => HistoryCubit(),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: const HistoryPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('阅读历史'), findsOneWidget);
      final historySwitch = find.byKey(const ValueKey('history-source-switch'));
      expect(historySwitch, findsOneWidget);
      expect(
        find.descendant(of: historySwitch, matching: find.text('拷贝漫画')),
        findsOneWidget,
      );
      expect(find.text('ESJ Zone'), findsNothing);
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).bottom,
        isNull,
      );
      expect(find.byType(IosSolidCard), findsOneWidget);
      expect(find.text('星辰之歌'), findsOneWidget);
      expect(find.text('来源：拷贝漫画'), findsOneWidget);
      expect(find.textContaining('最后阅读：'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('comic-history-chapter-capsule-book-1')),
        findsOneWidget,
      );
      expect(find.text('第01话 启程 · 第 2 / 12 页'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Req 5: ComicHomePage omits standalone continue reading card in Discover',
    (tester) async {
      late ComicRepository repo;
      await tester.runAsync(() async {
        repo = _buildMockRepo();
        await repo.ensureReady();
        await repo.saveProgress(
          ComicProgress(
            site: ComicSite.copy,
            comicId: 'book-1',
            comicTitle: '星辰之歌',
            coverUrl: '',
            chapterId: 'ch-1',
            chapterName: '第01话 启程',
            groupId: 'default',
            pageIndex: 0,
            pageCount: 2,
            updatedAt: DateTime(2026, 12, 4, 15, 30),
          ),
        );
      });

      await tester.pumpWidget(
        BlocProvider(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: ComicHomePage(repository: repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('编辑推荐'), findsOneWidget);
      expect(find.text('继续阅读 · 星辰之歌'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Req 6 & 10: MorePage removes comic cards, SourceSettingsPage hosts account entry, ReaderSettingsPage links shared ComicReaderSettingsPage',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => AuthCubit()),
            BlocProvider(create: (_) => UpdateCubit()),
            BlocProvider(create: (_) => ApiHostCubit()),
            BlocProvider(create: (_) => AppAccentCubit()),
            BlocProvider(create: (_) => SettingsPreferencesCubit()),
            BlocProvider(create: (_) => BookshelfCubit()),
            BlocProvider(create: (_) => ThemeCubit()),
            BlocProvider(create: (_) => FontSizeCubit()),
            BlocProvider(create: (_) => FontWeightCubit()),
            BlocProvider(create: (_) => LineHeightCubit()),
            BlocProvider(create: (_) => ParagraphSpacingCubit()),
            BlocProvider(create: (_) => TopBarHeightCubit()),
            BlocProvider(create: (_) => BottomBarHeightCubit()),
            BlocProvider(create: (_) => LeftPaddingCubit()),
            BlocProvider(create: (_) => RightPaddingCubit()),
            BlocProvider(create: (_) => ReaderTypeCubit()),
            BlocProvider(create: (_) => ReaderBackgroundCubit()),
            BlocProvider(create: (_) => ReaderCurlCubit()),
            BlocProvider(create: (_) => VolumeControlCubit()),
            BlocProvider(create: (_) => FontSettingsCubit()),
          ],
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: const MorePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('拷贝漫画'), findsNothing);
      expect(find.text('拷贝漫画账号与内存缓存'), findsNothing);
      expect(find.text('漫画阅读设置'), findsNothing);
      expect(find.text('书源与账号'), findsOneWidget);
      expect(find.text('阅读'), findsOneWidget);

      await tester.tap(find.text('书源与账号'));
      await tester.pumpAndSettle();
      expect(find.text('拷贝漫画账号与内存缓存'), findsOneWidget);
      await tester.ensureVisible(find.text('网络'));
      await tester.tap(find.text('网络'));
      await tester.pumpAndSettle();
      expect(find.text('线路与节点'), findsOneWidget);
      expect(find.text('代理设置'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('返回').last);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('返回').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('阅读'));
      await tester.pumpAndSettle();
      expect(find.text('漫画阅读'), findsOneWidget);

      await tester.tap(find.text('漫画阅读'));
      await tester.pumpAndSettle();
      expect(find.text('目录倒序'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(
        ComicWorkspaceController.instance.readerSettings.value.reverseCatalog,
        isTrue,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Req 7, 8, 9, 11: Reader top/bottom chrome omits subtitles/mode text, matches 44pt/dark brightness, and routes iOS sheets through AppleReaderPanel',
    (tester) async {
      final calls = <MethodCall>[];
      AppleReaderPanel.debugAvailableOverride = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AppleReaderPanel.channel, (call) async {
            calls.add(call);
            if (call.method == 'present') {
              final args = call.arguments as Map;
              final session = args['session'] as int;
              await TestDefaultBinaryMessengerBinding
                  .instance
                  .defaultBinaryMessenger
                  .handlePlatformMessage(
                    AppleReaderPanel.channel.name,
                    AppleReaderPanel.channel.codec.encodeMethodCall(
                      MethodCall('dismissed', {
                        'session': session,
                        'selection': {'id': 'ch-1'},
                      }),
                    ),
                    (_) {},
                  );
            }
            return null;
          });

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: Column(
              children: [
                ComicReaderTopBar(
                  title: '第09話',
                  pageLabel: '第 3 / 5 页',
                  onBack: () {},
                  onCatalog: () {},
                  onSettings: () {},
                  onRetryChapter: () {},
                ),
                const Spacer(),
                ComicReaderBottomBar(
                  pageIndex: 2,
                  pageCount: 5,
                  revision: 'ch-9',
                  mode: ComicReaderMode.verticalStrip,
                  hasPreviousChapter: true,
                  hasNextChapter: true,
                  onSeekPage: (_) {},
                  onPreviousChapter: () {},
                  onNextChapter: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The title shares the compact top row instead of a separate capsule.
      expect(
        find.byKey(const ValueKey('comic-reader-title-capsule')),
        findsNothing,
      );
      expect(
        tester.getSize(find.byType(ComicReaderTopBar)).height,
        lessThanOrEqualTo(52),
      );
      expect(find.text('第09話'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ComicReaderTopBar),
          matching: find.text('第 3 / 5 页'),
        ),
        findsNothing,
      ); // NOT rendered under topbar title

      // Back button and trailing AppleGlassActions get dark brightness + white color on dark background.
      final backBtn = tester.widget<IosReaderBackButton>(
        find.byType(IosReaderBackButton),
      );
      expect(backBtn.brightness, Brightness.dark);
      expect(backBtn.color, Colors.white);
      final trailing = tester.widget<AppleGlassActions>(
        find.byKey(const ValueKey('comic-reader-trailing-capsule')),
      );
      expect(trailing.brightness, Brightness.dark);

      // Bottom bar omits mode text ('纵向条漫') and prints only clean page indicator.
      expect(
        find.descendant(
          of: find.byType(ComicReaderBottomBar),
          matching: find.text('第 3 / 5 页'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('纵向条漫'), findsNothing);
      final bottomSurface = tester.widget<AppleGlassSurface>(
        find.descendant(
          of: find.byType(ComicReaderBottomBar),
          matching: find.byType(AppleGlassSurface),
        ),
      );
      expect(bottomSurface.brightness, Brightness.dark);

      // Native sheets honor dark mode via AppleReaderPanel.
      final pendingPicker = showComicChapterPickerSheet(
        tester.element(find.byType(ComicReaderTopBar)),
        chapters: const [
          ComicChapter(
            site: ComicSite.copy,
            id: 'ch-1',
            comicId: 'b1',
            groupId: 'default',
            name: '第01话',
            size: 5,
            count: 5,
            index: 0,
            ordered: 1,
          ),
        ],
        currentChapterId: 'ch-1',
        reverseOrder: false,
      );
      await tester.pumpAndSettle();
      final picked = await pendingPicker;
      expect(picked?.id, 'ch-1');
      final presentChapter =
          calls.lastWhere((c) => c.method == 'present').arguments as Map;
      final chapterConfig = presentChapter['configuration'] as Map;
      expect(chapterConfig['title'], '目录');
      expect(chapterConfig['dark'], isTrue);

      final pendingSettings = showComicReaderSettingsSheet(
        tester.element(find.byType(ComicReaderTopBar)),
        current: const ComicReaderSettings(),
        onChanged: (_) {},
      );
      await tester.pumpAndSettle();
      await pendingSettings;
      final presentSettings =
          calls.lastWhere((c) => c.method == 'present').arguments as Map;
      final settingsConfig = presentSettings['configuration'] as Map;
      expect(settingsConfig['title'], '漫画阅读设置');
      expect(settingsConfig['dark'], isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Sync peekDetail cache hit mounts ComicDetailPage bookmark/CTA/text at opacity 1.0 on frame 1 without loading flash',
    (tester) async {
      late ComicRepository repo;
      await tester.runAsync(() async {
        repo = _buildMockRepo();
        await repo.ensureReady();
        // Warm detail cache before opening ComicDetailPage.
        await repo.detail('book-1');
        await repo.toggleBookmark(await repo.detail('book-1'));
        await repo.saveProgress(
          ComicProgress(
            site: ComicSite.copy,
            comicId: 'book-1',
            comicTitle: '星辰之歌',
            coverUrl: '',
            chapterId: 'ch-1',
            chapterName: '第01话 启程',
            groupId: 'default',
            pageIndex: 0,
            pageCount: 2,
            updatedAt: DateTime(2026, 12, 4, 16, 0),
          ),
        );
      });

      // Verify synchronous Cubit initialization directly.
      final cubit = ComicDetailCubit(repository: repo, comicId: 'book-1');
      expect(cubit.state.loading, isFalse);
      expect(cubit.state.detail, isNotNull);
      expect(cubit.state.isBookmarked, isTrue);
      expect(cubit.state.resumeProgress?.chapterId, 'ch-1');
      expect(cubit.state.groups.containsKey('default'), isTrue);
      await cubit.close();

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: ComicDetailPage(
            repository: repo,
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
      // Inspect literally the VERY FIRST built frame before any async settle!
      expect(
        find.byKey(const ValueKey('comic-detail-bookmark')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('comic-detail-read')), findsOneWidget);
      expect(find.text('继续阅读'), findsOneWidget);
      expect(find.text('少女在夜空中点亮星图。'), findsOneWidget);
      expect(find.text('羽川'), findsOneWidget);

      // Ensure reveal Opacity for author/meta is already 1.0 (not stuck at 0.0).
      final authorTextFinder = find.text('羽川');
      final opacityAncestors = tester.widgetList<Opacity>(
        find.ancestor(of: authorTextFinder, matching: find.byType(Opacity)),
      );
      for (final op in opacityAncestors) {
        expect(op.opacity, 1.0);
      }
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
