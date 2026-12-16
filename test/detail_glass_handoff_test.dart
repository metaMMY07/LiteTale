import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/novel/novel_info_cubit.dart';
import 'package:wild/pages/novel/novel_info_page.dart';
import 'package:wild/services/source_cache_store.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as w8;
import 'package:wild/src/rust/api/wenku8.dart' show ReadingHistory;
import 'package:wild/src/rust/frb_generated.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/ios_page_arrival.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/reader_controls.dart';

NovelInfo _sampleInfo() => const NovelInfo(
  title: '无职转生',
  author: '理不尽な孫の手',
  status: '完结',
  finUpdate: '2026-04-09',
  imgUrl: '',
  introduce: '一段用于验证详情玻璃交接的简介。',
  tags: ['校园'],
  heat: '',
  trending: '',
  isAnimated: false,
);

List<Volume> _sampleVolumes() => const [
  Volume(
    id: '1',
    title: '第1卷',
    chapters: [
      Chapter(title: '序章', url: '', aid: '3057', cid: 'c-1'),
      Chapter(title: '第一话', url: '', aid: '3057', cid: 'c-2'),
    ],
  ),
];

void main() {
  testWidgets(
    'detail controls paint native first even after warmup and late data',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      final messenger = tester.binding.defaultBinaryMessenger;
      final gates = <Completer<void>>[];
      final loaded = ValueNotifier(false);
      addTearDown(() {
        for (final gate in gates) {
          if (!gate.isCompleted) gate.complete();
        }
        loaded.dispose();
        appleGlassPlatformViews = previous;
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final gate = Completer<void>();
          gates.add(gate);
          await gate.future;
        }
        return null;
      });
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: iosGlassTheme(Brightness.light),
          home: const Scaffold(),
        ),
      );
      final route = HorizontalCoverPageRoute<void>(
        builder: (_) => AppleDetailGlass(
          child: Scaffold(
            body: Column(
              children: [
                IosReaderBackButton(onPressed: () {}),
                AppleGlassActions(
                  actions: [
                    AppleGlassAction(
                      id: 'refresh',
                      label: '刷新',
                      symbol: 'arrow.clockwise',
                      fallbackIcon: CupertinoIcons.refresh,
                      onPressed: () {},
                    ),
                  ],
                ),
                AppleGlassToolbar(
                  source: '拷贝漫画',
                  onSearch: () {},
                  onTheme: () {},
                ),
                AppleGlassSegments(index: 0, lastLabel: '专题', onSelect: (_) {}),
                AppleGlassSlider(value: 1, min: 0, max: 5, onChanged: (_) {}),
                ValueListenableBuilder<bool>(
                  valueListenable: loaded,
                  builder: (_, ready, _) => ready
                      ? ReaderRoundAction(
                        label: '加入书架',
                        symbol: 'bookmark',
                        icon: CupertinoIcons.bookmark,
                        onPressed: () {},
                        size: 56,
                      )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      );
      unawaited(navigator.currentState!.push(route));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 230));
      await tester.pump(const Duration(milliseconds: 185));
      expect(route.animation!.value, inExclusiveRange(0, 1));
      expect(gates, hasLength(5));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      // Button previews stay laid out to reserve the hit area. Check paint
      // visibility rather than relying on the glyph being unmounted.
      void expectHidden(IconData icon) {
        final visibility = find.ancestor(
          of: find.byIcon(icon),
          matching: find.byType(Visibility),
        );
        expect(tester.widget<Visibility>(visibility.first).visible, isFalse);
      }

      expectHidden(CupertinoIcons.chevron_back);
      expect(_countPlatformViewLayers(tester), 0);
      for (final gate in gates) {
        gate.complete();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(_countPlatformViewLayers(tester), 5);
      await tester.pumpAndSettle();

      loaded.value = true;
      await tester.pump();
      expect(gates, hasLength(6));
      expectHidden(CupertinoIcons.bookmark);
      expect(_countPlatformViewLayers(tester), 5);
      expect(
        tester.getSize(find.byType(ReaderRoundAction).last),
        const Size.square(56),
      );
      gates.last.complete();
      await tester.pumpAndSettle();
      expect(_countPlatformViewLayers(tester), 6);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'detail actions and bookmark show complete glyphs before UIKit replies',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      final messenger = tester.binding.defaultBinaryMessenger;
      final createGate = Completer<void>();
      addTearDown(() {
        if (!createGate.isCompleted) createGate.complete();
        appleGlassPlatformViews = previous;
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') await createGate.future;
        return null;
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            appBar: AppBar(
              actions: [
                AppleGlassActions(
                  actions: [
                    AppleGlassAction(
                      id: 'tags',
                      label: '书籍标签',
                      symbol: 'tag',
                      fallbackIcon: CupertinoIcons.tag,
                      onPressed: () {},
                    ),
                    AppleGlassAction(
                      id: 'comments',
                      label: '书评',
                      symbol: 'bubble.left',
                      fallbackIcon: CupertinoIcons.chat_bubble,
                      onPressed: () {},
                    ),
                  ],
                ),
              ],
            ),
            body: Center(
              child: ReaderRoundAction(
                label: '移出书架',
                symbol: 'bookmark.fill',
                icon: CupertinoIcons.bookmark_fill,
                selected: true,
                tint: Colors.blue,
                preserveTint: true,
                color: Colors.white,
                onPressed: () {},
                size: 56,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final actionPreview = find.descendant(
        of: find.byType(AppleGlassActions),
        matching: find.byKey(const ValueKey('glass-preview')),
      );
      expect(actionPreview, findsOneWidget);
      expect(
        find.descendant(of: actionPreview, matching: find.byType(Icon)),
        findsNWidgets(2),
      );
      expect(
        tester
            .widgetList<Icon>(
              find.descendant(of: actionPreview, matching: find.byType(Icon)),
            )
            .every((icon) => icon.size == AppleGlassActions.defaultIconSize),
        isTrue,
      );

      final bookmarkPreview = find.descendant(
        of: find.byType(AppleGlassButton),
        matching: find.byType(Visibility),
      );
      expect(bookmarkPreview, findsOneWidget);
      expect(tester.widget<Visibility>(bookmarkPreview).visible, isTrue);
      expect(
        find.descendant(
          of: bookmarkPreview,
          matching: find.byIcon(CupertinoIcons.bookmark_fill),
        ),
        findsOneWidget,
      );
      expect(
        IconTheme.of(
          tester.element(
            find.descendant(
              of: bookmarkPreview,
              matching: find.byIcon(CupertinoIcons.bookmark_fill),
            ),
          ),
        ).color,
        Colors.white,
      );

      createGate.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(UiKitView), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'NovelInfoPage cached detail with late history hands off a complete action bar',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      final messenger = tester.binding.defaultBinaryMessenger;
      final createGate = Completer<void>();
      final history = Completer<ReadingHistory?>();
      final shelf = BookshelfCubit();
      addTearDown(() {
        if (!createGate.isCompleted) createGate.complete();
        if (!history.isCompleted) history.complete(null);
        appleGlassPlatformViews = previous;
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
        shelf.close();
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') await createGate.future;
        return null;
      });

      await tester.pumpWidget(
        BlocProvider.value(
          value: shelf,
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: NovelInfoPage(
              novelId: '3057',
              createCubit:
                  (id) => NovelInfoCubit(
                    id,
                    loadDetail:
                        ({required aid}) async =>
                            SourceBookDetail(_sampleInfo(), _sampleVolumes()),
                    loadHistory: ({required novelId}) => history.future,
                  ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));

      // The optional history read still owns the transition into Loaded. The
      // detail must not present an empty glass base while that is pending.
      expect(find.byType(AppleGlassActions), findsNothing);
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);

      history.complete(null);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      final actions = find.byType(AppleGlassActions);
      expect(actions, findsOneWidget);
      final actionPreview = find.descendant(
        of: actions,
        matching: find.byKey(const ValueKey('glass-preview')),
      );
      expect(actionPreview, findsOneWidget);
      expect(
        find.descendant(of: actionPreview, matching: find.byType(Icon)),
        findsWidgets,
      );

      final bookmarkPreview = find.descendant(
        of: find.byType(AppleGlassButton),
        matching: find.byType(Visibility),
      );
      expect(bookmarkPreview, findsOneWidget);
      expect(tester.widget<Visibility>(bookmarkPreview).visible, isTrue);
      expect(
        find.descendant(
          of: bookmarkPreview,
          matching: find.byIcon(CupertinoIcons.bookmark),
        ),
        findsOneWidget,
      );

      createGate.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(UiKitView), findsWidgets);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'cached detail from RAM or disk mounts all 3 native glass controls on frame 1 warmup without preview flash',
    (tester) async {
      final fakeApi = _CachedDetailMockApi();
      RustLib.initMock(api: fakeApi);
      final previousGlass = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      final tempDir = Directory.systemTemp.createTempSync(
        'litetale_cached_detail_test_',
      );
      addTearDown(() async {
        appleGlassPlatformViews = previousGlass;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        );
        w8.debugResetSourceReadCaches();
        RustLib.dispose();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final messenger = tester.binding.defaultBinaryMessenger;
      var pendingCreates = <Completer<void>>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) {
        if (call.method == 'create') {
          final gate = Completer<void>();
          pendingCreates.add(gate);
          return gate.future;
        }
        return Future<Object?>.value(null);
      });

      await tester.runAsync(() async {
        await SourceCacheStore.instance.initialize(tempDir.path);
        const bookId = 'hm:cached-1';
        final cachedDetail = SourceBookDetail(_sampleInfo(), _sampleVolumes());
        await SourceCacheStore.instance.writeDetail(
          source: SourceId.huanmeng,
          scope: 'public',
          bookId: bookId,
          detail: cachedDetail,
        );
        // Case 1: Disk cache hit (RAM cache empty, as after app restart).
        final diskPeek = w8.peekBookDetail(aid: bookId);
        expect(diskPeek, isNotNull);
        expect(diskPeek!.info.title, '无职转生');
      });

      final cachedDetail = SourceBookDetail(_sampleInfo(), _sampleVolumes());
      // Case 2: RAM cache hit via debugSeedBookDetailCache + initialHistory.
      const ramBookId = 'hm:cached-2';
      w8.debugSeedBookDetailCache(aid: ramBookId, detail: cachedDetail);
      const history = ReadingHistory(
        novelId: ramBookId,
        novelName: '无职转生',
        volumeId: '1',
        volumeName: '第1卷',
        chapterId: 'c-2',
        chapterTitle: '第一话',
        lastReadAt: 1700000000,
        progressPage: 1,
        progress: 0,
        cover: '',
        author: '理不尽な孫の手',
      );
      fakeApi.history = history;

      final navigator = GlobalKey<NavigatorState>();
      final shelf = BookshelfCubit();
      addTearDown(shelf.close);

      await tester.pumpWidget(
        BlocProvider.value(
          value: shelf,
          child: MaterialApp(
            navigatorKey: navigator,
            theme: iosGlassTheme(Brightness.light),
            home: const Scaffold(body: Text('历史列表')),
          ),
        ),
      );

      final warmup = IosPageChromeWarmup();
      final route = HorizontalCoverPageRoute<void>(
        settings: const RouteSettings(
          name: novelInfoRouteName,
          arguments: {'novelId': ramBookId, 'initialHistory': history},
        ),
        chromeWarmup: warmup,
        builder:
            (_) => NovelInfoPage(
              novelId: ramBookId,
              initialHistory: history,
            ),
      );
      unawaited(navigator.currentState!.push(route));
      await tester.pump();

      // Frame 1 (offstage Hero measurement): Loaded detail + all 3 glass controls
      // (Back button, AppleGlassActions, Bookmark) already mounted and joined warmup.
      expect(warmup.sawChrome, isTrue);
      expect(warmup.pending, 3);
      expect(pendingCreates, hasLength(3));
      expect(warmup.entranceStarted, isFalse);

      // Simulate realistic 120ms UIKit creation (> old 100ms maximumHold, < 200ms).
      await tester.pump(const Duration(milliseconds: 120));
      expect(warmup.entranceStarted, isFalse);
      expect(route.animation!.value, 0.0);

      for (final gate in pendingCreates) {
        gate.complete();
      }
      pendingCreates.clear();
      await tester.pump();
      expect(warmup.pending, 0);

      // Advance into the route entrance slide: ZERO glass-preview ever appears,
      // and all 3 PlatformViewLayers paint immediately with the native SF symbols.
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump(const Duration(milliseconds: 220));
      expect(route.animation!.value, inExclusiveRange(0, 1));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(_countPlatformViewLayers(tester), 3);
      expect(find.text('继续阅读'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(_countPlatformViewLayers(tester), 3);
      expect(IosPageArrival.chromeAtRestOf(tester.element(find.byType(NovelInfoPage))), isTrue);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}

int _countPlatformViewLayers(WidgetTester tester) {
  var count = 0;
  void visit(Layer? layer) {
    if (layer == null) return;
    if (layer is PlatformViewLayer) count++;
    if (layer is ContainerLayer) {
      var child = layer.firstChild;
      while (child != null) {
        visit(child);
        child = child.nextSibling;
      }
    }
  }

  // ignore: invalid_use_of_protected_member
  visit(tester.binding.renderViews.first.debugLayer);
  return count;
}

class _CachedDetailMockApi implements RustLibApi {
  ReadingHistory? history;

  @override
  Future<ReadingHistory?> crateApiWenku8NovelHistoryById({
    required String novelId,
  }) async => history;

  @override
  Future<String> crateApiDatabaseLoadProperty({required String key}) async =>
      '';

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected Rust call: ${invocation.memberName}');
}
