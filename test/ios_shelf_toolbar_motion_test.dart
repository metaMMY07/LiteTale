import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home/bookshelf_page.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/services/bookshelf_organization.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart'
    show LocalShelfEntry, bookshelfSelectedSource;
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/bookshelf_tile.dart';

LocalShelfEntry _localBook(String id, String title) => (
  book: BookcaseItem(
    aid: id,
    bid: id,
    title: title,
    author: '作者',
    cid: '',
    chapterName: '',
  ),
  coverUrl: '',
);

List<AppleGlassAction> _browseActions({
  VoidCallback? onNewFolder,
  VoidCallback? onEdit,
}) => [
  AppleGlassAction(
    id: 'new-folder',
    label: '新建文件夹',
    symbol: 'folder.badge.plus',
    fallbackIcon: CupertinoIcons.folder_badge_plus,
    onPressed: onNewFolder,
  ),
  AppleGlassAction(
    id: 'edit',
    label: '编辑书架',
    symbol: 'square.and.pencil',
    fallbackIcon: CupertinoIcons.square_pencil,
    onPressed: onEdit,
  ),
];

List<AppleGlassAction> _editActions({
  bool reorder = false,
  VoidCallback? onInteraction,
  VoidCallback? onMove,
  VoidCallback? onDelete,
  VoidCallback? onClose,
}) => [
  AppleGlassAction(
    id: 'interaction',
    label: reorder ? '切换到多选' : '切换到拖动排序',
    symbol: reorder ? 'checkmark.circle' : 'arrow.up.arrow.down',
    fallbackIcon:
        reorder
            ? CupertinoIcons.check_mark_circled
            : CupertinoIcons.arrow_up_arrow_down,
    onPressed: onInteraction,
  ),
  AppleGlassAction(
    id: 'move',
    label: '移动所选书籍',
    symbol: 'folder',
    fallbackIcon: CupertinoIcons.folder,
    onPressed: onMove,
  ),
  AppleGlassAction(
    id: 'delete',
    label: '删除所选项目',
    symbol: 'trash',
    fallbackIcon: CupertinoIcons.trash,
    onPressed: onDelete,
  ),
  AppleGlassAction(
    id: 'close',
    label: '退出编辑',
    symbol: 'xmark',
    fallbackIcon: CupertinoIcons.xmark,
    onPressed: onClose,
  ),
];

