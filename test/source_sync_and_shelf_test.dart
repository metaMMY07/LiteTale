import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/comics/comic_detail_page.dart';
import 'package:wild/pages/comics/comic_library_tabs.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home/bookshelf_page.dart';
import 'package:wild/pages/home/history_cubit.dart';
import 'package:wild/pages/home/history_page.dart';
import 'package:wild/pages/home_page.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/services/bookshelf_organization.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as api;
import 'package:wild/src/rust/api/wenku8.dart' show ReadingHistory;
import 'package:wild/src/rust/frb_generated.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/bookshelf_tile.dart';
import 'package:wild/widgets/bookshelf_grid.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/novel_card.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_settings.dart';

class _InMemorySourceRustApi extends Fake implements RustLibApi {
  final Map<String, String> properties = {};
  final List<ReadingHistory> allHistories = [];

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
  }) async => allHistories.skip(offset).take(limit).toList();

  @override
  Future<void> crateApiWenku8DeleteHistoryByNovelId({
    required String novelId,
  }) async {
    allHistories.removeWhere((h) => h.novelId == novelId);
  }

  @override
  Future<void> crateApiWenku8DeleteAllHistory() async {
    allHistories.clear();
  }
}

class _StubAuthCubit extends AuthCubit {
  _StubAuthCubit()
    : super(
        login:
            ({
              required username,
              required password,
              required checkcode,
            }) async {},
        preLoginState: () async => false,
        downloadCheckcode: () async => Uint8List(0),
      ) {
    emit(AuthState(status: AuthStatus.unauthenticated));
  }
}

class _StubUpdateCubit extends UpdateCubit {
  _StubUpdateCubit() : super();
}

class _StubThemeCubit extends ThemeCubit {
  _StubThemeCubit() : super();
}

class _StubApiHostCubit extends ApiHostCubit {
  _StubApiHostCubit() : super();
}

class _FakeHttpClient implements HttpClient {
  @override
  set connectionTimeout(Duration? value) {}

  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      Future.error(StateError('Offline widget test'));

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      Future.error(StateError('Offline widget test'));

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future.error(StateError('Offline widget test: ${invocation.memberName}'));
}

class _OfflineHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

Future<ComicRepository> _buildMockComicRepo({
  ComicSite site = ComicSite.copy,
  List<ComicSummary> bookmarks = const [],
  List<ComicProgress> history = const [],
}) async {
  final config = ComicSourceConfig(
    site: site,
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
          if (path.endsWith('/chapters')) {
            return jsonUtf8({
              'code': 200,
              'results': {
                'list': <dynamic>[],
                'total': 0,
                'limit': 100,
                'offset': 0,
              },
            });
          }
          if (path.contains('/api/v3/comic2/')) {
            return jsonUtf8({
              'code': 200,
              'results': {
                'is_lock': false,
                'is_login': false,
                'is_vip': false,
                'is_banned': false,
                'comic': {
                  'path_word': 'comic-1',
                  'name': '蓝箱',
                  'cover': '',
                  'author': [
                    {'name': '三浦糀'},
                  ],
                  'brief': '',
                  'status': {'value': 0, 'display': '连载中'},
                  'free_type': {'value': 1, 'display': '免费'},
                  'datetime_updated': '2026-12-09',
                  'theme': <dynamic>[],
                },
                'groups': {
                  'default': {'path_word': 'default', 'name': '默认', 'count': 0},
                },
              },
            });
          }
          return jsonUtf8({
            'code': 200,
            'results': {
              'banners': <dynamic>[],
              'topics': {'list': <dynamic>[]},
              'recComics': {'list': <dynamic>[]},
              'rankDayComics': {'list': <dynamic>[]},
              'hotComics': <dynamic>[],
              'newComics': <dynamic>[],
              'finishComics': {'list': <dynamic>[]},
              'list': <dynamic>[],
            },
          });
        }),
  );
  final library = ComicLibraryService(MemoryComicLibraryStore());
  final repo = ComicRepository(
    config: config,
    transport: transport,
    library: library,
    account: ComicAccountService(
      config: config,
      transport: transport,
      store: MemoryComicAccountStore(),
    ),
  );
  await repo.ensureReady();
  for (final comic in bookmarks) {
    await repo.toggleBookmark(ComicDetail(comic: comic));
  }
  for (final item in history) {
    await repo.saveProgress(item);
  }
  return repo;
}

class _FakeDiscoveryBookSource extends Fake implements BookSource {
  _FakeDiscoveryBookSource(this.id);

  @override
  final SourceId id;

  @override
  Future<List<HomeBlock>> discover() async => const [];
}

