import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/bookshelf_sheets.dart';
import 'package:wild/widgets/ios_app_dock.dart';
import 'package:wild/widgets/platform_controls.dart';

void main() {
  late IosDockController dock;
  late GlobalKey<NavigatorState> navigator;
  late BuildContext pageContext;

  Future<void> mount(WidgetTester tester, {bool reduceMotion = false}) async {
    dock = IosDockController();
    navigator = GlobalKey<NavigatorState>();
    addTearDown(dock.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: iosGlassTheme(Brightness.light),
        navigatorKey: navigator,
        navigatorObservers: [dock],
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: reduceMotion),
              child: IosAppDockHost(controller: dock, child: child!),
            ),
        initialRoute: IosDockController.homeRouteName,
        onGenerateRoute:
            (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (context) {
                pageContext = context;
                return const Scaffold(body: Text('主页面'));
              },
            ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double reveal(WidgetTester tester) {
    final finder = find.byKey(const ValueKey('ios-dock-reveal'));
    final rect = tester.widget<ClipRect>(finder);
    final size = tester.getSize(finder);
    return (rect.clipper?.getClip(size).height ?? size.height) / size.height;
  }

  Future<void> reentry(WidgetTester tester) async {
    for (var i = 0; i < 65; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      if (find.byType(AppleGlassBottomBar).evaluate().isNotEmpty) return;
    }
    fail('dock did not return after sheet dismissal');
  }

  void materialSheet() => unawaited(
    showModalBottomSheet<void>(
      context: pageContext,
      builder: (_) => const SizedBox(height: 240, child: Text('卡片')),
    ),
  );

  void cupertinoSheet() => unawaited(
    showCupertinoModalPopup<void>(
      context: pageContext,
      builder: (_) => const CupertinoActionSheet(title: Text('操作卡片')),
    ),
  );

  for (final kind in ['Material', 'Cupertino', 'app wrapper', 'native form']) {
    testWidgets(
      'unnamed $kind sheet shares dock hide/restore motion',
      (tester) async {
        final calls = <MethodCall>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(AppleReaderPanel.channel, (
          call,
        ) async {
          calls.add(call);
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(
            AppleReaderPanel.channel,
            null,
          ),
        );
        await mount(tester);
        final original = tester.element(find.byType(AppleGlassBottomBar));
        final originalRect = tester.getRect(find.byType(AppleGlassBottomBar));
        switch (kind) {
          case 'Material':
            materialSheet();
          case 'Cupertino':
            cupertinoSheet();
          case 'app wrapper':
            unawaited(
              showAppBottomSheet<void>(
                context: pageContext,
                builder:
                    (_) => const SizedBox(height: 240, child: Text('通用卡片')),
              ),
            );
          case 'native form':
            unawaited(
              AppleReaderPanel.show(
                pageContext,
                configuration: () => {'kind': 'settings', 'title': '原生设置'},
              ),
            );
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        expect(reveal(tester), inExclusiveRange(0, 1));
        dock.select(2);
        expect(dock.selection.value, 0);
        await tester.pumpAndSettle();
        expect(find.byType(AppleGlassBottomBar), findsNothing);
        if (kind == 'native form') {
          final args =
              calls.firstWhere((call) => call.method == 'present').arguments
                  as Map;
          await messenger.handlePlatformMessage(
            AppleReaderPanel.channel.name,
            const StandardMethodCodec().encodeMethodCall(
              MethodCall('dismissed', {'session': args['session']}),
            ),
            (_) {},
          );
        } else {
          navigator.currentState!.pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 40));
          expect(
            find.byType(AppleGlassBottomBar),
            findsNothing,
            reason: 'wait for the closing card, not just its pop result',
          );
        }
        await reentry(tester);
        expect(reveal(tester), lessThan(.2));
        await tester.pump(const Duration(milliseconds: 90));
        expect(reveal(tester), inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        expect(reveal(tester), 1);
        expect(
          tester.element(find.byType(AppleGlassBottomBar)),
          same(original),
        );
        expect(tester.getRect(find.byType(AppleGlassBottomBar)), originalRect);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets(
    'nested sheets and a replacement during dismissal keep the dock covered',
    (tester) async {
      await mount(tester);
      materialSheet();
      await tester.pumpAndSettle();
      cupertinoSheet();
      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      navigator.currentState!.pop();
      await tester.pump(const Duration(milliseconds: 40));
      cupertinoSheet();
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      navigator.currentState!.pop();
      await reentry(tester);
      await tester.pump(const Duration(milliseconds: 60));
      final before = reveal(tester);
      expect(before, inExclusiveRange(0, 1));
      materialSheet();
      await tester.pump();
      expect(reveal(tester), closeTo(before, .001));
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(reveal(tester), 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'every sheet waits for the keyboard and respects reduced motion',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await mount(tester);
      materialSheet();
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      expect(reveal(tester), 0);
      await tester.pumpAndSettle();
      expect(reveal(tester), 1);
      await tester.pumpWidget(const SizedBox());
      await mount(tester, reduceMotion: true);
      cupertinoSheet();
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      navigator.currentState!.pop();
      await reentry(tester);
      expect(reveal(tester), 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'a page above a sheet, cancelled drag and forced removal preserve coverage',
    (tester) async {
      await mount(tester);
      late Route<dynamic> sheet;
      unawaited(
        showModalBottomSheet<void>(
          context: pageContext,
          builder: (context) {
            sheet = ModalRoute.of(context)!;
            return const SizedBox(
              height: 240,
              child: Center(child: Text('选源卡片')),
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('原站验证页')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      await tester.timedDrag(
        find.text('选源卡片'),
        const Offset(0, 30),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      expect(sheet.isActive, isTrue);
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      navigator.currentState!.removeRoute(sheet);
      await reentry(tester);
      expect(reveal(tester), lessThan(.2));
      await tester.pumpAndSettle();
      expect(reveal(tester), 1);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'search keyboard reuses the exact folder-form dock restore',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await mount(tester);
      final original = tester.element(find.byType(AppleGlassBottomBar));
      Future<List<double>> closeKeyboard() async {
        tester.view.viewInsets = const FakeViewPadding();
        await tester.pump();
        final values = [reveal(tester)];
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 45));
          values.add(reveal(tester));
        }
        await tester.pumpAndSettle();
        return values;
      }

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      final search = await closeKeyboard();
      expect(search.first, 0);
      expect(search[2], inExclusiveRange(0, 1));
      expect(search.last, 1);
      unawaited(showBookshelfFolderName(pageContext));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AppleGlassBottomBar), findsNothing);
      final folder = await closeKeyboard();
      expect(search, orderedEquals(folder));
      expect(tester.element(find.byType(AppleGlassBottomBar)), same(original));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'centered dialogs block input without moving the dock',
    (tester) async {
      await mount(tester);
      unawaited(
        showDialog<void>(
          context: pageContext,
          builder: (_) => const AlertDialog(title: Text('确认')),
        ),
      );
      await tester.pumpAndSettle();
      expect(reveal(tester), 1);
      dock.select(1);
      expect(dock.selection.value, 0);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(reveal(tester), 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
