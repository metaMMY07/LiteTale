import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/reader_background_cubit.dart';
import 'package:wild/cubits/reader_curl_cubit.dart';
import 'package:wild/cubits/volume_control_cubit.dart';
import 'package:wild/pages/novel/bottom_bar_height_cubit.dart';
import 'package:wild/pages/novel/font_size_cubit.dart';
import 'package:wild/pages/novel/font_weight_cubit.dart';
import 'package:wild/widgets/reader_settings_binding.dart';
import 'package:wild/pages/novel/left_padding_cubit.dart';
import 'package:wild/pages/novel/line_height_cubit.dart';
import 'package:wild/pages/novel/paragraph_spacing_cubit.dart';
import 'package:wild/pages/novel/reader_type_cubit.dart';
import 'package:wild/pages/novel/right_padding_cubit.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/pages/novel/top_bar_height_cubit.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/reader_settings_panel.dart';
import 'package:wild/widgets/wavy_slider_track_shape.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('ReaderUIQA')..addFont(
      rootBundle.load('lib/assets/fonts/LXGWNeoZhiSongPlus.ttf'),
    )).load();
    await (FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  testWidgets('scrub previews freely and commits exactly once on release', (
    tester,
  ) async {
    final seeks = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderPageScrubber(
            index: 3,
            count: 100,
            revision: 'chapter-a',
            onSeek: seeks.add,
          ),
        ),
      ),
    );
    final slider = tester.widget<AppSlider>(
      find.byKey(const ValueKey('reader-page-scrubber')),
    );
    slider.onChangeStart!(3);
    slider.onChanged!(20);
    slider.onChanged!(55);
    await tester.pump();
    expect(seeks, isEmpty);
    expect(find.text('本章 56/100'), findsOneWidget);
    slider.onChangeEnd!(55);
    await tester.pump();
    expect(seeks, [55]);
  });
  testWidgets(
    'non-iOS scrubber smoothly animates snap-back on fractional release',
    (tester) async {
      var pageIndex = 5;
      final seeks = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder:
                  (context, setState) => ReaderPageScrubber(
                    index: pageIndex,
                    count: 9,
                    revision: 'chapter-snap',
                    onSeek: (target) {
                      seeks.add(target);
                      setState(() => pageIndex = target);
                    },
                  ),
            ),
          ),
        ),
      );
      final slider = tester.widget<AppSlider>(
        find.byKey(const ValueKey('reader-page-scrubber')),
      );
      slider.onChangeStart!(5.0);
      slider.onChanged!(5.4);
      await tester.pump();
      expect(find.text('本章 6/9'), findsOneWidget);

      slider.onChangeEnd!(5.4);
      await tester.pump();
      expect(seeks, [5]);
      expect(find.text('本章 6/9'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 110));
      final midValue =
          tester
              .widget<AppSlider>(
                find.byKey(const ValueKey('reader-page-scrubber')),
              )
              .value;
      expect(midValue, greaterThan(5.0));
      expect(midValue, lessThan(5.4));

      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AppSlider>(
              find.byKey(const ValueKey('reader-page-scrubber')),
            )
            .value,
        closeTo(5.0, 0.001),
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'iOS scrubber still syncs native slider when releasing onto same page',
    (tester) async {
      final previousGlass = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final createdIds = <int>[];
      final createdParams = <int, Map<Object?, Object?>>{};
      final sliderUpdates = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          final id = args['id'] as int;
          createdIds.add(id);
          final encoded = args['params'];
          final data = switch (encoded) {
            final ByteData value => value,
            final Uint8List value => ByteData.sublistView(value),
            _ => null,
          };
          final params =
              data == null
                  ? const <Object?, Object?>{}
                  : Map<Object?, Object?>.from(
                    const StandardMessageCodec().decodeMessage(data) as Map,
                  );
          createdParams[id] = params;
          messenger.setMockMethodCallHandler(
            MethodChannel('litetale/apple_glass/$id'),
            (methodCall) async {
              if (methodCall.method == 'update' && params['kind'] == 'slider') {
                sliderUpdates.add(
                  Map<Object?, Object?>.from(methodCall.arguments as Map),
                );
              }
              return null;
            },
          );
        }
        return null;
      });
      addTearDown(() {
        appleGlassPlatformViews = previousGlass;
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
        for (final id in createdIds) {
          messenger.setMockMethodCallHandler(
            MethodChannel('litetale/apple_glass/$id'),
            null,
          );
        }
      });

      final seeks = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderPageScrubber(
              index: 5,
              count: 9,
              revision: 'ios-snap',
              onSeek: seeks.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final sliderId =
          createdParams.entries
              .firstWhere((entry) => entry.value['kind'] == 'slider')
              .key;
      final sliderWidget = tester.widget<AppleGlassSlider>(
        find.byType(AppleGlassSlider),
      );
      final rev = Object.hash(
        sliderWidget.min,
        sliderWidget.max,
        sliderWidget.interactionRevision,
      );
      Future<void> send(String action, double value) => messenger
          .handlePlatformMessage(
            'litetale/apple_glass/$sliderId',
            const StandardMethodCodec().encodeMethodCall(
              MethodCall('action', {
                'action': action,
                'value': value,
                'revision': rev,
              }),
            ),
            (_) {},
          );
      sliderUpdates.clear();
      await send('start', 5.0);
      await send('change', 5.38);
      await send('end', 5.38);
      await tester.pump();
      expect(seeks, [5]);
      expect(sliderUpdates, isNotEmpty);
      expect(sliderUpdates.last['value'], 5.0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('ReaderSettingSlider allows exact numeric input by tapping value', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final saved = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: iosGlassTheme(Brightness.light),
        home: Scaffold(
          body: ReaderSettingSlider(
            icon: Icons.text_fields,
            title: '字号',
            description: '小说正文的文字大小',
            value: 24,
            min: 10,
            max: 40,
            onSaved: (v) async => saved.add(v),
          ),
        ),
      ),
    );
    await tester.tap(find.text('24 点'));
    await tester.pumpAndSettle();
    expect(find.text('设置字号'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('numeric-setting-input')),
        matching: find.byType(EditableText),
      ),
      '31',
    );
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(saved, [31.0]);
    expect(tester.takeException(), isNull);
  });
  testWidgets('a stale scrub cannot seek a different chapter', (tester) async {
    final seeks = <int>[];
    Widget app(String chapter) => MaterialApp(
      home: Scaffold(
        body: ReaderPageScrubber(
          index: 0,
          count: 30,
          revision: chapter,
          onSeek: seeks.add,
        ),
      ),
    );
    await tester.pumpWidget(app('a'));
    final old = tester.widget<AppSlider>(
      find.byKey(const ValueKey('reader-page-scrubber')),
    );
    old.onChangeStart!(0);
    old.onChanged!(20);
    await tester.pumpWidget(app('b'));
    old.onChangeEnd!(20);
    expect(seeks, isEmpty);
  });
  testWidgets(
    'the Android wave repaints in playback and stops with reduced motion',
    (tester) async {
      final state = ValueNotifier((playing: true, reduceMotion: false));
      addTearDown(state.dispose);
      const key = ValueKey('wave-capture');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ValueListenableBuilder(
                valueListenable: state,
                builder:
                    (context, value, _) => MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(disableAnimations: value.reduceMotion),
                      child: RepaintBoundary(
                        key: key,
                        child: SizedBox(
                          width: 320,
                          child: WavySlider(
                            flowing: value.playing,
                            child: Slider(value: .6, onChanged: (_) {}),
                          ),
                        ),
                      ),
                    ),
              ),
            ),
          ),
        ),
      );

      Future<List<int>> pixels() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(key),
        );
        return (await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final bytes =
                (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
            return bytes.buffer.asUint8List();
          } finally {
            image.dispose();
          }
        }))!;
      }

      final initial = await pixels();
      await tester.pump(const Duration(milliseconds: 210));
      expect(listEquals(initial, await pixels()), isFalse);

      state.value = (playing: false, reduceMotion: false);
      await tester.pump();
      final paused = await pixels();
      await tester.pump(const Duration(milliseconds: 210));
      expect(listEquals(paused, await pixels()), isTrue);

      state.value = (playing: true, reduceMotion: true);
      await tester.pump();
      final reduced = await pixels();
      await tester.pump(const Duration(milliseconds: 210));
      expect(listEquals(reduced, await pixels()), isTrue);
    },
  );

  testWidgets('one-page chapters disable the scrub without invalid ranges', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderPageScrubber(
            index: 0,
            count: 1,
            revision: 'single',
            onSeek: (_) => fail('single page seek'),
          ),
        ),
      ),
    );
    expect(tester.widget<AppSlider>(find.byType(AppSlider)).onChanged, isNull);
    expect(find.text('本章 1/1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('typography saves only once after release', (tester) async {
    final saves = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderSettingSlider(
            icon: Icons.text_fields,
            title: '字号',
            description: '正文大小',
            value: 18,
            min: 10,
            max: 40,
            onSaved: (v) async => saves.add(v),
          ),
        ),
      ),
    );
    final slider = tester.widget<AppSlider>(find.byType(AppSlider));
    slider.onChanged!(20);
    slider.onChanged!(24);
    expect(saves, isEmpty);
    slider.onChangeEnd!(24);
    await tester.pumpAndSettle();
    expect(saves, [24]);
  });

  testWidgets('typography exposes the persistent 100–900 weight row', (
    tester,
  ) async {
    await tester.pumpWidget(
      providers(
        MaterialApp(
          home: Scaffold(
            body: ReaderSettingsPanel(
              section: ReaderSettingsSection.typography,
            ),
          ),
        ),
      ),
    );
    final row = find.byKey(const ValueKey('reader-font-weight'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.textContaining('字重')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.textContaining('400')),
      findsWidgets,
    );
  });

  testWidgets(
    'iOS settings sheet expands with its list and keeps the reader below it',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.binding.setSurfaceSize(const Size(402, 874));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        providers(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder:
                    (context) => TextButton(
                      onPressed: () => showReaderSettingsPanel(context),
                      child: const Text('打开阅读设置'),
                    ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开阅读设置'));
      await tester.pumpAndSettle();
      final before = tester.getRect(find.byType(ReaderSettingsPanel));
      expect(before.height, greaterThan(350));
      expect(before.height, lessThan(700));
      await tester.drag(
        find.byType(ReaderSettingsPanel),
        const Offset(0, -210),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(ReaderSettingsPanel)).height,
        greaterThan(before.height),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('native slider phases preview, commit and cancel separately', (
    tester,
  ) async {
    final events = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppleGlassSlider(
            value: 18,
            min: 10,
            max: 40,
            divisions: 30,
            onChangeStart: (v) => events.add('start:$v'),
            onChanged: (v) => events.add('change:$v'),
            onChangeEnd: (v) => events.add('end:$v'),
            onChangeCancel: () => events.add('cancel'),
          ),
        ),
      ),
    );
    final dynamic bridge = tester.widget(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == '_AppleChrome'),
    );
    bridge.onAction('start', 18.0);
    bridge.onAction('change', 20.4);
    bridge.onAction('end', 20.4);
    bridge.onAction('cancel', null);
    expect(events, ['start:18.0', 'change:20.0', 'end:20.0', 'cancel']);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final size in [
      const Size(402, 874),
      const Size(1200, 800),
      const Size(320, 700),
    ]) {
      testWidgets(
        '$platform grouped settings fit $size and retain platform controls',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final boundary = GlobalKey();
          await tester.pumpWidget(
            providers(
              MaterialApp(
                theme: (platform == TargetPlatform.iOS
                        ? iosGlassTheme(Brightness.dark)
                        : ThemeData(
                          platform: platform,
                          brightness: Brightness.dark,
                          useMaterial3: true,
                          colorScheme: ColorScheme.fromSeed(
                            seedColor: Colors.pink,
                            brightness: Brightness.dark,
                          ),
                        ))
                    .copyWith(
                      textTheme:
                          ThemeData(
                            brightness: Brightness.dark,
                            fontFamily: 'ReaderUIQA',
                          ).textTheme,
                    ),
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(size.width == 320 ? 1.8 : 1),
                  ),
                  child: Scaffold(
                    body: RepaintBoundary(
                      key: boundary,
                      child: const ReaderSettingsPanel(),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('排版'), findsOneWidget);
          expect(find.text('字号'), findsOneWidget);
          if (platform == TargetPlatform.iOS) {
            expect(find.byType(AppleGlassSlider), findsWidgets);
            // Desktop tests use the fallback; UIKit rendering is device-only.
            expect(find.byType(CupertinoSlider), findsWidgets);
          } else {
            expect(find.byType(Slider), findsWidgets);
          }
          expect(tester.takeException(), isNull);
          if (size.width == 402) {
            await tester.runAsync(() async {
              final image = await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                'build/qa/reader-1.2.1-20261103/settings-${platform.name}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
  }
}

Widget providers(Widget child) => MultiBlocProvider(
  providers: [
    BlocProvider(create: (_) => FontSizeCubit()),
    BlocProvider(create: (_) => FontWeightCubit()),
    BlocProvider(create: (_) => LineHeightCubit()),
    BlocProvider(create: (_) => ParagraphSpacingCubit()),
    BlocProvider(create: (_) => TopBarHeightCubit()),
    BlocProvider(create: (_) => BottomBarHeightCubit()),
    BlocProvider(create: (_) => LeftPaddingCubit()),
    BlocProvider(create: (_) => RightPaddingCubit()),
    BlocProvider(create: (_) => ReaderTypeCubit()),
    BlocProvider(create: (_) => ThemeCubit()),
    BlocProvider(create: (_) => ReaderBackgroundCubit()),
    BlocProvider(
      create: (_) => ReaderCurlCubit(read: () async => '', write: (_) async {}),
    ),
    BlocProvider(
      create: (_) => VolumeControlCubit(supported: true, write: (_) async {}),
    ),
  ],
  child: child,
);
