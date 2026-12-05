import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/pages/comics/comic_search_page.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';

class _OptionsTestApi extends ComicApi {
  _OptionsTestApi({
    required super.config,
    required super.transport,
    this.dynamicOptions = true,
    this.searchGroups = const [],
  });

  final bool dynamicOptions;
  final List<ComicSourceOptionGroup> searchGroups;

  final List<ComicDiscoverQuery> discoverQueries = [];
  final List<String?> filterCategories = [];
  final List<(String query, Map<String, String> options)> searchCalls = [];

  @override
  List<ComicSourceOptionGroup> get searchOptionGroups => searchGroups;

  @override
  Future<ComicHomeFeed> loadHome() async => const ComicHomeFeed(
    sections: [
      ComicFeedSection(
        title: '发现',
        items: [
          ComicSummary(
            site: ComicSite.copy,
            pathWord: 'h-1',
            title: '首页漫画',
            coverUrl: '',
          ),
        ],
      ),
    ],
  );

  @override
  Future<ComicFilterOptions> loadFilterOptions() async {
    if (!dynamicOptions) {
      return const ComicFilterOptions(
        themes: [ComicTheme(name: '奇幻', pathWord: 'fantasy')],
        orders: ComicFilterOptions.defaultOrders,
      );
    }
    return const ComicFilterOptions(
      themes: [
        ComicTheme(name: '常规分类', pathWord: 'regular'),
        ComicTheme(name: '周排行', pathWord: 'weekly'),
      ],
      orders: [ComicSortOption(id: 'popular', label: '热门')],
    );
  }

  @override
  Future<List<ComicSourceOptionGroup>> loadSourceCategoryOptions(
    String? theme,
  ) async {
    filterCategories.add(theme);
    if (!dynamicOptions) return const [];
    return [
      const ComicSourceOptionGroup(
        id: 'region',
        label: '地区',
        defaultValue: 'jp',
        options: [
          ComicSortOption(id: 'all', label: '全部地区'),
          ComicSortOption(id: 'jp', label: '日漫'),
        ],
      ),
      const ComicSourceOptionGroup(
        id: 'normal_sort',
        label: '排序方式',
        notShowWhen: ['weekly'],
        options: [
          ComicSortOption(id: 'new', label: '最新上传'),
          ComicSortOption(id: 'view', label: '最多观看'),
        ],
      ),
      if (theme == 'weekly')
        const ComicSourceOptionGroup(
          id: 'week_period',
          label: '周榜期数',
          showWhen: ['weekly'],
          options: [
            ComicSortOption(id: 'this_week', label: '本周'),
            ComicSortOption(id: 'last_week', label: '上周'),
          ],
        ),
    ];
  }

  @override
  Future<ComicListPage> discover(ComicDiscoverQuery query) async {
    discoverQueries.add(query);
    return ComicListPage(
      items: [
        ComicSummary(
          site: config.site,
          pathWord: 'c-${discoverQueries.length}',
          title: '样本漫画 ${discoverQueries.length}',
          coverUrl: '',
        ),
      ],
      total: 1,
      offset: 0,
      limit: 20,
    );
  }

  @override
  Future<ComicListPage> search(
    String query, {
    int page = 0,
    int pageSize = 20,
  }) => searchWithOptions(query, page: page, pageSize: pageSize);

  @override
  Future<ComicListPage> searchWithOptions(
    String query, {
    int page = 0,
    int pageSize = 20,
    Map<String, String> options = const {},
  }) async {
    searchCalls.add((query, Map<String, String>.from(options)));
    return ComicListPage(
      items: [
        ComicSummary(
          site: config.site,
          pathWord: 's-1',
          title: '搜索结果：$query',
          coverUrl: '',
        ),
      ],
      total: 1,
      offset: 0,
      limit: 20,
    );
  }
}

