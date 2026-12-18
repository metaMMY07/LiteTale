import 'dart:collection';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/models/book_detail_hint.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/novel/novel_info_cubit.dart';
import 'package:wild/pages/novel/novel_info_page.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as w8;
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/app_launch_screen.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/book_details_view.dart';
import 'package:wild/widgets/cf_action_loader.dart';
import 'package:wild/widgets/detail_progress_motion.dart';
import 'package:wild/widgets/detail_text_motion.dart';
import 'package:wild/widgets/reader_controls.dart' show ReaderRoundAction;

class _CountingChapterList extends ListBase<Chapter> {
  _CountingChapterList(this._length, {required this.volumeIndex});

  final int _length;
  final int volumeIndex;
  int reads = 0;

  @override
  int get length => _length;

  @override
  set length(int newLength) => throw UnsupportedError('readonly');

  @override
  Chapter operator [](int index) {
    reads++;
    return Chapter(
      aid: '3057',
      cid: 'v$volumeIndex-c$index',
      title: '第${index + 1}话 长标题用于测试稳态行高与折行',
      url: '',
    );
  }

  @override
  void operator []=(int index, Chapter value) =>
      throw UnsupportedError('readonly');
}

NovelInfo _sampleBook({String title = '败北女角太多了！'}) => NovelInfo(
  title: title,
  author: '雨森焚火',
  status: '连载中',
  finUpdate: '2026-11-28',
  imgUrl: '',
  introduce: '<p>平常担任班上背景人物的我，偶然目击人气女同学失恋现场。</p>',
  tags: const ['校园', '恋爱'],
  heat: '',
  trending: '',
  isAnimated: true,
);

List<Volume> _sampleVolumes(int count) => [
  for (var i = 0; i < count; i++)
    Volume(
      id: 'v-$i',
      title: '第${i + 1}卷',
      chapters: [
        Chapter(
          aid: '3057',
          cid: 'c-$i-0',
          title: '第${i + 1}话',
          url: '',
        ),
      ],
    ),
];

