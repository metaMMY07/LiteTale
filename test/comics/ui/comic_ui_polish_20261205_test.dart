import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/network/comic_cover_provider.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/comics/venera/venera_runtime.dart';
import 'package:wild/cubits/comics/comic_comments_cubit.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/comic_account_page.dart';
import 'package:wild/pages/comics/comic_detail_page.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/pages/comics/comic_search_page.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/comics/comic_chapter_comments.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/comics/comic_reader_view.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/reader_draggable_sheet.dart';

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

class _FakePresenter implements SourceVerificationPresenter {
  @override
  Future<bool> present(SourceVerificationRequest request) async => true;
}

class _FakeSessionReader implements SourceBrowserSessionReader {
  @override
  Future<SourceBrowserSession?> read(SourceAccessIssue issue) async => null;
}

class _TestComicRegistry extends ChangeNotifier implements ComicSourceRegistry {
  _TestComicRegistry(this._items);

  final List<ImportedComicSource> _items;
  int importSourcesCalls = 0;

  @override
  List<ImportedComicSource> get entries => List.unmodifiable(_items);

  @override
  Future<void> ensureLoaded() async {}

  @override
  Future<CombinedSourceImportResult> importSources(
    String content, {
    VeneraUiHandler? onUi,
  }) async {
    importSourcesCalls++;
    return CombinedSourceImportResult(comics: _items, novels: 2);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ComicRepository _buildRepo({
  Future<http.Response> Function(http.Request request)? handler,
}) {
  final client = MockClient((req) async {
    if (handler != null) {
      return handler(req);
    }
    final path = req.url.path;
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
        'results': {'theme': [], 'top': [], 'ordering': []},
      });
    }
    if (path == '/api/v3/comic2/book-1') {
      return _json({
        'code': 200,
        'results': {
          'comic': {
            'path_word': 'book-1',
            'name': '隔壁的精靈太過懶散',
            'cover': '',
            'brief': '简介正文',
            'status': {'value': 0, 'display': '连载中'},
            'author': [
              {'name': 'もゆる'},
            ],
            'theme': [
              {'name': '日常', 'path_word': 'daily'},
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
          'total': 1,
          'list': [
            {'uuid': 'ch-1', 'name': '第01話'},
          ],
        },
      });
    }
    if (path == '/api/v3/roasts') {
      final chapterId = req.url.queryParameters['chapter_id'] ?? '';
      return _json({
        'code': 200,
        'results': {
          'total': 12,
          'offset': 0,
          'list': [
            for (var i = 0; i < 6; i++)
              {
                'id': '$chapterId-$i',
                'user_name': '读者$i',
                'create_at': '2026-08-14 17:39:08',
                'comment': '$chapterId 评论内容 $i',
              },
          ],
        },
      });
    }
    if (path == '/api/v3/member/info') {
      return _json({
        'code': 200,
        'results': {
          'user_id': '61411f',
          'username': 'user1',
          'nickname': '3062278642@qq.com',
        },
      });
    }
    return _json({'code': 200, 'results': {}});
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
    presenter: _FakePresenter(),
    sessionAuthority: authority,
  );
  final library = ComicLibraryService(MemoryComicLibraryStore());
  final account = ComicAccountService(
    config: config,
    transport: transport,
    store: MemoryComicAccountStore(),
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
  testWidgets(
    'ComicSourceManagerPage and ComicAccountPage omit redundant subtitles while keeping status and footer',
    (tester) async {
      final registry = _TestComicRegistry(const [
        ImportedComicSource(
          key: 'jm',
          name: '禁漫天堂',
          version: '1.4.1',
          kind: 'venera',
          digest: 'd1',
        ),
        ImportedComicSource(
          key: 'manga',
          name: 'Pixiv 漫画',
          version: '1794',
          kind: 'pixiv',
          digest: 'd2',
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: ComicSourceManagerPage(registry: registry),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('导入漫画源'), findsOneWidget);
      expect(find.text('禁漫天堂'), findsOneWidget);
      expect(find.text('Pixiv 漫画'), findsOneWidget);
      expect(find.text('支持 Venera JS 脚本与 Pixiv JSON 规则'), findsNothing);
      expect(find.textContaining('Venera 漫画源 ·'), findsNothing);
      expect(find.textContaining('Pixiv 漫画 ·'), findsNothing);
      expect(find.textContaining('移除漫画源会保留书架收藏与阅读历史'), findsOneWidget);

      final repo = (await tester.runAsync(() async {
        final r = _buildRepo();
        await r.ensureReady();
        await r.account.acceptWebToken(
          token: 'tok',
          userId: '61411f',
          username: 'user1',
          nickname: '3062278642@qq.com',
        );
        return r;
      }))!;
      addTearDown(() => tester.runAsync(repo.close));
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: ComicAccountPage(repository: repo),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('已登录拷贝漫画'), findsOneWidget);
      expect(find.textContaining('3062278642@qq.com (ID: 61411f)'), findsOneWidget);
      expect(find.text('拷贝远端书架'), findsOneWidget);
      expect(find.text('清理漫画图片内存缓存'), findsOneWidget);
      expect(find.textContaining('查看账号云端收藏'), findsNothing);
      expect(find.textContaining('仅清空当前运行期有界内存图片'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Android ComicHomePage matches Novel discover top bar on portrait and landscape',
    (tester) async {
      final repo = (await tester.runAsync(() async {
        final r = _buildRepo();
        await r.ensureReady();
        return r;
      }))!;
      addTearDown(() => tester.runAsync(repo.close));

      for (final size in [const Size(412, 915), const Size(1200, 800)]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;

        await tester.pumpWidget(
          BlocProvider<ThemeCubit>(
            create: (_) => ThemeCubit(),
            child: MaterialApp(
              theme: materialYouTheme(Brightness.dark),
              home: ComicHomePage(
                repository: repo,
                sourceSelected: 'comics:copy',
                sourceItems: const [
                  {'label': '拷贝漫画（漫画）', 'value': 'comics:copy'},
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('发现'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('discovery-source-switch')),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.local_library_outlined), findsOneWidget);
        expect(
          find.byKey(const ValueKey('comic-discovery-search-bar')),
          findsOneWidget,
        );
        expect(find.text('推荐'), findsOneWidget);
        expect(find.text('分类'), findsOneWidget);
        expect(find.text('排行'), findsOneWidget);
        expect(find.text('专题'), findsOneWidget);

        final switchBox = tester.getRect(
          find.byKey(const ValueKey('discovery-source-switch')),
        );
        expect(switchBox.width, lessThanOrEqualTo(180));
        expect(tester.takeException(), isNull);
      }
      tester.view.reset();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'iOS ComicSearchPage places AppTextField in body instead of bare AppBar TextField',
    (tester) async {
      final repo = (await tester.runAsync(() async {
        final r = _buildRepo();
        await r.ensureReady();
        return r;
      }))!;
      addTearDown(() => tester.runAsync(repo.close));

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: ComicSearchPage(repository: repo),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('搜索'), findsOneWidget);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.title, isA<Text>());
      expect(find.byType(AppTextField), findsOneWidget);
      expect(find.byType(CupertinoTextField), findsOneWidget);

      final appBarBottom = tester.getRect(find.byType(AppBar)).bottom;
      final fieldTop = tester.getRect(find.byType(AppTextField)).top;
      expect(fieldTop, greaterThanOrEqualTo(appBarBottom));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Android ComicDetailPage separates cover cleanly below transparent AppBar title',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);

      final repo = (await tester.runAsync(() async {
        final r = _buildRepo();
        await r.ensureReady();
        return r;
      }))!;
      addTearDown(() => tester.runAsync(repo.close));

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.dark),
          home: ComicDetailPage(
            repository: repo,
            comicId: 'book-1',
            initialComic: const ComicSummary(
              site: ComicSite.copy,
              pathWord: 'book-1',
              title: '隔壁的精靈太過懶散',
              coverUrl: '',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final titleRect = tester.getRect(find.text('漫画详情'));
      final coverRect = tester.getRect(
        find.byKey(const ValueKey('comic-detail-cover:')),
      );
      expect(
        coverRect.top,
        greaterThanOrEqualTo(titleRect.bottom + 8),
        reason: 'cover=$coverRect should stay below appBar title=$titleRect',
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'iOS dark chapter comments align directly below header without blank gap or clipping',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
      addTearDown(tester.view.reset);

      final setup = (await tester.runAsync(() async {
        final r = _buildRepo();
        await r.ensureReady();
        final c = ComicCommentsCubit(
          repository: r,
          comicId: 'book-1',
          chapterId: 'ch-1',
        );
        await c.load();
        return (repo: r, cubit: c);
      }))!;
      final cubit = setup.cubit;
      addTearDown(() => tester.runAsync(() async {
        await setup.cubit.close();
        await setup.repo.close();
      }));

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: Scaffold(
            body: ReaderDraggableSheet(
              handleKey: const ValueKey('comic-comments-handle'),
              initialChildSize: .55,
              snapToPages: false,
              builder:
                  (context, scroll, handle) => ColoredBox(
                    color: Colors.black,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        children: [
                          handle,
                          Expanded(
                            child: ComicChapterCommentsPanel(
                              cubit: cubit,
                              chapterName: '第01話',
                              scrollController: scroll,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final titleRect = tester.getRect(find.text('第01話 · 评论 12'));
      final listRect = tester.getRect(find.byType(ListView));
      final firstCommentRect = tester.getRect(
        find.byKey(const ValueKey('chapter-comment:ch-1-0')),
      );
      expect(
        find.byKey(const ValueKey('comic-comments-ios-group')),
        findsOneWidget,
      );
      final groupSurface = tester.widget<IosGroupedCardSurface>(
        find.byKey(const ValueKey('comic-comments-ios-group')),
      );
      expect(groupSurface.shape ?? iosGroupedCardShape, iosGroupedCardShape);
      expect(
        firstCommentRect.top - titleRect.bottom,
        lessThan(32),
        reason: 'title=$titleRect firstComment=$firstCommentRect',
      );
      expect(firstCommentRect.top, greaterThanOrEqualTo(listRect.top));
      expect(firstCommentRect.bottom, lessThanOrEqualTo(listRect.bottom));
      expect(find.byKey(const ValueKey('comic-comments-close')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'showComicChapterComments reuses native AppleReaderPanel channel with live pagination updates when available on iOS',
    (tester) async {
      final previousOverride = AppleReaderPanel.debugAvailableOverride;
      AppleReaderPanel.debugAvailableOverride = true;
      addTearDown(() => AppleReaderPanel.debugAvailableOverride = previousOverride);

      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AppleReaderPanel.channel, (call) async {
            calls.add(call);
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AppleReaderPanel.channel, null),
      );

      final setup = (await tester.runAsync(() async {
        final r = _buildRepo(
          handler: (req) async {
            if (req.url.path == '/api/v3/roasts') {
              final offset =
                  int.tryParse(req.url.queryParameters['offset'] ?? '0') ?? 0;
              final chapterId = req.url.queryParameters['chapter_id'] ?? '';
              return _json({
                'code': 200,
                'results': {
                  'total': 12,
                  'offset': offset,
                  'list': [
                    for (var i = 0; i < 6; i++)
                      {
                        'id': '$chapterId-${offset + i}',
                        'user_name': '读者${offset + i}',
                        'create_at': '2026-08-14',
                        'comment': '$chapterId 评论 ${offset + i}',
                      },
                  ],
                },
              });
            }
            return _json({'code': 200, 'results': {}});
          },
        );
        await r.ensureReady();
        final c = ComicCommentsCubit(
          repository: r,
          comicId: 'book-1',
          chapterId: 'ch-uuid-1',
        );
        await c.load();
        return (repo: r, cubit: c);
      }))!;
      final cubit = setup.cubit;
      addTearDown(() => tester.runAsync(() async {
        await setup.cubit.close();
        await setup.repo.close();
      }));

      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );

      var dismissed = false;
      unawaited(
        showComicChapterComments(
          hostContext,
          cubit: cubit,
          chapterName: '第01話',
        ).whenComplete(() => dismissed = true),
      );
      await tester.pump();
      await tester.pump();

      final presentCall = calls.firstWhere((c) => c.method == 'present');
      final presentArgs = Map<Object?, Object?>.from(presentCall.arguments as Map);
      final sessionId = presentArgs['session'] as int;
      final config = Map<Object?, Object?>.from(
        presentArgs['configuration'] as Map,
      );
      expect(config['title'], '第01話 · 评论 12');
      expect(config['dark'], isTrue);
      final sections = (config['sections'] as List).cast<Map<Object?, Object?>>();
      final commentRows = (sections[0]['rows'] as List).cast<Map<Object?, Object?>>();
      expect(commentRows, hasLength(6));
      expect(commentRows.first['kind'], 'comment');
      expect(commentRows.first['value'], 'ch-uuid-1 评论 0');
      final footerRows = (sections[1]['rows'] as List).cast<Map<Object?, Object?>>();
      expect(footerRows.single['id'], 'more');
      expect(footerRows.single['stayOpen'], isTrue);

      // Trigger native "more" pagination event via MethodChannel and expect live update.
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const codec = StandardMethodCodec();
      await tester.runAsync(() async {
        await messenger.handlePlatformMessage(
          AppleReaderPanel.channel.name,
          codec.encodeMethodCall(
            MethodCall('change', {'session': sessionId, 'id': 'more', 'value': true}),
          ),
          (_) {},
        );
      });
      await tester.pump();

      expect(cubit.state.items, hasLength(12));
      expect(calls.where((c) => c.method == 'update'), isNotEmpty);

      // Dismiss cleanly from native channel.
      await tester.runAsync(() async {
        await messenger.handlePlatformMessage(
          AppleReaderPanel.channel.name,
          codec.encodeMethodCall(
            MethodCall('dismissed', {'session': sessionId}),
          ),
          (_) {},
        );
      });
      await tester.pump();
      await tester.pump();
      expect(dismissed, isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'AppleReaderPanel buffers updates arriving before present resolves, never leaks updates to expired sessions, and matches Catalog/Settings paper brightness',
    (tester) async {
      final previousOverride = AppleReaderPanel.debugAvailableOverride;
      AppleReaderPanel.debugAvailableOverride = true;
      addTearDown(() => AppleReaderPanel.debugAvailableOverride = previousOverride);

      Completer<void>? presentGate;
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AppleReaderPanel.channel, (call) async {
            calls.add(call);
            final gate = presentGate;
            if (call.method == 'present' && gate != null) {
              await gate.future;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AppleReaderPanel.channel, null),
      );

      final responseGate = Completer<void>();
      final setup = (await tester.runAsync(() async {
        final r = _buildRepo(
          handler: (req) async {
            if (req.url.path == '/api/v3/roasts') {
              await responseGate.future;
              return _json({
                'code': 200,
                'results': {
                  'total': 1,
                  'offset': 0,
                  'list': [
                    {
                      'id': 'race-1',
                      'user_name': '读者A',
                      'create_at': '2026-08-14',
                      'comment': '竞态恢复后的评论',
                    },
                  ],
                },
              });
            }
            return _json({'code': 200, 'results': {}});
          },
        );
        await r.ensureReady();
        final c = ComicCommentsCubit(
          repository: r,
          comicId: 'book-1',
          chapterId: 'ch-race',
        );
        return (repo: r, cubit: c);
      }))!;
      final cubit = setup.cubit;
      addTearDown(() => tester.runAsync(() async {
        await setup.cubit.close();
        await setup.repo.close();
      }));

      // Dark app theme + white reader paper: Catalog, Settings, and Comments must all report dark == false.
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const codec = StandardMethodCodec();

      // 1) Verify paper brightness parity across Catalog, Settings, and Comments.
      unawaited(
        showComicChapterPickerSheet(
          hostContext,
          chapters: const [
            ComicChapter(
              site: ComicSite.copy,
              comicId: 'book-1',
              id: 'ch-race',
              groupId: 'default',
              index: 0,
              name: '第01話',
            ),
          ],
          currentChapterId: 'ch-race',
          reverseOrder: false,
        ),
      );
      await tester.pump();
      await tester.pump();
      final catalogPresent = Map<Object?, Object?>.from(
        calls.lastWhere((c) => c.method == 'present').arguments as Map,
      );
      expect((catalogPresent['configuration'] as Map)['dark'], isFalse);
      await messenger.handlePlatformMessage(
        AppleReaderPanel.channel.name,
        codec.encodeMethodCall(
          MethodCall('dismissed', {'session': catalogPresent['session']}),
        ),
        (_) {},
      );
      await tester.pump();

      unawaited(
        showComicReaderSettingsSheet(
          hostContext,
          current: const ComicReaderSettings(),
          onChanged: (_) {},
        ),
      );
      await tester.pump();
      await tester.pump();
      final settingsPresent = Map<Object?, Object?>.from(
        calls.lastWhere((c) => c.method == 'present').arguments as Map,
      );
      expect((settingsPresent['configuration'] as Map)['dark'], isFalse);
      await messenger.handlePlatformMessage(
        AppleReaderPanel.channel.name,
        codec.encodeMethodCall(
          MethodCall('dismissed', {'session': settingsPresent['session']}),
        ),
        (_) {},
      );
      await tester.pump();

      // 2) Start loading comments and hold presentGate so load finishes WHILE present is in-flight.
      presentGate = Completer<void>();
      unawaited(cubit.load());
      await tester.pump();
      unawaited(
        showComicChapterComments(
          hostContext,
          cubit: cubit,
          chapterName: '第01話',
        ),
      );
      await tester.pump();
      await tester.pump();

      final commentPresent = Map<Object?, Object?>.from(
        calls.lastWhere((c) => c.method == 'present').arguments as Map,
      );
      final commentSession = commentPresent['session'] as int;
      final initialConfig = Map<Object?, Object?>.from(
        commentPresent['configuration'] as Map,
      );
      expect(initialConfig['dark'], isFalse);
      final initialFooter =
          ((initialConfig['sections'] as List).single as Map)['rows'] as List;
      expect((initialFooter.single as Map)['id'], 'comments-loading');

      // Finish loading BEFORE present returns.
      responseGate.complete();
      await tester.pump();
      expect(
        calls.where(
          (c) =>
              c.method == 'update' &&
              (c.arguments as Map)['session'] == commentSession,
        ),
        isEmpty,
      );

      // Now let present complete -> buffered update must flush to native panel.
      presentGate.complete();
      presentGate = null;
      await tester.pump();
      await tester.pump();

      final updatesForSession =
          calls
              .where(
                (c) =>
                    c.method == 'update' &&
                    (c.arguments as Map)['session'] == commentSession,
              )
              .toList();
      expect(updatesForSession, hasLength(1));
      final updatedConfig =
          (updatesForSession.single.arguments as Map)['configuration'] as Map;
      final updatedSections = updatedConfig['sections'] as List;
      final updatedComments = (updatedSections[0] as Map)['rows'] as List;
      expect((updatedComments.single as Map)['value'], '竞态恢复后的评论');

      // Dismiss session 1 and open session 2; late updates to session 1 stream must not fire.
      await messenger.handlePlatformMessage(
        AppleReaderPanel.channel.name,
        codec.encodeMethodCall(
          MethodCall('dismissed', {'session': commentSession}),
        ),
        (_) {},
      );
      await tester.pump();

      final otherController = StreamController<Map<String, Object?>>.broadcast();
      addTearDown(otherController.close);
      unawaited(
        AppleReaderPanel.show(
          hostContext,
          configuration: () => {'title': '其他面板', 'dark': false, 'sections': []},
          updates: otherController.stream,
        ),
      );
      await tester.pump();
      await tester.pump();
      final otherSession =
          (calls.lastWhere((c) => c.method == 'present').arguments as Map)['session']
              as int;
      expect(otherSession, isNot(commentSession));

      final updateCountBefore = calls.where((c) => c.method == 'update').length;
      unawaited(cubit.load(refresh: true));
      await tester.pump();
      expect(
        calls.where((c) => c.method == 'update').length,
        updateCountBefore,
      );

      await messenger.handlePlatformMessage(
        AppleReaderPanel.channel.name,
        codec.encodeMethodCall(
          MethodCall('dismissed', {'session': otherSession}),
        ),
        (_) {},
      );
      await tester.pump();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'showComicChapterComments opens compact iOS popup fallback and dismisses via >=44pt close button when native panel unavailable',
    (tester) async {
      final previousOverride = AppleReaderPanel.debugAvailableOverride;
      AppleReaderPanel.debugAvailableOverride = false;
      addTearDown(() => AppleReaderPanel.debugAvailableOverride = previousOverride);
      addTearDown(tester.view.reset);
      for (final size in [const Size(430, 932), const Size(640, 360)]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 20);

        final setup = (await tester.runAsync(() async {
          final r = _buildRepo();
          await r.ensureReady();
          final c = ComicCommentsCubit(
            repository: r,
            comicId: 'book-1',
            chapterId: 'ch-1',
          );
          await c.load();
          return (repo: r, cubit: c);
        }))!;
        final cubit = setup.cubit;

        late BuildContext hostContext;
        await tester.pumpWidget(
          MaterialApp(
            theme: iosGlassTheme(Brightness.dark),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        var dismissed = false;
        showComicChapterComments(
          hostContext,
          cubit: cubit,
          chapterName: '第01話',
        ).whenComplete(() => dismissed = true);
        await tester.pumpAndSettle();

        final titleRect = tester.getRect(find.text('第01話 · 评论 12'));
        final firstCommentRect = tester.getRect(
          find.byKey(const ValueKey('chapter-comment:ch-1-0')),
        );
        final closeRect = tester.getRect(
          find.byKey(const ValueKey('comic-comments-close')),
        );
        expect(closeRect.width, greaterThanOrEqualTo(44));
        expect(closeRect.height, greaterThanOrEqualTo(44));
        expect(firstCommentRect.top - titleRect.bottom, lessThan(32));

        await tester.tap(find.byKey(const ValueKey('comic-comments-close')));
        await tester.pumpAndSettle();
        expect(dismissed, isTrue);
        expect(find.byType(ComicChapterCommentsPanel), findsNothing);

        await tester.runAsync(() async {
          await setup.cubit.close();
          await setup.repo.close();
        });
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'ComicReaderBottomBar reuses Novel ReaderControlSurface capsule shape/clip on both iOS and Android while keeping <=100pt height and >=44pt targets',
    (tester) async {
      final isIos = defaultTargetPlatform == TargetPlatform.iOS;
      await tester.pumpWidget(
        MaterialApp(
          theme:
              isIos
                  ? iosGlassTheme(Brightness.dark)
                  : materialYouTheme(Brightness.dark),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ComicReaderBottomBar(
                pageIndex: 1,
                pageCount: 5,
                revision: 'capsule-check',
                mode: ComicReaderMode.singlePageLtr,
                hasPreviousChapter: true,
                hasNextChapter: true,
                onSeekPage: (_) {},
                onPreviousChapter: () {},
                onCatalog: () {},
                onComments: () {},
                onSettings: () {},
                onNextChapter: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final surfaceFinder = find.descendant(
        of: find.byType(ComicReaderBottomBar),
        matching: find.byType(ReaderControlSurface),
      );
      expect(surfaceFinder, findsOneWidget);
      if (isIos) {
        final glass = tester.widget<AppleGlassSurface>(
          find.descendant(
            of: surfaceFinder,
            matching: find.byType(AppleGlassSurface),
          ),
        );
        expect(glass.capsule, isTrue);
        final clip = tester.widget<ClipPath>(
          find.descendant(
            of: surfaceFinder,
            matching: find.byType(ClipPath),
          ).first,
        );
        expect(
          (clip.clipper as ShapeBorderClipper).shape,
          isA<StadiumBorder>(),
        );
      } else {
        final mat = tester.widget<Material>(
          find.descendant(
            of: surfaceFinder,
            matching: find.byType(Material),
          ).first,
        );
        expect(mat.shape, isA<StadiumBorder>());
        expect(mat.clipBehavior, Clip.antiAlias);
      }
      expect(
        tester
            .getSize(find.byKey(const ValueKey('comic-reader-bottom-content')))
            .height,
        lessThanOrEqualTo(100.0),
      );
      expect(tester.getSize(surfaceFinder).height, lessThanOrEqualTo(100.0));
      for (final tip in ['上一话', '目录', '本话评论', '阅读设置', '下一话']) {
        expect(tester.getSize(find.byTooltip(tip)).width, greaterThanOrEqualTo(44.0));
        expect(tester.getSize(find.byTooltip(tip)).height, greaterThanOrEqualTo(44.0));
      }
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant(const {TargetPlatform.iOS, TargetPlatform.android}),
  );

  testWidgets(
    'ComicReaderView loading placeholder shows AppLoadingIndicator without page progress copy while reader bars keep page labels',
    (tester) async {
      final repo = (await tester.runAsync(() async {
        final r = _buildRepo();
        await r.ensureReady();
        return r;
      }))!;
      addTearDown(() => tester.runAsync(repo.close));

      const chapter = ComicChapter(
        site: ComicSite.copy,
        comicId: 'book-1',
        id: 'ch-1',
        groupId: 'default',
        index: 0,
        name: '第01話',
      );
      const content = ComicChapterContent(
        chapter: chapter,
        pages: [
          ComicImage(
            site: ComicSite.copy,
            comicId: 'book-1',
            chapterId: 'ch-1',
            index: 0,
            url: 'https://cdn/1.png',
          ),
          ComicImage(
            site: ComicSite.copy,
            comicId: 'book-1',
            chapterId: 'ch-1',
            index: 1,
            url: 'https://cdn/2.png',
          ),
          ComicImage(
            site: ComicSite.copy,
            comicId: 'book-1',
            chapterId: 'ch-1',
            index: 2,
            url: 'https://cdn/3.png',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.dark),
          home: Scaffold(
            body: Stack(
              children: [
                ComicReaderView(
                  content: content,
                  pageStates: const {
                    0: ComicPageImageState(loading: true),
                  },
                  currentPage: 0,
                  mode: ComicReaderMode.singlePageLtr,
                  broker: repo.verification,
                  onPageChanged: (_) {},
                  onRetryPage: (_) async {},
                  onToggleMenu: () {},
                  onPreviousChapter: () {},
                  onNextChapter: () {},
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: ComicReaderBottomBar(
                    pageIndex: 0,
                    pageCount: 3,
                    revision: 'ch-1',
                    mode: ComicReaderMode.singlePageLtr,
                    hasPreviousChapter: false,
                    hasNextChapter: false,
                    onSeekPage: (_) {},
                    onPreviousChapter: () {},
                    onNextChapter: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(AppLoadingIndicator), findsOneWidget);
      expect(find.textContaining('页加载中'), findsNothing);
      expect(find.text('第 1 / 3 页'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'ComicCoverImage reuses BookCoverImage iOS glass blur/200ms dissolve and Android gradient/500ms fade while preserving ComicCoverSources',
    (tester) async {
      const pngBase64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      final pngBytes = Uint8List.fromList(base64Decode(pngBase64));
      final gate = Completer<Uint8List>();
      var loaderCalls = 0;
      Future<Uint8List> loader(String url) {
        loaderCalls++;
        return gate.future;
      }

      final isIos = defaultTargetPlatform == TargetPlatform.iOS;
      final coverUrl =
          'https://cdn.example/cover-reveal-check-${isIos ? 'ios' : 'android'}.png';

      ComicCoverSources.register('copy', loader, revision: () => 7);
      addTearDown(() {
        ComicCoverSources.unregister('copy', loader);
        PaintingBinding.instance.imageCache.clear();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme:
              isIos
                  ? iosGlassTheme(Brightness.dark)
                  : materialYouTheme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 120,
                height: 180,
                child: ComicCoverImage(
                  url: coverUrl,
                  config: ComicSourceConfig.copy,
                  cacheWidth: 240,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(loaderCalls, 1);
      expect(find.byType(BookCoverImage), findsOneWidget);
      final bookCover = tester.widget<BookCoverImage>(
        find.byType(BookCoverImage),
      );
      expect(bookCover.cacheNamespace, 'comic:copy:7');
      expect(bookCover.imageProvider, isA<ResizeImage>());
      final resized = bookCover.imageProvider! as ResizeImage;
      expect(resized.width, 240);
      expect(resized.imageProvider, isA<SourceComicCoverProvider>());
      expect(
        find.byKey(
          ValueKey(
            isIos ? 'cover-ios-placeholder' : 'cover-android-placeholder',
          ),
        ),
        findsOneWidget,
      );

      await tester.runAsync(() async {
        gate.complete(pngBytes);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
      await tester.pump();

      final fade = tester.widget<FadeTransition>(
        find.byKey(const ValueKey('cover-reveal')),
      );
      if (isIos) {
        expect(find.byKey(const ValueKey('cover-local-blur')), findsOneWidget);
      } else {
        expect(find.byKey(const ValueKey('cover-local-blur')), findsNothing);
      }

      await tester.pump(Duration(milliseconds: isIos ? 200 : 500));
      await tester.pumpAndSettle();
      expect(fade.opacity.value, 1.0);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant(const {TargetPlatform.iOS, TargetPlatform.android}),
  );
}
