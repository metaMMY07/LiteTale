import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/models/source_comment.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/comics/comic_library_tabs.dart';
import 'package:wild/pages/home/index_page.dart';
import 'package:wild/pages/home/more_page.dart';
import 'package:wild/pages/local_epub_library_page.dart';
import 'package:wild/pages/novel/novel_downloading_page.dart';
import 'package:wild/pages/novel/reviews_page.dart';
import 'package:wild/pages/search_page.dart';
import 'package:wild/pages/shelf_login_page.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/services/epub/local_epub_library.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/settings/settings_theme.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/src/rust/api/wenku8.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/book_details_view.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/comics/comic_reading_directory.dart';
import 'package:wild/widgets/fluid_navigation_bar.dart';
import 'package:wild/widgets/fluid_navigation_glyph.dart';
import 'package:wild/widgets/reader_controls.dart';

import 'support/epub_fixture.dart';

class _PreviewAuthCubit extends AuthCubit {
  _PreviewAuthCubit({AuthStatus status = AuthStatus.unauthenticated}) {
    emit(
      AuthState(
        status: status,
        username: status == AuthStatus.authenticated ? 'LiteReader' : null,
      ),
    );
  }

  @override
  Future<void> init() async {}

  @override
  Future<void> loadCheckcode() async {}
}

const _captureKey = ValueKey('md3-qa-capture');

const _navDestinations = [
  FluidNavigationDestination(
    icon: Icons.explore_outlined,
    selectedIcon: Icons.explore_rounded,
    label: '发现',
    symbol: FluidNavSymbol.compass,
  ),
  FluidNavigationDestination(
    icon: Icons.bookmarks_outlined,
    selectedIcon: Icons.bookmarks_rounded,
    label: '书架',
    symbol: FluidNavSymbol.ribbonBook,
  ),
  FluidNavigationDestination(
    icon: Icons.history_outlined,
    selectedIcon: Icons.history_rounded,
    label: '历史',
    symbol: FluidNavSymbol.history,
  ),
  FluidNavigationDestination(
    icon: Icons.person_outline_rounded,
    selectedIcon: Icons.person_rounded,
    label: '我的',
    symbol: FluidNavSymbol.person,
  ),
];

ThemeData _qaTheme(
  Brightness brightness, {
  Color? seedColor,
  bool blackTheme = false,
}) {
  final base = applySettingsTheme(
    materialYouTheme(brightness, seedColor: seedColor),
    SettingsPreferences(blackTheme: blackTheme),
  );
  return base.copyWith(
    platform: TargetPlatform.android,
    textTheme: base.textTheme.apply(fontFamily: 'MD3-QA'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'MD3-QA'),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: base.appBarTheme.titleTextStyle?.copyWith(
        fontFamily: 'MD3-QA',
      ),
    ),
  );
}

Widget _qaApp({
  required ThemeData theme,
  required Widget home,
  double textScale = 1.0,
}) {
  return RepaintBoundary(
    key: _captureKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      builder:
          (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
      home: home,
    ),
  );
}

