import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/settings/reading_statistics.dart';
import 'package:wild/settings/reading_statistics_page.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/reader_controls.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final fixedNow = DateTime(2026, 11, 26, 18, 30);

  Future<ReadingStatisticsCubit> buildCubit({bool empty = false}) async {
    final events =
        empty
            ? const <Map<String, Object?>>[]
            : <Map<String, Object?>>[
              {
                'id': 's1:session',
                'sessionId': 's1',
                'bookId': 'bili:101',
                'source': 'bili',
                'title': '一周一次买下同班同学的那些事',
                'kind': 'session',
                'occurredAt': '2026-11-26T10:15:00',
                'seconds': 0,
              },
              {
                'id': 's1:20261126:10',
                'sessionId': 's1',
                'bookId': 'bili:101',
                'source': 'bili',
                'title': '一周一次买下同班同学的那些事',
                'kind': 'duration',
                'occurredAt': '2026-11-26T10:00:00',
                'seconds': 3600,
              },
              {
                'id': 's2:session',
                'sessionId': 's2',
                'bookId': '1234',
                'source': 'wenku8',
                'title': '败北女角太多了',
                'kind': 'session',
                'occurredAt': '2026-11-24T21:10:00',
                'seconds': 0,
              },
              {
                'id': 's2:20261124:21',
                'sessionId': 's2',
                'bookId': '1234',
                'source': 'wenku8',
                'title': '败北女角太多了',
                'kind': 'duration',
                'occurredAt': '2026-11-24T21:00:00',
                'seconds': 21180,
              },
            ];
    final payload = jsonEncode({'version': 1, 'events': events});
    final cubit = ReadingStatisticsCubit(
      read: () async => payload,
      write: (_) async {},
      clock: () => fixedNow,
    );
    await cubit.initialize();
    return cubit;
  }

  Widget wrapApp({
    required TargetPlatform platform,
    required ReadingStatisticsCubit cubit,
    bool pushed = true,
    double textScale = 1.0,
    bool disableAnimations = false,
  }) {
    final theme =
        platform == TargetPlatform.iOS
            ? iosGlassTheme(Brightness.light)
            : materialYouTheme(Brightness.light);
    return BlocProvider<ReadingStatisticsCubit>.value(
      value: cubit,
      child: MaterialApp(
        theme: theme,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
        home:
            pushed
                ? Builder(
                  builder:
                      (context) => Scaffold(
                        body: Center(
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const ReadingStatisticsPage(),
                                ),
                              );
                            },
                            child: const Text('open'),
                          ),
                        ),
                      ),
                )
                : const ReadingStatisticsPage(),
      ),
    );
  }

  testWidgets(
    'iOS 顶部返回与筛选按钮对称留边且标题居中，默认汇总全部书源并可切换',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      final cubit = await buildCubit();
      addTearDown(cubit.close);

      await tester.pumpWidget(
        wrapApp(platform: TargetPlatform.iOS, cubit: cubit),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final backFinder = find.byType(IosReaderBackButton);
      final filterFinder = find.byKey(
        const ValueKey('statistics-source-filter'),
      );
      final titleFinder = find.text('阅读统计');
      expect(backFinder, findsOneWidget);
      expect(filterFinder, findsOneWidget);
      expect(titleFinder, findsOneWidget);

      final backRect = tester.getRect(backFinder);
      final filterRect = tester.getRect(filterFinder);
      final titleRect = tester.getRect(titleFinder);
      expect(backRect.size, const Size(44, 44));
      expect(filterRect.size, const Size(44, 44));
      expect(backRect.left, closeTo(16, .1));
      expect(390 - filterRect.right, closeTo(16, .1));
      expect(titleRect.center.dx, closeTo(195, 1.0));

      // 默认全部书源：3600 + 21180 = 24780 秒 -> 6 小时 53 分钟
      expect(find.text('统计书源：全部书源'), findsOneWidget);
      final durationFinder = find.text('6 小时 53 分钟');
      expect(durationFinder, findsOneWidget);
      expect(tester.getSize(durationFinder).height, lessThan(40));
      expect(find.text('2 次'), findsOneWidget);
      expect(find.text('2 天'), findsOneWidget);
      expect(find.text('今天 · 11月26日'), findsNWidgets(2));
      expect(find.text('一周一次买下同班同学的那些事'), findsOneWidget);

      // 切换到单书源，再切回「全部书源」（验证非空菜单值可被 iOS 菜单回传）
      await tester.tap(filterFinder);
      await tester.pumpAndSettle();
      expect(find.text('全部书源'), findsOneWidget);
      await tester.tap(find.text('文库8'));
      await tester.pumpAndSettle();

      expect(find.text('统计书源：文库8'), findsOneWidget);
      expect(find.text('5 小时 53 分钟'), findsOneWidget);
      expect(find.text('1 次'), findsOneWidget);
      expect(find.text('1 天'), findsOneWidget);
      expect(find.text('一周一次买下同班同学的那些事'), findsNothing);

      await tester.tap(filterFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部书源'));
      await tester.pumpAndSettle();
      expect(find.text('统计书源：全部书源'), findsOneWidget);
      expect(find.text('6 小时 53 分钟'), findsOneWidget);

      // 精简说明性文字并保留热力图坐标、图例、日期和纯色主题胶囊按钮
      expect(find.text('本地记录 · 只统计阅读器实际开启的时间'), findsNothing);
      expect(find.text('近 1 年 · 左右滑动查看更早记录'), findsNothing);
      expect(find.textContaining('按本地时间统计'), findsNothing);
      expect(find.text('每日、每周与每月阅读时长'), findsNothing);
      expect(find.textContaining('统计数据只保存在这台设备'), findsNothing);
      expect(find.text('近 1 年'), findsOneWidget);
      expect(find.text('少'), findsOneWidget);
      expect(find.text('多'), findsOneWidget);
      expect(find.text('一'), findsOneWidget);
      expect(find.text('日'), findsOneWidget);

      // 打开详情页继承「全部书源」范围，且使用主题色纯色胶囊按钮
      await tester.scrollUntilVisible(
        find.text('查看详情'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(IosAccentPillButton), findsOneWidget);
      final pill = tester.widget<DecoratedBox>(
        find.ancestor(
          of: find.byKey(const ValueKey('statistics-open-details')),
          matching: find.byType(DecoratedBox),
        ).first,
      );
      final shape = pill.decoration as ShapeDecoration;
      expect(shape.color, iosGlassTheme(Brightness.light).colorScheme.primary);
      expect(shape.shape, const StadiumBorder());
      await tester.tap(find.text('查看详情'));
      await tester.pumpAndSettle();
      expect(find.text('阅读趋势'), findsOneWidget);
      expect(find.text('统计书源：全部书源'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform 热力图可点击选日、宽屏完整展示及减弱动态兼容',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);

        final cubit = await buildCubit();
        addTearDown(cubit.close);

        await tester.pumpWidget(
          wrapApp(
            platform: platform,
            cubit: cubit,
            pushed: false,
            disableAnimations: true,
          ),
        );
        await tester.pumpAndSettle();

        if (platform == TargetPlatform.android) {
          final cards = tester.widgetList<Card>(find.byType(Card)).toList();
          expect(
            cards.first.color,
            materialYouTheme(Brightness.light).colorScheme.secondaryContainer,
          );
          // Android 保留默认全部书源并支持菜单切源
          await tester.tap(find.byKey(const ValueKey('statistics-source-filter')));
          await tester.pumpAndSettle();
          expect(find.text('全部书源'), findsOneWidget);
          await tester.tap(find.text('哔哩轻小说').last, warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(find.text('统计书源：哔哩轻小说'), findsOneWidget);
          expect(find.text('1 小时'), findsWidgets);
          await tester.tap(find.byKey(const ValueKey('statistics-source-filter')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('全部书源').last, warnIfMissed: false);
          await tester.pumpAndSettle();
        }

        // 手机端热力图保持可读格宽（可横向查看更早记录）
        final heatmapPaint = find.byKey(
          const ValueKey('statistics-heatmap-paint'),
        );
        final paintSize = tester.getSize(heatmapPaint);
        expect(paintSize.width, greaterThan(600));
        expect(paintSize.height, greaterThanOrEqualTo(120));

        // 点击 2026-11-24 对应格子（11月26日为周四 row=3，11月24日为同一列周二 row=1）
        final rect = tester.getRect(heatmapPaint);
        await tester.tapAt(Offset(rect.right - 7.5, rect.top + 44.5));
        await tester.pumpAndSettle();

        expect(find.text('2026年11月24日'), findsNWidgets(2));
        expect(find.text('败北女角太多了'), findsOneWidget);
        expect(find.text('5 小时 53 分钟'), findsWidgets);

        // 平板宽屏完整容纳 53 周网格
        tester.view.physicalSize = const Size(1024, 900);
        await tester.pumpAndSettle();
        final tabletPaintSize = tester.getSize(heatmapPaint);
        final tabletScrollSize = tester.getSize(
          find.byKey(const ValueKey('statistics-heatmap-scroll')),
        );
        expect(tabletPaintSize.width, closeTo(tabletScrollSize.width, 1.5));
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets(
      '$platform 空记录与窄屏大字号无布局异常',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 800);
        addTearDown(tester.view.reset);

        final cubit = await buildCubit(empty: true);
        addTearDown(cubit.close);

        await tester.pumpWidget(
          wrapApp(
            platform: platform,
            cubit: cubit,
            pushed: false,
            textScale: 1.7,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('统计书源：全部书源'), findsOneWidget);
        expect(find.text('开始阅读后，活动格子会逐步点亮'), findsOneWidget);
        expect(find.text('这一天还没有阅读记录。'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'iOS 阅读统计到阅读趋势推入、侧滑取消与返回保持顶栏连续且不使用 SnapshotWidget',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);

      final cubit = await buildCubit();
      addTearDown(cubit.close);

      await tester.pumpWidget(
        wrapApp(platform: TargetPlatform.iOS, cubit: cubit),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('阅读统计'), findsOneWidget);
      expect(find.byType(SnapshotWidget), findsNothing);

      await tester.scrollUntilVisible(
        find.text('查看详情'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('查看详情'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      // Neither route mounts SnapshotWidget, so AppBar native controls stay mounted.
      expect(find.byType(SnapshotWidget), findsNothing);
      expect(find.byType(IosReaderBackButton), findsNWidgets(2));
      expect(
        find.byKey(const ValueKey('statistics-source-filter')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(find.text('阅读趋势'), findsOneWidget);

      // Edge-swipe cancel keeps ReadingStatisticsDetailPage mounted cleanly.
      final cancelDrag = await tester.startGesture(const Offset(4, 300));
      await cancelDrag.moveBy(const Offset(100, 0));
      await tester.pump();
      await cancelDrag.moveBy(const Offset(-90, 0));
      await cancelDrag.up();
      await tester.pumpAndSettle();
      expect(find.text('阅读趋势'), findsOneWidget);

      // Pop back via back button keeps ReadingStatisticsPage AppBar controls mounted.
      await tester.tap(find.byType(IosReaderBackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(SnapshotWidget), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('阅读统计'), findsOneWidget);
      expect(find.byType(IosReaderBackButton), findsOneWidget);
      expect(
        find.byKey(const ValueKey('statistics-source-filter')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
