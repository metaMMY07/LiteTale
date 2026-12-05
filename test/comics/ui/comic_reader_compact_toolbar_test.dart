import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/reader_controls.dart';

void main() {
  testWidgets(
    'iOS compact TopBar/BottomBar match Kira geometry (<=52pt top, <=100pt bottom), glass chrome, per-page bookmark, and 5 bottom actions',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      var backCalls = 0;
      var reloadCalls = 0;
      var bookmarkCalls = 0;
      var prevCalls = 0;
      var catalogCalls = 0;
      var commentsCalls = 0;
      var settingsCalls = 0;
      var nextCalls = 0;

      Widget buildReaderBars({
        required bool bookmarked,
        bool bookmarkBusy = false,
        int? commentCount,
        bool hasPrevious = true,
        bool hasNext = true,
      }) => MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(top: 47, bottom: 34),
        ),
        child: MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: ComicReaderTopBar(
                    title: '第02話',
                    pageLabel: '第 3 / 5 页',
                    onBack: () => backCalls++,
                    onRetryChapter: () => reloadCalls++,
                    onBookmark: () => bookmarkCalls++,
                    bookmarked: bookmarked,
                    bookmarkBusy: bookmarkBusy,
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: ComicReaderBottomBar(
                    pageIndex: 2,
                    pageCount: 5,
                    revision: 'ch-2',
                    mode: ComicReaderMode.verticalStrip,
                    hasPreviousChapter: hasPrevious,
                    hasNextChapter: hasNext,
                    onSeekPage: (_) {},
                    onPreviousChapter: () => prevCalls++,
                    onCatalog: () => catalogCalls++,
                    onComments: () => commentsCalls++,
                    onSettings: () => settingsCalls++,
                    onNextChapter: () => nextCalls++,
                    commentCount: commentCount,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildReaderBars(bookmarked: false, commentCount: 65));
      await tester.pumpAndSettle();

      // TopBar geometry: no big title capsule, content <= 52pt (excluding 47pt top safe area),
      // 44pt back & 44pt trailing capsule preserved, left-aligned chapter title.
      expect(find.byKey(const ValueKey('comic-reader-title-capsule')), findsNothing);
      final topBarHeight = tester.getSize(find.byType(ComicReaderTopBar)).height;
      expect(topBarHeight - 47, lessThanOrEqualTo(52.0));
      expect(topBarHeight - 47, greaterThanOrEqualTo(44.0));

      final backRect = tester.getRect(find.byType(IosReaderBackButton));
      final titleRect = tester.getRect(
        find.byKey(const ValueKey('comic-reader-top-title')),
      );
      final trailingRect = tester.getRect(
        find.byKey(const ValueKey('comic-reader-trailing-capsule')),
      );
      expect(backRect.size, const Size(44, 44));
      expect(trailingRect.height, 44);
      expect(titleRect.left, greaterThan(backRect.right));
      expect(titleRect.right, lessThan(trailingRect.left));
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('comic-reader-top-title'))).textAlign,
        TextAlign.start,
      );

      // pageLabel is not rendered inside TopBar; mode text is not rendered in BottomBar.
      expect(
        find.descendant(
          of: find.byType(ComicReaderTopBar),
          matching: find.text('第 3 / 5 页'),
        ),
        findsNothing,
      );
      expect(find.textContaining('纵向条漫'), findsNothing);

      // Top trailing AppleGlassActions: only reload + bookmark (44pt slot, 22pt icons).
      final trailing = tester.widget<AppleGlassActions>(
        find.byKey(const ValueKey('comic-reader-trailing-capsule')),
      );
      expect(trailing.buttonSize, 44);
      expect(trailing.iconSize, 22);
      expect(trailing.brightness, Brightness.dark);
      expect(trailing.actions.map((a) => a.id).toList(), equals(['reload', 'bookmark']));
      expect(trailing.actions[1].symbol, 'bookmark');
      expect(trailing.actions[1].label, '添加本页书签');
      expect(find.textContaining('书架'), findsNothing);

      // Verify TopBar action callbacks (back, reload, bookmark) via rendered actions.
      trailing.actions[0].onPressed?.call();
      trailing.actions[1].onPressed?.call();
      tester.widget<IosReaderBackButton>(find.byType(IosReaderBackButton)).onPressed();
      expect(reloadCalls, 1);
      expect(bookmarkCalls, 1);
      expect(backCalls, 1);

      // Bookmarked & busy states update symbol/tooltip and lock callback when busy.
      await tester.pumpWidget(
        buildReaderBars(bookmarked: true, bookmarkBusy: true, commentCount: 65),
      );
      await tester.pumpAndSettle();
      final trailingBusy = tester.widget<AppleGlassActions>(
        find.byKey(const ValueKey('comic-reader-trailing-capsule')),
      );
      expect(trailingBusy.actions[1].symbol, 'bookmark.fill');
      expect(trailingBusy.actions[1].label, '移除本页书签');
      expect(trailingBusy.actions[1].onPressed, isNull);

      // BottomBar geometry: AppleGlassSurface + AppleGlassSlider (44pt) + 5 equal 44x44 buttons,
      // content <= 100pt (excluding 34pt bottom safe area).
      final bottomBarHeight = tester.getSize(find.byType(ComicReaderBottomBar)).height;
      expect(bottomBarHeight - 34, lessThanOrEqualTo(100.0));
      expect(
        tester.getSize(find.byType(AppleGlassSlider)).height,
        44.0,
      );
      expect(
        find.descendant(
          of: find.byType(ComicReaderBottomBar),
          matching: find.byType(AppleGlassSurface),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ComicReaderBottomBar),
          matching: find.text('第 3 / 5 页'),
        ),
        findsOneWidget,
      );
      expect(find.text('65'), findsOneWidget);

      const tooltips = ['上一话', '目录', '本话评论', '阅读设置', '下一话'];
      for (final tip in tooltips) {
        final btnFinder = find.byTooltip(tip);
        expect(btnFinder, findsOneWidget);
        expect(tester.getSize(btnFinder), const Size(44, 44));
        await tester.tap(btnFinder);
      }
      await tester.pumpAndSettle();
      expect(prevCalls, 1);
      expect(catalogCalls, 1);
      expect(commentsCalls, 1);
      expect(settingsCalls, 1);
      expect(nextCalls, 1);

      // Disabled prev/next when unavailable.
      await tester.pumpWidget(
        buildReaderBars(
          bookmarked: false,
          commentCount: 65,
          hasPrevious: false,
          hasNext: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('上一话'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('下一话'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Comment count badge distinguishes null (unknown, hidden) from 0 and real counts (e.g. 999+)',
    (tester) async {
      Widget wrap(int? commentCount) => MaterialApp(
        theme: iosGlassTheme(Brightness.light),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ComicReaderBottomBar(
              pageIndex: 0,
              pageCount: 4,
              revision: 'c1',
              mode: ComicReaderMode.singlePageLtr,
              hasPreviousChapter: true,
              hasNextChapter: true,
              onSeekPage: (_) {},
              onPreviousChapter: () {},
              onNextChapter: () {},
              onCatalog: () {},
              onComments: () {},
              onSettings: () {},
              commentCount: commentCount,
            ),
          ),
        ),
      );

      // null = unknown -> no badge shown (never fakes '0').
      await tester.pumpWidget(wrap(null));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('comic-reader-comment-badge')), findsNothing);
      expect(find.text('0'), findsNothing);

      // 0 = real zero comments -> badge renders '0'.
      await tester.pumpWidget(wrap(0));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('comic-reader-comment-badge')), findsOneWidget);
      expect(find.text('0'), findsOneWidget);

      // > 999 caps cleanly at '999+'.
      await tester.pumpWidget(wrap(1200));
      await tester.pumpAndSettle();
      expect(find.text('999+'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Android compact TopBar/BottomBar follow Material theme surfaces, compact heights, and full 5-action interactions',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);

      var reloadCalls = 0;
      var bookmarkCalls = 0;
      var commentsCalls = 0;

      Widget buildAndroid({required Brightness brightness, required bool bookmarked}) =>
          MediaQuery(
            data: const MediaQueryData(
              size: Size(402, 874),
              padding: EdgeInsets.only(top: 24, bottom: 16),
            ),
            child: MaterialApp(
              theme: materialYouTheme(brightness),
              home: Scaffold(
                backgroundColor:
                    brightness == Brightness.dark ? Colors.black : Colors.white,
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ComicReaderTopBar(
                        title: '第02話 超长标题检验省略效果测试文本',
                        onBack: () {},
                        onRetryChapter: () => reloadCalls++,
                        onBookmark: () => bookmarkCalls++,
                        bookmarked: bookmarked,
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: ComicReaderBottomBar(
                        pageIndex: 1,
                        pageCount: 8,
                        revision: 'ch-android',
                        mode: ComicReaderMode.verticalStrip,
                        hasPreviousChapter: true,
                        hasNextChapter: true,
                        onSeekPage: (_) {},
                        onPreviousChapter: () {},
                        onCatalog: () {},
                        onComments: () => commentsCalls++,
                        onSettings: () {},
                        onNextChapter: () {},
                        commentCount: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

      // Light mode honors Material You light surface rather than hardcoded pure black.
      await tester.pumpWidget(
        buildAndroid(brightness: Brightness.light, bookmarked: false),
      );
      await tester.pumpAndSettle();

      final topMaterial = tester.widget<Material>(
        find.descendant(
          of: find.byType(ComicReaderTopBar),
          matching: find.byType(Material),
        ).first,
      );
      expect(topMaterial.color?.computeLuminance(), greaterThan(0.5));
      expect(tester.getSize(find.byType(ComicReaderTopBar)).height - 24, lessThanOrEqualTo(52.0));
      expect(tester.getSize(find.byType(ComicReaderBottomBar)).height - 16, lessThanOrEqualTo(100.0));

      expect(find.byTooltip('刷新本话'), findsOneWidget);
      expect(find.byTooltip('添加本页书签'), findsOneWidget);
      expect(find.byTooltip('目录'), findsOneWidget);
      expect(find.byTooltip('本话评论'), findsOneWidget);
      expect(find.byTooltip('阅读设置'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);

      await tester.tap(find.byTooltip('刷新本话'));
      await tester.tap(find.byTooltip('添加本页书签'));
      await tester.tap(find.byTooltip('本话评论'));
      await tester.pumpAndSettle();
      expect(reloadCalls, 1);
      expect(bookmarkCalls, 1);
      expect(commentsCalls, 1);

      // Dark mode adapts surface luminance and bookmarked label.
      await tester.pumpWidget(
        buildAndroid(brightness: Brightness.dark, bookmarked: true),
      );
      await tester.pumpAndSettle();
      final darkTopMaterial = tester.widget<Material>(
        find.descendant(
          of: find.byType(ComicReaderTopBar),
          matching: find.byType(Material),
        ).first,
      );
      expect(darkTopMaterial.color?.computeLuminance(), lessThan(0.3));
      expect(find.byTooltip('移除本页书签'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    '320pt narrow screen, large textScaler, and disableAnimations stay within <=52pt / <=100pt without overflow on iOS & Android',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);

      final isIos = defaultTargetPlatform == TargetPlatform.iOS;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            padding: EdgeInsets.only(top: 20, bottom: 20),
            textScaler: TextScaler.linear(1.8),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme:
                isIos
                    ? iosGlassTheme(Brightness.dark)
                    : materialYouTheme(Brightness.dark),
            home: Scaffold(
              backgroundColor: Colors.black,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: ComicReaderTopBar(
                      title: '第128话 在暴风雪降临前的极夜长廊之中等待黎明到来',
                      onBack: () {},
                      onRetryChapter: () {},
                      onBookmark: () {},
                      bookmarked: true,
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: ComicReaderBottomBar(
                      pageIndex: 99,
                      pageCount: 200,
                      revision: 'narrow-320',
                      mode: ComicReaderMode.verticalStrip,
                      hasPreviousChapter: true,
                      hasNextChapter: true,
                      onSeekPage: (_) {},
                      onPreviousChapter: () {},
                      onCatalog: () {},
                      onComments: () {},
                      onSettings: () {},
                      onNextChapter: () {},
                      commentCount: 999,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(ComicReaderTopBar)).height - 20, lessThanOrEqualTo(52.0));
      expect(tester.getSize(find.byType(ComicReaderBottomBar)).height - 20, lessThanOrEqualTo(100.0));
      expect(find.text('第 100 / 200 页'), findsOneWidget);
      expect(find.text('999'), findsOneWidget);
      for (final tip in ['上一话', '目录', '本话评论', '阅读设置', '下一话']) {
        expect(tester.getSize(find.byTooltip(tip)).width, greaterThanOrEqualTo(44.0));
        expect(tester.getSize(find.byTooltip(tip)).height, greaterThanOrEqualTo(44.0));
      }
    },
    variant: TargetPlatformVariant(const {TargetPlatform.iOS, TargetPlatform.android}),
  );
}
