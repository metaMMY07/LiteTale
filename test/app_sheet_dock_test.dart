import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/widgets/app_sheet_dock.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/bookshelf_sheets.dart';
import 'package:wild/widgets/fluid_navigation_bar.dart';
import 'package:wild/widgets/fluid_navigation_glyph.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_picker_sheet.dart';
import 'package:wild/widgets/source_settings.dart';

void main() {
  const destinations = [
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

  Future<
    ({
      GlobalKey<NavigatorState> navigator,
      AppSheetDockObserver observer,
      BuildContext Function() homeContext,
      double Function() bodyBottomPadding,
      double Function() bodyHeight,
      int Function() tabTaps,
    })
  >
  pumpAndroidDockApp(
    WidgetTester tester, {
    bool materialYou = true,
    bool disableAnimations = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(bottom: 16);
    addTearDown(tester.view.reset);

    final navigator = GlobalKey<NavigatorState>();
    final observer = AppSheetDockObserver();
    addTearDown(observer.dispose);
    late BuildContext capturedHomeContext;
    var capturedBottomPadding = 0.0;
    var capturedBodyHeight = 0.0;
    var selected = 0;
    var taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [observer],
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: disableAnimations),
              child: AppSheetDockScope(
                obscured: observer.obscured,
                child: child!,
              ),
            ),
        home: StatefulBuilder(
          builder:
              (context, setState) => Scaffold(
                extendBody: materialYou,
                body: LayoutBuilder(
                  builder: (bodyContext, constraints) {
                    capturedHomeContext = bodyContext;
                    capturedBottomPadding =
                        MediaQuery.paddingOf(bodyContext).bottom;
                    capturedBodyHeight = constraints.maxHeight;
                    return const Center(child: Text('home-body'));
                  },
                ),
                bottomNavigationBar: AppSheetDockReveal(
                  child:
                      materialYou
                          ? FluidNavigationBar(
                            destinations: destinations,
                            selectedIndex: selected,
                            onDestinationSelected: (i) {
                              setState(() => selected = i);
                              taps++;
                            },
                          )
                          : NavigationBar(
                            selectedIndex: selected,
                            onDestinationSelected: (i) {
                              setState(() => selected = i);
                              taps++;
                            },
                            destinations: [
                              for (final d in destinations)
                                NavigationDestination(
                                  icon: Icon(d.icon),
                                  selectedIcon: Icon(d.selectedIcon),
                                  label: d.label,
                                ),
                            ],
                          ),
                ),
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (
      navigator: navigator,
      observer: observer,
      homeContext: () => capturedHomeContext,
      bodyBottomPadding: () => capturedBottomPadding,
      bodyHeight: () => capturedBodyHeight,
      tabTaps: () => taps,
    );
  }

  double? clipHeightOfDock(WidgetTester tester) {
    final finder = find.byKey(const ValueKey('android-dock-reveal'));
    final clipRect = tester.widget<ClipRect>(finder);
    final clipper = clipRect.clipper;
    if (clipper == null) return null;
    return clipper.getClip(tester.getSize(finder)).height;
  }

  IgnorePointer dockIgnorePointer(WidgetTester tester) {
    final reveal = find.byKey(const ValueKey('android-dock-reveal'));
    return tester.widget<IgnorePointer>(
      find.ancestor(of: reveal, matching: find.byType(IgnorePointer)).first,
    );
  }

  testWidgets(
    'isAppSheetRoute classifies sheet routes and excludes popovers/dialogs',
    (tester) async {
      final app = await pumpAndroidDockApp(tester);
      final sheet = ModalBottomSheetRoute<void>(
        builder: (_) => const SizedBox(),
        isScrollControlled: false,
      );
      final cupertinoSheet = CupertinoModalPopupRoute<void>(
        builder: (_) => const SizedBox(),
      );
      final namedFolder = PageRouteBuilder<void>(
        settings: const RouteSettings(name: bookshelfFolderSheetRouteName),
        pageBuilder: (_, _, _) => const SizedBox(),
      );
      final normalPage = MaterialPageRoute<void>(
        builder: (_) => const SizedBox(),
      );
      final dialog = DialogRoute<void>(
        context: app.homeContext(),
        builder: (_) => const SizedBox(),
      );
      final cupertinoDialog = CupertinoDialogRoute<void>(
        context: app.homeContext(),
        builder: (_) => const SizedBox(),
      );

      expect(isAppSheetRoute(sheet), isTrue);
      expect(isAppSheetRoute(cupertinoSheet), isTrue);
      expect(isAppSheetRoute(namedFolder), isTrue);
      expect(isAppSheetRoute(normalPage), isFalse);
      expect(isAppSheetRoute(dialog), isFalse);
      expect(isAppSheetRoute(cupertinoDialog), isFalse);
    },
  );

  testWidgets(
    'Android MaterialYou dock animates out/in on direct & helper sheets without changing MediaQuery bottom padding or bar state',
    (tester) async {
      final app = await pumpAndroidDockApp(tester, materialYou: true);
      final initialPadding = app.bodyBottomPadding();
      final barState = tester.state(find.byType(FluidNavigationBar));
      final revealFinder = find.byKey(const ValueKey('android-dock-reveal'));
      final fullHeight = tester.getSize(revealFinder).height;

      expect(initialPadding, greaterThan(0));
      expect(clipHeightOfDock(tester), isNull);
      expect(dockIgnorePointer(tester).ignoring, isFalse);

      // 1. Direct showModalBottomSheet (bypasses showAppBottomSheet).
      showModalBottomSheet<void>(
        context: app.homeContext(),
        builder:
            (_) => const SizedBox(height: 220, child: Text('direct-sheet')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(clipHeightOfDock(tester), inExclusiveRange(0, fullHeight));
      expect(dockIgnorePointer(tester).ignoring, isTrue);

      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);
      expect(app.observer.obscured.value, isTrue);
      expect(app.bodyBottomPadding(), initialPadding);
      expect(tester.getSize(revealFinder).height, fullHeight);
      expect(
        identical(tester.state(find.byType(FluidNavigationBar)), barState),
        isTrue,
      );

      // Popping waits until ModalBottomSheetRoute.completed (~200ms) finishes before reveal.
      app.navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(app.observer.obscured.value, isTrue);
      expect(clipHeightOfDock(tester), 0);

      // Finish sheet close transition, run 1 frame for didChangeDependencies -> forward(),
      // then advance 90ms into the 180ms dock return animation.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      expect(app.observer.obscured.value, isFalse);
      await tester.pump(const Duration(milliseconds: 90));
      expect(clipHeightOfDock(tester), inExclusiveRange(0, fullHeight));

      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), isNull);
      expect(dockIgnorePointer(tester).ignoring, isFalse);
      expect(app.bodyBottomPadding(), initialPadding);
      expect(
        identical(tester.state(find.byType(FluidNavigationBar)), barState),
        isTrue,
      );

      // 2. Direct showCupertinoModalPopup + showAppBottomSheet + discovery/source pickers.
      showCupertinoModalPopup<void>(
        context: app.homeContext(),
        builder: (_) => const SizedBox(height: 160),
      );
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);
      app.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), isNull);

      showAppBottomSheet<void>(
        context: app.homeContext(),
        builder: (_) => const SizedBox(height: 160),
      );
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);
      app.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), isNull);

      showDiscoverySourcePickerSheet(
        app.homeContext(),
        selectedValue: SourceId.wenku8.name,
        entries: const [
          DiscoverySourceEntry(value: 'wenku8', label: '文库8', isComic: false),
        ],
      );
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);
      app.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), isNull);

      showSourcePicker(
        app.homeContext(),
        value: SourceId.wenku8,
        sources: const [SourceId.wenku8, SourceId.bili],
      );
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);
      app.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), isNull);
    },
  );

  testWidgets(
    'Android Classic NavigationBar keeps fixed layout height, element, and body geometry',
    (tester) async {
      final app = await pumpAndroidDockApp(tester, materialYou: false);
      final initialBodyHeight = app.bodyHeight();
      final barElement = tester.element(find.byType(NavigationBar));
      final revealFinder = find.byKey(const ValueKey('android-dock-reveal'));
      final fullHeight = tester.getSize(revealFinder).height;

      showBookshelfFolderName(app.homeContext());
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);
      expect(app.bodyHeight(), initialBodyHeight);
      expect(tester.getSize(revealFinder).height, fullHeight);
      expect(
        identical(tester.element(find.byType(NavigationBar)), barElement),
        isTrue,
      );

      app.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), isNull);
      expect(app.bodyHeight(), initialBodyHeight);
      expect(
        identical(tester.element(find.byType(NavigationBar)), barElement),
        isTrue,
      );
    },
  );

  testWidgets(
    'AppleReaderPanel presentation route is recognized and restored cleanly',
    (tester) async {
      final previous = AppleReaderPanel.debugAvailableOverride;
      AppleReaderPanel.debugAvailableOverride = true;
      addTearDown(() => AppleReaderPanel.debugAvailableOverride = previous);

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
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

      final app = await pumpAndroidDockApp(tester);
      final pending = AppleReaderPanel.show(
        app.homeContext(),
        configuration: () => const {'title': '目录'},
      );
      await tester.pumpAndSettle();
      expect(app.observer.obscured.value, isTrue);
      expect(clipHeightOfDock(tester), 0);

      final session =
          (calls.firstWhere((c) => c.method == 'present').arguments
              as Map)['session'];
      await messenger.handlePlatformMessage(
        AppleReaderPanel.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('dismissed', {'session': session}),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(await pending, isNull);
      expect(app.observer.obscured.value, isFalse);
      expect(clipHeightOfDock(tester), isNull);
    },
  );

  testWidgets('Popup menus and centered dialogs do not hide the dock', (
    tester,
  ) async {
    final app = await pumpAndroidDockApp(tester);
    expect(clipHeightOfDock(tester), isNull);

    showDialog<void>(
      context: app.homeContext(),
      builder: (_) => const AlertDialog(title: Text('dialog')),
    );
    await tester.pumpAndSettle();
    expect(app.observer.obscured.value, isFalse);
    expect(clipHeightOfDock(tester), isNull);
    app.navigator.currentState!.pop();
    await tester.pumpAndSettle();

    showMenu<String>(
      context: app.homeContext(),
      position: const RelativeRect.fromLTRB(24, 80, 200, 200),
      items: const [PopupMenuItem(value: 'a', child: Text('选项'))],
    );
    await tester.pumpAndSettle();
    expect(app.observer.obscured.value, isFalse);
    expect(clipHeightOfDock(tester), isNull);
    app.navigator.currentState!.pop();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Handles nested dialog/page above sheet, closing replacement, mid-return reopen, and forced removeRoute',
    (tester) async {
      final app = await pumpAndroidDockApp(tester);
      final revealFinder = find.byKey(const ValueKey('android-dock-reveal'));
      final fullHeight = tester.getSize(revealFinder).height;

      // 1. Nested sheet -> dialog -> page -> pop page & dialog -> still hidden.
      showModalBottomSheet<void>(
        context: app.homeContext(),
        builder: (_) => const SizedBox(height: 180),
      );
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);

      showAdaptiveDialog<void>(
        context: app.homeContext(),
        builder: (_) => const AlertDialog(title: Text('nested-dialog')),
      );
      await tester.pumpAndSettle();
      app.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(app.observer.obscured.value, isTrue);
      expect(clipHeightOfDock(tester), 0);

      app.navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const SizedBox()),
      );
      await tester.pumpAndSettle();
      app.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(app.observer.obscured.value, isTrue);
      expect(clipHeightOfDock(tester), 0);

      // 2. Replace while Sheet A is dismissing: pop A, immediately push Sheet B.
      app.navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(app.observer.obscured.value, isTrue);

      showModalBottomSheet<void>(
        context: app.homeContext(),
        builder: (_) => const SizedBox(height: 180),
      );
      await tester.pumpAndSettle();
      expect(app.observer.obscured.value, isTrue);
      expect(clipHeightOfDock(tester), 0);

      // 3. Reopen mid-return (90ms into 180ms reveal) reverses smoothly without snapping to 1.
      app.navigator.currentState!.pop();
      await tester.pump(); // start closing transition
      await tester.pump(
        const Duration(milliseconds: 220),
      ); // complete route.completed
      await tester.pump(); // start dock forward() from 0
      expect(app.observer.obscured.value, isFalse);
      await tester.pump(const Duration(milliseconds: 90)); // mid-reveal
      final midHeight = clipHeightOfDock(tester)!;
      expect(midHeight, inExclusiveRange(0, fullHeight));

      showModalBottomSheet<void>(
        context: app.homeContext(),
        builder: (_) => const SizedBox(height: 180),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      final reversingHeight = clipHeightOfDock(tester)!;
      expect(reversingHeight, lessThan(midHeight));

      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);

      // 4. Forced removeRoute clears obscured state without leak.
      late Route<void> forcedRoute;
      app.navigator.currentState!.popUntil((r) {
        if (r is ModalBottomSheetRoute) {
          forcedRoute = r;
          return false;
        }
        return true;
      });
      await tester.pumpAndSettle();
      expect(forcedRoute.isActive, isFalse);
      expect(app.observer.obscured.value, isFalse);
      expect(clipHeightOfDock(tester), isNull);

      final directRoute = ModalBottomSheetRoute<void>(
        builder: (_) => const SizedBox(height: 150),
        isScrollControlled: false,
      );
      app.navigator.currentState!.push(directRoute);
      await tester.pumpAndSettle();
      expect(app.observer.obscured.value, isTrue);
      app.navigator.currentState!.removeRoute(directRoute);
      await tester.pumpAndSettle();
      expect(app.observer.obscured.value, isFalse);
      expect(clipHeightOfDock(tester), isNull);
    },
  );

  testWidgets(
    'Keyboard alone uses the sheet dock animation; restore waits if keyboard outlives sheet',
    (tester) async {
      final app = await pumpAndroidDockApp(tester);
      final revealFinder = find.byKey(const ValueKey('android-dock-reveal'));
      final fullHeight = tester.getSize(revealFinder).height;

      // A search keyboard follows the same hide/restore path as a folder form.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);
      expect(dockIgnorePointer(tester).ignoring, isTrue);

      // Clear keyboard, then open sheet + keyboard, pop sheet while keyboard stays up.
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      expect(clipHeightOfDock(tester), 0);
      await tester.pump(const Duration(milliseconds: 90));
      final keyboardMidpoint = clipHeightOfDock(tester);
      expect(keyboardMidpoint, inExclusiveRange(0, fullHeight));
      await tester.pumpAndSettle();

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      showModalBottomSheet<void>(
        context: app.homeContext(),
        builder: (_) => const SizedBox(height: 160),
      );
      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), 0);

      app.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(app.observer.obscured.value, isFalse);
      expect(clipHeightOfDock(tester), 0);
      expect(dockIgnorePointer(tester).ignoring, isTrue);

      // Once keyboard finishes closing, dock animates back in over 180ms.
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(clipHeightOfDock(tester), inExclusiveRange(0, fullHeight));
      expect(clipHeightOfDock(tester), closeTo(keyboardMidpoint!, .001));

      await tester.pumpAndSettle();
      expect(clipHeightOfDock(tester), isNull);
      expect(dockIgnorePointer(tester).ignoring, isFalse);
    },
  );

  testWidgets('disableAnimations snaps hide/restore immediately', (
    tester,
  ) async {
    final app = await pumpAndroidDockApp(tester, disableAnimations: true);

    showModalBottomSheet<void>(
      context: app.homeContext(),
      builder: (_) => const SizedBox(height: 160),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(clipHeightOfDock(tester), 0);
    expect(dockIgnorePointer(tester).ignoring, isTrue);

    app.navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump();
    expect(clipHeightOfDock(tester), isNull);
    expect(dockIgnorePointer(tester).ignoring, isFalse);
  });
}
