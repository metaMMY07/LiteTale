import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/pages/comics/comic_detail_page.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/source_website.dart';

class _RangeFakeComicApi extends ComicApi {
  _RangeFakeComicApi({required this.groupTotals, required this.apiPageSize})
    : super(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory: () => MockClient((_) async => http.Response('', 500)),
        ),
      );

  final Map<String, int> groupTotals;
  final int apiPageSize;
  int detailVersion = 0;
  bool failNextPage = false;
  bool repeatFirstPage = false;
  int chapterRequests = 0;

  @override
  Future<ComicDetail> loadDetail(String comicId, {bool refresh = false}) async {
    if (refresh) detailVersion++;
    return ComicDetail(
      comic: ComicSummary(
        site: ComicSite.copy,
        pathWord: comicId,
        title: '分页回归测试漫画',
        coverUrl: '',
      ),
      brief: '简介文本',
      groups: {
        for (final entry in groupTotals.entries)
          entry.key: ComicGroup(
            pathWord: entry.key,
            name: entry.key == 'default' ? '连载话' : '番外篇',
            count: entry.value,
          ),
      },
    );
  }

  @override
  Future<ComicChapterPage> loadChapters(
    String comicId, {
    String group = 'default',
    int page = 0,
    int pageSize = 100,
  }) async {
    chapterRequests++;
    final total = groupTotals[group] ?? 0;
    if (failNextPage && page > 0) {
      failNextPage = false;
      throw StateError('mock chapter page error');
    }
    final effectiveLimit = apiPageSize;
    final offset = repeatFirstPage ? 0 : page * effectiveLimit;
    final end = (offset + effectiveLimit).clamp(0, total);
    final suffix = detailVersion > 0 ? '(刷新$detailVersion)' : '';
    final prefix = group == 'default' ? '' : '$group ';
    return ComicChapterPage(
      groupId: group,
      total: total,
      offset: offset,
      limit: effectiveLimit,
      items: [
        for (var i = offset + 1; i <= end; i++)
          ComicChapter(
            site: ComicSite.copy,
            comicId: comicId,
            id: '$group-ch-$i',
            groupId: group,
            index: i - 1,
            name: '$prefix第$i话$suffix',
          ),
      ],
    );
  }
}

ComicRepository _buildRepo(_RangeFakeComicApi api) {
  final broker = SourceVerificationBroker();
  final account = ComicAccountService(
    config: ComicSourceConfig.copy,
    transport: api.transport,
    store: MemoryComicAccountStore(),
    verification: broker,
  );
  final library = ComicLibraryService(MemoryComicLibraryStore());
  return ComicRepository(
    config: ComicSourceConfig.copy,
    transport: api.transport,
    library: library,
    account: account,
    api: api,
    verification: broker,
  );
}

void main() {
  testWidgets(
    'ComicDetailPage keeps reversed tail chapters visible across refreshDetail and group switch',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);

      final api = _RangeFakeComicApi(
        groupTotals: const {'default': 250, 'extra': 230},
        apiPageSize: 100,
      );
      final repo = _buildRepo(api);
      await repo.ensureReady();

      await tester.pumpWidget(
        MaterialApp(
          theme:
              defaultTargetPlatform == TargetPlatform.iOS
                  ? iosGlassTheme(Brightness.light)
                  : materialYouTheme(Brightness.light),
          home: ComicDetailPage(repository: repo, comicId: 'book-rev'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('第1话'), findsOneWidget);
      await tester.tap(find.text('正序'));
      await tester.pumpAndSettle();
      expect(find.text('倒序'), findsOneWidget);
      expect(find.text('第250话'), findsOneWidget);

      // Refresh while reversed: last range (201-250) must reload instead of blanking out.
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final actionsWidget = tester.widget<AppleGlassActions>(
          find.byType(AppleGlassActions),
        );
        actionsWidget.actions
            .firstWhere((action) => action.id == 'refresh')
            .onPressed!();
      } else {
        await tester.tap(find.byTooltip('刷新目录'));
      }
      await tester.pumpAndSettle();
      expect(find.text('第250话(刷新1)'), findsOneWidget);

      // Switch group while reversed: must load through last range (201-230) instead of blanking out.
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final menu = tester.widget<AppleGlassMenu>(
          find.byKey(const ValueKey('comic-detail-group-menu')),
        );
        menu.onSelect('extra');
      } else {
        await tester.tap(find.text('番外篇 (230)'));
      }
      await tester.pumpAndSettle();
      expect(find.text('extra 第230话(刷新1)'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'ComicDetailPage auto-completes active 100-chapter range for small API pages (limit=12) and retries failures',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);

      final api = _RangeFakeComicApi(
        groupTotals: const {'default': 105},
        apiPageSize: 12,
      )..failNextPage = true;
      final repo = _buildRepo(api);
      await repo.ensureReady();

      await tester.pumpWidget(
        MaterialApp(
          theme:
              defaultTargetPlatform == TargetPlatform.iOS
                  ? iosGlassTheme(Brightness.light)
                  : materialYouTheme(Brightness.light),
          home: ComicDetailPage(repository: repo, comicId: 'book-pixiv'),
        ),
      );
      await tester.pumpAndSettle();

      // Page 1 failed once mid-range; recovery retry must complete range 1-100.
      expect(find.byType(SourceReloadIconButton), findsOneWidget);
      await tester.tap(find.byType(SourceReloadIconButton));
      await tester.pumpAndSettle();

      expect(find.text('1-100'), findsOneWidget);
      expect(find.text('101-105'), findsOneWidget);
      expect(find.text('第1话'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('第100话'),
        600,
        scrollable:
            find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
        maxScrolls: 30,
      );
      expect(find.text('第100话'), findsOneWidget);

      tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('101-105'));
      await tester.pumpAndSettle();
      expect(find.text('第101话'), findsOneWidget);
      expect(find.text('第105话'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('duplicate catalog pages stop automatic range loading', (
    tester,
  ) async {
    final api = _RangeFakeComicApi(
      groupTotals: const {'default': 105},
      apiPageSize: 12,
    )..repeatFirstPage = true;
    final repo = _buildRepo(api);
    await repo.ensureReady();
    await tester.pumpWidget(
      MaterialApp(
        home: ComicDetailPage(repository: repo, comicId: 'duplicates'),
      ),
    );
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(api.chapterRequests, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
