import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/home/more_page.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/settings/settings_widgets.dart' show chooseSetting;
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/ios_page_arrival.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/services/reader_listening_chapter.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/app_launch_screen.dart';
import 'package:wild/widgets/bookshelf_sheets.dart';
import 'package:wild/widgets/home_tab_transition.dart';
import 'package:wild/widgets/ios_app_dock.dart';
import 'package:wild/widgets/reader_chapter_sheet.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/reader_speech_scope.dart';

void iosTest(String name, WidgetTesterCallback body) {
  testWidgets(
    name,
    body,
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}

int _paintedPlatformViewLayers(WidgetTester tester) {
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

Widget _dockedApp(
  GlobalKey<NavigatorState> navigator,
  IosDockController dock, {
  String initialRoute = IosDockController.homeRouteName,
}) => MaterialApp(
  theme: iosGlassTheme(Brightness.light),
  navigatorKey: navigator,
  navigatorObservers: [dock],
  builder: (context, child) => IosAppDockHost(controller: dock, child: child!),
  initialRoute: initialRoute,
  onGenerateRoute:
      (settings) => switch (settings.name) {
        IosDockController.homeRouteName => HorizontalCoverPageRoute<void>(
          settings: settings,
          animateEntrance: false,
          builder:
              (_) => Scaffold(
                key: const ValueKey('home-fixture'),
                body: ValueListenableBuilder<int>(
                  valueListenable: dock.selection,
                  builder: (_, index, _) => Text('首页 $index'),
                ),
              ),
        ),
        '/init' => HorizontalCoverPageRoute<void>(
          settings: settings,
          builder: (_) => const Scaffold(body: Text('加载')),
        ),
        _ => null,
      },
);

void main() {
  iosTest('tab fade keeps the outgoing glass painted and blocks its input', (
    tester,
  ) async {
    final previousGlass = appleGlassPlatformViews;
    appleGlassPlatformViews = true;
    final binary = tester.binding.defaultBinaryMessenger;
    binary.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) async => null,
    );
    addTearDown(() {
      appleGlassPlatformViews = previousGlass;
      binary.setMockMethodCallHandler(SystemChannels.platform_views, null);
    });
    final selection = ValueNotifier(0);
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: iosGlassTheme(Brightness.light),
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: selection,
            builder:
                (_, index, _) => HomeTabTransition(
                  index: index,
                  children: [
                    Align(
                      alignment: Alignment.topCenter,
                      child: AppleGlassToolbar(
                        source: '文库8',
                        onSource: () {},
                        onSearch: () {},
                        onTheme: () {},
                      ),
                    ),
                    const ColoredBox(color: Colors.white),
                  ],
                ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final native = find.byType(UiKitView);
    final toolbar = tester.widget<UiKitView>(native);
    selection.value = 1;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.widget<UiKitView>(native), same(toolbar));
    expect(
      tester
          .widget<IgnorePointer>(
            find
                .ancestor(of: native, matching: find.byType(IgnorePointer))
                .first,
          )
          .ignoring,
      isTrue,
    );
    expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
    await tester.pumpAndSettle();
    expect(native, findsNothing);
    selection.value = 0;
    await tester.pumpAndSettle();
    expect(tester.widget<UiKitView>(native), same(toolbar));
  });

  test('iOS typography uses registered system fonts', () {
    expect(
      iosGlassTheme(Brightness.light).textTheme.bodyMedium!.fontFamily,
      'CupertinoSystemText',
    );
  });
  iosTest('iOS toolbar keeps source switching, theme and search accessible', (
    tester,
  ) async {
    final actions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: iosGlassTheme(Brightness.light),
        home: Scaffold(
          body: AppleGlassToolbar(
            source: '哔哩轻小说',
            onSource: () => actions.add('source'),
            onSearch: () => actions.add('search'),
            onTheme: () => actions.add('theme'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('ios-source-switch')));
    await tester.tap(find.byTooltip('搜索'));
    await tester.tap(find.byTooltip('切换深浅色模式'));
    expect(actions, ['source', 'search', 'theme']);
    expect(tester.takeException(), isNull);
  });
  iosTest('covered glass chrome stays mounted and cannot receive taps', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    var selections = 0;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: iosGlassTheme(Brightness.dark),
        home: Scaffold(
          bottomNavigationBar: AppleGlassBottomBar(
            index: 0,
            onSelect: (_) => selections++,
          ),
        ),
      ),
    );
    final visible = find.byType(CupertinoTabBar);
    final retained = find.byType(CupertinoTabBar, skipOffstage: false);
    final element = tester.element(visible);
    final shelf = tester.getCenter(find.text('书架'));
    navigator.currentState!.push(
      HorizontalCoverPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('详情')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.element(visible), same(element));
    await tester.tapAt(tester.getCenter(find.text('书架')));
    expect(selections, 0);
    await tester.pumpAndSettle();
    expect(visible, findsNothing);
    expect(tester.element(retained), same(element));
    await tester.tapAt(shelf);
    expect(selections, 0);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(tester.element(visible), same(element));
    await tester.tapAt(shelf);
    expect(selections, 1);
  });

  iosTest(
    'dock stays fixed and tapping the active Discover returns to the same home',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      final dock = IosDockController();
      addTearDown(dock.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _dockedApp(navigator, dock, initialRoute: '/init'),
      );
      final bar = find.byType(AppleGlassBottomBar);
      expect(bar, findsNothing);
      navigator.currentState!.pushReplacementNamed(
        IosDockController.homeRouteName,
      );
      await tester.pump();
      final home = find.byKey(const ValueKey('home-fixture'));
      expect(tester.getRect(home).left, 0);
      expect(find.text('加载'), findsNothing);
      expect(navigator.currentState!.canPop(), isFalse);
      final homeElement = tester.element(home);
      final barElement = tester.element(bar);
      final rect = tester.getRect(bar);
      expect(rect, const Rect.fromLTWH(0, 734, 390, 110));

      final detail = HorizontalCoverPageRoute<void>(
        builder:
            (_) => const Scaffold(body: SizedBox.expand(key: ValueKey('详情'))),
      );
      navigator.currentState!.push(detail);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester.getRect(find.byKey(const ValueKey('详情'))).left / 390,
        closeTo(1 / 16, .001),
      );
      expect(tester.getRect(home).left, inExclusiveRange(-390 / 16, 0));
      await tester.pump(const Duration(milliseconds: 60));
      expect(detail.animation!.value, inExclusiveRange(0, 1));
      expect(tester.element(bar), same(barElement));
      expect(tester.getRect(bar), rect);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const ValueKey('详情'))).bottom,
        rect.bottom,
      );
      await tester.tap(find.text('发现'));
      await tester.pumpAndSettle();
      expect(tester.element(home), same(homeElement));
      expect(tester.element(bar), same(barElement));
      expect(find.byKey(const ValueKey('详情')), findsNothing);
      expect(find.text('首页 0'), findsOneWidget);
    },
  );

  iosTest(
    'detail keeps the dock through arrival, then hides it and restores on return',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.reset);
      final navigator = GlobalKey<NavigatorState>();
      final dock = IosDockController();
      addTearDown(dock.dispose);
      await tester.pumpWidget(_dockedApp(navigator, dock));
      await tester.pumpAndSettle();
      final bar = find.byType(AppleGlassBottomBar);
      expect(bar, findsOneWidget);
      final barElement = tester.element(bar);

      final detail = HorizontalCoverPageRoute<void>(
        settings: const RouteSettings(name: '/novel/info'),
        builder:
            (_) => const Scaffold(
              body: SizedBox.expand(key: ValueKey('detail-page')),
            ),
      );
      navigator.currentState!.push(detail);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(bar, findsOneWidget);
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(
        find.byType(AppleGlassBottomBar, skipOffstage: false),
        findsOneWidget,
      );

      // A cancelled edge gesture reveals the dock while the page follows the
      // finger, then hides it again once the detail route settles.
      dock.didStartUserGesture(detail, null);
      await tester.pump(const Duration(milliseconds: 200));
      expect(bar, findsOneWidget);
      dock.didStopUserGesture();
      await tester.pumpAndSettle();
      expect(bar, findsNothing);

      final reviews = HorizontalCoverPageRoute<void>(
        settings: const RouteSettings(name: '/novel/reviews'),
        builder: (_) => const Scaffold(body: Text('评论子页')),
      );
      navigator.currentState!.push(reviews);
      await tester.pumpAndSettle();
      expect(find.text('评论子页'), findsOneWidget);
      expect(bar, findsNothing);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(bar, findsNothing);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('detail-page')), findsNothing);
      expect(bar, findsOneWidget);
      expect(tester.element(bar), same(barElement));
    },
  );

  iosTest('reduced motion hides the detail dock without a second animation', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    final dock = IosDockController();
    addTearDown(dock.dispose);
    await tester.pumpWidget(_dockedApp(navigator, dock));
    await tester.pumpAndSettle();
    navigator.currentState!.push(
      HorizontalCoverPageRoute<void>(
        settings: const RouteSettings(name: '/novel/info'),
        builder:
            (_) => const Scaffold(
              body: SizedBox.expand(key: ValueKey('detail-page')),
            ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppleGlassBottomBar), findsNothing);
    expect(
      find.byType(AppleGlassBottomBar, skipOffstage: false),
      findsOneWidget,
    );
  });

  iosTest('dock skips intervening pages and respects an open modal', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    final dock = IosDockController();
    addTearDown(dock.dispose);
    await tester.pumpWidget(_dockedApp(navigator, dock));
    await tester.pumpAndSettle();
    final barElement = tester.element(find.byType(AppleGlassBottomBar));
    final book = HorizontalCoverPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('书籍详情')),
    );
    navigator.currentState!.push(book);
    await tester.pumpAndSettle();
    final source = HorizontalCoverPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('书源')),
    );
    navigator.currentState!.push(source);
    await tester.pumpAndSettle();
    final history = find.text('历史');
    final context = tester.element(find.text('书源'));
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(title: Text('确认')),
      barrierDismissible: false,
    );
    await tester.pumpAndSettle();
    await tester.tap(history, warnIfMissed: false);
    expect(find.text('确认'), findsOneWidget);
    expect(dock.selection.value, 0);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.tap(history);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(source.animation!.value, inExclusiveRange(0, 1));
    expect(book.isActive, false);
    expect(find.text('书籍详情', skipOffstage: false), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(AppleGlassBottomBar)), same(barElement));
    expect(find.text('首页 2'), findsOneWidget);
  });

  iosTest('reader fades and reveals the same dock', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    final dock = IosDockController(fullscreenRoutes: const {'/reader'});
    addTearDown(dock.dispose);
    await tester.pumpWidget(_dockedApp(navigator, dock));
    await tester.pumpAndSettle();
    final bar = find.byType(AppleGlassBottomBar);
    final retainedBar = find.byType(AppleGlassBottomBar, skipOffstage: false);
    final barElement = tester.element(bar);
    final dockClip = find.ancestor(of: bar, matching: find.byType(ClipPath));
    final restingDock = tester.getRect(bar);
    Path dockOutline() => tester
        .widget<ClipPath>(dockClip)
        .clipper!
        .getClip(tester.getSize(dockClip));
    final home = find.byKey(const ValueKey('home-fixture'));
    final homeHeight = tester.getSize(home).height;
    final homeBottomInset =
        MediaQuery.paddingOf(tester.element(find.text('首页 0'))).bottom;
    expect(homeBottomInset, greaterThan(0));
    final reader = HorizontalCoverPageRoute<void>(
      settings: const RouteSettings(name: '/reader'),
      builder:
          (_) => const Scaffold(body: SizedBox.expand(key: ValueKey('正文'))),
    );
    navigator.currentState!.push(reader);
    final paper = find.byKey(const ValueKey('正文'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.element(bar), same(barElement));
    expect(tester.getRect(bar).left, lessThan(restingDock.left));
    final paperClip = find.ancestor(
      of: paper,
      matching: find.byType(ClipRRect),
    );
    final movingPage = tester.widget<ClipRRect>(paperClip);
    expect(movingPage.clipBehavior, Clip.none);
    final outline = movingPage.borderRadius
        .resolve(TextDirection.ltr)
        .toRRect(Offset.zero & tester.getSize(paperClip));
    expect(outline.contains(const Offset(12, 12)), isFalse);
    expect(outline.contains(const Offset(12, 832)), isFalse);
    expect(outline.contains(const Offset(26, 26)), isTrue);
    expect(outline.contains(const Offset(2, 422)), isTrue);
    // A normal fade-through does not cut a moving hole out of the dock.
    expect(tester.widget<ClipPath>(dockClip).clipBehavior, Clip.none);

    await tester.pumpAndSettle();
    expect(bar, findsNothing);
    expect(tester.element(retainedBar), same(barElement));
    expect(find.text('书架').hitTestable(), findsNothing);
    expect(tester.widget<ClipRRect>(paperClip).clipBehavior, Clip.none);
    final coveredHome = find.byKey(
      const ValueKey('home-fixture'),
      skipOffstage: false,
    );
    expect(tester.getSize(coveredHome).height, homeHeight);
    expect(
      MediaQuery.paddingOf(
        tester.element(find.text('首页 0', skipOffstage: false)),
      ).bottom,
      homeBottomInset,
    );
    final rect = tester.getRect(paper);
    expect(
      MediaQuery.paddingOf(tester.element(paper)).bottom,
      tester.view.padding.bottom / tester.view.devicePixelRatio,
    );
    expect(
      rect.bottom,
      tester.view.physicalSize.height / tester.view.devicePixelRatio,
    );
    final swipe = await tester.startGesture(const Offset(2, 422));
    await swipe.moveBy(const Offset(100, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.element(bar), same(barElement));
    await tester.pump(const Duration(seconds: 1));
    await swipe.up();
    await tester.pumpAndSettle();
    expect(paper, findsOneWidget);
    expect(bar, findsNothing);
    expect(tester.element(retainedBar), same(barElement));

    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(tester.element(bar), same(barElement));
    expect(dockOutline().getBounds().width, inExclusiveRange(0, 390));
    expect(tester.getRect(paper).height, rect.height);
    expect(tester.widget<ClipRRect>(paperClip).clipBehavior, Clip.none);
    await tester.pumpAndSettle();
    expect(tester.element(bar), same(barElement));
    expect(tester.getRect(bar), restingDock);
  });

  iosTest(
    'native folder form holds the dock until native dismissal and returns a trimmed name',
    (tester) async {
      AppleReaderPanel.debugAvailableOverride = true;
      addTearDown(() => AppleReaderPanel.debugAvailableOverride = null);
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AppleReaderPanel.channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(AppleReaderPanel.channel, null),
      );

      final dock = IosDockController();
      addTearDown(dock.dispose);
      late BuildContext shelfContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          navigatorObservers: [dock],
          builder:
              (context, child) =>
                  IosAppDockHost(controller: dock, child: child!),
          initialRoute: IosDockController.homeRouteName,
          onGenerateRoute:
              (settings) => MaterialPageRoute<void>(
                settings: settings,
                builder: (context) {
                  shelfContext = context;
                  return const Scaffold(body: Text('书架'));
                },
              ),
        ),
      );
      await tester.pumpAndSettle();

      final pending = showBookshelfFolderName(shelfContext, initialName: '原名');
      await tester.pumpAndSettle();
      final args = calls.single.arguments as Map;
      expect(calls.single.method, 'present');
      expect(
        args['configuration'],
        containsPair('kind', 'bookshelfFolderName'),
      );
      expect(args['configuration'], containsPair('initialName', '原名'));
      expect(args['configuration'], containsPair('dark', true));
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      expect(find.byType(TextField), findsNothing);

      await messenger.handlePlatformMessage(
        AppleReaderPanel.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('dismissed', {
            'session': args['session'],
            'selection': {'name': '  新文件夹  '},
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(await pending, '新文件夹');
      expect(find.byType(AppleGlassBottomBar), findsOneWidget);
    },
  );

  iosTest(
    'bookshelf folder sheet restores the dock with one composited reveal',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.reset);
      final navigator = GlobalKey<NavigatorState>();
      final dock = IosDockController();
      addTearDown(dock.dispose);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [dock],
          theme: iosGlassTheme(Brightness.light),
          initialRoute: IosDockController.homeRouteName,
          onGenerateRoute:
              (settings) => HorizontalCoverPageRoute<void>(
                settings: settings,
                builder:
                    (_) => Scaffold(
                      body: Builder(
                        builder:
                            (context) => TextButton(
                              onPressed: () => showBookshelfFolderName(context),
                              child: const Text('新建文件夹'),
                            ),
                      ),
                    ),
              ),
          builder:
              (context, child) =>
                  IosAppDockHost(controller: dock, child: child!),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsOneWidget);

      // The keyboard is already up while the folder sheet closes. Keep the
      // dock hidden until both the route and keyboard are gone.
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.tap(find.text('新建文件夹'));
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);

      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      expect(find.byType(AppleGlassBottomBar), findsOneWidget);
      final reveal = find.byKey(const ValueKey('ios-dock-reveal'));
      final size = tester.getSize(reveal);
      var clipper = tester.widget<ClipRect>(reveal).clipper;
      expect(clipper, isNotNull);
      expect(clipper!.getClip(size).height, 0);

      await tester.pump(const Duration(milliseconds: 90));
      clipper = tester.widget<ClipRect>(reveal).clipper;
      expect(clipper, isNotNull);
      expect(clipper!.getClip(size).height, inExclusiveRange(0, size.height));

      await tester.pumpAndSettle();
      expect(tester.widget<ClipRect>(reveal).clipper, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  iosTest('reader controls reverse smoothly over the same paper', (
    tester,
  ) async {
    var visible = false;
    late StateSetter update;
    const topKey = ValueKey('menu-top');
    const bottomKey = ValueKey('menu-bottom');
    final paper = find.byKey(const ValueKey('paper'));
    final toolbar = find.byKey(topKey);
    final scrubber = find.byKey(bottomKey);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Stack(
                children: [
                  const Positioned.fill(
                    child: SizedBox(key: ValueKey('paper')),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: ReaderMenuMotion(
                      visible: visible,
                      child: const SizedBox(key: topKey, height: 56),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: ReaderMenuMotion(
                      visible: visible,
                      fromBottom: true,
                      child: const SizedBox(key: bottomKey, height: 56),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    final paperRect = tester.getRect(paper);
    expect(toolbar, findsNothing);
    update(() => visible = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getTopLeft(toolbar).dy, inExclusiveRange(-56, 0));
    final restingBottom = paperRect.bottom - 56;
    expect(
      tester.getTopLeft(scrubber).dy,
      // The current spring starts below the viewport. Check the two visual
      // endpoints rather than the old short-translation timing assumption.
      inExclusiveRange(restingBottom, paperRect.bottom),
    );
    await tester.pumpAndSettle();
    final toolbarElement = tester.element(toolbar);
    update(() => visible = false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final departing = tester.getTopLeft(toolbar).dy;
    expect(departing, inExclusiveRange(-56, 0));
    update(() => visible = true);
    await tester.pump();
    expect(tester.getTopLeft(toolbar).dy, closeTo(departing, .001));
    await tester.pumpAndSettle();
    expect(tester.element(toolbar), same(toolbarElement));
    expect(tester.getTopLeft(toolbar).dy, 0);
    expect(tester.getTopLeft(scrubber).dy, restingBottom);
    expect(tester.getRect(paper), paperRect);
  });

  iosTest('first-frame work waits for arrival and cancels on early exit', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: iosGlassTheme(Brightness.light),
        home: const Scaffold(),
      ),
    );
    final outcomes = <bool>[];
    void open() => navigator.currentState!.push(
      HorizontalCoverPageRoute<void>(
        builder: (context) {
          final pending = IosPageArrival.pendingOf(context);
          expect(pending, isNotNull);
          pending!.then(outcomes.add);
          return const Scaffold(body: Text('下一页'));
        },
      ),
    );

    open();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(outcomes, isEmpty);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(outcomes, [false]);

    open();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(outcomes, [false]);
    await tester.pumpAndSettle();
    expect(outcomes, [false, true]);
  });
  iosTest('native chrome waits for both directions of a page slide', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    final rest = <String, bool>{};
    Widget page(String name) => Builder(
      builder: (context) {
        rest[name] = IosPageArrival.chromeAtRestOf(context);
        return Scaffold(body: Text(name));
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: iosGlassTheme(Brightness.light),
        home: page('我的'),
      ),
    );
    expect(rest['我的'], true);
    navigator.currentState!.push(
      HorizontalCoverPageRoute<void>(builder: (_) => page('书源与账号')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(rest, {'我的': false, '书源与账号': false});
    await tester.pumpAndSettle();
    expect(rest['书源与账号'], true);

    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(rest, {'我的': false, '书源与账号': false});
    await tester.pumpAndSettle();
    expect(rest['我的'], true);
    expect(find.text('书源与账号'), findsNothing);
  });

  iosTest(
    'settings snapshot follows the departing page and releases on return',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      final dock = IosDockController();
      addTearDown(dock.dispose);
      await tester.pumpWidget(_dockedApp(navigator, dock));
      void open(String title) => navigator.currentState!.push(
        HorizontalCoverPageRoute<void>(
          cachePageDuringTransition: true,
          builder: (_) => Scaffold(body: Text(title)),
        ),
      );
      SnapshotWidget snapshot(String title) => tester.widget<SnapshotWidget>(
        find.ancestor(
          of: find.text(title),
          matching: find.byType(SnapshotWidget),
        ),
      );

      open('外观');
      await tester.pumpAndSettle();
      final appearance = snapshot('外观');
      expect(appearance.mode, SnapshotMode.permissive);
      expect(appearance.controller.allowSnapshotting, isFalse);

      open('字体');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(appearance.controller.allowSnapshotting, isTrue);
      expect(snapshot('字体').controller.allowSnapshotting, isFalse);
      await tester.pumpAndSettle();

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(appearance.controller.allowSnapshotting, isFalse);
      expect(snapshot('字体').controller.allowSnapshotting, isTrue);
      await tester.pumpAndSettle();
      expect(snapshot('外观').controller, same(appearance.controller));
      expect(find.text('字体'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  iosTest(
    'iOS route follows an edge drag and supports cancelling before returning',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      late HorizontalCoverPageRoute<void> route;
      var chromeAtRest = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: TextButton(
                    onPressed: () {
                      route = HorizontalCoverPageRoute<void>(
                        builder:
                            (context) => Builder(
                              builder: (context) {
                                chromeAtRest = IosPageArrival.chromeAtRestOf(
                                  context,
                                );
                                return const Scaffold(body: Text('详情'));
                              },
                            ),
                      );
                      Navigator.push(context, route);
                    },
                    child: const Text('打开'),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(chromeAtRest, true);
      final gesture = await tester.startGesture(const Offset(2, 400));
      await gesture.moveBy(const Offset(100, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(route.animation!.value, inExclusiveRange(0, 1));
      expect(chromeAtRest, false);
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('详情'), findsOneWidget);
      expect(route.animation!.value, 1);
      expect(chromeAtRest, true);
      await tester.flingFrom(const Offset(2, 400), const Offset(370, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('详情'), findsNothing);
      expect(find.text('打开'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  iosTest('reduced motion skips route animation and keeps the edge gesture', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: iosGlassTheme(Brightness.dark),
        home: const Scaffold(body: Text('主页')),
      ),
    );
    final page = HorizontalCoverPageRoute<void>(
      cachePageDuringTransition: true,
      builder: (_) => const Scaffold(body: Text('设置')),
    );
    navigator.currentState!.push(page);
    await tester.pump();
    expect(page.animation!.value, 1);
    expect(find.byType(SnapshotWidget), findsNothing);
    await tester.flingFrom(const Offset(2, 200), const Offset(610, 0), 2400);
    await tester.pumpAndSettle();
    expect(find.text('主页'), findsOneWidget);
    expect(find.text('设置'), findsNothing);
  });

  iosTest('launch artwork stays centred and follows the system appearance', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpWidget(
        MaterialApp(
          // The in-app setting is intentionally independent of the OS here.
          theme: iosGlassTheme(Brightness.light),
          home: const AppLaunchScreen(),
        ),
      );
      final artwork = find.byType(ClipRRect);
      expect(
        tester.widget<ClipRRect>(artwork).borderRadius,
        BorderRadius.circular(24),
      );
      expect(
        tester.getRect(artwork),
        Rect.fromCenter(
          center: const Offset(195, 422),
          width: 104,
          height: 104,
        ),
      );
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        IosSystemColors.color('background', brightness),
      );
    }
  });
  for (final width in [320.0, 1024.0]) {
    iosTest('iOS 我的 exposes book sources at full width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final auth = AuthCubit();
      final updates = UpdateCubit();
      addTearDown(auth.close);
      addTearDown(updates.close);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: auth),
            BlocProvider<UpdateCubit>.value(value: updates),
          ],
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: const Scaffold(body: MorePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('more-entry-source')), findsOneWidget);
      final card = tester.getRect(
        find.byKey(const ValueKey('more-navigation-card')),
      );
      final padding = width < 600 ? 16.0 : 32.0;
      expect(card.left, padding);
      expect(card.width, width - 2 * padding);
      expect(find.text('我的'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('我的')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('ios-more-scroll')),
          matching: find.text('我的'),
        ),
        findsNothing,
      );
      expect(iosHomeTitleStyle.fontSize, 17);
      expect(iosHomeTitleStyle.fontWeight, FontWeight.w600);
      expect(find.text('阅读'), findsOneWidget);
      expect(find.text('外观'), findsOneWidget);
      expect(find.text('你的阅读空间'), findsNothing);
      expect(find.byType(AppleGlassCard), findsNothing);
      final group = find.descendant(
        of: find.byKey(const ValueKey('more-navigation-card')),
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.shape == iosGroupedCardShape,
        ),
      );
      expect(group, findsOneWidget);
      expect(tester.widget<Material>(group).clipBehavior, Clip.antiAlias);
      await tester.ensureVisible(find.text('应用相关'));
      await tester.pumpAndSettle();
      expect(find.text('应用相关').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  iosTest(
    'iosSlidingPageRadius rounds only the leading edge to prevent top-right dark gaps',
    (tester) async {
      final phoneLtr = iosSlidingPageRadius(const Size(402, 874));
      expect(phoneLtr.topLeft, const Radius.circular(64));
      expect(phoneLtr.bottomLeft, const Radius.circular(64));
      expect(phoneLtr.topRight, Radius.zero);
      expect(phoneLtr.bottomRight, Radius.zero);

      final tabletLtr = iosSlidingPageRadius(const Size(834, 1194));
      expect(tabletLtr.topLeft, const Radius.circular(32));
      expect(tabletLtr.topRight, Radius.zero);
    },
  );

  iosTest(
    'four iOS main tabs share the 17pt title style across light/dark and text scale',
    (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: iosGlassTheme(brightness),
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(1.3)),
                  child: child!,
                ),
            home: Scaffold(
              body: AppleGlassToolbar(
                source: '文库8',
                onSource: () {},
                onSearch: () {},
                onTheme: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        final discover = tester.widget<Text>(find.text('发现'));
        expect(discover.style?.fontSize, 17);
        expect(discover.style?.fontWeight, FontWeight.w600);
        expect(discover.style?.fontWeight, iosHomeTitleStyle.fontWeight);
      }
    },
  );

  test('chrome warmup waits for layout and every attached glass view', () {
    final empty = IosPageChromeWarmup();
    expect(empty.waiting, isTrue);
    expect(empty.empty, isFalse);
    empty.pageLaidOut();
    expect(empty.waiting, isFalse);
    expect(empty.empty, isTrue);

    final gate = IosPageChromeWarmup();
    gate.register();
    gate.pageLaidOut();
    expect(gate.pending, 1);
    expect(gate.waiting, isTrue);
    expect(gate.empty, isFalse);
    gate.attached();
    expect(gate.pending, 0);
    expect(gate.waiting, isFalse);
    expect(gate.empty, isFalse);
    gate.release();
    expect(gate.waiting, isFalse);
    expect(gate.empty, isFalse);
  });

  iosTest('pushed page holds its slide until UIKit glass is attached', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    final gate = IosPageChromeWarmup();
    late IosPageChromeWarmup? seenByPage;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: iosGlassTheme(Brightness.light),
        home: const Scaffold(body: Text('阅读统计')),
      ),
    );
    gate.register();
    final route = HorizontalCoverPageRoute<void>(
      chromeWarmup: gate,
      builder: (context) {
        seenByPage = IosPageArrival.chromeWarmupOf(context);
        return const Scaffold(body: Text('阅读趋势'));
      },
    );
    navigator.currentState!.push(route);
    await tester.pump();
    expect(seenByPage, same(gate));
    expect(gate.pageBuilt, isTrue);
    await tester.pump(const Duration(milliseconds: 40));
    expect(route.animation!.value, 0);
    expect(tester.getTopLeft(find.text('阅读趋势')).dx, greaterThan(0));

    gate.attached();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(route.animation!.value, greaterThan(0));
    await tester.pumpAndSettle();
    expect(route.animation!.value, 1);
  });

  iosTest('stuck UIKit glass releases the entrance after the hold budget', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    final gate = IosPageChromeWarmup(
      maximumHold: const Duration(milliseconds: 50),
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: iosGlassTheme(Brightness.light),
        home: const Scaffold(body: Text('我的')),
      ),
    );
    gate.register();
    final route = HorizontalCoverPageRoute<void>(
      chromeWarmup: gate,
      builder: (_) => const Scaffold(body: Text('书源')),
    );
    navigator.currentState!.push(route);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(gate.pending, 0);
    expect(gate.waiting, isFalse);
    await tester.pump(const Duration(milliseconds: 60));
    expect(route.animation!.value, greaterThan(0));
    await tester.pumpAndSettle();
    expect(route.animation!.value, 1);
  });

  iosTest('page without UIKit glass keeps its ordinary first-frame timing', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: iosGlassTheme(Brightness.light),
        home: const Scaffold(body: Text('我的')),
      ),
    );
    final route = HorizontalCoverPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('字体')),
    );
    navigator.currentState!.push(route);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(route.animation!.value, closeTo(.1, .001));
    await tester.pumpAndSettle();
    expect(route.animation!.value, 1);
  });

  iosTest('glass chrome joins the route warmup and releases on UIKit reply', (
    tester,
  ) async {
    final previous = appleGlassPlatformViews;
    appleGlassPlatformViews = true;
    addTearDown(() => appleGlassPlatformViews = previous);
    final messenger = tester.binding.defaultBinaryMessenger;
    final created = <int>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final args = call.arguments as Map<Object?, Object?>;
        created.add(args['id'] as int);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );

    final navigator = GlobalKey<NavigatorState>();
    final gate = IosPageChromeWarmup();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: iosGlassTheme(Brightness.light),
        home: const Scaffold(body: Text('阅读统计')),
      ),
    );
    final route = HorizontalCoverPageRoute<void>(
      chromeWarmup: gate,
      builder:
          (_) => Scaffold(
            appBar: AppBar(leading: IosReaderBackButton(onPressed: () {})),
            body: Center(
              child: AppleGlassChoiceBar(
                labels: const ['日', '周', '月'],
                index: 0,
                onSelect: (_) {},
              ),
            ),
          ),
    );
    navigator.currentState!.push(route);
    await tester.pump();
    // The first frame is offstage for Hero measurement, but the warm-up
    // still registers the page's glass so the entrance can wait for it.
    expect(gate.sawChrome, isTrue);
    await tester.pump();
    // The route is on stage now: both glass views attach and, with the mock
    // platform view channel, report their ids before the next animation tick.
    expect(created.length, 2);
    expect(gate.pending, 0);
    expect(find.byType(UiKitView), findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 40));
    expect(route.animation!.value, greaterThan(0));
    await tester.pumpAndSettle();
    expect(route.animation!.value, 1);
  });

  iosTest(
    'slow UIKit reply and non-warmed routes keep static preview visible until attached',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      addTearDown(() => appleGlassPlatformViews = previous);
      final messenger = tester.binding.defaultBinaryMessenger;
      final pendingCreates = <Completer<void>>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) {
        if (call.method == 'create') {
          final completer = Completer<void>();
          pendingCreates.add(completer);
          return completer.future;
        }
        return Future<Object?>.value(null);
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        ),
      );

      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: iosGlassTheme(Brightness.light),
          home: const Scaffold(body: Text('我的')),
        ),
      );

      // 1. Warmed-up route whose UIKit reply exceeds maximumHold:
      // once the slide starts, the back button keeps its static preview
      // instead of disappearing while moving, then hands off when ready.
      final gate = IosPageChromeWarmup(
        maximumHold: const Duration(milliseconds: 50),
      );
      final warmedRoute = HorizontalCoverPageRoute<void>(
        chromeWarmup: gate,
        builder:
            (_) => Scaffold(
              appBar: AppBar(leading: IosReaderBackButton(onPressed: () {})),
              body: const SizedBox.shrink(),
            ),
      );
      navigator.currentState!.push(warmedRoute);
      await tester.pump();
      await tester.pump();
      expect(pendingCreates.length, 1);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 40));
      expect(warmedRoute.animation!.value, inExclusiveRange(0, 1));
      final backVisibility = find.descendant(
        of: find.byType(IosReaderBackButton),
        matching: find.byType(Visibility),
      );
      expect(tester.widget<Visibility>(backVisibility).visible, isTrue);
      expect(_paintedPlatformViewLayers(tester), 0);

      // When the delayed UIKit reply arrives mid-slide, keep the static preview
      // latched until the entrance settles at rest instead of painting both.
      pendingCreates.removeAt(0).complete();
      await tester.pump();
      expect(warmedRoute.animation!.value, inExclusiveRange(0, 1));
      expect(tester.widget<Visibility>(backVisibility).visible, isTrue);
      expect(_paintedPlatformViewLayers(tester), 0);
      await tester.pumpAndSettle();
      expect(tester.widget<Visibility>(backVisibility).visible, isFalse);
      expect(_paintedPlatformViewLayers(tester), 1);

      // 2. Non-warmed route: preview remains visible mid-slide until ready,
      // and the native layer never paints underneath the preview.
      final plainRoute = MaterialPageRoute<void>(
        builder:
            (_) => Scaffold(
              body: Center(
                child: AppleGlassChoiceBar(
                  labels: const ['日', '周', '月'],
                  index: 0,
                  onSelect: (_) {},
                ),
              ),
            ),
      );
      navigator.currentState!.push(plainRoute);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(plainRoute.animation!.value, inExclusiveRange(0, 1));
      expect(find.byKey(const ValueKey('glass-preview')), findsOneWidget);
      // Only the underlying settled warmedRoute paints a native layer; plainRoute
      // does not paint its PlatformViewLayer underneath glass-preview.
      expect(_paintedPlatformViewLayers(tester), 1);

      pendingCreates.removeAt(0).complete();
      await tester.pump();
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      // The incoming view is mounted, but its fade-in starts after 200 ms.
      expect(_paintedPlatformViewLayers(tester), 1);
      await tester.pump(const Duration(milliseconds: 210));
      expect(_paintedPlatformViewLayers(tester), 1);
      await tester.pumpAndSettle();
      expect(_paintedPlatformViewLayers(tester), 1);
      expect(tester.takeException(), isNull);
    },
  );

  iosTest(
    'detail glass stays live behind sheets and pages while input is blocked',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      addTearDown(() => appleGlassPlatformViews = previous);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (_) async => null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        ),
      );

      final navigator = GlobalKey<NavigatorState>();
      final dock = IosDockController();
      addTearDown(dock.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [dock],
          theme: iosGlassTheme(Brightness.light),
          builder:
              (context, child) =>
                  IosAppDockHost(controller: dock, child: child!),
          home: Scaffold(
            appBar: AppBar(
              title: const Text('小说详情'),
              actions: [
                AppleGlassActions(
                  keepGlassInSheets: true,
                  actions: [
                    AppleGlassAction(
                      id: 'tags',
                      label: '书籍标签',
                      symbol: 'tag',
                      fallbackIcon: Icons.sell_outlined,
                      onPressed: () {},
                    ),
                    AppleGlassAction(
                      id: 'comments',
                      label: '书评',
                      symbol: 'bubble.left',
                      fallbackIcon: Icons.chat_bubble_outline_rounded,
                      onPressed: () {},
                    ),
                  ],
                ),
              ],
            ),
            body: const Text('详情正文'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final nativeFinder = find.byType(UiKitView);
      final liveView = tester.widget<UiKitView>(nativeFinder);
      void expectLiveGlass({required bool blocked}) {
        expect(tester.widget<UiKitView>(nativeFinder), same(liveView));
        expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
        final pointerGate = tester.widget<IgnorePointer>(
          find
              .ancestor(of: nativeFinder, matching: find.byType(IgnorePointer))
              .first,
        );
        expect(pointerGate.ignoring, blocked);
      }

      expectLiveGlass(blocked: false);
      final sheetContext = tester.element(find.text('详情正文'));
      showModalBottomSheet<void>(
        context: sheetContext,
        builder: (_) => const SizedBox(height: 200, child: Text('书籍标签面板')),
      );
      await tester.pump();
      expectLiveGlass(blocked: true);

      await tester.pumpAndSettle();
      expectLiveGlass(blocked: true);

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expectLiveGlass(blocked: true);

      await tester.pumpAndSettle();
      expectLiveGlass(blocked: false);

      showDialog<void>(
        context: sheetContext,
        builder: (_) => const AlertDialog(title: Text('确认')),
      );
      await tester.pumpAndSettle();
      expectLiveGlass(blocked: true);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expectLiveGlass(blocked: false);

      // Push an unnamed upper PageRoute. The same native view follows the page
      // during the slide, then stops painting only once the route is opaque.
      navigator.currentState!.push(
        HorizontalCoverPageRoute<void>(
          builder:
              (_) => Scaffold(
                appBar: AppBar(title: const Text('评论')),
                body: const Center(child: Text('评论列表')),
              ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('评论'), findsOneWidget);
      expectLiveGlass(blocked: true);

      await tester.pumpAndSettle();
      expect(nativeFinder, findsNothing);
      expect(find.byType(UiKitView, skipOffstage: false), findsOneWidget);

      // Pop back to 小说详情: the live instance is already following the
      // shared page scene from the first visible pop frame.
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expectLiveGlass(blocked: true);
      await tester.pumpAndSettle();
      expectLiveGlass(blocked: false);
      expect(tester.takeException(), isNull);
    },
  );

  iosTest('reader header keeps the same glass behind the native panel', (
    tester,
  ) async {
    final previous = appleGlassPlatformViews;
    appleGlassPlatformViews = true;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) async => null,
    );
    final panelCalls = <MethodCall>[];
    messenger.setMockMethodCallHandler(AppleReaderPanel.channel, (call) async {
      panelCalls.add(call);
      return null;
    });
    addTearDown(() {
      appleGlassPlatformViews = previous;
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      messenger.setMockMethodCallHandler(AppleReaderPanel.channel, null);
    });

    final dock = IosDockController();
    addTearDown(dock.dispose);
    late BuildContext readerContext;
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [dock],
        theme: iosGlassTheme(Brightness.dark),
        builder:
            (context, child) => IosAppDockHost(controller: dock, child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              readerContext = context;
              return ReaderToolbar(
                title: '第一章',
                onBack: () {},
                onCatalog: () {},
                onSettings: () {},
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final nativeFinder = find.byType(UiKitView);
    final liveViews = tester.widgetList<UiKitView>(nativeFinder).toList();
    expect(liveViews, hasLength(3));
    expect(
      liveViews.map(
        (view) => (view.creationParams as Map)['keepGlassInSheets'],
      ),
      everyElement(isTrue),
    );

    final panel = AppleReaderPanel.show(
      readerContext,
      configuration: () => {'title': '目录'},
    );
    await tester.pumpAndSettle();
    expect(panelCalls.single.method, 'present');
    expect(
      tester.widgetList<UiKitView>(nativeFinder),
      orderedEquals(liveViews),
    );
    expect(find.byKey(const ValueKey('glass-preview')), findsNothing);

    final session = (panelCalls.single.arguments as Map)['session'];
    await messenger.handlePlatformMessage(
      AppleReaderPanel.channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('dismissed', {'session': session}),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(await panel, isNull);
    expect(
      tester.widgetList<UiKitView>(nativeFinder),
      orderedEquals(liveViews),
    );
    expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
  });

  iosTest(
    'detail and reader controls keep compact glyphs in glass and covered states',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      addTearDown(() => appleGlassPlatformViews = previous);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      final messenger = tester.binding.defaultBinaryMessenger;
      final createdParams = <Map<String, Object?>>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final raw = Map<Object?, Object?>.from(call.arguments as Map);
          final encoded = raw['params'];
          final byteData = switch (encoded) {
            final ByteData d => d,
            final Uint8List u => ByteData.sublistView(u),
            _ => null,
          };
          final params =
              byteData != null
                  ? Map<Object?, Object?>.from(
                    const StandardMessageCodec().decodeMessage(byteData) as Map,
                  )
                  : const <Object?, Object?>{};
          createdParams.add({
            for (final entry in params.entries) '${entry.key}': entry.value,
          });
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        ),
      );

      final navigator = GlobalKey<NavigatorState>();
      final dock = IosDockController(fullscreenRoutes: const {'/reader'});
      addTearDown(dock.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [dock],
          theme: iosGlassTheme(Brightness.dark),
          builder:
              (context, child) =>
                  IosAppDockHost(controller: dock, child: child!),
          home: const Scaffold(body: Text('发现')),
        ),
      );

      // 1. Push Novel Details top bar (back + tags / comments / download):
      late HorizontalCoverPageRoute<void> detailRoute;
      detailRoute = HorizontalCoverPageRoute<void>(
        builder:
            (context) => Scaffold(
              appBar: AppBar(
                leadingWidth: 60,
                leading: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 16),
                  child: Center(
                    child: IosReaderBackButton(
                      onPressed: () => Navigator.maybePop(context),
                      keepGlassInSheets: true,
                    ),
                  ),
                ),
                title: const Text('小说详情'),
                actions: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 16),
                    child: Center(
                      child: AppleGlassActions(
                        keepGlassInSheets: true,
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
                          AppleGlassAction(
                            id: 'download',
                            label: '离线下载',
                            symbol: 'arrow.down.to.line',
                            fallbackIcon: CupertinoIcons.arrow_down_to_line,
                            onPressed: () {},
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              body: const Text('详情正文'),
            ),
      );
      navigator.currentState!.push(detailRoute);
      await tester.pumpAndSettle();

      final buttonParams = createdParams.firstWhere(
        (p) => p['kind'] == 'button' && p['label'] == '返回',
      );
      expect(
        buttonParams['iconCodePoint'],
        CupertinoIcons.chevron_back.codePoint,
      );
      expect(
        buttonParams['iconFontFamily'],
        'packages/cupertino_icons/CupertinoIcons',
      );
      expect(buttonParams['iconSize'], 22.0);

      final detailActionsPayload = createdParams.firstWhere(
        (p) => p['kind'] == 'actions',
      );
      expect(detailActionsPayload['buttonSize'], 44.0);
      final detailActionParams =
          (detailActionsPayload['actions'] as List)
              .map((item) => Map<Object?, Object?>.from(item as Map))
              .toList();
      expect(detailActionParams.map((a) => a['iconCodePoint']).toList(), [
        CupertinoIcons.tag.codePoint,
        CupertinoIcons.chat_bubble.codePoint,
        CupertinoIcons.arrow_down_to_line.codePoint,
      ]);
      expect(detailActionParams.every((a) => a['iconSize'] == 22.0), isTrue);
      expect(
        detailActionParams.every(
          (a) =>
              a['iconFontFamily'] == 'packages/cupertino_icons/CupertinoIcons',
        ),
        isTrue,
      );

      final restingBackRect = tester.getRect(find.byType(IosReaderBackButton));
      final restingActionsRect = tester.getRect(find.byType(AppleGlassActions));
      expect(restingBackRect.size, const Size(44, 44));
      expect(restingActionsRect.size, const Size(132, 44));
      expect(
        tester.getSize(
          find.descendant(
            of: find.byType(AppleGlassActions),
            matching: find.byType(UiKitView),
          ),
        ),
        const Size(132, 44),
      );

      // A dialog keeps the same live glyphs and dims them through its barrier.
      final nativeFinder = find.byType(UiKitView);
      expect(nativeFinder, findsNWidgets(2));
      showDialog<void>(
        context: tester.element(find.text('详情正文')),
        builder: (_) => const AlertDialog(title: Text('操作确认')),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(IosReaderBackButton)), restingBackRect);
      expect(
        tester.getRect(find.byType(AppleGlassActions)),
        restingActionsRect,
      );
      expect(nativeFinder, findsNWidgets(2));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      final dialogGate = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: nativeFinder.first,
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      expect(dialogGate.ignoring, isTrue);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();

      // Edge-swipe back & cancel keeps back button and capsule size stable.
      final gesture = await tester.startGesture(const Offset(2, 420));
      await gesture.moveBy(const Offset(90, 0));
      await tester.pump(const Duration(milliseconds: 120));
      expect(detailRoute.animation!.value, inExclusiveRange(0, 1));
      expect(
        tester.getSize(find.byType(IosReaderBackButton)),
        const Size(44, 44),
      );
      expect(
        tester.getSize(find.byType(AppleGlassActions)),
        const Size(132, 44),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(detailRoute.animation!.value, 1);

      // 2. Push Reader top bar (back + catalog / auto-scroll / settings / speech):
      createdParams.clear();
      navigator.currentState!.push(
        HorizontalCoverPageRoute<ReaderListeningRequest>(
          settings: const RouteSettings(name: '/reader'),
          builder:
              (context) => Scaffold(
                backgroundColor: const Color(0xFF2B281F),
                body: ReaderSpeechScope(
                  chapter: const ReaderListeningChapter(
                    cid: 'c1',
                    aid: 'bili:1',
                    title: '第1话 008号房间',
                    text: '我翻到那一页，确信这里绝对应该有一个深绿色的陶制杯子。',
                  ),
                  request: (_) => throw UnimplementedError(),
                  child: ReaderToolbar(
                    title: '第1话 008号房间',
                    onBack: () => Navigator.maybePop(context),
                    onCatalog: () {},
                    onAutoScroll: () {},
                    onSettings: () {},
                  ),
                ),
              ),
        ),
      );
      await tester.pumpAndSettle();

      final readerBackParams = createdParams.firstWhere(
        (p) => p['kind'] == 'button' && p['label'] == '返回',
      );
      expect(
        readerBackParams['iconCodePoint'],
        CupertinoIcons.chevron_back.codePoint,
      );
      expect(readerBackParams['iconSize'], 22.0);

      final readerActionsPayload = createdParams.firstWhere(
        (p) => p['kind'] == 'actions',
      );
      expect(readerActionsPayload['buttonSize'], 44.0);
      final readerActionParams =
          (readerActionsPayload['actions'] as List)
              .map((item) => Map<Object?, Object?>.from(item as Map))
              .toList();
      expect(readerActionParams.map((a) => a['iconCodePoint']).toList(), [
        CupertinoIcons.list_bullet.codePoint,
        CupertinoIcons.play_fill.codePoint,
        CupertinoIcons.gear.codePoint,
        CupertinoIcons.headphones.codePoint,
      ]);
      expect(readerActionParams.every((a) => a['iconSize'] == 22.0), isTrue);

      showDialog<void>(
        context: tester.element(find.text('第1话 008号房间')),
        builder: (_) => const AlertDialog(title: Text('阅读确认')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(UiKitView), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    },
  );

  iosTest(
    'discovery toolbar and segments stay live through source push, pop and swipe cancel',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      addTearDown(() => appleGlassPlatformViews = previous);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (_) async => null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        ),
      );
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                AppleGlassToolbar(
                  source: '哔哩轻小说',
                  onSource: () {},
                  onSearch: () {},
                  onTheme: () {},
                ),
                AppleGlassSegments(index: 0, lastLabel: '全部', onSelect: (_) {}),
                const Expanded(child: SizedBox()),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final native = find.byType(UiKitView);
      expect(native, findsNWidgets(2));
      final live = tester.widgetList<UiKitView>(native).toList();
      void expectLive({required bool blocked}) {
        expect(tester.widgetList<UiKitView>(native), orderedEquals(live));
        expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
        for (var i = 0; i < 2; i++) {
          final gate = tester.widget<IgnorePointer>(
            find
                .ancestor(
                  of: native.at(i),
                  matching: find.byType(IgnorePointer),
                )
                .first,
          );
          expect(gate.ignoring, blocked, reason: 'index $i');
        }
      }

      expectLive(blocked: false);
      final source = HorizontalCoverPageRoute<void>(
        builder:
            (_) => Scaffold(
              appBar: AppBar(title: const Text('书源设置')),
              body: const Text('设置内容'),
            ),
      );
      navigator.currentState!.push(source);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('书源设置'), findsOneWidget);
      expectLive(blocked: true);
      await tester.pumpAndSettle();
      expect(native, findsNothing);
      expect(find.byType(UiKitView, skipOffstage: false), findsNWidgets(2));

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expectLive(blocked: true);
      await tester.pumpAndSettle();
      expectLive(blocked: false);

      final second = HorizontalCoverPageRoute<void>(
        builder:
            (_) => Scaffold(
              appBar: AppBar(title: const Text('书源设置')),
              body: const Text('设置内容'),
            ),
      );
      navigator.currentState!.push(second);
      await tester.pumpAndSettle();
      final swipe = await tester.startGesture(const Offset(2, 420));
      await swipe.moveBy(const Offset(90, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(second.animation!.value, inExclusiveRange(0, 1));
      expectLive(blocked: true);

      await swipe.up();
      await tester.pumpAndSettle();
      expect(second.animation!.value, 1);
      expect(native, findsNothing);
      expect(find.byType(UiKitView, skipOffstage: false), findsNWidgets(2));

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expectLive(blocked: false);
      expect(tester.takeException(), isNull);
    },
  );

  iosTest(
    'bookshelf actions stay live but inert under source dialog and folder sheet',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      addTearDown(() => appleGlassPlatformViews = previous);
      final messenger = tester.binding.defaultBinaryMessenger;
      final createdParams = <Map<String, Object?>>[];
      final attachGate = Completer<void>();
      addTearDown(() {
        if (!attachGate.isCompleted) attachGate.complete();
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final raw = Map<Object?, Object?>.from(call.arguments as Map);
          final encoded = raw['params'];
          final data = switch (encoded) {
            final ByteData d => d,
            final Uint8List u => ByteData.sublistView(u),
            _ => null,
          };
          final params =
              data != null
                  ? Map<Object?, Object?>.from(
                    const StandardMessageCodec().decodeMessage(data) as Map,
                  )
                  : const <Object?, Object?>{};
          createdParams.add({
            for (final entry in params.entries) '${entry.key}': entry.value,
          });
          await attachGate.future;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        ),
      );
      final dock = IosDockController();
      addTearDown(dock.dispose);
      late BuildContext pageContext;
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [dock],
          theme: iosGlassTheme(Brightness.light),
          builder:
              (context, child) =>
                  IosAppDockHost(controller: dock, child: child!),
          home: Scaffold(
            appBar: AppBar(
              title: const Text('书架'),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: AppleGlassActions(
                    actions: [
                      AppleGlassAction(
                        id: 'new-folder',
                        label: '新建文件夹',
                        symbol: 'folder.badge.plus',
                        fallbackIcon: CupertinoIcons.folder_badge_plus,
                        onPressed: () {},
                      ),
                      AppleGlassAction(
                        id: 'edit',
                        label: '编辑书架',
                        symbol: 'square.and.pencil',
                        fallbackIcon: CupertinoIcons.square_pencil,
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
              ],
            ),
            body: Builder(
              builder: (context) {
                pageContext = context;
                return const Text('书架正文');
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        tester.getSize(find.byKey(const ValueKey('glass-preview'))),
        const Size(88, 44),
      );
      expect(find.byType(IconButton), findsNothing);
      // The attachment preview is a complete control, not an empty glass base:
      // both 22pt glyphs are already visible before UIKit replies.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('glass-preview')),
          matching: find.byType(Icon),
        ),
        findsNWidgets(2),
      );
      attachGate.complete();
      await tester.pumpAndSettle();
      final native = find.byType(UiKitView);
      expect(native, findsOneWidget);
      expect(
        tester.getSize(find.byType(AppleGlassActions)),
        const Size(88, 44),
      );
      expect(tester.getSize(native), const Size(88, 44));
      expect(createdParams.single['buttonSize'], 44.0);
      final bookshelfActionParams =
          (createdParams.single['actions'] as List)
              .map((item) => Map<Object?, Object?>.from(item as Map))
              .toList();
      expect(bookshelfActionParams.every((a) => a['iconSize'] == 22.0), isTrue);
      final live = tester.widget<UiKitView>(native);
      void expectLive({required bool blocked}) {
        expect(tester.widget<UiKitView>(native), same(live));
        expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
        final gate = tester.widget<IgnorePointer>(
          find.ancestor(of: native, matching: find.byType(IgnorePointer)).first,
        );
        final semantics = tester.widget<ExcludeSemantics>(
          find
              .ancestor(of: native, matching: find.byType(ExcludeSemantics))
              .first,
        );
        expect(gate.ignoring, blocked);
        expect(semantics.excluding, blocked);
      }

      expectLive(blocked: false);
      unawaited(
        chooseSetting<int>(pageContext, '书架筛选', {0: '全部书源', 1: '文库8'}, 0),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('书架筛选'), findsOneWidget);
      expect(find.byType(ModalBarrier), findsWidgets);
      expectLive(blocked: true);
      await tester.pumpAndSettle();
      expectLive(blocked: true);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expectLive(blocked: false);

      unawaited(showBookshelfFolderName(pageContext));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('新建文件夹'), findsOneWidget);
      expectLive(blocked: true);
      await tester.pumpAndSettle();
      expectLive(blocked: true);

      Navigator.of(pageContext).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expectLive(blocked: true);
      await tester.pumpAndSettle();
      expectLive(blocked: false);
      expect(tester.takeException(), isNull);
    },
  );

  iosTest(
    'AppleGlassActions keeps 22pt icons padded in 44pt slots across fallback and tab switches',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = false;
      addTearDown(() => appleGlassPlatformViews = previous);

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            appBar: AppBar(
              title: const Text('详情'),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 16),
                  child: Center(
                    child: AppleGlassActions(
                      key: const ValueKey('test-shelf-capsule'),
                      actions: [
                        AppleGlassAction(
                          id: 'new-folder',
                          label: '新建文件夹',
                          symbol: 'folder.badge.plus',
                          fallbackIcon: CupertinoIcons.folder_badge_plus,
                          onPressed: () {},
                        ),
                        AppleGlassAction(
                          id: 'edit',
                          label: '编辑书架',
                          symbol: 'square.and.pencil',
                          fallbackIcon: CupertinoIcons.square_pencil,
                          onPressed: () {},
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            body: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppleGlassActions(
                  key: const ValueKey('test-single-capsule'),
                  actions: [
                    AppleGlassAction(
                      id: 'clear-history',
                      label: '清空历史',
                      symbol: 'trash',
                      fallbackIcon: CupertinoIcons.trash,
                      onPressed: () {},
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AppleGlassActions(
                  key: const ValueKey('test-detail-capsule'),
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
                    AppleGlassAction(
                      id: 'download',
                      label: '离线下载',
                      symbol: 'arrow.down.to.line',
                      fallbackIcon: CupertinoIcons.arrow_down_to_line,
                      onPressed: () {},
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final singleCapsule = find.byKey(const ValueKey('test-single-capsule'));
      final shelfCapsule = find.byKey(const ValueKey('test-shelf-capsule'));
      final detailCapsule = find.byKey(const ValueKey('test-detail-capsule'));
      expect(tester.getSize(singleCapsule), const Size(44, 44));
      expect(tester.getSize(shelfCapsule), const Size(88, 44));
      expect(tester.getSize(detailCapsule), const Size(132, 44));

      for (final capsule in [singleCapsule, shelfCapsule, detailCapsule]) {
        final capsuleRect = tester.getRect(capsule);
        final buttons = find.descendant(
          of: capsule,
          matching: find.byType(IconButton),
        );
        final icons = find.descendant(of: capsule, matching: find.byType(Icon));
        expect(buttons, findsNWidgets(icons.evaluate().length));
        for (var i = 0; i < icons.evaluate().length; i++) {
          final slotRect = tester.getRect(buttons.at(i));
          final glyphRect = tester.getRect(icons.at(i));
          expect(slotRect.size, const Size(44, 44));
          expect(glyphRect.size, const Size(22, 22));
          expect(glyphRect.top - capsuleRect.top, closeTo(11, 0.5));
          expect(capsuleRect.bottom - glyphRect.bottom, closeTo(11, 0.5));
          expect(glyphRect.left - slotRect.left, closeTo(11, 0.5));
          expect(slotRect.right - glyphRect.right, closeTo(11, 0.5));
        }
      }

      // Verify HomeTabTransition switches attach once at exact capsule size and
      // never flash old Flutter buttons when revisiting a tab.
      appleGlassPlatformViews = true;
      final messenger = tester.binding.defaultBinaryMessenger;
      final attachGate = Completer<void>();
      final createdParams = <Map<Object?, Object?>>[];
      const codec = StandardMessageCodec();
      addTearDown(() {
        if (!attachGate.isCompleted) attachGate.complete();
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          final encoded = args['params'];
          final data = switch (encoded) {
            final ByteData value => value,
            final Uint8List value => ByteData.sublistView(value),
            _ => null,
          };
          if (data != null) {
            createdParams.add(
              Map<Object?, Object?>.from(codec.decodeMessage(data) as Map),
            );
          }
          await attachGate.future;
        }
        return null;
      });

      var tabIndex = 0;
      var editingShelf = false;
      late StateSetter setTab;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: StatefulBuilder(
            builder: (context, setState) {
              setTab = setState;
              return Scaffold(
                body: HomeTabTransition(
                  index: tabIndex,
                  children: [
                    const Center(child: Text('发现')),
                    Scaffold(
                      appBar: AppBar(
                        title: const Text('书架'),
                        actions: [
                          AppleGlassActions(
                            actions: [
                              if (!editingShelf) ...[
                                AppleGlassAction(
                                  id: 'new-folder',
                                  label: '新建文件夹',
                                  symbol: 'folder.badge.plus',
                                  fallbackIcon:
                                      CupertinoIcons.folder_badge_plus,
                                  onPressed: () {},
                                ),
                                AppleGlassAction(
                                  id: 'edit',
                                  label: '编辑书架',
                                  symbol: 'square.and.pencil',
                                  fallbackIcon: CupertinoIcons.square_pencil,
                                  onPressed: () {},
                                ),
                              ] else ...[
                                AppleGlassAction(
                                  id: 'move',
                                  label: '移动到分组',
                                  symbol: 'folder',
                                  fallbackIcon: CupertinoIcons.folder,
                                  onPressed: () {},
                                ),
                                AppleGlassAction(
                                  id: 'delete',
                                  label: '移除选中书籍',
                                  symbol: 'trash',
                                  fallbackIcon: CupertinoIcons.trash,
                                  onPressed: () {},
                                ),
                                AppleGlassAction(
                                  id: 'cancel',
                                  label: '取消编辑',
                                  symbol: 'xmark',
                                  fallbackIcon: CupertinoIcons.xmark,
                                  onPressed: () {},
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(UiKitView, skipOffstage: false), findsNothing);

      setTab(() => tabIndex = 1);
      await tester.pump();
      final previewFinder = find.byKey(const ValueKey('glass-preview'));
      final previewRect = tester.getRect(previewFinder);
      expect(previewRect.size, const Size(88, 44));
      expect(find.byType(IconButton), findsNothing);
      final previewIcons = find.descendant(
        of: previewFinder,
        matching: find.byType(Icon),
      );
      expect(previewIcons, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        final glyphRect = tester.getRect(previewIcons.at(i));
        final slotLeft = previewRect.left + i * 44.0;
        expect(glyphRect.size, const Size(22, 22));
        expect(glyphRect.top - previewRect.top, closeTo(11, 0.5));
        expect(previewRect.bottom - glyphRect.bottom, closeTo(11, 0.5));
        expect(glyphRect.left - slotLeft, closeTo(11, 0.5));
        expect(slotLeft + 44.0 - glyphRect.right, closeTo(11, 0.5));
      }

      attachGate.complete();
      await tester.pumpAndSettle();
      expect(createdParams, hasLength(1));
      expect(createdParams.single['buttonSize'], 44.0);
      final shelfParams =
          (createdParams.single['actions'] as List)
              .map((item) => Map<Object?, Object?>.from(item as Map))
              .toList();
      expect(shelfParams.every((a) => a['iconSize'] == 22.0), isTrue);
      final nativeFinder = find.byType(UiKitView);
      final liveView = tester.widget<UiKitView>(nativeFinder);
      expect(tester.getSize(nativeFinder), const Size(88, 44));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);

      setTab(() => editingShelf = true);
      await tester.pump();
      expect(tester.widget<UiKitView>(nativeFinder), same(liveView));
      expect(tester.getSize(nativeFinder), const Size(132, 44));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(IconButton), findsNothing);

      setTab(() => editingShelf = false);
      await tester.pump();
      expect(tester.widget<UiKitView>(nativeFinder), same(liveView));
      expect(tester.getSize(nativeFinder), const Size(88, 44));

      showDialog<void>(
        context: tester.element(find.text('书架')),
        builder: (_) => const AlertDialog(title: Text('新建文件夹')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<UiKitView>(nativeFinder), same(liveView));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(IconButton), findsNothing);
      Navigator.of(tester.element(find.text('新建文件夹'))).pop();
      await tester.pumpAndSettle();

      setTab(() => tabIndex = 0);
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      await tester.pumpAndSettle();

      setTab(() => tabIndex = 1);
      await tester.pump();
      expect(tester.widget<UiKitView>(nativeFinder), same(liveView));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(IconButton), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.widget<UiKitView>(nativeFinder), same(liveView));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(IconButton), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  iosTest(
    'reader scrubber keeps its slider and shell under the native directory panel',
    (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.reset);
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      AppleReaderPanel.debugAvailableOverride = true;
      addTearDown(() {
        appleGlassPlatformViews = previous;
        AppleReaderPanel.debugAvailableOverride = null;
      });
      final messenger = tester.binding.defaultBinaryMessenger;
      final created = <int, Map<Object?, Object?>>{};
      const codec = StandardMessageCodec();
      const methodCodec = StandardMethodCodec();
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          final encoded = args['params'];
          final data = switch (encoded) {
            final ByteData value => value,
            final Uint8List value => ByteData.sublistView(value),
            _ => null,
          };
          created[args['id'] as int] =
              data == null
                  ? const {}
                  : Map<Object?, Object?>.from(
                    codec.decodeMessage(data) as Map,
                  );
        }
        return null;
      });
      final panelCalls = <MethodCall>[];
      messenger.setMockMethodCallHandler(AppleReaderPanel.channel, (
        call,
      ) async {
        panelCalls.add(call);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
        messenger.setMockMethodCallHandler(AppleReaderPanel.channel, null);
      });
      final dock = IosDockController();
      addTearDown(dock.dispose);
      int? seek;
      late BuildContext pageContext;
      const volumes = [
        Volume(
          id: 'v1',
          title: '卷一',
          chapters: [Chapter(title: '第一章', aid: 'a', cid: 'c', url: '')],
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [dock],
          theme: iosGlassTheme(Brightness.light),
          builder:
              (context, child) =>
                  IosAppDockHost(controller: dock, child: child!),
          home: Scaffold(
            body: SafeArea(
              child: Builder(
                builder: (context) {
                  pageContext = context;
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: ReaderPageScrubber(
                      index: 2,
                      count: 22,
                      revision: 'chapter-a',
                      onSeek: (value) => seek = value,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(created.length, 2);
      expect(
        created.values.map((params) => params['kind']),
        unorderedEquals(['surface', 'slider']),
      );
      final surface = created.values.firstWhere(
        (params) => params['kind'] == 'surface',
      );
      expect(surface['keepGlassInSheets'], isTrue);
      final native = find.byType(UiKitView);
      expect(native, findsNWidgets(2));
      final live = tester.widgetList<UiKitView>(native).toList();
      void expectGates({required bool blocked}) {
        expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
        for (var i = 0; i < 2; i++) {
          final gate = tester.widget<IgnorePointer>(
            find
                .ancestor(
                  of: native.at(i),
                  matching: find.byType(IgnorePointer),
                )
                .first,
          );
          expect(gate.ignoring, blocked);
        }
      }

      expectGates(blocked: false);
      final pending = showReaderChapterSheet(
        pageContext,
        volumes: volumes,
        currentAid: 'a',
        currentCid: 'c',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        panelCalls.where((call) => call.method == 'present'),
        hasLength(1),
      );
      expect(tester.widgetList<UiKitView>(native), orderedEquals(live));
      expect(created.length, 2);
      expectGates(blocked: true);

      final sliderId =
          created.entries
              .firstWhere((entry) => entry.value['kind'] == 'slider')
              .key;
      final sliderRevision = created[sliderId]!['revision'];
      Future<void> sendSlider(String action, double value) async {
        await messenger.handlePlatformMessage(
          'litetale/apple_glass/$sliderId',
          methodCodec.encodeMethodCall(
            MethodCall('action', {
              'action': action,
              'value': value,
              'revision': sliderRevision,
            }),
          ),
          (_) {},
        );
      }

      await sendSlider('start', 2);
      await sendSlider('change', 9);
      await sendSlider('end', 9);
      await tester.pump();
      expect(find.text('本章 3/22'), findsOneWidget);

      final session =
          (panelCalls.firstWhere((call) => call.method == 'present').arguments
              as Map)['session'];
      await messenger.handlePlatformMessage(
        AppleReaderPanel.channel.name,
        methodCodec.encodeMethodCall(
          MethodCall('dismissed', {
            'session': session,
            'selection': {'id': '0:0'},
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      final selected = await pending;
      expect(selected?.cid, 'c');
      expect(tester.widgetList<UiKitView>(native), orderedEquals(live));
      expect(created.length, 2);
      expectGates(blocked: false);

      await sendSlider('end', 9);
      await tester.pump();
      expect(find.text('本章 3/22'), findsOneWidget);
      expect(seek, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'preserves the 1.2.8test2 widget icon geometry, symbol map, and Swift baseline',
    () {
      expect(AppleGlassActions.defaultIconSize, 22.0);
      expect(AppleGlassSourceGeometry.height, 44.0);
      expect(AppleGlassSourceGeometry.leadingInset, 8.0);
      expect(AppleGlassSourceGeometry.widthFor(402), closeTo(136.0, 0.01));

      const expectedSymbols = <String, IconData>{
        'tag': CupertinoIcons.tag,
        'bubble.left': CupertinoIcons.chat_bubble,
        'arrow.down.to.line': CupertinoIcons.arrow_down_to_line,
        'list.bullet': CupertinoIcons.list_bullet,
        'play.fill': CupertinoIcons.play_fill,
        'gearshape': CupertinoIcons.gear,
        'headphones': CupertinoIcons.headphones,
        'chevron.left': CupertinoIcons.chevron_left,
        'square.and.arrow.up': CupertinoIcons.share,
        'xmark': CupertinoIcons.xmark,
        'folder': CupertinoIcons.folder,
        'folder.badge.plus': CupertinoIcons.folder_badge_plus,
        'pencil': CupertinoIcons.pencil,
        'square.and.pencil': CupertinoIcons.square_pencil,
        'arrow.up.arrow.down': CupertinoIcons.arrow_up_arrow_down,
        'checkmark.circle': CupertinoIcons.check_mark_circled,
        'trash': CupertinoIcons.trash,
        'arrow.clockwise': CupertinoIcons.refresh,
        'ellipsis': CupertinoIcons.ellipsis,
      };
      for (final entry in expectedSymbols.entries) {
        expect(
          resolveAppleGlassActionIcon(entry.key, Icons.help_outline),
          entry.value,
          reason: 'Symbol mapping drifted for ${entry.key}',
        );
      }

      const actions = AppleGlassActions(
        actions: [
          AppleGlassAction(
            id: 'a',
            label: 'A',
            symbol: 'folder.badge.plus',
            fallbackIcon: CupertinoIcons.folder_badge_plus,
          ),
        ],
      );
      expect(actions.buttonSize, 44.0);
      expect(actions.iconSize, 22.0);

      final swift =
          File('ios/Runner/AppleGlassPlugin.swift').readAsStringSync();
      expect(swift, contains('static let size: CGFloat = 22'));
      expect(
        swift,
        contains('static let weight: UIImage.SymbolWeight = .regular'),
      );
      expect(
        swift,
        contains('static let symbolScale: UIImage.SymbolScale = .medium'),
      );
      expect(swift, contains('CGSize(width: 32, height: 28)'));
      expect(
        swift,
        contains(
          'let maxIconWidth = max(AppleGlassIcon.size, buttonSize - 12)',
        ),
      );
      expect(
        swift,
        contains(
          'let maxIconHeight = max(AppleGlassIcon.size, buttonSize - 16)',
        ),
      );
      expect(swift, contains('let maxHalfSpan = max(pointSize * 0.68, 15)'));
      expect(swift, contains('style.contentInsets = .zero'));
      expect(swift, isNot(contains('standaloneSymbolRatio')));
      expect(swift, isNot(contains('buttonSize - 20')));
      expect(swift, isNot(contains('pointSize * 0.55')));
    },
  );
}
