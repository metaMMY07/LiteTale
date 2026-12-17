import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/font_settings_cubit.dart';
import 'package:wild/cubits/reader_curl_cubit.dart';
import 'package:wild/pages/novel/html_reader_page.dart';
import 'package:wild/pages/novel/reader_cubit.dart';
import 'package:wild/pages/novel/reader_page.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as api;
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_cover_view.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/reader_settings_binding.dart';
import 'package:wild/widgets/reader_settings_panel.dart';

import 'paginated_reader_requests_test.dart' show info;
import 'reader_controls_test.dart' show providers;

class _ReaderTapSource implements BookSource {
  _ReaderTapSource([this.content]);
  final String? content;

  @override
  SourceId get id => SourceId.lnovel;

  @override
  Future<SourceChapter> chapter(String bookId, String chapterId) async =>
      SourceChapter(
        content ?? List.filled(100, '这是阅读点击区的离线测试内容。' * 10).join('\n'),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const image = '<!--image-->test://illustration<!--image-->';

  testWidgets(
    'the reader menu switch persists both footer visibility states',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final old = api.bookSources[SourceId.lnovel]!;
      api.bookSources[SourceId.lnovel] = _ReaderTapSource();
      addTearDown(() => api.bookSources[SourceId.lnovel] = old);
      const aid = 'lnv:footer-visibility';
      var stored = '{"version":1}';
      final preferences = SettingsPreferencesCubit(
        read: () async => stored,
        write: (value) async => stored = value,
      );
      addTearDown(preferences.close);
      await preferences.initialize();
      await tester.pumpWidget(
        providers(
          BlocProvider.value(
            value: preferences,
            child: BlocProvider(
              create: (_) => FontSettingsCubit(),
              child: MaterialApp(
                home: ReaderPage(
                  aid: aid,
                  cid: 'a',
                  initialTitle: '正文',
                  initialPage: 1,
                  novelInfo: info,
                  volumes: const [
                    Volume(
                      id: 'v',
                      title: '卷',
                      chapters: [
                        Chapter(aid: aid, cid: 'a', title: '正文', url: ''),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final clock = find.byKey(const ValueKey('reader-clock'));
      final progress = find.byKey(const ValueKey('reader-page-number'));
      expect(clock, findsOneWidget);
      expect(progress, findsOneWidget);
      final cubit =
          tester.element(find.byType(ReaderCoverView)).read<ReaderCubit>();
      final loaded = cubit.state as ReaderLoaded;
      await tester.tapAt(const Offset(200, 300));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reader-settings')));
      await tester.pumpAndSettle();

      final panel = find.byType(ReaderSettingsPanel);
      final toggle = find.byKey(const ValueKey('reader-footer-setting'));
      await tester.scrollUntilVisible(
        toggle,
        260,
        scrollable: find.descendant(
          of: panel,
          matching: find.byType(Scrollable),
        ),
      );
      expect(tester.widget<AppSwitch>(toggle).value, true);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<AppSwitch>(toggle).value, false);
      expect(clock, findsNothing);
      expect(progress, findsNothing);
      final restored = SettingsPreferencesCubit(read: () async => stored);
      addTearDown(restored.close);
      await restored.initialize();
      expect(restored.state.showReaderFooter, false);
      expect((cubit.state as ReaderLoaded).pages, same(loaded.pages));
      expect(
        (cubit.state as ReaderLoaded).currentPageIndex,
        loaded.currentPageIndex,
      );

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(clock, findsOneWidget);
      expect(progress, findsOneWidget);
      await restored.initialize();
      expect(restored.state.showReaderFooter, true);
      Navigator.of(tester.element(panel)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(ReaderPageScrubber), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final source in [SourceId.lnovel, SourceId.localEpub]) {
    testWidgets(
      'iOS ${source.name} uses the shared paper effect and keeps its portrait tap zones',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final old = api.bookSources[source]!;
        api.bookSources[source] = _ReaderTapSource();
        addTearDown(() => api.bookSources[source] = old);

        final local = source == SourceId.localEpub;
        final aid = local ? 'epub:${'a' * 64}' : 'lnv:tap-zones-fixture';
        const cid = 'a';
        await tester.pumpWidget(
          providers(
            BlocProvider(
              create: (_) => FontSettingsCubit(),
              child: MaterialApp(
                home: ReaderPage(
                  aid: aid,
                  cid: cid,
                  initialTitle: '正文',
                  initialPage: 1,
                  novelInfo: info,
                  volumes: [
                    Volume(
                      id: 'v',
                      title: '卷',
                      chapters: [
                        Chapter(aid: aid, cid: cid, title: '正文', url: ''),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(ReaderCoverView));
        final cubit = context.read<ReaderCubit>();
        final pageEffect = context.read<ReaderCurlCubit>();
        ReaderLoaded loaded() => cubit.state as ReaderLoaded;
        expect(loaded().currentPageIndex, 1);

        await pageEffect.setEffect(ReaderPageEffect.nativeCurl);
        await tester.pump();
        expect(
          tester.widget<ReaderCoverView>(find.byType(ReaderCoverView)).effect,
          ReaderPageEffect.slide,
        );
        final binding = ReaderSettingsBinding(context, localEpub: local);
        final rows =
            (binding.snapshot()['sections'] as List)
                .cast<Map>()
                .expand((s) => s['rows'] as List)
                .cast<Map>();
        final row = rows.singleWhere((r) => r['id'] == 'pageEffect');
        expect(row['choices'], ['平移', '纸页翻动', '覆盖', '渐隐', '无动画']);
        await binding.change({'id': 'pageEffect', 'value': '纸页翻动'});
        await tester.pump();
        expect(
          tester.widget<ReaderCoverView>(find.byType(ReaderCoverView)).effect,
          ReaderPageEffect.paper,
        );

        await tester.tapAt(const Offset(350, 120));
        await tester.pumpAndSettle();
        expect(loaded().currentPageIndex, 2);

        await tester.tapAt(const Offset(40, 120));
        await tester.pumpAndSettle();
        expect(loaded().currentPageIndex, 1);

        await tester.tapAt(const Offset(240, 120));
        await tester.pumpAndSettle();
        expect(loaded().currentPageIndex, 1);
        expect(loaded().showControls, isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets('an image on either leaf hides the scrubber with the menu open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final old = api.bookSources[SourceId.lnovel]!;
    api.bookSources[SourceId.lnovel] = _ReaderTapSource('左页正文\n$image\n后续正文');
    addTearDown(() => api.bookSources[SourceId.lnovel] = old);

    const aid = 'lnv:image-spread-taps';
    const cid = 'a';
    final preferences = SettingsPreferencesCubit(write: (_) async {});
    addTearDown(preferences.close);
    await tester.pumpWidget(
      providers(
        BlocProvider.value(
          value: preferences,
          child: BlocProvider(
            create: (_) => FontSettingsCubit(),
            child: MaterialApp(
              home: ReaderPage(
                aid: aid,
                cid: cid,
                initialTitle: '正文',
                novelInfo: info,
                volumes: const [
                  Volume(
                    id: 'v',
                    title: '卷',
                    chapters: [
                      Chapter(aid: aid, cid: cid, title: '正文', url: ''),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cubit =
        tester.element(find.byType(ReaderCoverView)).read<ReaderCubit>();
    ReaderLoaded loaded() => cubit.state as ReaderLoaded;
    expect(loaded().layout.isSpread, isTrue);
    expect(loaded().pages[1].isImage, isTrue);

    const leftMiddle = Offset(500, 330);
    await tester.tapAt(leftMiddle);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderToolbar), findsOneWidget);
    expect(find.byType(ReaderPageScrubber), findsNothing);

    await preferences.update((value) => value.copyWith(tapToTurn: false));
    await tester.pump();
    await tester.tapAt(const Offset(1120, 330));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderToolbar), findsNothing);
    expect(loaded().currentPageIndex, 0);

    await tester.tapAt(const Offset(1120, 330));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderToolbar), findsOneWidget);
    expect(find.byType(ReaderPageScrubber), findsNothing);
    await tester.tapAt(leftMiddle);
    await tester.pumpAndSettle();

    await preferences.update((value) => value.copyWith(tapToTurn: true));
    await tester.pump();
    await tester.tapAt(const Offset(1120, 330));
    await tester.pumpAndSettle();
    expect(loaded().currentPageIndex, 2);
    final paper = tester.getRect(find.byType(ReaderCoverView));
    final toolbar = find.byType(ReaderToolbar);
    final scrubber = find.byType(ReaderPageScrubber);
    await tester.tapAt(leftMiddle);
    await tester.pump();
    final toolbarStart = tester.getTopLeft(toolbar).dy;
    final scrubberStart = tester.getTopLeft(scrubber).dy;
    await tester.pump(const Duration(milliseconds: 80));
    final toolbarDuring = tester.getTopLeft(toolbar).dy;
    final scrubberDuring = tester.getTopLeft(scrubber).dy;
    await tester.pumpAndSettle();
    expect(
      toolbarDuring,
      inExclusiveRange(toolbarStart, tester.getTopLeft(toolbar).dy),
    );
    expect(
      scrubberDuring,
      inExclusiveRange(tester.getTopLeft(scrubber).dy, scrubberStart),
    );
    expect(tester.getRect(find.byType(ReaderCoverView)), paper);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
  });

  testWidgets('scroll reader opens its menu even with an image in view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final old = api.bookSources[SourceId.lnovel]!;
    api.bookSources[SourceId.lnovel] = _ReaderTapSource(
      [image, ...List.filled(50, '向下滚动后的正文。')].join('\n'),
    );
    addTearDown(() => api.bookSources[SourceId.lnovel] = old);
    const aid = 'lnv:image-scroll-taps';
    const cid = 'a';
    await tester.pumpWidget(
      providers(
        BlocProvider(
          create: (_) => FontSettingsCubit(),
          child: MaterialApp(
            home: HtmlReaderPage(
              initialAid: aid,
              initialCid: cid,
              novelInfo: info,
              volumes: const [
                Volume(
                  id: 'v',
                  title: '卷',
                  chapters: [Chapter(aid: aid, cid: cid, title: '正文', url: '')],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ReaderToolbar), findsOneWidget);
    const textPoint = Offset(200, 420);
    await tester.tapAt(textPoint);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderToolbar), findsNothing);

    await tester.tapAt(textPoint);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderToolbar), findsOneWidget);

    tester.widget<ListView>(find.byType(ListView)).controller!.jumpTo(440);
    await tester.pumpAndSettle();
    await tester.tapAt(textPoint);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderToolbar), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'scroll reader opens a saved chapter at the visible text anchor',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final old = api.bookSources[SourceId.lnovel]!;
      final lines = List.generate(110, (index) => '第 $index 段，滚动阅读测试。');
      api.bookSources[SourceId.lnovel] = _ReaderTapSource(lines.join('\n'));
      addTearDown(() => api.bookSources[SourceId.lnovel] = old);
      const aid = 'lnv:scroll-resume-fixture', cid = 'a';
      final offset = lines
          .take(60)
          .fold(0, (count, line) => count + line.length + 1);
      await tester.pumpWidget(
        providers(
          BlocProvider(
            create: (_) => FontSettingsCubit(),
            child: MaterialApp(
              home: HtmlReaderPage(
                initialAid: aid,
                initialCid: cid,
                initialTextOffset: offset,
                novelInfo: info,
                volumes: const [
                  Volume(
                    id: 'v',
                    title: '卷',
                    chapters: [
                      Chapter(aid: aid, cid: cid, title: '正文', url: ''),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(lines[0]), findsNothing);
      expect(find.text(lines[60]).hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(find.text(lines[60])).dy, lessThan(180));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);
    },
  );
}