Future<void> _capturePng(WidgetTester tester, String name) async {
  final dirPath = Platform.environment['LITETALE_MD3_SCREENSHOT_DIR'];
  if (dirPath == null || dirPath.trim().isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final image = await boundary.toImage(pixelRatio: 2.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File('${dir.path}/$name.png').writeAsBytes(
      bytes!.buffer.asUint8List(),
    );
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await (FontLoader('MD3-QA')..addFont(
      File(
        'lib/assets/fonts/LXGWNeoZhiSongPlus.ttf',
      ).readAsBytes().then(ByteData.sublistView),
    )).load();
    await (FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'Android 17 MD3 Expressive theme & pure-black AMOLED ramp keep distinct container roles',
    () {
      final light = materialYouTheme(Brightness.light);
      final dark = materialYouTheme(Brightness.dark);
      expect(light.splashFactory, InkSparkle.splashFactory);
      expect(dark.splashFactory, InkSparkle.splashFactory);

      final selectedThumb = light.switchTheme.thumbIcon?.resolve({
        WidgetState.selected,
      });
      expect(selectedThumb, isNotNull);
      expect(selectedThumb!.icon, Icons.check_rounded);

      final black = applySettingsTheme(
        dark,
        const SettingsPreferences(blackTheme: true),
      );
      final cs = black.colorScheme;
      expect(black.scaffoldBackgroundColor, Colors.black);
      expect(black.appBarTheme.backgroundColor, Colors.black);
      expect(cs.surface, Colors.black);
      expect({
        cs.surfaceContainerLowest,
        cs.surfaceContainerLow,
        cs.surfaceContainer,
        cs.surfaceContainerHigh,
        cs.surfaceContainerHighest,
      }, hasLength(5));
      expect(black.cardTheme.color, cs.surfaceContainerHigh);
      expect(black.navigationBarTheme.backgroundColor, cs.surfaceContainerHigh);
      expect(black.inputDecorationTheme.fillColor, cs.surfaceContainerHigh);
      expect(black.bottomSheetTheme.backgroundColor, cs.surfaceContainer);
      expect(black.dialogTheme.backgroundColor, cs.surfaceContainer);
    },
  );

  testWidgets(
    'Discovery hub, source picker sheet, and floating dock render cleanly across compact/wide & light/dark',
    (tester) async {
      final auth = _PreviewAuthCubit();
      addTearDown(auth.close);
      activeSource.value = SourceId.wenku8;

      // 1. Compact Light (390x844)
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: auth,
          child: _qaApp(
            theme: _qaTheme(Brightness.light),
            home: Scaffold(
              extendBody: true,
              body: const IndexPage(),
              bottomNavigationBar: FluidNavigationBar(
                destinations: _navDestinations,
                selectedIndex: 0,
                onDestinationSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('欢迎使用 LiteTale'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '01_discovery_compact_light');

      // 2. Compact Dark with Discovery Source Picker Sheet open (390x844)
      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: auth,
          child: _qaApp(
            theme: _qaTheme(Brightness.dark, seedColor: const Color(0xFF3F51B5)),
            home: Scaffold(
              extendBody: true,
              body: const IndexPage(),
              bottomNavigationBar: FluidNavigationBar(
                destinations: _navDestinations,
                selectedIndex: 0,
                onDestinationSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('discovery-source-switch')));
      await tester.pumpAndSettle();
      expect(find.text('切换发现源'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('discovery-source-option-comics:copy')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '02_discovery_source_sheet_dark');
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();

      // 3. Wide Tablet Light (1280x800)
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: auth,
          child: _qaApp(
            theme: _qaTheme(Brightness.light, seedColor: Colors.teal),
            home: Scaffold(
              extendBody: true,
              body: SearchPage(
                historyLoader:
                    () async => const [
                      SearchHistory(
                        searchType: 'articlename',
                        searchKey: '魔女之旅',
                        searchTime: 1,
                      ),
                      SearchHistory(
                        searchType: 'author',
                        searchKey: '白石定规',
                        searchTime: 2,
                      ),
                    ],
                searcher:
                    ({
                      required searchType,
                      required searchKey,
                      required page,
                    }) async => const PageStatsNovelCover(
                      currentPage: 1,
                      maxPage: 1,
                      records: [],
                    ),
              ),
              bottomNavigationBar: FluidNavigationBar(
                destinations: _navDestinations,
                selectedIndex: 0,
                onDestinationSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('魔女之旅'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '03_search_wide_tablet_light');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Local EPUB Library uses Android MaterialChoiceBar and supports narrow/compact layouts',
    (tester) async {
      late Directory root;
      late LocalEpubLibrary library;
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('litetale_md3_epub_');
        library = LocalEpubLibrary(useIsolates: false);
        await library.initialize(root.path);
      });
      addTearDown(() async {
        library.dispose();
        await tester.runAsync(() async {
          final entries =
              await root.list(recursive: true, followLinks: false).toList();
          for (final file in entries.where((e) => e is File || e is Link)) {
            await file.delete();
          }
          for (final folder
              in entries.whereType<Directory>().toList()
                ..sort((a, b) => b.path.length.compareTo(a.path.length))) {
            await folder.delete();
          }
          await root.delete();
        });
      });

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _qaApp(
          theme: _qaTheme(Brightness.light),
          home: LocalEpubLibraryPage(
            library: library,
            pickFiles:
                () async => [
                  XFile.fromData(
                    buildEpubFixture(title: '银河铁道之夜'),
                    name: '银河铁道之夜.epub',
                  ),
                ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('epub-sections')),
          matching: find.byWidgetPredicate(
            (w) => w.runtimeType.toString().startsWith('MaterialChoiceBar'),
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('全部书籍'), findsOneWidget);
      expect(find.text('小说'), findsOneWidget);
      expect(find.text('漫画'), findsOneWidget);
      await tester.tap(find.text('漫画'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '04_local_epub_compact_light');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'History cards, Mine/Settings, and Pure-Black AMOLED dark mode keep crisp MD3 tonal separation',
    (tester) async {
      final auth = _PreviewAuthCubit(status: AuthStatus.authenticated);
      final updates = UpdateCubit();
      addTearDown(auth.close);
      addTearDown(updates.close);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      // 1. History cards in Dark mode
      await tester.pumpWidget(
        _qaApp(
          theme: _qaTheme(Brightness.dark),
          home: Scaffold(
            extendBody: true,
            appBar: AppBar(title: const Text('阅读历史')),
            body: ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 112),
              children: [
                ComicHistoryEntryCard(
                  entry: ComicProgress(
                    site: ComicSite.copy,
                    comicId: 'star-song',
                    comicTitle: '星辰之歌 · 苍穹编年史',
                    coverUrl: '',
                    chapterId: 'ch-9',
                    chapterName: '第9话 流星坠落之夜',
                    groupId: 'default',
                    pageIndex: 7,
                    pageCount: 24,
                    updatedAt: DateTime(2026, 12, 14, 21, 30),
                  ),
                  sourceLabel: '拷贝漫画',
                  resolveRepository: () async => null,
                  onDelete: () async {},
                ),
                ComicHistoryEntryCard(
                  entry: ComicProgress(
                    site: ComicSite.copy,
                    comicId: 'moon-archive',
                    comicTitle: '月影图书馆与白银魔女',
                    coverUrl: '',
                    chapterId: 'ch-3',
                    chapterName: '第3话 古卷残页',
                    groupId: 'default',
                    pageIndex: 14,
                    pageCount: 32,
                    updatedAt: DateTime(2026, 12, 13, 19, 10),
                  ),
                  sourceLabel: '拷贝漫画',
                  resolveRepository: () async => null,
                  onDelete: () async {},
                ),
              ],
            ),
            bottomNavigationBar: FluidNavigationBar(
              destinations: _navDestinations,
              selectedIndex: 2,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('继续阅读 - 第9话 流星坠落之夜'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '05_history_cards_dark');

      // 2. Mine page in Light mode
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: auth),
            BlocProvider<UpdateCubit>.value(value: updates),
          ],
          child: _qaApp(
            theme: _qaTheme(Brightness.light),
            home: Scaffold(
              extendBody: true,
              body: const MorePage(),
              bottomNavigationBar: FluidNavigationBar(
                destinations: _navDestinations,
                selectedIndex: 3,
                onDestinationSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('书源与账号'), findsOneWidget);
      expect(find.text('外观'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '06_mine_settings_light');

      // 3. Mine page in Pure-Black AMOLED Dark mode
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: auth),
            BlocProvider<UpdateCubit>.value(value: updates),
          ],
          child: _qaApp(
            theme: _qaTheme(Brightness.dark, blackTheme: true),
            home: Scaffold(
              extendBody: true,
              body: const MorePage(),
              bottomNavigationBar: FluidNavigationBar(
                destinations: _navDestinations,
                selectedIndex: 3,
                onDestinationSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '07_mine_pure_black_amoled');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Offline chapter picker, Shelf login, Book Detail, Reader toolbar, Comic settings/directory, and Reviews render cleanly',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      // 1. Offline chapter picker with bottom pill bar
      const sampleInfo = NovelInfo(
        title: '远海灯塔与风之歌',
        author: '夏川海音',
        status: '连载中',
        finUpdate: '2026-12-14',
        imgUrl: '',
        introduce: '在被雾海包围的群岛尽头，守塔人记录下每一艘航船的故事。',
        trending: '9.8',
        heat: '12.4万',
        isAnimated: true,
        tags: ['奇幻', '旅行', '治愈', '轻小说'],
      );
      const sampleVolumes = [
        Volume(
          id: 'v1',
          title: '第一卷 雾海黎明',
          chapters: [
            Chapter(title: '序章 灯火未眠', url: '', cid: '101', aid: '1001'),
            Chapter(title: '第一章 潮汐信使', url: '', cid: '102', aid: '1001'),
            Chapter(title: '第二章 星盘与旧航图', url: '', cid: '103', aid: '1001'),
          ],
        ),
      ];

      await tester.pumpWidget(
        _qaApp(
          theme: _qaTheme(Brightness.light),
          home: const NovelDownloadingPage(
            novelId: '1001',
            existsDownload: null,
            novelInfo: sampleInfo,
            volumes: sampleVolumes,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('第一章 潮汐信使'));
      await tester.pumpAndSettle();
      expect(find.text('已选择 1 章'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '08_download_chapter_picker_light');

      // 2. Novel Detail with open MD3 stadium tags sheet (Compact Dark)
      await tester.pumpWidget(
        _qaApp(
          theme: _qaTheme(Brightness.dark, seedColor: Colors.indigo),
          home: Scaffold(
            extendBodyBehindAppBar: true,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              actions: [
                BookDetailTagsButton(tags: sampleInfo.tags, onTag: (_) {}),
              ],
            ),
            body: BookDetailsView(
              info: sampleInfo,
              volumes: sampleVolumes,
              source: SourceId.wenku8,
              inShelf: true,
              onBookmark: () async {},
              onRead: (_) {},
              onComments: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('书籍标签'));
      await tester.pumpAndSettle();
      expect(find.text('书籍标签'), findsOneWidget);
      expect(find.text('奇幻'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '09_novel_detail_tags_dark');
      Navigator.of(tester.element(find.text('书籍标签'))).pop();
      await tester.pumpAndSettle();

      // 3. Comic Reader Settings & Directory with Page Bookmarks (Compact Dark)
      var comicSettings = const ComicReaderSettings(
        reverseCatalog: false,
        keepScreenOn: true,
      );
      await tester.pumpWidget(
        _qaApp(
          theme: _qaTheme(Brightness.dark),
          home: StatefulBuilder(
            builder:
                (context, setState) => Scaffold(
                  appBar: AppBar(
                    title: const Text('漫画阅读'),
                    actions: [
                      TextButton(
                        onPressed:
                            () => showComicReadingDirectory(
                              context,
                              chapters: const [
                                ComicChapter(
                                  site: ComicSite.copy,
                                  comicId: 'star',
                                  id: 'c1',
                                  groupId: 'default',
                                  index: 0,
                                  name: '第1话 初遇星海',
                                ),
                                ComicChapter(
                                  site: ComicSite.copy,
                                  comicId: 'star',
                                  id: 'c2',
                                  groupId: 'default',
                                  index: 1,
                                  name: '第2话 银翼回响',
                                ),
                                ComicChapter(
                                  site: ComicSite.copy,
                                  comicId: 'star',
                                  id: 'c3',
                                  groupId: 'default',
                                  index: 2,
                                  name: '第3话 破晓之约',
                                ),
                              ],
                              bookmarks: [
                                ComicPageBookmark(
                                  createdAt: DateTime(2026, 12, 14),
                                  location: ComicProgress(
                                    site: ComicSite.copy,
                                    comicId: 'star',
                                    comicTitle: '星辰之歌',
                                    coverUrl: '',
                                    chapterId: 'c2',
                                    chapterName: '第2话 银翼回响',
                                    groupId: 'default',
                                    pageIndex: 11,
                                    pageCount: 24,
                                    updatedAt: DateTime(2026, 12, 14),
                                  ),
                                ),
                              ],
                              currentChapterId: 'c2',
                              currentPageIndex: 11,
                              reverseOrder: false,
                            ),
                        child: const Text('打开目录'),
                      ),
                    ],
                  ),
                  body: ComicReaderSettingsPanel(
                    current: comicSettings,
                    fullScreen: true,
                    onChanged: (next) => setState(() => comicSettings = next),
                  ),
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MaterialSettingsRow), findsNWidgets(2));
      await _capturePng(tester, '10a_comic_reader_settings_dark');
      await tester.tap(find.text('打开目录'));
      await tester.pumpAndSettle();
      expect(find.text('目录与书签'), findsOneWidget);
      expect(find.text('页书签'), findsOneWidget);
      expect(find.text('第2话 银翼回响 · 第 12 页'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '10b_comic_directory_bookmarks_dark');
      Navigator.of(tester.element(find.text('目录与书签'))).pop();
      await tester.pumpAndSettle();

      // 4. Wide Tablet Reader Floating Chrome & Scrubber (1280x800 Dark)
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(
        _qaApp(
          theme: _qaTheme(Brightness.dark),
          home: Scaffold(
            backgroundColor: const Color(0xFF16171B),
            body: Stack(
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        '海风穿过灯塔顶层的玻璃棱镜，将淡金色的光束投向夜雾深处。\n\n'
                        '“只要航标还在闪烁，远航的人就总能找到归途。”守塔人合上厚重的航海日志，听见远处传来清脆的钟声。',
                        style: TextStyle(
                          color: Color(0xFFE6E6EA),
                          fontSize: 20,
                          height: 1.8,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ReaderToolbar(
                    title: '第一章 潮汐信使',
                    onBack: () {},
                    onCatalog: () {},
                    onSettings: () {},
                    onAutoScroll: () {},
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 20,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: ReaderPageScrubber(
                        index: 4,
                        count: 18,
                        revision: 1,
                        onSeek: (_) {},
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final backRect = tester.getRect(find.byTooltip('返回'));
      final catalogRect = tester.getRect(find.byTooltip('目录'));
      expect(backRect.center.dy, closeTo(catalogRect.center.dy, 1.0));
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '11_novel_reader_wide_dark');

      // 5. Landscape + Keyboard safety on ShelfLoginPage & ReviewsPage
      tester.view.physicalSize = const Size(640, 360);
      tester.view.viewInsets = const FakeViewPadding(bottom: 160);
      await tester.pumpWidget(
        _qaApp(
          theme: _qaTheme(Brightness.light),
          home: const ShelfLoginPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      tester.view.viewInsets = FakeViewPadding.zero;
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(
        _qaApp(
          theme: _qaTheme(Brightness.light),
          home: ReviewsPage(
            aid: '1001',
            title: '远海灯塔与风之歌',
            feeds: const [CommentFeed.comments, CommentFeed.reviews],
            loader:
                (
                  bookId, {
                  page = 1,
                  feed = CommentFeed.comments,
                  threadId,
                  refresh = false,
                }) async => const SourceCommentPage(
                  page: 1,
                  hasMore: false,
                  items: [
                    SourceComment(
                      id: 'r1',
                      author: '星海旅人',
                      time: '2026-12-14 20:15',
                      title: '氛围感极佳的第一卷',
                      content: '雾海与灯塔的描写非常细腻，节奏舒缓而有余韵。',
                      replies: [
                        SourceComment(
                          id: 'r1-sub',
                          author: '潮汐读者',
                          time: '2026-12-14 21:02',
                          content: '同感，尤其是第二章旧航图的伏笔回收很惊艳！',
                        ),
                      ],
                    ),
                  ],
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('查看回复 / 引用'));
      await tester.pumpAndSettle();
      expect(find.textContaining('旧航图的伏笔'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capturePng(tester, '12_reviews_comments_light');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
