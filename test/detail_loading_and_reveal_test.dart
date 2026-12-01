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
import 'package:wild/widgets/detail_text_motion.dart';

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
}