void main() {
  testWidgets(
    'AppleGlassActions expands/collapses right-anchored from 88pt to 176pt, blocks old action taps mid-flight, and reverses smoothly',
    (tester) async {
      final prevPlatformViews = appleGlassPlatformViews;
      appleGlassPlatformViews = false;
      addTearDown(() => appleGlassPlatformViews = prevPlatformViews);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var editing = false;
      var reorder = false;
      var deleteEnabled = false;
      var newFolderTaps = 0;
      var editTaps = 0;
      var closeTaps = 0;
      late StateSetter setHostState;

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return Scaffold(
                appBar: AppBar(
                  title: const Text('书架'),
                  actions: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: AppleGlassActions(
                        animateChanges: true,
                        actions:
                            editing
                                ? _editActions(
                                  reorder: reorder,
                                  onInteraction:
                                      () => setState(() => reorder = !reorder),
                                  onMove: null,
                                  onDelete: deleteEnabled ? () {} : null,
                                  onClose: () {
                                    closeTaps++;
                                    setState(() => editing = false);
                                  },
                                )
                                : _browseActions(
                                  onNewFolder: () => newFolderTaps++,
                                  onEdit: () {
                                    editTaps++;
                                    setState(() => editing = true);
                                  },
                                ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final barFinder = find.byType(AppleGlassActions);
      final initialRect = tester.getRect(barFinder);
      expect(initialRect.size, const Size(88, 44));
      expect(initialRect.right, closeTo(390 - 12, 0.5));

      // Enter edit mode via tap.
      final oldEditCenter = tester.getCenter(find.byTooltip('编辑书架'));
      await tester.tap(find.byTooltip('编辑书架'));
      await tester.pump();
      expect(editTaps, 1);

      // Immediately after switching to edit: old tooltips are gone and outgoing
      // icons are wrapped in IgnorePointer/ExcludeSemantics.
      expect(find.byTooltip('新建文件夹'), findsNothing);
      expect(find.byTooltip('编辑书架'), findsNothing);
      expect(
        find.descendant(of: barFinder, matching: find.byType(ImageFiltered)),
        findsNothing,
      );

      // Pump into mid-flight (~120ms): width expands leftward while right edge stays pinned.
      await tester.pump(const Duration(milliseconds: 120));
      final midExpandRect = tester.getRect(barFinder);
      expect(midExpandRect.height, 44);
      expect(midExpandRect.width, greaterThan(88));
      expect(midExpandRect.width, lessThan(176));
      expect(midExpandRect.right, closeTo(initialRect.right, 0.2));
      expect(midExpandRect.left, lessThan(initialRect.left));
      expect(
        find.descendant(of: barFinder, matching: find.byType(ImageFiltered)),
        findsWidgets,
      );

      // Attempting to tap the old 'new-folder' slot while outgoing blur/fade runs
      // must NOT trigger the stale browse callback (the incoming 'delete' slot
      // there is also disabled).
      await tester.tapAt(
        Offset(initialRect.left + 22, initialRect.center.dy),
      );
      await tester.pump();
      expect(newFolderTaps, 0);

      // Also verify an intermediate tap on 'close' rapidly reverses from the
      // current mid-flight width without snapping to 88 or 176.
      final widthBeforeReverse = tester.getSize(barFinder).width;
      await tester.tap(find.byTooltip('退出编辑'));
      await tester.pump();
      expect(closeTaps, 1);
      final widthAtReverseStart = tester.getSize(barFinder).width;
      expect((widthAtReverseStart - widthBeforeReverse).abs(), lessThan(2.0));

      // Reverse progresses back toward 88pt anchored on right.
      await tester.pump(const Duration(milliseconds: 90));
      final reversingRect = tester.getRect(barFinder);
      expect(reversingRect.width, greaterThan(88));
      expect(reversingRect.width, lessThan(widthBeforeReverse));
      expect(reversingRect.right, closeTo(initialRect.right, 0.2));

      await tester.pumpAndSettle();
      expect(tester.getSize(barFinder), const Size(88, 44));
      expect(tester.getRect(barFinder).right, closeTo(initialRect.right, 0.2));

      // Expand fully and verify settled 176pt width + same-set enabled/symbol updates
      // stay steady without restarting transition overlays.
      await tester.tapAt(oldEditCenter);
      await tester.pumpAndSettle();
      expect(tester.getSize(barFinder), const Size(176, 44));
      expect(tester.getRect(barFinder).right, closeTo(initialRect.right, 0.2));

      setHostState(() {
        deleteEnabled = true;
        reorder = true;
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getSize(barFinder), const Size(176, 44));
      expect(
        find.descendant(of: barFinder, matching: find.byType(ImageFiltered)),
        findsNothing,
      );
      final deleteButton = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, CupertinoIcons.trash),
      );
      expect(deleteButton.onPressed, isNotNull);

      // Collapse back 176 -> 88 and verify width continuity across the 320ms
      // icon-fade completion boundary (no sudden snap to 88pt).
      await tester.tap(find.byTooltip('退出编辑'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 304));
      final wBeforeBoundary = tester.getSize(barFinder).width;
      await tester.pump(const Duration(milliseconds: 16));
      final wAtBoundary = tester.getSize(barFinder).width;
      await tester.pump(const Duration(milliseconds: 16));
      final wAfterBoundary = tester.getSize(barFinder).width;
      expect(wAtBoundary, greaterThan(88));
      expect(wAfterBoundary, greaterThanOrEqualTo(88));
      expect((wBeforeBoundary - wAtBoundary).abs(), lessThan(2.0));
      expect((wAtBoundary - wAfterBoundary).abs(), lessThan(2.0));
      expect(wAfterBoundary, lessThanOrEqualTo(wAtBoundary));

      await tester.pumpAndSettle();
      expect(tester.getSize(barFinder), const Size(88, 44));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'AppleGlassActions respects disableAnimations, leaves opt-out callers unchanged, and reuses one native platform view',
    (tester) async {
      final prevPlatformViews = appleGlassPlatformViews;
      addTearDown(() => appleGlassPlatformViews = prevPlatformViews);

      // 1) Reduced motion & default opt-out behavior (fallback path).
      appleGlassPlatformViews = false;
      var editing = false;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: StatefulBuilder(
              builder:
                  (context, setState) => Scaffold(
                    appBar: AppBar(
                      actions: [
                        AppleGlassActions(
                          key: const ValueKey('opt-out-bar'),
                          actions: _browseActions(onEdit: () {}),
                        ),
                        AppleGlassActions(
                          key: const ValueKey('reduce-motion-bar'),
                          animateChanges: true,
                          actions:
                              editing
                                  ? _editActions(
                                    onClose:
                                        () => setState(() => editing = false),
                                  )
                                  : _browseActions(
                                    onEdit:
                                        () => setState(() => editing = true),
                                  ),
                        ),
                      ],
                    ),
                  ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        tester.getSize(find.byKey(const ValueKey('opt-out-bar'))),
        const Size(88, 44),
      );
      final bar = find.byKey(const ValueKey('reduce-motion-bar'));
      expect(tester.getSize(bar), const Size(88, 44));

      await tester.tap(
        find.descendant(of: bar, matching: find.byTooltip('编辑书架')),
      );
      await tester.pump();
      expect(tester.getSize(bar), const Size(176, 44));
      expect(
        find.descendant(of: bar, matching: find.byType(ImageFiltered)),
        findsNothing,
      );

      // 2) Platform view path: single UiKitView lifecycle + stale action guard.
      appleGlassPlatformViews = true;
      var createCount = 0;
      var createdId = 0;
      final updateConfigs = <Map<Object?, Object?>>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      Future<void> handleMethodCall(MethodCall call, int id) async {
        if (call.method == 'update') {
          updateConfigs.add(Map<Object?, Object?>.from(call.arguments as Map));
        }
      }

      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          createCount++;
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          createdId = args['id'] as int;
          messenger.setMockMethodCallHandler(
            MethodChannel('litetale/apple_glass/$createdId'),
            (channelCall) => handleMethodCall(channelCall, createdId),
          );
          return 0;
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
        if (createdId != 0) {
          messenger.setMockMethodCallHandler(
            MethodChannel('litetale/apple_glass/$createdId'),
            null,
          );
        }
      });

      var nativeEditing = false;
      var staleBrowseFired = 0;
      var liveCloseFired = 0;
      late StateSetter setNativeState;

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: StatefulBuilder(
            builder: (context, setState) {
              setNativeState = setState;
              return Scaffold(
                appBar: AppBar(
                  actions: [
                    AppleGlassActions(
                      key: const ValueKey('native-animated-bar'),
                      animateChanges: true,
                      actions:
                          nativeEditing
                              ? _editActions(
                                onClose: () {
                                  liveCloseFired++;
                                  setState(() => nativeEditing = false);
                                },
                              )
                              : _browseActions(
                                onEdit: () {
                                  staleBrowseFired++;
                                  setState(() => nativeEditing = true);
                                },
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
      expect(createCount, 1);

      // Signal native attachment ready (`ready`), then flip to editing.
      final codec = const StandardMethodCodec();
      await messenger.handlePlatformMessage(
        'litetale/apple_glass/$createdId',
        codec.encodeMethodCall(const MethodCall('ready')),
        (_) {},
      );
      await tester.pumpAndSettle();

      setNativeState(() => nativeEditing = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(createCount, 1);
      expect(updateConfigs, isNotEmpty);
      expect(updateConfigs.last['animateActions'], isTrue);
      expect((updateConfigs.last['actions'] as List).length, 4);

      // A stale 'edit' action arriving asynchronously after entering editing
      // must NOT fire old browse logic.
      await messenger.handlePlatformMessage(
        'litetale/apple_glass/$createdId',
        codec.encodeMethodCall(
          const MethodCall('action', <String, Object?>{'action': 'edit'}),
        ),
        (_) {},
      );
      expect(staleBrowseFired, 0);

      // Tapping live 'close' action works cleanly and still keeps the same single view.
      await messenger.handlePlatformMessage(
        'litetale/apple_glass/$createdId',
        codec.encodeMethodCall(
          const MethodCall('action', <String, Object?>{'action': 'close'}),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(liveCloseFired, 1);
      expect(createCount, 1);
      expect((updateConfigs.last['actions'] as List).length, 2);
      expect(
        tester.getSize(find.byKey(const ValueKey('native-animated-bar'))),
        const Size(88, 44),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'BookshelfPage preserves browse/edit functionality with right-anchored expanding toolbar and rapid exit cancellation',
    (tester) async {
      final prevSource = activeSource.value;
      final prevShelf = bookshelfSelectedSource.value;
      final prevComicMode = ComicWorkspaceController.instance.comicModeActive.value;
      addTearDown(() {
        activeSource.value = prevSource;
        bookshelfSelectedSource.value = prevShelf;
        ComicWorkspaceController.instance.setComicMode(prevComicMode);
      });
      activeSource.value = SourceId.lnovel;
      bookshelfSelectedSource.value = SourceId.lnovel.name;
      ComicWorkspaceController.instance.setComicMode(false);
      final prevPlatformViews = appleGlassPlatformViews;
      appleGlassPlatformViews = false;
      addTearDown(() => appleGlassPlatformViews = prevPlatformViews);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var storage = '';
      final organization = BookshelfOrganization(
        read: () async => storage,
        write: (value) async => storage = value,
      );
      final cubit = BookshelfCubit(
        organization: organization,
        localSources: () => [SourceId.lnovel],
        loadLocal:
            (_) async => [
              _localBook('lnv:1', '第一本书'),
              _localBook('lnv:2', '第二本书'),
            ],
        loadUnread: (_) async => {},
      )..setWenku8Enabled(false);
      addTearDown(cubit.close);
      await organization.load();
      await cubit.loadLocalShelves();

      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: const BookshelfPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final barFinder = find.byType(AppleGlassActions);
      final browseRect = tester.getRect(barFinder);
      expect(browseRect.size, const Size(132, 44));

      expect(find.byTooltip('本地阅读'), findsOneWidget);

      // Long pressing a non-Wenku8 cover must use the same toolbar animation.
      final first = find.widgetWithText(BookshelfTile, '第一本书');
      await tester.longPress(first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      final expandingRect = tester.getRect(barFinder);
      expect(tester.widget<BookshelfTile>(first).selected, isTrue);
      expect(expandingRect.width, greaterThan(132));
      expect(expandingRect.width, lessThan(176));
      expect(expandingRect.right, closeTo(browseRect.right, 0.2));

      // Rapid close mid-flight cancels editing cleanly without jump or error.
      await tester.tap(find.byTooltip('退出编辑'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.getSize(barFinder), const Size(132, 44));

      // Re-enter editing, settle, verify multi-select + delete enable state + reorder switch.
      await tester.tap(find.byTooltip('编辑书架'));
      await tester.pumpAndSettle();
      expect(tester.getSize(barFinder), const Size(176, 44));

      final deleteDisabled = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, CupertinoIcons.trash),
      );
      expect(deleteDisabled.onPressed, isNull);

      await tester.tap(find.widgetWithText(BookshelfTile, '第一本书'));
      await tester.pumpAndSettle();
      final deleteEnabled = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, CupertinoIcons.trash),
      );
      expect(deleteEnabled.onPressed, isNotNull);

      await tester.tap(find.byTooltip('切换到拖动排序'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('切换到多选'), findsOneWidget);

      await tester.tap(find.byTooltip('退出编辑'));
      await tester.pumpAndSettle();
      expect(tester.getSize(barFinder), const Size(132, 44));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
