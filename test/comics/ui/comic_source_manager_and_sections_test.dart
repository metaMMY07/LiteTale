import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/comics/venera/venera_runtime.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';

class _SectionComicApi extends ComicApi {
  _SectionComicApi({required super.config, required super.transport});

  int rankCalls = 0;
  int topicCalls = 0;

  @override
  bool get supportsRanking => false;

  @override
  bool get supportsTopics => false;

  @override
  Future<ComicHomeFeed> loadHome() async => const ComicHomeFeed(
    sections: [
      ComicFeedSection(
        title: '站内最新',
        viewMore: 'more',
        items: [
          ComicSummary(
            site: ComicSite.copy,
            pathWord: 'v-1',
            title: '导入漫画甲',
            coverUrl: '',
          ),
        ],
      ),
      ComicFeedSection(
        title: '站内热榜',
        items: [
          ComicSummary(
            site: ComicSite.copy,
            pathWord: 'v-2',
            title: '导入漫画乙',
            coverUrl: '',
          ),
        ],
      ),
    ],
  );

  @override
  Future<ComicFilterOptions> loadFilterOptions() async =>
      const ComicFilterOptions(
        themes: [ComicTheme(name: '奇幻', pathWord: 'fantasy')],
        orders: [ComicSortOption(id: 'default', label: '默认')],
      );

  @override
  Future<ComicListPage> discover(ComicDiscoverQuery query) async =>
      const ComicListPage(
        items: [
          ComicSummary(
            site: ComicSite.copy,
            pathWord: 'v-1',
            title: '导入漫画甲',
            coverUrl: '',
          ),
        ],
        total: 1,
        offset: 0,
        limit: 20,
      );

  @override
  Future<List<ComicSummary>> rank(ComicRankQuery query) async {
    rankCalls++;
    throw StateError('rank should not be called');
  }

  @override
  Future<List<ComicTopic>> loadTopics({int page = 0, int pageSize = 18}) async {
    topicCalls++;
    throw StateError('topics should not be called');
  }
}

class _FakeVeneraRuntime implements VeneraRuntime {
  _FakeVeneraRuntime({Map<String, dynamic>? initialData})
    : data = initialData ?? <String, dynamic>{};

  @override
  final Map<String, dynamic> data;

  final List<(String, dynamic)> updatedSettings = [];
  final List<String> calls = [];

  @override
  String baseUrl = 'https://example.invalid';

  @override
  Future<void> updateSetting(String setting, dynamic value) async {
    updatedSettings.add((setting, value));
    final settings = Map<String, dynamic>.from((data['settings'] as Map?) ?? {});
    settings[setting] = value;
    data['settings'] = settings;
  }

  @override
  Future<dynamic> call(String path, [List<dynamic> args = const []]) async {
    calls.add(path);
    return null;
  }

