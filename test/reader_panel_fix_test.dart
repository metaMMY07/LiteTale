import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/reader_curl_cubit.dart';
import 'package:wild/pages/novel/font_size_cubit.dart';
import 'package:wild/pages/novel/reader_type_cubit.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/src/rust/wenku8/models.dart' show NovelInfo;
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_details_view.dart';
import 'package:wild/widgets/ios_app_dock.dart';
import 'package:wild/widgets/reader_chapter_sheet.dart';
import 'package:wild/widgets/reader_settings_binding.dart';
import 'package:wild/sources/book_source.dart';
import 'reader_controls_test.dart' show providers;
import 'book_cover_details_test.dart' show info, volumes;

class _Size extends FontSizeCubit {
  final values = <double>[];
  Completer<void>? wait;
  @override
  Future<void> updateFontSize(double value) async {
    values.add(value);
    await wait?.future;
    emit(value);
  }
}

void main() {
  testWidgets('every native setting has its own label and validated identity', (
    tester,
  ) async {
    late ReaderSettingsBinding binding;
    final size = _Size();
    final preferences = SettingsPreferencesCubit(write: (_) async {});
    addTearDown(preferences.close);
    var layouts = 0;
    await tester.pumpWidget(
      providers(
        MaterialApp(
          home: BlocProvider<FontSizeCubit>.value(
            value: size,
            child: Builder(
              builder: (context) {
                binding = ReaderSettingsBinding(
                  context,
                  footerPreferences: preferences,
                  onLayoutChanged: () async {
                    layouts++;
                  },
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    await binding.pageEffect.setEffect(ReaderPageEffect.nativeCurl);
    final rows =
        (binding.snapshot()['sections'] as List)
            .cast<Map>()
            .expand((s) => s['rows'] as List)
            .cast<Map>()
            .toList();
    expect(
      rows.map((r) => r['title']),
      containsAll(['字号', '行高', '段间距', '左侧留白', '右侧留白', '上边距', '下边距']),
    );
    expect(rows.map((r) => r['id']).toSet().length, rows.length);
    expect(rows.every((r) => (r['description'] as String).isEmpty), true);
    expect(rows.singleWhere((r) => r['id'] == 'size')['unit'], '点');
    expect(rows.singleWhere((r) => r['id'] == 'line')['unit'], '倍');
    final weightRow = rows.singleWhere((r) => r['id'] == 'weight');
    expect(weightRow['min'], 100);
    expect(weightRow['max'], 900);
    expect(weightRow['step'], 100);
    expect(weightRow['value'], 400);
    expect(weightRow['unit'], '');
    final turnRow = rows.singleWhere((r) => r['id'] == 'pageEffect');
    expect(turnRow['value'], '平移');
    expect(turnRow['choices'], ['平移', '纸页翻动', '覆盖', '渐隐', '无动画']);
    for (final event in [
      {'id': 'size', 'value': double.nan},
      {'id': 'size', 'value': '24'},
      {'id': 'mode', 'value': 'unsupported'},
      {'id': 'pageEffect', 'value': '原有仿真'},
      {'id': 'volume', 'value': 1},
      {'id': 'readerFooter', 'value': 1},
      {'id': 'lightBackground', 'value': -1},
      {'id': 'missing', 'value': 24},
    ]) {
      expect(await binding.change(event), isEmpty);
    }
    expect(size.values, isEmpty);
    expect(layouts, 0);
    final footer = rows.singleWhere((row) => row['id'] == 'readerFooter');
    expect(footer['kind'], 'toggle');
    expect(footer['value'], true);
    final changedFooter = await binding.change({
      'id': 'readerFooter',
      'value': false,
    });
    expect(changedFooter['configuration'], isA<Map>());
    expect(preferences.state.showReaderFooter, false);
    expect(layouts, 0);
    final effect = await binding.change({'id': 'pageEffect', 'value': '纸页翻动'});
    expect(effect['configuration'], isA<Map>());
    expect(binding.pageEffect.state, ReaderPageEffect.paper);
    await binding.type.updateType(ReaderType.html);
    expect(await binding.change({'id': 'pageEffect', 'value': '覆盖'}), isEmpty);
    expect(binding.pageEffect.state, ReaderPageEffect.paper);
    expect(layouts, 0);
    final reply = await binding.change({'id': 'size', 'value': 100});
    expect(size.values, [40]);
    expect(reply['configuration'], isA<Map>());
    expect(layouts, 1);
    final lineReply = await binding.change({'id': 'line', 'value': 1.54});
    expect(lineReply['configuration'], isA<Map>());
    expect(binding.line.state, 1.5);
    expect(layouts, 2);
    size.wait = Completer<void>();
    final pending = binding.change({'id': 'size', 'value': 23.2});
    expect(await binding.change({'id': 'size', 'value': 30}), isEmpty);
    size.wait!.complete();
    await pending;
    expect(size.values, [40, 23]);
    expect(layouts, 3);
  });

  testWidgets(
    'native modal back removes only its route and isolates stale events',
    (tester) async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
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
      late BuildContext reader;
      var changes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              reader = context;
              return const Scaffold(body: Text('reader remains'));
            },
          ),
        ),
      );
      final future = AppleReaderPanel.show(
        reader,
        configuration: () => {'title': '排版'},
        onChange: (_) async {
          changes++;
          return {};
        },
      );
      await tester.pumpAndSettle();
      expect(ModalRoute.of(reader)!.isCurrent, false);
      final firstId =
          (calls.singleWhere((c) => c.method == 'present').arguments
              as Map)['session'];
      Navigator.of(reader).pop();
      await tester.pumpAndSettle();
      expect(await future, null);
      expect(ModalRoute.of(reader)!.isCurrent, true);
      expect(calls.last.method, 'dismiss');
      final second = AppleReaderPanel.show(
        reader,
        configuration: () => {'title': '目录'},
      );
      await tester.pumpAndSettle();
      await messenger.handlePlatformMessage(
        'litetale/reader_panel',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('dismissed', {'session': firstId}),
        ),
        (_) {},
      );
      await tester.pump();
      expect(ModalRoute.of(reader)!.isCurrent, false);
      expect(changes, 0);
      final secondId =
          (calls.lastWhere((c) => c.method == 'present').arguments
              as Map)['session'];
      await messenger.handlePlatformMessage(
        'litetale/reader_panel',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('dismissed', {
            'session': secondId,
            'selection': {'id': '1:0'},
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(await second, {'id': '1:0'});
      expect(ModalRoute.of(reader)!.isCurrent, true);
      expect(tester.takeException(), null);
    },
  );

  testWidgets('bookmark contents stay in the centre of its glass frame', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookDetailsView(
            info: info,
            volumes: volumes,
            source: SourceId.wenku8,
            inShelf: true,
            onBookmark: () async {},
            onComments: () {},
            onRead: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    final frame = tester.getRect(find.byKey(const ValueKey('detail-bookmark')));
    final readButton = find.byKey(const ValueKey('detail-read'));
    final read = tester.getRect(readButton);
    final icon = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('detail-bookmark')),
        matching: find.byType(Icon),
      ),
    );
    expect((frame.center - icon.center).distance, lessThan(.01));
    expect(frame.size, const Size(56, 56));
    expect(read.top, frame.top);
    expect(read.bottom, frame.bottom);
    expect(
      find.descendant(of: readButton, matching: find.byType(AppleGlassSurface)),
      findsNothing,
    );
    final bookmarkGlass = tester.widget<AppleGlassButton>(
      find.descendant(
        of: find.byKey(const ValueKey('detail-bookmark')),
        matching: find.byType(AppleGlassButton),
      ),
    );
    expect(bookmarkGlass.tint, isNotNull);
    expect(bookmarkGlass.foreground, isNotNull);
    expect(bookmarkGlass.keepGlassInSheets, isTrue);
    final play = tester.getRect(
      find.descendant(
        of: readButton,
        matching: find.byIcon(CupertinoIcons.play_fill),
      ),
    );
    expect(play.center.dy, closeTo(read.center.dy, .01));
    expect(
      tester.getRect(
        find.descendant(of: readButton, matching: find.byType(CupertinoButton)),
      ),
      read,
    );
    expect(find.text('书评'), findsNothing);
    expect(tester.takeException(), null);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'detail bookmark keeps live glass while the introduction sheet is up',
    (tester) async {
      final previousGlass = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (_) async => null,
      );
      addTearDown(() {
        appleGlassPlatformViews = previousGlass;
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      });
      const book = NovelInfo(
        title: '通用小说',
        author: '',
        status: '',
        finUpdate: '',
        imgUrl: '',
        introduce: '这是小说简介。',
        tags: [],
        heat: '',
        trending: '',
        isAnimated: false,
      );
      final dock = IosDockController();
      addTearDown(dock.dispose);
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [dock],
          builder:
              (context, child) =>
                  IosAppDockHost(controller: dock, child: child!),
          home: Scaffold(
            body: BookDetailsView(
              info: book,
              volumes: volumes,
              source: SourceId.bili,
              inShelf: true,
              onBookmark: () async {},
              onRead: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bookmark = find.byKey(const ValueKey('detail-bookmark'));
      final native = find.descendant(
        of: bookmark,
        matching: find.byType(UiKitView),
      );
      expect(native, findsOneWidget);
      final live = tester.widget<UiKitView>(native);
      expect((live.creationParams as Map)['keepGlassInSheets'], isTrue);
      final intro = find.byKey(const ValueKey('detail-introduction'));
      await tester.ensureVisible(intro);
      await tester.pumpAndSettle();
      await tester.tap(intro);
      await tester.pumpAndSettle();

      expect(find.byType(ModalBarrier), findsWidgets);
      expect(tester.widget<UiKitView>(native), same(live));
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      final gate = tester.widget<IgnorePointer>(
        find.ancestor(of: native, matching: find.byType(IgnorePointer)).first,
      );
      expect(gate.ignoring, isTrue);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
      appleGlassPlatformViews = previousGlass;
    },
  );

  testWidgets(
    'directory list shares its sheet scroll controller and selection is explicit',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      var selected = '';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderChapterPanel(
              volumes: volumes,
              currentAid: 'bili:1',
              currentCid: 'two',
              scrollController: controller,
              onSelect: (c) => selected = c.cid,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<ListView>(find.byType(ListView)).controller,
        same(controller),
      );
      expect(selected, '');
      await tester.tap(find.text('第一章'));
      expect(selected, 'one');
      expect(tester.takeException(), null);
    },
  );
}