({ComicRepository repo, _OptionsTestApi api}) _buildOptionsRepo({
  ComicSite site = const ComicSite('venera_jm', label: '禁漫天堂'),
  bool dynamicOptions = true,
  List<ComicSourceOptionGroup> searchGroups = const [],
}) {
  final config = ComicSourceConfig(
    site: site,
    apiBase: 'https://example.invalid',
    webBase: 'https://example.invalid',
  );
  final authority = SourceSessionAuthority();
  final transport = ComicHttpTransport(
    clientFactory: () => MockClient((_) async => http.Response('{}', 200)),
    sessionAuthority: authority,
  );
  final broker = SourceVerificationBroker(sessionAuthority: authority);
  final api = _OptionsTestApi(
    config: config,
    transport: transport,
    dynamicOptions: dynamicOptions,
    searchGroups: searchGroups,
  );
  final repo = ComicRepository(
    config: config,
    transport: transport,
    library: ComicLibraryService(MemoryComicLibraryStore()),
    account: ComicAccountService(
      config: config,
      transport: transport,
      store: MemoryComicAccountStore(),
      verification: broker,
    ),
    verification: broker,
    api: api,
    sessionAuthority: authority,
  );
  return (repo: repo, api: api);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const appleGlassChannel = MethodChannel('litetale/apple_glass');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appleGlassChannel, null);
  });

  testWidgets(
    'iOS ComicCategoryTab renders visible dynamic AppleGlassMenu sourceOptions, selects default/initialValue, and passes selected sourceOptions on category switch',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(appleGlassChannel, (call) async => null);

      final env = _buildOptionsRepo();
      await env.repo.ensureReady();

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

      // Default category shows 'region' (defaultValue='jp' -> '日漫') and
      // 'normal_sort' (first option -> '最新上传'), hiding 'week_period'.
      final regionMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-category-source-option-region')),
      );
      expect(regionMenu.label, '日漫');
      expect(regionMenu.selected, 'jp');

      final normalSortMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-category-source-option-normal_sort')),
      );
      expect(normalSortMenu.label, '最新上传');
      expect(normalSortMenu.selected, 'new');
      expect(
        find.byKey(const ValueKey('comic-category-source-option-week_period')),
        findsNothing,
      );

      // Selecting from AppleGlassMenu passes sourceOptions to discover.
      normalSortMenu.onSelect('view');
      await tester.pumpAndSettle();
      expect(env.api.discoverQueries.last.sourceOptions['normal_sort'], 'view');
      expect(
        tester
            .widget<AppleGlassMenu>(
              find.byKey(
                const ValueKey('comic-category-source-option-normal_sort'),
              ),
            )
            .label,
        '最多观看',
      );

      // Switching theme to 'weekly' calls dynamic loadSourceCategoryOptions('weekly'),
      // hides 'normal_sort', and displays 'week_period' with initial value.
      final themeMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-category-theme-menu')),
      );
      themeMenu.onSelect('weekly');
      await tester.pumpAndSettle();

      expect(env.api.filterCategories, contains('weekly'));
      expect(
        find.byKey(const ValueKey('comic-category-source-option-normal_sort')),
        findsNothing,
      );
      final weekMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-category-source-option-week_period')),
      );
      expect(weekMenu.label, '本周');
      expect(weekMenu.selected, 'this_week');

      weekMenu.onSelect('last_week');
      await tester.pumpAndSettle();
      expect(env.api.discoverQueries.last.theme, 'weekly');
      expect(
        env.api.discoverQueries.last.sourceOptions['week_period'],
        'last_week',
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Android ComicCategoryTab groups sourceOptions in AppPopupMenuButton without ChoiceChip overflow at 320pt / 1.6x scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final env = _buildOptionsRepo();
      await env.repo.ensureReady();

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.6),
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
      expect(
        find.byKey(const ValueKey('comic-category-filter-menu')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('comic-category-filter-menu')));
      await tester.pumpAndSettle();
      expect(find.text('地区'), findsOneWidget);
      expect(find.text('排序方式'), findsOneWidget);

      await tester.tap(find.text('最多观看').last);
      await tester.pumpAndSettle();

      expect(env.api.discoverQueries.last.sourceOptions['normal_sort'], 'view');
      expect(find.textContaining('最多观看'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Empty sourceOptions preserves accepted Copy layout without extra menus or search filter bar',
    (tester) async {
      final env = _buildOptionsRepo(
        site: ComicSite.copy,
        dynamicOptions: false,
      );
      await env.repo.ensureReady();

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

      expect(
        find.byKey(const ValueKey('comic-category-sort-menu')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('comic-category-theme-menu')),
        findsOneWidget,
      );
      expect(find.byType(AppleGlassMenu), findsNWidgets(2));

      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: ComicSearchPage(repository: env.repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('搜索拷贝漫画...'), findsOneWidget);
      expect(find.byType(AppleGlassMenu), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'ComicSearchPage shows site displayName hint and passes selected searchOptionGroups on iOS',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(appleGlassChannel, (call) async => null);

      final env = _buildOptionsRepo(
        searchGroups: const [
          ComicSourceOptionGroup(
            id: '0',
            label: '搜索排序',
            options: [
              ComicSortOption(id: 'mr', label: '最新'),
              ComicSortOption(id: 'mv', label: '最多点阅'),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: ComicSearchPage(repository: env.repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('搜索禁漫天堂...'), findsOneWidget);
      final menu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-search-option-0')),
      );
      expect(menu.label, '最新');
      expect(menu.selected, 'mr');

      await tester.enterText(find.byType(TextField), '冒险');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(env.api.searchCalls.last.$1, '冒险');

      menu.onSelect('mv');
      await tester.pumpAndSettle();
      expect(env.api.searchCalls.last.$1, '冒险');
      expect(env.api.searchCalls.last.$2, const {'0': 'mv'});
      expect(
        tester
            .widget<AppleGlassMenu>(
              find.byKey(const ValueKey('comic-search-option-0')),
            )
            .label,
        '最多点阅',
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'ComicSearchPage shows site displayName hint and grouped AppPopupMenuButton on Android without ChoiceChips',
    (tester) async {
      final env = _buildOptionsRepo(
        searchGroups: const [
          ComicSourceOptionGroup(
            id: '0',
            label: '搜索排序',
            options: [
              ComicSortOption(id: 'mr', label: '最新'),
              ComicSortOption(id: 'mv', label: '最多点阅'),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: materialYouTheme(Brightness.light),
            home: ComicSearchPage(repository: env.repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('搜索禁漫天堂...'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('comic-search-filter-menu')),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), '奇幻');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('comic-search-filter-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('最多点阅').last);
      await tester.pumpAndSettle();

      expect(env.api.searchCalls.last.$1, '奇幻');
      expect(env.api.searchCalls.last.$2, const {'0': 'mv'});
      expect(find.text('最多点阅'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'ImportedComicSourceSettingsPage displays non-empty compatibilityNote as plain explanatory text',
    (tester) async {
      final env = _buildOptionsRepo(
        site: const ComicSite('venera_baozi', label: '包子漫画'),
      );
      const note = '仅针对包子 1.1.7 适配目录标题选择器（div / h2），原始脚本保留，未知版本不改。';
      final opened = OpenComicSource(
        const ImportedComicSource(
          key: 'baozi',
          name: '包子漫画',
          version: '1.1.7',
          kind: 'venera',
          digest: 'd1',
        ),
        env.repo,
        metadata: const {'compatibilityNote': note},
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ImportedComicSourceSettingsPage(source: opened),
        ),
      );
      await tester.pumpAndSettle();

      final noteFinder = find.byKey(
        const ValueKey('comic-source-compatibility-note'),
      );
      expect(noteFinder, findsOneWidget);
      expect(tester.widget<Text>(noteFinder).data, note);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