Future<void> _selectFromMenuOrSheet(
  WidgetTester tester, {
  required Finder trigger,
  required String value,
  required String label,
}) async {
  await tester.tap(trigger);
  await tester.pumpAndSettle();
  final popup = find.byWidgetPredicate(
    (w) => w is CheckedPopupMenuItem<String> && w.value == value,
  );
  if (popup.evaluate().isNotEmpty) {
    await tester.tap(popup);
  } else {
    final sheetOption = find.byKey(ValueKey('discovery-source-option-$value'));
    if (sheetOption.evaluate().isNotEmpty) {
      await tester.tap(sheetOption);
    } else {
      await tester.tap(find.widgetWithText(AppRadioListTile<int>, label));
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  const secureChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  late Directory tempDir;
  final rustApi = _InMemorySourceRustApi();
  late ComicDiscoverySourceHandler? prevComicHandler;
  late ComicDiscoverySourceProvider? prevComicProvider;
  late SourceId prevActiveSource;
  late String prevBookshelfSource;
  late String prevHistorySource;
  late bool prevComicMode;
  late String prevSelectedComic;
  late Map<SourceId, BookSource> prevBookSources;

  setUpAll(() {
    RustLib.initMock(api: rustApi);
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('litetale_sync_test_');
    rustApi.properties.clear();
    rustApi.allHistories.clear();

    prevComicHandler = comicDiscoverySourceHandler;
    prevComicProvider = comicDiscoverySourceProvider;
    prevActiveSource = activeSource.value;
    prevBookshelfSource = api.bookshelfSelectedSource.value;
    prevHistorySource = api.historySelectedSource.value;
    prevComicMode = ComicWorkspaceController.instance.comicModeActive.value;
    prevSelectedComic = ComicWorkspaceController.instance.selectedSource.value;
    prevBookSources = Map<SourceId, BookSource>.of(api.bookSources);

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathChannel, (call) async {
      switch (call.method) {
        case 'getApplicationSupportDirectory':
        case 'getApplicationDocumentsDirectory':
        case 'getTemporaryDirectory':
          return tempDir.path;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(secureChannel, (call) async => null);
  });

  tearDown(() async {
    comicDiscoverySourceHandler = prevComicHandler;
    comicDiscoverySourceProvider = prevComicProvider;
    api.bookSources
      ..clear()
      ..addAll(prevBookSources);
    activeSource.value = prevActiveSource;
    api.bookshelfSelectedSource.value = prevBookshelfSource;
    api.historySelectedSource.value = prevHistorySource;
    final controller = ComicWorkspaceController.instance;
    controller.sourceRepositoryOpener = null;
    controller.importedBookmarksLoader = null;
    controller.importedBookmarkRemover = null;
    controller.importedHistoryLoader = null;
    controller.importedHistoryRemover = null;
    controller.importedHistoryClearer = null;
    controller.setComicMode(prevComicMode);
    controller.selectedSource.value = prevSelectedComic;
    await controller.dispose();

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathChannel, null);
    messenger.setMockMethodCallHandler(secureChannel, null);
    if (await tempDir.exists()) {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    }
  });

  test(
    'history includes recorded sources beyond the first 200 books',
    () async {
      rustApi.allHistories.addAll([
        for (var i = 0; i < 251; i++)
          ReadingHistory(
            novelId: i == 250 ? 'hm:250' : 'bili:$i',
            novelName: 'Book $i',
            volumeId: 'v',
            volumeName: 'Volume',
            chapterId: 'c',
            chapterTitle: 'Chapter',
            lastReadAt: 1733188310000 - i,
            progressPage: 1,
            progress: 0,
            cover: '',
            author: '',
          ),
      ]);
      final cubit = HistoryCubit();
      addTearDown(cubit.close);
      await cubit.load();
      final histories = (cubit.state as HistoryLoaded).histories;
      expect(histories, hasLength(251));
      expect(histories.last.novelId, 'hm:250');
      expect(sourceOf(histories.last.novelId), SourceId.huanmeng);
    },
  );

  testWidgets(
    'all-sources history safely renders records with an invalid source ID',
    (tester) async {
      rustApi.allHistories.add(
        const ReadingHistory(
          novelId: 'missing:old-book',
          novelName: 'Old retained history',
          volumeId: 'v',
          volumeName: 'Volume',
          chapterId: 'c',
          chapterTitle: 'Chapter',
          lastReadAt: 1733188310000,
          progressPage: 1,
          progress: 0,
          cover: '',
          author: '',
        ),
      );
      final repo = (await tester.runAsync(() => _buildMockComicRepo()))!;
      ComicWorkspaceController.instance.attachRepository(
        repo,
        attachDefaultPresenter: false,
      );
      api.historySelectedSource.value = 'all';
      final cubit = HistoryCubit();
      await cubit.load();
      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: const MaterialApp(home: HistoryPage()),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Old retained history'), findsOneWidget);
      expect(find.text('来源：已移除书源'), findsOneWidget);
      await tester.tap(find.text('Old retained history'));
      await tester.pump();
      expect(find.text('此书源已移除或记录无效，请重新导入后查看'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(cubit.close);
    },
  );

  group('active source persistence across novel and comic sources', () {
    test(
      'loadSourceSelection independently restores Discover, Bookshelf, and History across novel, comic, and removed sources',
      () async {
        final registry = ComicSourceRegistry.instance;
        final pixivJson = jsonEncode([
          {
            'bookSourceName': 'Pixiv 漫画',
            'bookSourceType': 2,
            'bookSourceUrl': 'https://www.pixiv.net',
            'lastUpdateTime': 1,
          },
        ]);
        final imported = await registry.importText(pixivJson);
        final pixivValue = 'comics:${imported.single.identity}';

        // 1) Independent novel + built-in comic + imported comic persistence
        rustApi.properties['litetale.active_source'] = SourceId.huanmeng.name;
        rustApi.properties['litetale.bookshelf_source'] = 'comics:copy';
        rustApi.properties['litetale.history_source'] = pixivValue;
        await api.loadSourceSelection();
        expect(
          ComicWorkspaceController.instance.comicModeActive.value,
          isFalse,
        );
        expect(activeSource.value, SourceId.huanmeng);
        expect(api.bookshelfSelectedSource.value, 'comics:copy');
        expect(api.historySelectedSource.value, pixivValue);

        // 2) Imported comic source on Discover + novel on Bookshelf + 'all' on History
        rustApi.properties['litetale.active_source'] = pixivValue;
        rustApi.properties['litetale.bookshelf_source'] = SourceId.bili.name;
        rustApi.properties['litetale.history_source'] = 'all';
        await api.loadSourceSelection();
        expect(ComicWorkspaceController.instance.comicModeActive.value, isTrue);
        expect(
          ComicWorkspaceController.instance.selectedSource.value,
          pixivValue,
        );
        expect(api.bookshelfSelectedSource.value, SourceId.bili.name);
        expect(api.historySelectedSource.value, 'all');

        // 3) Removed imported comic source falls back safely per tab
        rustApi.properties['litetale.active_source'] = pixivValue;
        rustApi.properties['litetale.bookshelf_source'] = pixivValue;
        rustApi.properties['litetale.history_source'] = pixivValue;
        await registry.remove(imported.single);
        await api.loadSourceSelection();
        expect(ComicWorkspaceController.instance.comicModeActive.value, isTrue);
        expect(
          ComicWorkspaceController.instance.selectedSource.value,
          'comics:copy',
        );
        expect(api.bookshelfSelectedSource.value, 'all');
        expect(api.historySelectedSource.value, 'all');

        // 4) Built-in comic on Discover + wenku8 on History + 'all' on Bookshelf
        rustApi.properties['litetale.active_source'] = 'comics:copy';
        rustApi.properties['litetale.bookshelf_source'] = 'all';
        rustApi.properties['litetale.history_source'] = SourceId.wenku8.name;
        await api.loadSourceSelection();
        expect(ComicWorkspaceController.instance.comicModeActive.value, isTrue);
        expect(
          ComicWorkspaceController.instance.selectedSource.value,
          'comics:copy',
        );
        expect(api.bookshelfSelectedSource.value, 'all');
        expect(api.historySelectedSource.value, SourceId.wenku8.name);
      },
    );

    testWidgets(
      'switching bili -> comics:copy -> bili persists bili again and failed comic open does not persist',
      (tester) async {
        activeSource.value = SourceId.bili;
        api.bookshelfSelectedSource.value = SourceId.bili.name;
        ComicWorkspaceController.instance.setComicMode(false);
        final repo = (await tester.runAsync(() => _buildMockComicRepo()))!;
        ComicWorkspaceController.instance.attachRepository(
          repo,
          attachDefaultPresenter: false,
        );
        comicDiscoverySourceHandler = (context, value) async {
          if (value == 'comics:broken') {
            return true;
          }
          if (value == 'comics:copy') {
            await ComicWorkspaceController.instance.selectCopySource();
            return true;
          }
          return false;
        };

        late BuildContext hostContext;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        await selectDiscoverySourceEntry(hostContext, 'comics:copy');
        expect(rustApi.properties['litetale.active_source'], 'comics:copy');
        expect(ComicWorkspaceController.instance.comicModeActive.value, isTrue);

        // Returning to the previously selected novel source (bili) must still
        // overwrite 'comics:copy' in storage even though activeSource.value stayed bili.
        await selectDiscoverySourceEntry(hostContext, SourceId.bili.name);
        expect(
          rustApi.properties['litetale.active_source'],
          SourceId.bili.name,
        );
        expect(
          ComicWorkspaceController.instance.comicModeActive.value,
          isFalse,
        );

        // Failing comic source activation must not overwrite persisted active source.
        await selectDiscoverySourceEntry(hostContext, 'comics:broken');
        expect(
          rustApi.properties['litetale.active_source'],
          SourceId.bili.name,
        );
        expect(
          ComicWorkspaceController.instance.comicModeActive.value,
          isFalse,
        );
      },
    );
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'Discover, Bookshelf, and History keep independent persisted selections, filter dropdowns to recorded sources, and support all-sources History on $platform',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        for (final id in [SourceId.bili, SourceId.huanmeng, SourceId.lnovel]) {
          api.bookSources[id] = _FakeDiscoveryBookSource(id);
        }
        activeSource.value = SourceId.huanmeng;
        api.bookshelfSelectedSource.value = SourceId.bili.name;
        api.historySelectedSource.value = 'all';
        ComicWorkspaceController.instance.setComicMode(false);
        await tester.runAsync(() async {
          await ComicSourceRegistry.instance.ensureLoaded();
          await ComicWorkspaceController.instance.ensureSettingsLoaded();
          installComicSourceIntegration();
        });

        rustApi.allHistories.add(
          const ReadingHistory(
            novelId: 'bili:1',
            novelName: '无职转生',
            volumeId: 'v-1',
            volumeName: '第一卷',
            chapterId: 'c-1',
            chapterTitle: '第一话',
            lastReadAt: 1733188310000,
            progressPage: 1,
            progress: 0,
            cover: '',
            author: '不讲理',
          ),
        );

        final copyRepo = await _buildMockComicRepo(
          bookmarks: const [
            ComicSummary(
              site: ComicSite.copy,
              pathWord: 'blue-box',
              title: '蓝箱',
              coverUrl: '',
            ),
          ],
          history: [
            ComicProgress(
              site: ComicSite.copy,
              comicId: 'blue-box',
              comicTitle: '蓝箱',
              coverUrl: '',
              chapterId: 'ch-230',
              chapterName: '第230话',
              groupId: 'default',
              pageIndex: 19,
              pageCount: 22,
              updatedAt: DateTime(2026, 12, 9, 14, 7),
            ),
          ],
        );
        ComicWorkspaceController.instance.attachRepository(
          copyRepo,
          attachDefaultPresenter: false,
        );

        final shelfCubit = BookshelfCubit(
          organization: BookshelfOrganization(read: () async => ''),
          localSources: () => const [SourceId.bili, SourceId.huanmeng],
          loadLocal:
              (source) async =>
                  source == SourceId.bili
                      ? const [
                        (
                          book: BookcaseItem(
                            aid: 'bili:1',
                            bid: 'bili:1',
                            title: '无职转生',
                            author: '不讲理',
                            cid: 'c1',
                            chapterName: '第一话',
                          ),
                          coverUrl: '',
                        ),
                      ]
                      : const [
                        (
                          book: BookcaseItem(
                            aid: 'hm:1',
                            bid: 'hm:1',
                            title: '败北女角太多了',
                            author: '雨森',
                            cid: 'c1',
                            chapterName: '第一话',
                          ),
                          coverUrl: '',
                        ),
                      ],
          loadUnread: (_) async => const {},
        )..setWenku8Enabled(false);
        addTearDown(shelfCubit.close);
        await shelfCubit.loadLocalShelves();

        await HttpOverrides.runWithHttpOverrides(() async {
          await tester.pumpWidget(
            MultiBlocProvider(
              providers: [
                BlocProvider<AuthCubit>(create: (_) => _StubAuthCubit()),
                BlocProvider<BookshelfCubit>.value(value: shelfCubit),
                BlocProvider<UpdateCubit>(create: (_) => _StubUpdateCubit()),
                BlocProvider<ThemeCubit>(create: (_) => _StubThemeCubit()),
                BlocProvider<ApiHostCubit>(create: (_) => _StubApiHostCubit()),
              ],
              child: MaterialApp(
                theme:
                    platform == TargetPlatform.iOS
                        ? iosGlassTheme(Brightness.light)
                        : materialYouTheme(Brightness.light),
                home: const HomePage(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Switch to Bookshelf: stays on its own remembered source (哔哩轻小说),
          // NOT Discover's 幻梦轻小说.
          await tester.tap(find.text('书架'));
          await tester.pumpAndSettle();
          expect(find.text('无职转生'), findsOneWidget);
          expect(find.text('败北女角太多了'), findsNothing);
          expect(activeSource.value, SourceId.huanmeng);

          // Bookshelf dropdown lists ONLY sources with books (excludes 文库8 / 轻小说百科)
          final shelfTrigger =
              platform == TargetPlatform.iOS
                  ? find.byKey(
                    const ValueKey('bookshelf-source-filter-capsule'),
                  )
                  : find.descendant(
                    of: find.byType(AppBar),
                    matching: find.text('哔哩轻小说'),
                  );
          await tester.tap(shelfTrigger);
          await tester.pumpAndSettle();
          expect(find.text('文库8'), findsNothing);
          expect(find.text('轻小说百科'), findsNothing);
          expect(find.text('全部书源'), findsOneWidget);
          expect(find.text('幻梦轻小说'), findsOneWidget);
          expect(find.text('拷贝漫画（漫画）'), findsOneWidget);

          // Select 拷贝漫画 in Bookshelf: Discover remains 幻梦轻小说 & non-comicMode!
          final popupCopy = find.byWidgetPredicate(
            (w) =>
                w is CheckedPopupMenuItem<String> && w.value == 'comics:copy',
          );
          if (popupCopy.evaluate().isNotEmpty) {
            await tester.tap(popupCopy);
          } else {
            await tester.tap(
              find.widgetWithText(AppRadioListTile<int>, '拷贝漫画（漫画）'),
            );
          }
          await tester.pumpAndSettle();

          expect(activeSource.value, SourceId.huanmeng);
          expect(
            ComicWorkspaceController.instance.comicModeActive.value,
            isFalse,
          );
          expect(
            rustApi.properties['litetale.bookshelf_source'],
            'comics:copy',
          );
          expect(find.text('蓝箱'), findsOneWidget);
          // Single-comic mode hides redundant '拷贝漫画' label below cover; only top-left shows it.
          expect(find.text('拷贝漫画'), findsOneWidget);

          // Switch to History tab: starts on '全部书源' showing BOTH novel & comic history
          await tester.tap(find.text('历史'));
          await tester.pumpAndSettle();
          final historySwitch = find.byKey(
            const ValueKey('history-source-switch'),
          );
          expect(historySwitch, findsOneWidget);
          expect(
            find.descendant(of: historySwitch, matching: find.text('全部书源')),
            findsOneWidget,
          );
          expect(find.text('无职转生'), findsOneWidget);
          expect(find.text('来源：哔哩轻小说'), findsOneWidget);
          expect(find.text('蓝箱'), findsOneWidget);
          expect(find.text('来源：拷贝漫画'), findsOneWidget);
          expect(
            find.textContaining('第230话 · 第 20 / 22 页', findRichText: true),
            findsOneWidget,
          );

          // History dropdown lists ONLY sources with history records (bili + copy, NOT huanmeng/wenku8/lnovel)
          await tester.tap(historySwitch);
          await tester.pumpAndSettle();
          expect(find.text('文库8'), findsNothing);
          expect(find.text('轻小说百科'), findsNothing);
          expect(find.text('幻梦轻小说'), findsNothing);
          final popupHistoryCopy = find.byWidgetPredicate(
            (w) =>
                w is CheckedPopupMenuItem<String> && w.value == 'comics:copy',
          );
          if (popupHistoryCopy.evaluate().isNotEmpty) {
            await tester.tap(popupHistoryCopy);
          } else {
            await tester.tap(
              find.widgetWithText(AppRadioListTile<int>, '拷贝漫画（漫画）'),
            );
          }
          await tester.pumpAndSettle();

          expect(rustApi.properties['litetale.history_source'], 'comics:copy');
          expect(
            find.descendant(of: historySwitch, matching: find.text('拷贝漫画')),
            findsOneWidget,
          );
          expect(find.text('蓝箱'), findsOneWidget);
          expect(find.text('无职转生'), findsNothing);
          // Discover & Bookshelf stayed unchanged
          expect(activeSource.value, SourceId.huanmeng);
          expect(
            ComicWorkspaceController.instance.comicModeActive.value,
            isFalse,
          );
          expect(api.bookshelfSelectedSource.value, 'comics:copy');
        }, _OfflineHttpOverrides());
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'All-sources shelf shows comic source labels without corner badge, keeps novel badges, and opens/removes comics on $platform',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        activeSource.value = SourceId.bili;
        api.bookshelfSelectedSource.value = SourceId.bili.name;
        ComicWorkspaceController.instance.setComicMode(false);
        await tester.runAsync(() async {
          await ComicSourceRegistry.instance.ensureLoaded();
          await ComicWorkspaceController.instance.ensureSettingsLoaded();
          installComicSourceIntegration();
        });

        final copyRepo = await _buildMockComicRepo(
          bookmarks: const [
            ComicSummary(
              site: ComicSite.copy,
              pathWord: 'comic-1',
              title: '蓝箱',
              coverUrl: '',
            ),
          ],
        );
        await copyRepo.detail('comic-1');
        ComicWorkspaceController.instance.attachRepository(
          copyRepo,
          attachDefaultPresenter: false,
        );

        final shelfCubit = BookshelfCubit(
          organization: BookshelfOrganization(read: () async => ''),
          localSources: () => const [SourceId.bili],
          loadLocal:
              (_) async => const [
                (
                  book: BookcaseItem(
                    aid: 'bili:1',
                    bid: 'bili:1',
                    title: '无职转生',
                    author: '不讲理',
                    cid: 'c1',
                    chapterName: '第一话',
                  ),
                  coverUrl: '',
                ),
              ],
          loadUnread: (_) async => const {},
        )..setWenku8Enabled(false);
        addTearDown(shelfCubit.close);
        await shelfCubit.loadLocalShelves();

        await tester.pumpWidget(
          BlocProvider<BookshelfCubit>.value(
            value: shelfCubit,
            child: MaterialApp(
              theme:
                  platform == TargetPlatform.iOS
                      ? iosGlassTheme(Brightness.light)
                      : materialYouTheme(Brightness.light),
              home: const BookshelfPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final shelfTrigger =
            platform == TargetPlatform.iOS
                ? find.byKey(const ValueKey('bookshelf-source-filter-capsule'))
                : find.text('哔哩轻小说');
        await _selectFromMenuOrSheet(
          tester,
          trigger: shelfTrigger,
          value: 'all',
          label: '全部书源',
        );

        expect(find.text('无职转生'), findsOneWidget);
        expect(find.text('蓝箱'), findsOneWidget);
        expect(find.text('哔哩轻小说'), findsOneWidget);
        expect(find.text('拷贝漫画'), findsOneWidget);

        if (platform == TargetPlatform.iOS) {
          final novelTile = find.widgetWithText(BookshelfTile, '无职转生');
          final comicTile = find.widgetWithText(BookshelfTile, '蓝箱');
          expect(tester.widget<BookshelfTile>(novelTile).showTypeBadge, isTrue);
          expect(
            tester.widget<BookshelfTile>(comicTile).showTypeBadge,
            isFalse,
          );
          expect(
            find.descendant(of: novelTile, matching: find.byType(ShelfIcon)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: comicTile, matching: find.byType(ShelfIcon)),
            findsNothing,
          );
        } else {
          expect(find.widgetWithText(NovelCard, '无职转生'), findsOneWidget);
          expect(find.widgetWithText(ComicCoverCard, '蓝箱'), findsOneWidget);
        }

        // Tapping comic in 全部书源 opens ComicDetailPage with its isolated repository.
        await tester.tap(find.text('蓝箱'));
        await tester.pumpAndSettle();
        expect(find.byType(ComicDetailPage), findsOneWidget);
        Navigator.of(tester.element(find.byType(ComicDetailPage))).pop();
        await tester.pumpAndSettle();

        // Long presses enter edit mode, selecting exactly the pressed item.
        await tester.longPress(find.text('无职转生'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('退出编辑'), findsOneWidget);
        await tester.tap(find.text('蓝箱'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('删除所选项目'));
        await tester.pumpAndSettle();
        expect(find.text('所选 2 本书将从书架移除。'), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('退出编辑'));
        await tester.pumpAndSettle();
        await tester.longPress(find.text('蓝箱'));
        await tester.pumpAndSettle();
        expect(find.text('移除收藏'), findsNothing);
        expect(copyRepo.bookmarks, isNotEmpty);
        await tester.tap(find.byTooltip('删除所选项目'));
        await tester.pumpAndSettle();
        expect(find.text('所选 1 本书将从书架移除。'), findsOneWidget);
        await tester.tap(find.text('删除'));
        await tester.pumpAndSettle();
        expect(copyRepo.bookmarks, isEmpty);
        expect(find.text('蓝箱'), findsNothing);
        expect(find.text('无职转生'), findsOneWidget);
        expect(find.text('蓝箱'), findsNothing);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  for (final style in ['ios', 'android', 'classic']) {
    final platform =
        style == 'ios' ? TargetPlatform.iOS : TargetPlatform.android;
    testWidgets(
      'shelf searches title/author within the selected source and restores folders on $style',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        api.bookshelfSelectedSource.value = 'all';
        final controller = ComicWorkspaceController.instance;
        final repo = await tester.runAsync(
          () => _buildMockComicRepo(
            bookmarks: const [
              ComicSummary(
                site: ComicSite.copy,
                pathWord: 'search-comic',
                title: '星空漫画',
                coverUrl: '',
                authors: [ComicAuthor(name: 'Manga Writer')],
              ),
            ],
          ),
        );
        controller.attachRepository(repo!, attachDefaultPresenter: false);
        final organization = BookshelfOrganization(
          read: () async => '',
          write: (_) async {},
        );
        await organization.load();
        await organization.createFolder('小说文件夹');
        final folderId = organization.folders.single.id;
        await organization.moveBooks({'bili:search'}, folderId: folderId);
        final originalOrder = organization.rootKeys([
          'bili:search',
          'hm:search',
        ]);
        final shelfCubit = BookshelfCubit(
          organization: organization,
          localSources: () => const [SourceId.bili, SourceId.huanmeng],
          loadLocal:
              (source) async => [
                (
                  book: BookcaseItem(
                    aid: source == SourceId.bili ? 'bili:search' : 'hm:search',
                    bid: 'search',
                    title: source == SourceId.bili ? '星空小说' : '另一部小说',
                    author: source == SourceId.bili ? 'Novel Writer' : '另一位作者',
                    cid: '',
                    chapterName: '',
                  ),
                  coverUrl: '',
                ),
              ],
          loadUnread: (_) async => const {},
        )..setWenku8Enabled(false);
        addTearDown(shelfCubit.close);
        await shelfCubit.loadLocalShelves();
        await tester.pumpWidget(
          BlocProvider.value(
            value: shelfCubit,
            child: MaterialApp(
              theme:
                  style == 'ios'
                      ? iosGlassTheme(Brightness.light)
                      : style == 'android'
                      ? materialYouTheme(Brightness.light)
                      : ThemeData(platform: TargetPlatform.android),
              home: const BookshelfPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final search = find.descendant(
          of: find.byKey(const ValueKey('bookshelf-search')),
          matching: find.byType(EditableText),
        );
        expect(search, findsOneWidget);
        final capsule = find.byKey(
          const ValueKey('bookshelf-source-filter-capsule'),
        );
        expect(
          find.descendant(of: find.byType(AppBar), matching: capsule),
          findsOneWidget,
        );
        expect(tester.getTopLeft(capsule).dx, lessThan(20));
        if (style != 'ios') {
          expect(
            find.descendant(
              of: capsule,
              matching: find.byIcon(Icons.local_library_outlined),
            ),
            findsOneWidget,
          );
        } else {
          final searchButton = find.widgetWithIcon(AppIconButton, Icons.search);
          final iconTheme = IconTheme.of(
            tester.element(find.byIcon(Icons.search)),
          );
          expect(
            iconTheme.color,
            Theme.of(tester.element(search)).colorScheme.primary,
          );
          expect(iconTheme.size, 24);
          expect(tester.getSize(searchButton), const Size(44, 44));
          await tester.tap(searchButton);
          await tester.pump();
          expect(
            tester.widget<EditableText>(search).focusNode.hasFocus,
            isTrue,
          );
        }
        Future<void> query(String value) async {
          await tester.enterText(search, value);
          await tester.pumpAndSettle();
        }

        await query(' 星空 ');
        expect(find.text('星空小说'), findsOneWidget);
        expect(find.text('星空漫画'), findsOneWidget);
        expect(find.text('另一部小说'), findsNothing);
        await query('NOVEL WRITER');
        expect(find.text('星空小说'), findsOneWidget);
        expect(find.text('星空漫画'), findsNothing);
        await query('manga writer');
        expect(find.text('星空漫画'), findsOneWidget);
        expect(find.text('星空小说'), findsNothing);
        await query('没有这本书');
        expect(find.text('未找到匹配的书籍'), findsOneWidget);
        expect(find.text('书架为空'), findsNothing);
        await tester.tap(
          find.widgetWithIcon(AppIconButton, Icons.close_rounded),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<EditableText>(search).controller.text, isEmpty);
        expect(find.text('星空漫画'), findsOneWidget);
        if (style != 'classic') {
          expect(find.text('小说文件夹'), findsOneWidget);
          await query('Novel Writer');
          tester.testTextInput.hide();
          await tester.longPress(find.text('星空小说'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('删除所选项目'));
          await tester.pumpAndSettle();
          expect(find.text('所选 1 本书将从书架移除。'), findsOneWidget);
          await tester.tap(find.text('取消'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('退出编辑'));
          await tester.pumpAndSettle();
          await query('Novel Writer');
          tester.testTextInput.hide();
          await tester.tap(find.byTooltip('编辑书架'));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('bookshelf-search')), findsNothing);
          expect(find.text('小说文件夹'), findsOneWidget);
          await tester.tap(find.byTooltip('切换到拖动排序'));
          await tester.pumpAndSettle();
          final grid = tester.widget<BookshelfGrid>(find.byType(BookshelfGrid));
          expect(grid.reordering, isTrue);
          expect(grid.ids, [...originalOrder, 'comic:copy:search-comic']);
          await tester.tap(find.byTooltip('退出编辑'));
          await tester.pumpAndSettle();
        }
        if (style != 'classic') {
          Future<void> press(Finder finder) async {
            await tester.tap(finder);
            await tester.pumpAndSettle();
          }

          await tester.longPress(find.text('星空漫画'));
          await tester.pumpAndSettle();
          await press(find.byTooltip('移动所选书籍'));
          await press(find.widgetWithText(ListTile, '小说文件夹'));
          expect(organization.folder(folderId)!.books, [
            'bili:search',
            'comic:copy:search-comic',
          ]);
          await press(find.byTooltip('退出编辑'));
          expect(find.text('星空漫画'), findsNothing);
          await press(find.text('小说文件夹'));
          expect(find.text('星空漫画'), findsOneWidget);
          await tester.longPress(find.text('星空漫画'));
          await tester.pumpAndSettle();
          await press(find.byTooltip('移动所选书籍'));
          await press(find.widgetWithText(ListTile, '书架根目录'));
          await press(find.byTooltip('退出编辑'));
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('星空漫画'), findsOneWidget);
          await api.selectBookshelfSource('comics:copy');
          await tester.pumpAndSettle();
          await press(find.byTooltip('新建文件夹'));
          await tester.enterText(
            find.byWidgetPredicate(
              (w) => w is TextField && w.decoration?.hintText == '请输入文件夹名称',
            ),
            '漫画收藏',
          );
          await tester.pump();
          await press(find.text('创建文件夹'));
          expect(
            organization.folders
                .firstWhere((e) => e.title == '漫画收藏')
                .sourceName,
            'comics:copy',
          );
          await tester.longPress(find.text('星空漫画'));
          await tester.pumpAndSettle();
          await press(find.byTooltip('移动所选书籍'));
          await press(find.widgetWithText(ListTile, '漫画收藏'));
          await press(find.byTooltip('退出编辑'));
          await press(find.text('漫画收藏'));
          expect(find.text('星空漫画'), findsOneWidget);
          expect(find.text('星空小说'), findsNothing);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await organization.removeItems(
            folderIds: {
              organization.folders.firstWhere((e) => e.title == '漫画收藏').id,
            },
          );
          await api.selectBookshelfSource('all');
          await tester.pumpAndSettle();
        }
        await query('星空');
        tester.testTextInput.hide();
        await _selectFromMenuOrSheet(
          tester,
          trigger: capsule,
          value: SourceId.huanmeng.name,
          label: SourceId.huanmeng.label,
        );
        expect(find.text('星空漫画'), findsNothing);
        expect(find.text('星空小说'), findsNothing);
        expect(find.text('未找到匹配的书籍'), findsOneWidget);
        expect(api.bookshelfSelectedSource.value, SourceId.huanmeng.name);
        await tester.tap(
          find.widgetWithIcon(AppIconButton, Icons.close_rounded),
        );
        await tester.pumpAndSettle();
        expect(find.text('另一部小说'), findsOneWidget);
        expect(
          organization.rootKeys(['bili:search', 'hm:search']),
          originalOrder,
        );
        expect(organization.folder(folderId)!.books, ['bili:search']);
        expect(repo.bookmarks.single.comic.pathWord, 'search-comic');
        expect(
          shelfCubit.state.localBooks.values.expand((e) => e),
          hasLength(2),
        );
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        final bar = tester.widget<AppBar>(find.byType(AppBar));
        final title = find.byWidget(bar.title!);
        expect(
          tester.getSize(title).width,
          greaterThan(style == 'ios' ? 32 : 40),
        );
        expect(
          tester.getRect(capsule).right,
          lessThanOrEqualTo(tester.getRect(title).left),
        );
        expect(tester.takeException(), isNull);
        if (style == 'android') {
          final shelfPhoneSize = tester.getSize(capsule);
          tester.view.physicalSize = const Size(1280, 900);
          await tester.pumpAndSettle();
          final shelfTabletSize = tester.getSize(capsule);
          api.historySelectedSource.value = 'all';
          final history = HistoryCubit();
          addTearDown(history.close);
          await history.load();
          await tester.pumpWidget(
            BlocProvider.value(
              value: history,
              child: MaterialApp(
                theme: materialYouTheme(Brightness.light),
                home: const HistoryPage(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final historyCapsule = find.byKey(
            const ValueKey('history-source-switch'),
          );
          expect(tester.getSize(historyCapsule), shelfTabletSize);
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();
          expect(tester.getSize(historyCapsule), shelfPhoneSize);
          expect(tester.takeException(), isNull);
        }
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'ComicBookshelfView hides source label by default and shows it only when showSource is true',
    (tester) async {
      final copyRepo = await _buildMockComicRepo(
        bookmarks: const [
          ComicSummary(
            site: ComicSite.copy,
            pathWord: 'comic-1',
            title: '蓝箱',
            coverUrl: '',
            authors: [],
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(body: ComicBookshelfView(repository: copyRepo)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('蓝箱'), findsOneWidget);
      expect(find.text('拷贝漫画'), findsNothing);
      expect(find.byType(ShelfIcon), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            body: ComicBookshelfView(repository: copyRepo, showSource: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('蓝箱'), findsOneWidget);
      expect(find.text('拷贝漫画'), findsOneWidget);
      expect(find.byType(ShelfIcon), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