void main() {
  testWidgets(
    'AppLoadingIndicator and AppLaunchScreen use system neutral CupertinoActivityIndicator on iOS',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('app-launch-test'),
          theme: iosGlassTheme(Brightness.light),
          home: const AppLaunchScreen(),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final indicator = tester.widget<CupertinoActivityIndicator>(
        find.byType(CupertinoActivityIndicator),
      );
      expect(indicator.color, isNull);
      expect(indicator.radius, 12.0);
      expect(indicator.animating, isTrue);
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == '正在加载',
        ),
        findsOneWidget,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'AppLoadingIndicator preserves explicit color inside buttons and CfActionLoader avoids CircularProgressIndicator on iOS',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('app-button-loader-test'),
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                const AppLoadingIndicator(size: 18, color: Colors.white),
                CfActionLoader(
                  apiHost: 'https://www.wenku8.net',
                  actionPath: '/test',
                  successUrlKeyword: 'ok',
                  successBodyKeyword: 'ok',
                  onSuccess: () {},
                  onError: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final indicators =
          tester
              .widgetList<CupertinoActivityIndicator>(
                find.byType(CupertinoActivityIndicator),
              )
              .toList();
      expect(indicators.length, 2);
      expect(indicators[0].radius, 9.0);
      expect(indicators[0].color, Colors.white);
      expect(indicators[1].radius, 12.0);
      expect(indicators[1].color, isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'BookDetailsView runs staggered directional text reveal once on real detail arrival while keeping Hero cover steady',
    (tester) async {
      const hint = BookDetailHint(
        title: '败北女角太多了！',
        coverUrl: '',
      );
      final ready = ValueNotifier(false);
      var inShelf = false;
      final volumes = _sampleVolumes(24);
      final book = _sampleBook();

      await tester.pumpWidget(
        MaterialApp(
          theme:
              defaultTargetPlatform == TargetPlatform.iOS
                  ? iosGlassTheme(Brightness.light)
                  : materialYouTheme(Brightness.light),
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: ready,
              builder:
                  (context, loaded, _) => StatefulBuilder(
                    builder:
                        (context, setState) =>
                            loaded
                                ? BookDetailsView(
                                  key: const ValueKey('book-details-3057'),
                                  info: book,
                                  hint: hint,
                                  volumes: volumes,
                                  source: SourceId.wenku8,
                                  inShelf: inShelf,
                                  onBookmark:
                                      () async =>
                                          setState(() => inShelf = !inShelf),
                                  onRead: (_) {},
                                )
                                : const BookDetailsView.loading(
                                  key: ValueKey('book-details-3057'),
                                  source: SourceId.wenku8,
                                  hint: hint,
                                  loading: Center(
                                    child: AppLoadingIndicator(),
                                  ),
                                ),
                  ),
            ),
          ),
        ),
      );

      final headerBefore = tester.state(find.byType(BookDetailsHeader));
      final coverBefore = tester.element(find.byType(BookCoverImage));
      expect(find.text('败北女角太多了！'), findsOneWidget);
      expect(find.byType(DetailTextReveal), findsNothing);

      // Detail data arrives.
      ready.value = true;
      await tester.pump();

      expect(tester.state(find.byType(BookDetailsHeader)), same(headerBefore));
      expect(tester.element(find.byType(BookCoverImage)), same(coverBefore));

      // Title matches hint so title stays steady; author, meta, intro, heading and <=8 rows reveal.
      expect(find.byKey(const ValueKey('detail-title-reveal')), findsNothing);
      expect(find.byKey(const ValueKey('detail-author-reveal')), findsOneWidget);
      expect(find.byKey(const ValueKey('detail-meta-reveal')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('detail-introduction-reveal')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('detail-directory-heading-reveal')),
        findsOneWidget,
      );
      expect(
        find.byType(DetailTextReveal).evaluate().length,
        lessThanOrEqualTo(DetailTextMotion.maxStaggeredRows + 6),
      );

      // Mid-reveal at 210ms: author fades ahead of synopsis.
      await tester.pump(const Duration(milliseconds: 210));
      final authorOpacity = tester.widget<Opacity>(
        find
            .descendant(
              of: find.byKey(const ValueKey('detail-author-reveal')),
              matching: find.byType(Opacity),
            )
            .first,
      );
      final introOpacity = tester.widget<Opacity>(
        find
            .descendant(
              of: find.byKey(const ValueKey('detail-introduction-reveal')),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(authorOpacity.opacity, greaterThan(introOpacity.opacity));

      // Complete 420ms reveal: no Opacity/Transform wrappers remain.
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );

      // Updating bookmark state must not replay detail text reveal.
      await tester.tap(find.byKey(const ValueKey('detail-bookmark')));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      await tester.pumpAndSettle();

      // Reloading (e.g. sourceRevision reload -> loading -> loaded) resets and plays once.
      ready.value = false;
      await tester.pump();
      ready.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'BookDetailsView waits for route arrival animation before starting reveal and skips motion under disableAnimations',
    (tester) async {
      const hint = BookDetailHint(title: '列表标题', coverUrl: '');
      final ready = ValueNotifier(false);
      final book = _sampleBook(title: '服务端标题');
      final volumes = _sampleVolumes(3);

      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('route-app'),
          theme: iosGlassTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => Navigator.of(context).push(
                        PageRouteBuilder<void>(
                          transitionDuration: const Duration(milliseconds: 300),
                          pageBuilder:
                              (_, __, ___) => Scaffold(
                                body: ValueListenableBuilder<bool>(
                                  valueListenable: ready,
                                  builder:
                                      (_, loaded, _) =>
                                          loaded
                                              ? BookDetailsView(
                                                key: const ValueKey(
                                                  'book-details-route',
                                                ),
                                                info: book,
                                                hint: hint,
                                                volumes: volumes,
                                                source: SourceId.wenku8,
                                                onRead: (_) {},
                                              )
                                              : const BookDetailsView.loading(
                                                key: ValueKey(
                                                  'book-details-route',
                                                ),
                                                source: SourceId.wenku8,
                                                hint: hint,
                                                loading: Center(
                                                  child: AppLoadingIndicator(),
                                                ),
                                              ),
                                ),
                              ),
                        ),
                      ),
                  child: const Text('open'),
                ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Data arrives mid-route-push: reveal holds until route push finishes.
      ready.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final earlyIntro = tester.widget<Opacity>(
        find
            .descendant(
              of: find.byKey(const ValueKey('detail-introduction-reveal')),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(earlyIntro.opacity, 0.0);

      // Route push finishes (~300ms total); then reveal runs over 420ms.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 220));
      final midIntro = tester.widget<Opacity>(
        find
            .descendant(
              of: find.byKey(const ValueKey('detail-introduction-reveal')),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(midIntro.opacity, greaterThan(0.0));
      expect(midIntro.opacity, lessThan(1.0));
      await tester.pumpAndSettle();

      // Reduced motion settles immediately on arrival.
      ready.value = false;
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('rm-app'),
          theme: iosGlassTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(disableAnimations: true),
                  child: Scaffold(
                    body: ValueListenableBuilder<bool>(
                      valueListenable: ready,
                      builder:
                          (_, loaded, _) =>
                              loaded
                                  ? BookDetailsView(
                                    key: const ValueKey('book-details-rm'),
                                    info: book,
                                    hint: hint,
                                    volumes: volumes,
                                    source: SourceId.wenku8,
                                    onRead: (_) {},
                                  )
                                  : const BookDetailsView.loading(
                                    key: ValueKey('book-details-rm'),
                                    source: SourceId.wenku8,
                                    hint: hint,
                                    loading: Center(child: AppLoadingIndicator()),
                                  ),
                    ),
                  ),
                ),
          ),
        ),
      );
      ready.value = true;
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Wenku8 detail bookmark reflects confirmed add, failed removal and retry',
    (tester) async {
      var added = false, reject = true;
      final shelf = BookshelfCubit(
        scope: () => 1,
        loadCases: () async => const [Bookcase(id: '0', title: '全部')],
        loadCase: ({required caseId}) async => BookcaseDto(
          tip: '',
          items: [
            if (added)
              const BookcaseItem(
                aid: '3057',
                bid: '42',
                title: 'fixture',
                author: '',
                cid: '',
                chapterName: '',
              ),
          ],
        ),
        loadUnread: (_) async => {},
        addRemote: ({required aid}) async => added = aid == '3057',
        deleteRemote: ({required bid}) async {
          if (!reject && bid == '42') added = false;
        },
      );
      addTearDown(shelf.close);
      await tester.pumpWidget(
        BlocProvider.value(
          value: shelf,
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: NovelInfoPage(
              novelId: '3057',
              createCubit: (id) => NovelInfoCubit(
                id,
                loadDetail: ({required aid}) async =>
                    SourceBookDetail(_sampleBook(), _sampleVolumes(2)),
                loadHistory: ({required novelId}) async => null,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('detail-bookmark'));
      Future<void> press() async {
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      expect(tester.widget<ReaderRoundAction>(button).symbol, 'bookmark');
      await press();
      expect(tester.widget<ReaderRoundAction>(button).symbol, 'bookmark.fill');
      await press();
      expect(find.textContaining('文库8未取消收藏'), findsOneWidget);
      expect(tester.widget<ReaderRoundAction>(button).symbol, 'bookmark.fill');
      reject = false;
      await press();
      expect(tester.widget<ReaderRoundAction>(button).symbol, 'bookmark');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'NovelInfoPage waits for reader exit completion, reloads history without refetching detail, and keeps loaded detail steady on both platforms',
    (tester) async {
      final volumes = _sampleVolumes(2);
      final book = _sampleBook();
      var detailLoads = 0;
      var historyLoads = 0;
      w8.ReadingHistory? currentHistory;
      final shelf = BookshelfCubit();
      addTearDown(shelf.close);

      await tester.pumpWidget(
        BlocProvider.value(
          value: shelf,
          child: MaterialApp(
            key: const ValueKey('novel-info-return-app'),
            theme:
                defaultTargetPlatform == TargetPlatform.iOS
                    ? iosGlassTheme(Brightness.light)
                    : materialYouTheme(Brightness.light),
            home: NovelInfoPage(
              novelId: '3057',
              createCubit:
                  (id) => NovelInfoCubit(
                    id,
                    loadDetail: ({required aid}) async {
                      detailLoads++;
                      return SourceBookDetail(book, volumes);
                    },
                    loadHistory: ({required novelId}) async {
                      historyLoads++;
                      return currentHistory;
                    },
                  ),
              openReader: (
                context,
                settings, {
                bool fromDetail = true,
                onListeningPosition,
              }) async {
                await pushAndWaitForPageExit(
                  context,
                  HorizontalCoverPageRoute<void>(
                    builder:
                        (ctx) => Scaffold(
                          body: Center(
                            child: TextButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: const Text('exit-reader'),
                            ),
                          ),
                        ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(detailLoads, 1);
      expect(historyLoads, 1);
      final coverBefore = tester.element(find.byType(BookCoverImage));

      await tester.tap(find.byKey(const ValueKey('detail-read')));
      await tester.pumpAndSettle();
      expect(find.text('exit-reader'), findsOneWidget);

      // Update saved reading progress and trigger edge-swipe back cancel on iOS.
      currentHistory = const w8.ReadingHistory(
        novelId: '3057',
        novelName: '败北女角太多了！',
        volumeId: 'v-0',
        volumeName: '第1卷',
        chapterId: 'c-0-0',
        chapterTitle: '第1话',
        lastReadAt: 1700000000,
        progressPage: 2,
        progress: 0,
        cover: '',
        author: '雨森焚火',
      );
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final cancelGesture = await tester.startGesture(const Offset(2, 300));
        await cancelGesture.moveBy(const Offset(90, 0));
        await tester.pump(const Duration(milliseconds: 80));
        await cancelGesture.up();
        await tester.pumpAndSettle();
        expect(find.text('exit-reader'), findsOneWidget);
        expect(historyLoads, 1);
        expect(detailLoads, 1);
      }

      await tester.tap(find.text('exit-reader'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      // Mid-exit (not settled yet): must NOT reload history or replay detail reveal.
      expect(historyLoads, 1);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );

      // Finish reader exit transition -> history reloads without refetching detail or replaying reveal.
      await tester.pumpAndSettle();
      expect(historyLoads, 2);
      expect(detailLoads, 1);
      expect(find.text('继续阅读'), findsOneWidget);
      expect(tester.element(find.byType(BookCoverImage)), same(coverBefore));

      await tester.pump(const Duration(milliseconds: 150));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'NovelInfoPage skips history reload and text replay when sourceRevision changes before reader returns',
    (tester) async {
      final prevRevision = sourceRevision.value;
      addTearDown(() => sourceRevision.value = prevRevision);
      final volumes = _sampleVolumes(2);
      final book = _sampleBook();
      var historyLoads = 0;
      final shelf = BookshelfCubit();
      addTearDown(shelf.close);

      await tester.pumpWidget(
        BlocProvider.value(
          value: shelf,
          child: MaterialApp(
            key: const ValueKey('novel-info-stale-app'),
            theme: iosGlassTheme(Brightness.light),
            home: NovelInfoPage(
              novelId: '3057',
              createCubit:
                  (id) => NovelInfoCubit(
                    id,
                    loadDetail:
                        ({required aid}) async =>
                            SourceBookDetail(book, volumes),
                    loadHistory: ({required novelId}) async {
                      historyLoads++;
                      return null;
                    },
                  ),
              openReader: (
                context,
                settings, {
                bool fromDetail = true,
                onListeningPosition,
              }) async {
                await pushAndWaitForPageExit(
                  context,
                  PageRouteBuilder<void>(
                    transitionDuration: const Duration(milliseconds: 160),
                    pageBuilder:
                        (ctx, _, __) => Scaffold(
                          body: Center(
                            child: TextButton(
                              onPressed: () {
                                sourceRevision.value++;
                                Navigator.of(ctx).pop();
                              },
                              child: const Text('switch-and-exit'),
                            ),
                          ),
                        ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(historyLoads, 1);

      await tester.tap(find.byKey(const ValueKey('detail-read')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('switch-and-exit'));
      await tester.pumpAndSettle();

      expect(historyLoads, 1);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'BookDetailsView animates single-volume expand/collapse with coupled chevron rotation and reverses cleanly mid-flight',
    (tester) async {
      final volumes = [
        for (var i = 0; i < 2; i++)
          Volume(
            id: 'v-$i',
            title: '第${i + 1}卷',
            chapters: [
              for (var j = 0; j < 3; j++)
                Chapter(
                  aid: '3057',
                  cid: 'c-$i-$j',
                  title: '第${i + 1}卷 第${j + 1}话',
                  url: '',
                ),
            ],
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('detail-accordion-single-app'),
          theme:
              defaultTargetPlatform == TargetPlatform.iOS
                  ? iosGlassTheme(Brightness.light)
                  : materialYouTheme(Brightness.light),
          home: Scaffold(
            body: BookDetailsView(
              hint: const BookDetailHint(
                title: '败北女角太多了！',
                coverUrl: '',
              ),
              info: _sampleBook(),
              volumes: volumes,
              source: SourceId.wenku8,
              inShelf: false,
              onBookmark: () async {},
              onRead: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('chapter-1-c-1-0')), findsNothing);

      double readHeightFactor() {
        final align = tester.widget<Align>(
          find
              .descendant(
                of: find.byKey(const ValueKey('volume-accordion-1')),
                matching: find.byType(Align),
              )
              .first,
        );
        return align.heightFactor!;
      }

      double readChevronTurns() {
        final rotation = tester.widget<RotationTransition>(
          find.descendant(
            of: find.byKey(const ValueKey('volume-1')),
            matching: find.byType(RotationTransition),
          ),
        );
        return rotation.turns.value;
      }

      // Scroll catalog header & volume 1 into view, then expand and inspect mid-flight coupling.
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('volume-1')),
        find.byType(CustomScrollView),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('volume-1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      expect(find.byKey(const ValueKey('volume-accordion-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('chapter-1-c-1-0')), findsOneWidget);
      final h1 = readHeightFactor();
      final t1 = readChevronTurns();
      expect(h1, greaterThan(0.0));
      expect(h1, lessThan(1.0));
      expect(t1, greaterThan(0.0));
      expect(t1, lessThan(0.5));

      await tester.pump(const Duration(milliseconds: 45));
      final h2 = readHeightFactor();
      final t2 = readChevronTurns();
      expect(h2, greaterThan(h1));
      expect(t2, greaterThan(t1));

      // Interrupt mid-flight and reverse back to collapsed without snapping.
      await tester.tap(find.byKey(const ValueKey('volume-1')));
      await tester.pump();
      expect(find.byKey(const ValueKey('chapter-1-c-1-0')), findsNothing);
      expect(find.byKey(const ValueKey('volume-accordion-1')), findsOneWidget);
      final hAtReverse = readHeightFactor();
      final tAtReverse = readChevronTurns();
      expect(hAtReverse, closeTo(h2, 1e-6));
      expect(tAtReverse, closeTo(t2, 1e-6));

      await tester.pump(const Duration(milliseconds: 60));
      final hReversed = readHeightFactor();
      final tReversed = readChevronTurns();
      expect(hReversed, lessThan(hAtReverse));
      expect(tReversed, lessThan(tAtReverse));
      expect(hReversed, greaterThan(0.0));

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('volume-accordion-1')), findsNothing);
      expect(find.byKey(const ValueKey('chapter-1-c-1-0')), findsNothing);
      expect(readChevronTurns(), closeTo(0.0, 1e-6));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'BookDetailsView animates 展开全部/收起全部 lazily on 80 volumes & 1000-chapter volumes and respects disableAnimations',
    (tester) async {
      final longChapters = _CountingChapterList(1000, volumeIndex: 1);
      final volumes = [
        Volume(
          id: 'v-0',
          title: '第1卷',
          chapters: const [
            Chapter(aid: '3057', cid: 'v0-c0', title: '第1话', url: ''),
            Chapter(aid: '3057', cid: 'v0-c1', title: '第2话', url: ''),
          ],
        ),
        Volume(id: 'v-1', title: '长卷', chapters: longChapters),
        for (var i = 2; i < 80; i++)
          Volume(
            id: 'v-$i',
            title: '第${i + 1}卷',
            chapters: [
              Chapter(aid: '3057', cid: 'v$i-c0', title: '章节$i', url: ''),
            ],
          ),
      ];

      Widget buildApp({bool disableAnimations = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: MaterialApp(
          key: const ValueKey('detail-accordion-bulk-app'),
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            body: BookDetailsView(
              hint: const BookDetailHint(
                title: '败北女角太多了！',
                coverUrl: '',
              ),
              info: _sampleBook(),
              volumes: volumes,
              source: SourceId.wenku8,
              inShelf: false,
              onBookmark: () async {},
              onRead: (_) {},
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('volume-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('volume-79')), findsNothing);
      expect(longChapters.reads, lessThan(20));

      // Scroll toggle-all button into view or tap directly after scrolling slightly.
      await tester.ensureVisible(find.text('展开全部'));
      await tester.tap(find.text('展开全部'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));

      expect(find.byKey(const ValueKey('volume-accordion-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('chapter-0-v0-c0')), findsOneWidget);
      expect(find.byKey(const ValueKey('volume-79')), findsNothing);
      expect(longChapters.reads, lessThan(100));

      await tester.pumpAndSettle();
      expect(find.text('收起全部'), findsOneWidget);
      expect(find.byKey(const ValueKey('volume-accordion-0')), findsNothing);
      expect(find.byKey(const ValueKey('chapter-0-v0-c0')), findsOneWidget);
      expect(find.byKey(const ValueKey('volume-79')), findsNothing);
      expect(longChapters.reads, lessThan(100));

      // Collapse all smoothly.
      await tester.tap(find.text('收起全部'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(find.byKey(const ValueKey('volume-accordion-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('chapter-0-v0-c0')), findsNothing);

      await tester.pumpAndSettle();
      expect(find.text('展开全部'), findsOneWidget);
      expect(find.byKey(const ValueKey('volume-accordion-0')), findsNothing);

      // Reduced motion jumps immediately without accordion wrapper.
      await tester.pumpWidget(buildApp(disableAnimations: true));
      await tester.pump();
      await tester.tap(find.text('展开全部'));
      await tester.pump();
      expect(find.byKey(const ValueKey('volume-accordion-0')), findsNothing);
      expect(find.byKey(const ValueKey('chapter-0-v0-c0')), findsOneWidget);
      expect(find.text('收起全部'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'NovelInfoPage transitions only CTA label, resume subtitle, and catalog rows on real progress updates across both platforms',
    (tester) async {
      final volumes = [
        const Volume(
          id: 'v-0',
          title: '第1卷',
          chapters: [
            Chapter(aid: '3057', cid: 'c-0-0', title: '插图', url: ''),
            Chapter(
              aid: '3057',
              cid: 'c-0-1',
              title: '序幕 这是一段足够长的章节标题用于验证过渡前后行高保持稳定不会跳动',
              url: '',
            ),
          ],
        ),
      ];
      final book = _sampleBook();
      w8.ReadingHistory? currentHistory;
      final shelf = BookshelfCubit();
      addTearDown(shelf.close);

      await tester.pumpWidget(
        BlocProvider.value(
          value: shelf,
          child: MaterialApp(
            key: const ValueKey('novel-info-progress-motion-app'),
            theme:
                defaultTargetPlatform == TargetPlatform.iOS
                    ? iosGlassTheme(Brightness.light)
                    : materialYouTheme(Brightness.light),
            home: NovelInfoPage(
              novelId: '3057',
              createCubit:
                  (id) => NovelInfoCubit(
                    id,
                    loadDetail:
                        ({required aid}) async =>
                            SourceBookDetail(book, volumes),
                    loadHistory: ({required novelId}) async => currentHistory,
                  ),
              openReader: (
                context,
                settings, {
                bool fromDetail = true,
                onListeningPosition,
              }) async {
                await pushAndWaitForPageExit(
                  context,
                  PageRouteBuilder<void>(
                    transitionDuration: const Duration(milliseconds: 80),
                    pageBuilder:
                        (ctx, _, __) => Scaffold(
                          body: Center(
                            child: TextButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: const Text('close-reader'),
                            ),
                          ),
                        ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('开始阅读'), findsOneWidget);
      final coverEl = tester.element(find.byType(BookCoverImage));
      final titleRectBefore = tester.getRect(find.text('败北女角太多了！'));
      final c0RowFinder = find.byKey(const ValueKey('chapter-0-c-0-0'));
      final c1RowFinder = find.byKey(const ValueKey('chapter-0-c-0-1'));
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
      );
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      final c0HeightBefore = tester.getSize(c0RowFinder).height;
      final c1HeightBefore = tester.getSize(c1RowFinder).height;
      scrollable.position.jumpTo(0.0);
      await tester.pump();

      Color rowMaterialColor(Finder rowFinder) {
        final mat = tester.widget<Material>(
          find
              .ancestor(of: rowFinder, matching: find.byType(Material))
              .first,
        );
        return mat.color!;
      }

      // First progress arrival: null -> '插图' ('开始阅读' -> '继续阅读').
      await tester.tap(find.byKey(const ValueKey('detail-read')));
      await tester.pumpAndSettle();
      currentHistory = const w8.ReadingHistory(
        novelId: '3057',
        novelName: '败北女角太多了！',
        volumeId: 'v-0',
        volumeName: '第1卷',
        chapterId: 'c-0-0',
        chapterTitle: '插图',
        lastReadAt: 1700000001,
        progressPage: 1,
        progress: 0,
        cover: '',
        author: '雨森焚火',
      );
      await tester.tap(find.text('close-reader'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));

      expect(find.text('继续阅读'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DetailResumeChapterLabel),
          matching: find.text('插图'),
        ),
        findsOneWidget,
      );

      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      final scheme = Theme.of(tester.element(c0RowFinder)).colorScheme;
      expect(rowMaterialColor(c0RowFinder), scheme.primaryContainer);
      expect(rowMaterialColor(c1RowFinder), Colors.transparent);
      expect(tester.getSize(c0RowFinder).height, closeTo(c0HeightBefore, 0.1));
      expect(tester.getSize(c1RowFinder).height, closeTo(c1HeightBefore, 0.1));

      // Scroll back to top CTA, then advance chapter 'c-0-0' -> 'c-0-1' ('插图' -> '序幕 ...').
      scrollable.position.jumpTo(0.0);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('detail-read')));
      await tester.pumpAndSettle();
      currentHistory = const w8.ReadingHistory(
        novelId: '3057',
        novelName: '败北女角太多了！',
        volumeId: 'v-0',
        volumeName: '第1卷',
        chapterId: 'c-0-1',
        chapterTitle: '序幕',
        lastReadAt: 1700000002,
        progressPage: 1,
        progress: 0,
        cover: '',
        author: '雨森焚火',
      );
      await tester.tap(find.text('close-reader'));
      // Advance frame-by-frame until reader pop exit completes and loadHistory delivers the new chapter.
      for (var i = 0;
          i < 20 &&
              find
                  .descendant(
                    of: find.byType(DetailResumeChapterLabel),
                    matching: find.textContaining('序幕'),
                  )
                  .evaluate()
                  .isEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 90));

      // Header stays static while DetailResumeChapterLabel cross-fades.
      expect(tester.element(find.byType(BookCoverImage)), same(coverEl));
      expect(tester.getRect(find.text('败北女角太多了！')), titleRectBefore);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('detail-introduction-reveal')),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(DetailResumeChapterLabel),
          matching: find.text('插图'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(DetailResumeChapterLabel),
          matching: find.text('序幕 这是一段足够长的章节标题用于验证过渡前后行高保持稳定不会跳动'),
        ),
        findsOneWidget,
      );

      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(DetailResumeChapterLabel),
          matching: find.text('插图'),
        ),
        findsNothing,
      );

      // Now stay scrolled on the catalog rows, open reader from c-0-1 -> return on c-0-0,
      // and verify both outgoing and incoming catalog rows transition cleanly mid-flight.
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      expect(rowMaterialColor(c0RowFinder), Colors.transparent);
      expect(rowMaterialColor(c1RowFinder), scheme.primaryContainer);

      await tester.tap(c1RowFinder);
      await tester.pumpAndSettle();
      currentHistory = const w8.ReadingHistory(
        novelId: '3057',
        novelName: '败北女角太多了！',
        volumeId: 'v-0',
        volumeName: '第1卷',
        chapterId: 'c-0-0',
        chapterTitle: '插图',
        lastReadAt: 1700000003,
        progressPage: 1,
        progress: 0,
        cover: '',
        author: '雨森焚火',
      );
      await tester.tap(find.text('close-reader'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.text('close-reader').evaluate().isEmpty &&
            c1RowFinder.evaluate().isNotEmpty &&
            rowMaterialColor(c1RowFinder) != scheme.primaryContainer) {
          break;
        }
      }
      await tester.pump(const Duration(milliseconds: 60));

      final midC0Color = rowMaterialColor(c0RowFinder);
      final midC1Color = rowMaterialColor(c1RowFinder);
      expect(midC0Color, isNot(scheme.primaryContainer));
      expect(midC0Color, isNot(Colors.transparent));
      expect(midC1Color, isNot(scheme.primaryContainer));
      expect(midC1Color, isNot(Colors.transparent));
      expect(tester.getSize(c0RowFinder).height, closeTo(c0HeightBefore, 0.1));
      expect(tester.getSize(c1RowFinder).height, closeTo(c1HeightBefore, 0.1));

      await tester.pumpAndSettle();
      expect(rowMaterialColor(c0RowFinder), scheme.primaryContainer);
      expect(rowMaterialColor(c1RowFinder), Colors.transparent);
      expect(
        find.descendant(
          of: c0RowFinder,
          matching: find.byIcon(Icons.bookmark_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: c1RowFinder,
          matching: find.byIcon(Icons.chevron_right_rounded),
        ),
        findsOneWidget,
      );

      scrollable.position.jumpTo(0.0);
      await tester.pump();

      // Returning with unchanged chapterId must NOT start another transition.
      await tester.tap(find.byKey(const ValueKey('detail-read')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('close-reader'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      await tester.pump(const Duration(milliseconds: 90));
      expect(
        find.descendant(
          of: find.byType(DetailResumeChapterLabel),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );
}
