import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/reader_chapter_sheet.dart';
import 'package:wild/widgets/reader_draggable_sheet.dart';
import 'package:wild/widgets/reader_settings_panel.dart';
import 'reader_controls_test.dart' show providers;

void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  testWidgets(
    'Android directory slides vertically and returns the chapter after closing',
    (tester) async {
      Chapter? selection;
      final volumes = [
        Volume(
          id: 'main',
          title: '目录',
          chapters: List.generate(
            100,
            (i) => Chapter(aid: 'bili:1', cid: '$i', title: '章节 $i', url: ''),
          ),
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed: () async {
                      selection = await showReaderChapterSheet(
                        context,
                        volumes: volumes,
                        currentAid: 'bili:1',
                        currentCid: '80',
                      );
                    },
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      // Navigator prepares a new route offstage for its first frame.
      await tester.pump(const Duration(milliseconds: 16));
      final directory = find.byType(ReaderChapterPanel);
      final start = tester.getTopLeft(directory);
      expect(start.dx, 0);
      expect(start.dy, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 50));
      final entering = tester.getTopLeft(directory);
      expect(entering.dx, 0);
      expect(entering.dy, allOf(greaterThan(0), lessThan(start.dy)));
      await tester.pumpAndSettle();
      expect(tester.getSize(directory).height, 300);
      expect(find.byType(ReaderDraggableSheet), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('目录'), findsNothing);
      expect(find.byTooltip('关闭目录'), findsNothing);
      final handle = find.byKey(const ValueKey('reader-chapter-drag-handle'));
      expect(find.text('章节 80'), findsOneWidget);
      await tester.drag(handle, const Offset(0, -65));
      await tester.pumpAndSettle();
      expect(tester.getSize(directory).height, 600);
      expect(find.text('章节 80'), findsOneWidget);
      await tester.drag(handle, const Offset(0, 65));
      await tester.pumpAndSettle();
      expect(tester.getSize(directory).height, 300);
      await tester.drag(handle, const Offset(0, 65));
      await tester.pumpAndSettle();
      expect(selection, null);
      expect(find.text('open'), findsOneWidget);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('章节 80'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final exiting = tester.getTopLeft(directory);
      expect(exiting.dx, 0);
      expect(exiting.dy, greaterThan(0));
      expect(selection, isNull);
      await tester.pumpAndSettle();
      expect(selection?.cid, '80');
      expect(directory, findsNothing);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'Android comic directory uses the same draggable handle and selection',
    (tester) async {
      ComicChapter? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed: () async {
                      selected = await showComicChapterPickerSheet(
                        context,
                        chapters: List.generate(
                          90,
                          (i) => ComicChapter(
                            site: ComicSite.copy,
                            comicId: 'book',
                            id: '$i',
                            groupId: 'main',
                            index: i,
                            name: '第 $i 话',
                          ),
                        ),
                        currentChapterId: '60',
                        reverseOrder: true,
                      );
                    },
                    child: const Text('打开'),
                  ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      final handle = find.byKey(
        const ValueKey('comic-reader-chapter-drag-handle'),
      );
      expect(find.byType(AppBar), findsNothing);
      expect(tester.getTopLeft(handle).dy, greaterThan(300));
      await tester.drag(handle, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(handle).dy, lessThan(50));
      await tester.tap(find.byKey(const ValueKey('comic-reader-chapter-29')));
      await tester.pumpAndSettle();
      expect(selected?.id, '60');
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  Future<void> openSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      providers(
        MaterialApp(
          theme: materialYouTheme(Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed: () => showReaderSettingsPanel(context),
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Android settings keeps a fixed handle while scrolling and reverses snaps',
    (tester) async {
      await openSettings(tester);
      final panel = find.byType(ReaderSettingsPanel);
      final handle = find.byKey(const ValueKey('reader-settings-drag-handle'));
      final region = find.byKey(const ValueKey('reader-sheet-handle-region'));
      final half = tester.getSize(panel).height;
      expect(
        tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,
        false,
      );
      expect(tester.getSize(region).height, 48);
      final headerBefore = tester.getRect(region);
      final controller =
          tester.widget<ListView>(find.byType(ListView)).controller!;
      controller.jumpTo(500);
      await tester.pumpAndSettle();
      expect(tester.getRect(region), headerBefore);
      expect(handle.hitTestable(), findsOneWidget);
      await tester.fling(handle, const Offset(0, -40), 400);
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).height, closeTo(half * 2, 1));
      expect(controller.offset, closeTo(500, .01));
      await tester.fling(handle, const Offset(0, 40), 400);
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).height, closeTo(half, 1));
      await tester.fling(handle, const Offset(0, -40), 400);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.fling(handle, const Offset(0, 40), 400);
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).height, closeTo(half, 1));
      await tester.fling(handle, const Offset(0, 40), 400);
      for (var i = 0; i < 8; i++) {
        if (panel.evaluate().isNotEmpty) {
          expect(tester.getSize(panel).height, closeTo(half, 1));
        }
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('open'), findsOneWidget);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'Android settings body returns to half and dismisses without a smaller stop',
    (tester) async {
      await openSettings(tester);
      final panel = find.byType(ReaderSettingsPanel);
      final half = tester.getSize(panel).height;
      final list = find.byType(ListView);
      final controller = tester.widget<ListView>(list).controller!;
      controller.jumpTo(400);
      await tester.pumpAndSettle();
      await tester.flingFrom(
        tester.getTopLeft(list) + const Offset(60, 30),
        const Offset(0, 40),
        400,
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(tester.getSize(panel).height, closeTo(half, 1));
      controller.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.fling(
        find.byKey(const ValueKey('reader-settings-drag-handle')),
        const Offset(0, -40),
        400,
      );
      await tester.pumpAndSettle();
      await tester.flingFrom(
        tester.getTopLeft(list) + const Offset(60, 30),
        const Offset(0, 80),
        600,
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(tester.getSize(panel).height, closeTo(half, 1));
      await tester.flingFrom(
        tester.getTopLeft(list) + const Offset(60, 30),
        const Offset(0, 60),
        400,
      );
      for (var i = 0; i < 8; i++) {
        if (panel.evaluate().isNotEmpty) {
          expect(tester.getSize(panel).height, closeTo(half, 1));
        }
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('open'), findsOneWidget);
      expect(tester.takeException(), null);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