  @override
  Future<void> close() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryComicSourceRegistry extends ChangeNotifier
    implements ComicSourceRegistry {
  final List<ImportedComicSource> _items = [];

  @override
  List<ImportedComicSource> get entries => List.unmodifiable(_items);

  @override
  Future<void> ensureLoaded() async {}

  @override
  Future<CombinedSourceImportResult> importSources(
    String content, {
    VeneraUiHandler? onUi,
  }) async {
    final trimmed = content.trimLeft();
    if (!trimmed.startsWith('[') && !trimmed.startsWith('{')) {
      return CombinedSourceImportResult(
        comics: await importText(content, onUi: onUi),
        novels: 0,
      );
    }
    final decoded = jsonDecode(trimmed);
    final rules = decoded is List ? decoded : [decoded];
    var novels = 0;
    var hasComic = false;
    for (final raw in rules.whereType<Map>()) {
      final uri = Uri.tryParse('${raw['bookSourceUrl']}');
      if (uri?.host != 'www.pixiv.net') continue;
      if ('${raw['bookSourceType']}' == '2') hasComic = true;
      if ('${raw['bookSourceType'] ?? 0}' == '0') novels++;
    }
    if (!hasComic && novels == 0) {
      throw const FormatException('JSON 中没有支持的 Pixiv 小说或漫画源');
    }
    final comics =
        hasComic
            ? await importText(content, onUi: onUi)
            : <ImportedComicSource>[];
    return CombinedSourceImportResult(comics: comics, novels: novels);
  }

  @override
  Future<List<ImportedComicSource>> importText(
    String content, {
    VeneraUiHandler? onUi,
  }) async {
    final parsed = <ImportedComicSource>[];
    final decoded = jsonDecode(content);
    final rules = decoded is List ? decoded : [decoded];
    for (final raw in rules.whereType<Map>()) {
      if ('${raw['bookSourceType']}' == '2' &&
          Uri.tryParse('${raw['bookSourceUrl']}')?.host == 'www.pixiv.net') {
        parsed.add(
          ImportedComicSource(
            key: 'manga',
            name: '${raw['bookSourceName'] ?? 'Pixiv 漫画'}',
            version: '${raw['lastUpdateTime'] ?? ''}',
            kind: 'pixiv',
            digest: 'pixiv-digest',
          ),
        );
      }
    }
    if (parsed.isEmpty) {
      throw const FormatException('JSON 中没有支持的漫画源。小说规则请使用小说书源导入。');
    }
    _items
      ..removeWhere((old) => parsed.any((n) => n.identity == old.identity))
      ..addAll(parsed);
    notifyListeners();
    return parsed;
  }

  @override
  Future<void> remove(ImportedComicSource entry) async {
    _items.removeWhere((e) => e.identity == entry.identity);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ComicRepository _buildSectionRepo() {
  const config = ComicSourceConfig.copy;
  final authority = SourceSessionAuthority();
  final transport = ComicHttpTransport(
    clientFactory: () => MockClient((_) async => http.Response('{}', 200)),
    sessionAuthority: authority,
  );
  final broker = SourceVerificationBroker(sessionAuthority: authority);
  final api = _SectionComicApi(config: config, transport: transport);
  return ComicRepository(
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
}

OpenComicSource _buildFakeOpenSource({
  required ImportedComicSource entry,
  required _FakeVeneraRuntime runtime,
}) {
  final repo = _buildSectionRepo();
  return OpenComicSource(
    entry,
    repo,
    runtime: runtime,
    metadata: {
      'account': true,
      'settings': {
        'auto_hd': {
          'title': '优先高清图',
          'type': 'switch',
          'default': false,
        },
        'cdn': {
          'title': '图片线路',
          'type': 'select',
          'default': 'main',
          'options': [
            {'text': '主线', 'value': 'main'},
            {'text': '备用线路', 'value': 'backup'},
          ],
        },
        'sync_action': {
          'title': '清理会话缓存',
          'type': 'callback',
        },
      },
    },
  );
}

void main() {
  testWidgets(
    'ComicHomePage renders ComicHomeFeed.sections and hides Ranking/Topics tabs when unsupported (Android)',
    (tester) async {
      final repo = _buildSectionRepo();
      await repo.ensureReady();
      final api = repo.api as _SectionComicApi;

      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: materialYouTheme(Brightness.light),
            home: ComicHomePage(
              repository: repo,
              sourceSelected: 'comics:venera_demo',
              sourceItems: const [
                {'label': '示例漫画源（漫画）', 'value': 'comics:venera_demo'},
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final visibleTexts =
          find
              .byType(Text)
              .evaluate()
              .map((e) => (e.widget as Text).data)
              .toList();
      expect(find.text('站内最新'), findsOneWidget, reason: 'texts=$visibleTexts');
      expect(find.text('站内热榜'), findsOneWidget);
      expect(find.text('导入漫画甲'), findsOneWidget);
      expect(find.text('导入漫画乙'), findsOneWidget);
      expect(find.text('编辑推荐'), findsNothing);
      expect(find.text('排行'), findsNothing);
      expect(find.text('专题'), findsNothing);
      expect(api.rankCalls, 0);
      expect(api.topicCalls, 0);

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.tabs.length, 2);

      await tester.tap(find.text('分类').first);
      await tester.pumpAndSettle();
      expect(find.text('导入漫画甲'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'ComicHomePage renders ComicHomeFeed.sections and uses 2-tab AppleGlassChoiceBar when unsupported (iOS)',
    (tester) async {
      final repo = _buildSectionRepo();
      await repo.ensureReady();
      final api = repo.api as _SectionComicApi;

      await tester.pumpWidget(
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: ComicHomePage(
              repository: repo,
              sourceSelected: 'comics:venera_demo',
              sourceItems: const [
                {'label': '示例漫画源（漫画）', 'value': 'comics:venera_demo'},
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('站内最新'), findsOneWidget);
      expect(find.text('站内热榜'), findsOneWidget);
      expect(find.text('编辑推荐'), findsNothing);
      expect(find.text('排行'), findsNothing);
      expect(find.text('专题'), findsNothing);
      expect(api.rankCalls, 0);
      expect(api.topicCalls, 0);

      final choiceBar = tester.widget<AppleGlassChoiceBar>(
        find.byType(AppleGlassChoiceBar),
      );
      expect(choiceBar.labels, equals(['推荐', '分类']));

      await tester.tap(find.text('分类').first);
      await tester.pumpAndSettle();
      expect(find.text('导入漫画甲'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'ComicSourceManagerPage imports Pixiv comic and novels via importSources with combined counts and removes without clearing library',
    (tester) async {
      final registry = _MemoryComicSourceRegistry();
      final pixivBundle = jsonEncode([
        {
          'bookSourceName': 'Pixiv 漫画',
          'bookSourceType': 2,
          'bookSourceUrl': 'https://www.pixiv.net',
          'lastUpdateTime': 1,
        },
        {
          'bookSourceName': 'Pixiv 小说一',
          'bookSourceType': 0,
          'bookSourceUrl': 'https://www.pixiv.net',
        },
        {
          'bookSourceName': 'Pixiv 小说二',
          'bookSourceType': 0,
          'bookSourceUrl': 'https://www.pixiv.net',
        },
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ComicSourceManagerPage(
            registry: registry,
            pickFile:
                () async => XFile.fromData(
                  Uint8List.fromList(utf8.encode(pixivBundle)),
                  name: 'pixiv.json',
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('comic-source-import')));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(registry.entries.length, 1);
      expect(registry.entries.first.kind, 'pixiv');
      expect(
        find.text('已导入 1 个漫画源（Pixiv 漫画）与 2 个小说源'),
        findsOneWidget,
      );
      expect(find.textContaining('未导入'), findsNothing);
      expect(
        find.byKey(const ValueKey('comic-source-row-pixiv_manga')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      ScaffoldMessenger.of(
        tester.element(find.byType(ComicSourceManagerPage)),
      ).clearSnackBars();
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey('remove-comic-source-pixiv_manga')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('移除'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(registry.entries, isEmpty);
      expect(
        find.text('已移除「Pixiv 漫画」，书架与阅读历史已保留'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'ImportedComicSourceSettingsPage uses iOS grouped sections and AppleGlassMenu without Card/SimpleDialog, syncing switch/select/callback and supporting Cupertino login & removal',
    (tester) async {
      final registry = _MemoryComicSourceRegistry();
      final runtime = _FakeVeneraRuntime(
        initialData: {
          'settings': {'auto_hd': false, 'cdn': 'main'},
        },
      );
      const entry = ImportedComicSource(
        key: 'demo',
        name: '测试漫画源',
        version: '1.0.0',
        kind: 'venera',
        digest: 'abc',
      );
      final opened = _buildFakeOpenSource(entry: entry, runtime: runtime);

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed:
                          () => Navigator.of(context).push(
                            CupertinoPageRoute<void>(
                              builder:
                                  (_) => ImportedComicSourceSettingsPage(
                                    source: opened,
                                    registry: registry,
                                  ),
                            ),
                          ),
                      child: const Text('open-settings'),
                    ),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('open-settings'));
      await tester.pumpAndSettle();

      // iOS grouped sections only: no Material Card / ListTile / SimpleDialog.
      expect(find.byType(IosSettingsSection), findsNWidgets(3));
      expect(find.byType(Card), findsNothing);
      expect(find.byType(ListTile), findsNothing);

      // Toggle switch and confirm runtime + UI sync.
      await tester.tap(
        find.byKey(const ValueKey('comic-source-setting-switch-auto_hd')),
      );
      await tester.pumpAndSettle();
      expect(runtime.updatedSettings.last, ('auto_hd', true));
      expect(
        tester.widget<CupertinoSwitch>(find.byType(CupertinoSwitch)).value,
        isTrue,
      );

      // Select via AppleGlassMenu and confirm option label updates.
      final selectMenu = tester.widget<AppleGlassMenu>(
        find.byKey(const ValueKey('comic-source-setting-menu-cdn')),
      );
      expect(selectMenu.label, '主线');
      selectMenu.onSelect('1');
      await tester.pumpAndSettle();
      expect(runtime.updatedSettings.last, ('cdn', 'backup'));
      expect(
        tester
            .widget<AppleGlassMenu>(
              find.byKey(const ValueKey('comic-source-setting-menu-cdn')),
            )
            .label,
        '备用线路',
      );

      // Callback invokes JS settings callback.
      await tester.tap(
        find.byKey(const ValueKey('comic-source-setting-sync_action')),
      );
      await tester.pumpAndSettle();
      expect(runtime.calls, contains('settings.sync_action.callback'));

      // Account login uses CupertinoAlertDialog + CupertinoTextField on iOS.
      await tester.tap(
        find.byKey(const ValueKey('comic-source-account-row')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      expect(find.byType(CupertinoTextField), findsNWidgets(2));
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      // Removing source confirms and pops back to parent route.
      await tester.ensureVisible(
        find.byKey(const ValueKey('comic-source-remove-button')),
      );
      await tester.tap(
        find.byKey(const ValueKey('comic-source-remove-button')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      await tester.tap(find.text('移除'));
      await tester.pumpAndSettle();
      expect(find.byType(ImportedComicSourceSettingsPage), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'ImportedComicSourceSettingsPage uses Material You grouped sections and bottom sheet selector on Android',
    (tester) async {
      final registry = _MemoryComicSourceRegistry();
      final runtime = _FakeVeneraRuntime(
        initialData: {
          'settings': {'auto_hd': false, 'cdn': 'main'},
        },
      );
      const entry = ImportedComicSource(
        key: 'demo',
        name: '测试漫画源',
        version: '1.0.0',
        kind: 'venera',
        digest: 'abc',
      );
      final opened = _buildFakeOpenSource(entry: entry, runtime: runtime);

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ImportedComicSourceSettingsPage(
            source: opened,
            registry: registry,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MaterialSettingsSection), findsNWidgets(3));
      expect(find.text('主线'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('comic-source-setting-cdn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('备用线路').last);
      await tester.pumpAndSettle();

      expect(runtime.updatedSettings.last, ('cdn', 'backup'));
      expect(find.text('备用线路'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
