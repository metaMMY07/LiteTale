import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/home/about_page.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home/bookshelf_page.dart';
import 'package:wild/pages/home/history_cubit.dart';
import 'package:wild/pages/home/history_page.dart';
import 'package:wild/pages/home/more_page.dart';
import 'package:wild/pages/novel/novel_info_page.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/services/reader_listening_chapter.dart';
import 'package:wild/settings/reader_settings_page.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/settings/source_settings_page.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart'
    show bookshelfSelectedSource, historySelectedSource;
import 'package:wild/src/rust/api/wenku8.dart' show ReadingHistory;
import 'package:wild/src/rust/frb_generated.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_details_view.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/material_control_motion.dart'
    show MaterialBookmarkGlyph;
import 'package:wild/widgets/press_feedback.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/reader_settings_binding.dart';
import 'package:wild/widgets/reader_settings_panel.dart';
import 'package:wild/widgets/reader_speech_scope.dart';
import 'reader_controls_test.dart' show providers;
import 'support/epub_fixture.dart';

Color? _pillFill(WidgetTester tester, Finder pill) =>
    (tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: pill,
                    matching: find.byWidgetPredicate(
                      (widget) =>
                          widget is DecoratedBox &&
                          widget.decoration is ShapeDecoration &&
                          (widget.decoration as ShapeDecoration).shape
                              is StadiumBorder,
                    ),
                  ),
                )
                .decoration
            as ShapeDecoration)
        .color;

class _SeededHistoryCubit extends HistoryCubit {
  _SeededHistoryCubit(List<ReadingHistory> items) {
    emit(HistoryLoaded(items));
  }
}

class _TestCoverProvider extends ImageProvider<_TestCoverProvider> {
  final ready = Completer<ImageInfo>();
  Object? errorToThrow;

  @override
  Future<_TestCoverProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _TestCoverProvider key,
    ImageDecoderCallback decode,
  ) {
    if (errorToThrow != null) {
      return OneFrameImageStreamCompleter(Future.error(errorToThrow!));
    }
    return OneFrameImageStreamCompleter(ready.future);
  }
}

Future<ui.Image> _decodeSampleCover(WidgetTester tester) async {
  late ui.Image result;
  await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(epubFixturePng());
    result = (await codec.getNextFrame()).image;
    codec.dispose();
  });
  return result;
}

NovelInfo _sampleNovelInfo() => const NovelInfo(
  title: '一周一次买下同班同学的那些事【Web版】',
  author: '羽田宇佐',
  status: '连载',
  finUpdate: '2025-07-24',
  imgUrl: '',
  introduce: '一段用于验证书籍详情与目录性能的简介内容。',
  tags: ['校园', '日常'],
  heat: '',
  trending: '',
  isAnimated: false,
);

extension on NovelInfo {
  NovelInfo copyWithCover(String url) => NovelInfo(
    title: title,
    author: author,
    status: status,
    finUpdate: finUpdate,
    imgUrl: url,
    introduce: introduce,
    tags: tags,
    heat: heat,
    trending: trending,
    isAnimated: isAnimated,
  );
}

List<Volume> _manyVolumes(int count) => List.generate(
  count,
  (i) => Volume(
    id: 'v-$i',
    title: '第${i + 1}卷',
    chapters: [
      Chapter(
        cid: 'c-$i-1',
        aid: 'wenku8:1',
        title: '第${i + 1}章 序幕',
        url: 'https://example.com/$i/1',
      ),
      Chapter(
        cid: 'c-$i-2',
        aid: 'wenku8:1',
        title: '第${i + 1}章 后日谈',
        url: 'https://example.com/$i/2',
      ),
    ],
  ),
);

void main() {
  testWidgets(
    'iOS BookDetailsView keeps black/white read CTA, stateful colored bookmark glass, and lazy 80-volume list',
    (tester) async {
      Chapter? readChapter;
      var inShelf = false;
      final theme = iosGlassTheme(Brightness.light);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: StatefulBuilder(
              builder:
                  (context, setState) => BookDetailsView(
                    info: _sampleNovelInfo(),
                    volumes: _manyVolumes(80),
                    source: SourceId.wenku8,
                    resumeChapterId: 'c-0-2',
                    inShelf: inShelf,
                    onBookmark: () async => setState(() => inShelf = !inShelf),
                    onRead: (chapter) => readChapter = chapter,
                  ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Volume headers stay lightweight solid grouped cards; only the bookmark action uses glass.
      expect(find.byType(AppleGlassCard), findsNothing);
      expect(find.byType(AppleGlassButton), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byKey(const ValueKey('volume-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('volume-79')), findsNothing);

      // Verify black pill CTA with white foreground in light appearance.
      final readBtn = find.byKey(const ValueKey('detail-read'));
      final pillDecor = tester.widget<DecoratedBox>(
        find.descendant(of: readBtn, matching: find.byType(DecoratedBox)).first,
      );
      final shapeDecor = pillDecor.decoration as ShapeDecoration;
      expect(shapeDecor.color, const Color(0xFF111114));
      final readTextColor =
          DefaultTextStyle.of(tester.element(find.text('继续阅读'))).style.color;
      expect(readTextColor, Colors.white);

      final bookmarkRect = tester.getRect(
        find.byKey(const ValueKey('detail-bookmark')),
      );
      final readRect = tester.getRect(readBtn);
      expect(bookmarkRect.top, readRect.top);
      expect(bookmarkRect.bottom, readRect.bottom);
      expect(bookmarkRect.height, greaterThanOrEqualTo(56));

      // Unsaved bookmark uses neutral un-tinted glass; saved uses chromatic glass tint.
      AppleGlassButton bookmarkGlass() => tester.widget<AppleGlassButton>(
        find.descendant(
          of: find.byKey(const ValueKey('detail-bookmark')),
          matching: find.byType(AppleGlassButton),
        ),
      );
      expect(bookmarkGlass().tint, isNull);
      expect(bookmarkGlass().symbol, 'bookmark');
      expect(bookmarkGlass().foreground, theme.colorScheme.onSurface);

      await tester.tap(find.byKey(const ValueKey('detail-bookmark')));
      await tester.pumpAndSettle();
      expect(inShelf, isTrue);
      expect(bookmarkGlass().tint, theme.colorScheme.primary);
      expect(bookmarkGlass().symbol, 'bookmark.fill');
      expect(bookmarkGlass().foreground, Colors.white);
      final bookmarkIcon = find.descendant(
        of: find.byKey(const ValueKey('detail-bookmark')),
        matching: find.byType(Icon),
      );
      expect(IconTheme.of(tester.element(bookmarkIcon)).color, Colors.white);

      // Primary CTA tap launches expected resume chapter.
      await tester.tap(readBtn);
      await tester.pump();
      expect(readChapter?.cid, 'c-0-2');

      // Volume 0 opens initially because resumeChapterId points to c-0-2;
      // collapse hides chapters and re-expanding restores them cleanly.
      await tester.ensureVisible(find.byKey(const ValueKey('volume-0')));
      await tester.tap(find.byKey(const ValueKey('volume-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chapter-0-c-0-1')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('volume-0')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('chapter-0-c-0-1')));
      await tester.tap(find.byKey(const ValueKey('chapter-0-c-0-1')));
      await tester.pump();
      expect(readChapter?.cid, 'c-0-1');

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1400));
      await tester.pump();
      expect(find.byType(AppleGlassCard), findsNothing);
      expect(find.byType(AppleGlassSurface), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'iOS BookDetailsView dark appearance switches read CTA to white pill with dark ink and scales with text',
    (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.65),
          ),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.dark),
            home: Scaffold(
              body: BookDetailsView(
                info: _sampleNovelInfo(),
                volumes: _manyVolumes(4),
                source: SourceId.wenku8,
                inShelf: false,
                onBookmark: () async {},
                onRead: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final readBtn = find.byKey(const ValueKey('detail-read'));
      final pillDecor = tester.widget<DecoratedBox>(
        find.descendant(of: readBtn, matching: find.byType(DecoratedBox)).first,
      );
      expect((pillDecor.decoration as ShapeDecoration).color, Colors.white);

      final bookmarkRect = tester.getRect(
        find.byKey(const ValueKey('detail-bookmark')),
      );
      final readRect = tester.getRect(readBtn);
      expect(bookmarkRect.height, greaterThan(56));
      expect(bookmarkRect.top, readRect.top);
      expect(bookmarkRect.bottom, readRect.bottom);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'iOS ReaderToolbar shares single glass base for 3 actions with neutral high-contrast colors on light, beige, dark, cross-brightness, and narrow viewports',
    (tester) async {
      for (final scenario in [
        (
          name: 'light-paper-narrow-scroll',
          brightness: Brightness.light,
          paper: const Color(0xFFF6EFE0),
          expectedPaperBrightness: Brightness.light,
          expectedColor: Colors.black,
          width: 320.0,
          withAutoScroll: true,
        ),
        (
          name: 'dark-night-paged',
          brightness: Brightness.dark,
          paper: const Color(0xFF141414),
          expectedPaperBrightness: Brightness.dark,
          expectedColor: Colors.white,
          width: 390.0,
          withAutoScroll: false,
        ),
        (
          name: 'dark-paper-light-app',
          brightness: Brightness.light,
          paper: const Color(0xFF141414),
          expectedPaperBrightness: Brightness.dark,
          expectedColor: Colors.white,
          width: 390.0,
          withAutoScroll: false,
        ),
        (
          name: 'light-paper-dark-app',
          brightness: Brightness.dark,
          paper: const Color(0xFFF6EFE0),
          expectedPaperBrightness: Brightness.light,
          expectedColor: Colors.black,
          width: 390.0,
          withAutoScroll: false,
        ),
      ]) {
        var backCount = 0;
        var catalogCount = 0;
        var settingsCount = 0;
        var autoScrollCount = 0;
        var speechCount = 0;
        var seekValue = -1;

        await tester.pumpWidget(
          MediaQuery(
            key: ValueKey('mq-${scenario.name}'),
            data: MediaQueryData(size: Size(scenario.width, 720)),
            child: MaterialApp(
              key: ValueKey('app-${scenario.name}'),
              theme: iosGlassTheme(scenario.brightness),
              home: Builder(
                builder:
                    (context) => Scaffold(
                      body: Center(
                        child: TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              HorizontalCoverPageRoute<ReaderListeningRequest>(
                                builder:
                                    (_) => Scaffold(
                                      backgroundColor: scenario.paper,
                                      body: ReaderSpeechScope(
                                        chapter: const ReaderListeningChapter(
                                          cid: 'c1',
                                          aid: 'wenku8:1',
                                          title: 'episode320',
                                          text: '一段用于验证阅读控制栏与听书按钮状态的正文。',
                                        ),
                                        request: (c) {
                                          speechCount++;
                                          return ReaderListeningRequest(
                                            chapter: c,
                                            volumes: const [],
                                            info: _sampleNovelInfo(),
                                            offset: 0,
                                          );
                                        },
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            ReaderMenuMotion(
                                              visible: true,
                                              child: ReaderToolbar(
                                                title: 'episode320',
                                                onBack: () => backCount++,
                                                onCatalog: () => catalogCount++,
                                                onAutoScroll:
                                                    scenario.withAutoScroll
                                                        ? () =>
                                                            autoScrollCount++
                                                        : null,
                                                onSettings:
                                                    () => settingsCount++,
                                              ),
                                            ),
                                            ReaderMenuMotion(
                                              visible: true,
                                              fromBottom: true,
                                              child: ReaderPageScrubber(
                                                index: 17,
                                                count: 53,
                                                revision: 1,
                                                onSeek: (v) => seekValue = v,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                              ),
                            );
                          },
                          child: const Text('进入阅读'),
                        ),
                      ),
                    ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('进入阅读'));
        await tester.pumpAndSettle();

        final chrome = find.byType(ReaderToolbar);
        final titleGlass = tester.widget<AppleGlassSurface>(
          find.descendant(of: chrome, matching: find.byType(AppleGlassSurface)),
        );
        final backGlass = tester.widget<AppleGlassButton>(
          find.descendant(of: chrome, matching: find.byType(AppleGlassButton)),
        );
        final trailingGlass = tester.widget<AppleGlassActions>(
          find.byKey(const ValueKey('reader-trailing-capsule')),
        );
        expect(titleGlass.brightness, scenario.expectedPaperBrightness);
        expect(backGlass.brightness, scenario.expectedPaperBrightness);
        expect(backGlass.symbol, 'chevron.left');
        expect(trailingGlass.brightness, scenario.expectedPaperBrightness);
        expect(trailingGlass.actions.length, scenario.withAutoScroll ? 4 : 3);

        final titleWidget = tester.widget<Text>(
          find.descendant(
            of: find.byType(ReaderToolbar),
            matching: find.text('episode320'),
          ),
        );
        expect(
          titleWidget.style?.color,
          scenario.expectedColor,
          reason: scenario.name,
        );

        final backAction = tester.widget<ReaderRoundAction>(
          find.descendant(
            of: find.byType(IosReaderBackButton),
            matching: find.byType(ReaderRoundAction),
          ),
        );
        expect(backAction.color, scenario.expectedColor, reason: scenario.name);
        final backIconElement = tester.element(
          find.descendant(
            of: find.byType(ReaderToolbar),
            matching: find.byIcon(CupertinoIcons.chevron_back),
          ),
        );
        expect(
          IconTheme.of(backIconElement).color,
          scenario.expectedColor,
          reason: scenario.name,
        );

        // Trailing 3 icons (and conditional auto-scroll) share one AppleGlassSurface(capsule: true)
        // and carry neutral high-contrast black/white icons (never blue primary).
        final themePrimary =
            iosGlassTheme(scenario.brightness).colorScheme.primary;
        for (final keyId in [
          'reader-catalog',
          'reader-settings',
          'reader-speech',
        ]) {
          final actionFinder = find.byKey(ValueKey(keyId));
          final action = tester.widget<ReaderRoundAction>(actionFinder);
          expect(action.color, scenario.expectedColor, reason: scenario.name);
          expect(action.color, isNot(themePrimary), reason: scenario.name);
          final size = tester.getSize(actionFinder);
          expect(size.width, greaterThanOrEqualTo(44));
          expect(size.height, greaterThanOrEqualTo(44));
          expect(
            find.descendant(
              of: actionFinder,
              matching: find.byType(AppleGlassSurface),
            ),
            findsNothing,
          );
        }

        // All three top-bar glass elements (back circle, chapter title capsule,
        // and trailing 3-action shared capsule) share the exact 44pt height & centerline.
        final backRect = tester.getRect(find.byType(IosReaderBackButton));
        final titleCapsuleRect = tester.getRect(
          find.byKey(const ValueKey('reader-title-capsule')),
        );
        final trailingCapsuleRect = tester.getRect(
          find.byKey(const ValueKey('reader-trailing-capsule')),
        );
        expect(backRect.size, const Size(44, 44), reason: scenario.name);
        expect(titleCapsuleRect.height, 44, reason: scenario.name);
        expect(trailingCapsuleRect.height, 44, reason: scenario.name);
        expect(titleCapsuleRect.top, backRect.top, reason: scenario.name);
        expect(titleCapsuleRect.bottom, backRect.bottom, reason: scenario.name);
        expect(trailingCapsuleRect.top, backRect.top, reason: scenario.name);
        expect(
          trailingCapsuleRect.bottom,
          backRect.bottom,
          reason: scenario.name,
        );

        await tester.tap(find.byIcon(CupertinoIcons.chevron_back));
        await tester.tap(find.byKey(const ValueKey('reader-catalog')));
        if (scenario.withAutoScroll) {
          await tester.tap(find.byIcon(CupertinoIcons.play_fill));
        }
        await tester.tap(find.byKey(const ValueKey('reader-settings')));
        await tester.tap(find.byKey(const ValueKey('reader-speech')));
        await tester.pumpAndSettle();

        expect(backCount, 1);
        expect(catalogCount, 1);
        expect(settingsCount, 1);
        if (scenario.withAutoScroll) expect(autoScrollCount, 1);
        expect(speechCount, 1);
        expect(seekValue, -1);
        expect(tester.takeException(), isNull);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'iOS 我的 and 阅读显示 align to borderless 26pt squircle cards, compact 56pt centered rows, neutral icons, and inline values',
    (tester) async {
      for (final brightness in Brightness.values) {
        final theme = iosGlassTheme(brightness);

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(brightness),
            theme: theme,
            home: Builder(
              builder:
                  (context) => Scaffold(
                    appBar: settingsAppBar(context, '阅读显示'),
                    body: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        IosSettingsSection(
                          key: const ValueKey('more-section'),
                          title: '通用',
                          rows: [
                            IosSettingsRow(
                              icon: CupertinoIcons.book,
                              title: '阅读',
                              onTap: () {},
                            ),
                            IosSettingsRow(
                              icon: CupertinoIcons.cloud_download,
                              title: '缓存',
                              onTap: () {},
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const ReaderSettingGroup(
                          key: ValueKey('display-section'),
                          children: [
                            ReaderSettingRow(
                              icon: Icons.text_fields,
                              title: '字号',
                              description: '小说正文的文字大小 · 24 点',
                              valueLabel: '24 点',
                              trailing: SizedBox(width: 100, height: 24),
                            ),
                            ReaderSettingRow(
                              icon: Icons.format_line_spacing,
                              title: '行距',
                              description: '段落中的行间距 · 1.7 倍',
                              valueLabel: '1.7 倍',
                              trailing: SizedBox(width: 100, height: 24),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
            ),
          ),
        );

        // Explanatory prose must not render on iOS reader rows, while current values remain visible.
        expect(find.textContaining('小说正文的文字大小'), findsNothing);
        expect(find.textContaining('段落中的行间距'), findsNothing);
        expect(find.text('24 点'), findsOneWidget);
        expect(find.text('1.7 倍'), findsOneWidget);

        for (final keyName in ['more-section', 'display-section']) {
          final group = find.byKey(ValueKey(keyName));
          // Borderless tonal separation: no foreground hairline stroke wrapper.
          expect(
            find.descendant(
              of: group,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is DecoratedBox &&
                    w.position == DecorationPosition.foreground,
              ),
            ),
            findsNothing,
          );

          final mat = tester.widget<Material>(
            find.descendant(of: group, matching: find.byType(Material)).first,
          );
          expect(mat.shape, iosGroupedCardShape);
          expect((mat.shape as IosGroupedCardBorder).radius, 26);
          expect(mat.clipBehavior, Clip.antiAlias);

          final dividerFinder = find.descendant(
            of: group,
            matching: find.byType(Divider),
          );
          expect(dividerFinder, findsOneWidget);
          final divider = tester.widget<Divider>(dividerFinder);
          expect(divider.thickness, iosGroupedDividerThickness);
          expect(divider.color, IosSystemColors.color('separator', brightness));
          final dividerPadding = tester.widget<Padding>(
            find
                .ancestor(of: dividerFinder, matching: find.byType(Padding))
                .first,
          );
          expect(
            dividerPadding.padding,
            const EdgeInsetsDirectional.only(start: 56),
          );
        }

        // Default entry icons on 我的 & 阅读显示 use semantic onSurface foreground, never blue accent.
        final moreIcon = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const ValueKey('more-section')),
            matching: find.byIcon(CupertinoIcons.book),
          ),
        );
        expect(moreIcon.color, theme.colorScheme.onSurface);
        expect(moreIcon.color, isNot(theme.colorScheme.primary));

        final displayIcon = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const ValueKey('display-section')),
            matching: find.byIcon(Icons.text_fields),
          ),
        );
        expect(displayIcon.color, theme.colorScheme.onSurface);
        expect(displayIcon.color, isNot(theme.colorScheme.primary));
        expect(tester.takeException(), isNull);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'test4七图: 我的 removes subtitles, 书源与账号 groups 3 peer 56pt rows, 关于 uses a solid accent CTA & regular prose, and 详情页 isolates cover backdrop',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);

      // 1) 图 02: MorePage removes explanatory subtitles and keeps 56pt rows.
      final auth = AuthCubit();
      final updates = UpdateCubit();
      final prefs = SettingsPreferencesCubit(write: (_) async {});
      final host = ApiHostCubit(
        read: () async => 'https://www.wenku8.net',
        write: (_) async {},
      );
      await host.initialized;
      addTearDown(auth.close);
      addTearDown(updates.close);
      addTearDown(prefs.close);
      addTearDown(host.close);

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: auth),
            BlocProvider<UpdateCubit>.value(value: updates),
            BlocProvider<SettingsPreferencesCubit>.value(value: prefs),
            BlocProvider<ApiHostCubit>.value(value: host),
          ],
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.dark),
            home: const MorePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final removedCopy in [
        '切换书源、导入规则和管理登录',
        '排版、翻页和阅读方式',
        '主题、颜色和字体',
        '管理已下载的书籍',
        '查看阅读活动与时长',
        '管理接口缓存',
        '版本、更新和开源信息',
      ]) {
        expect(find.text(removedCopy), findsNothing);
      }
      expect(
        tester.getSize(find.byKey(const ValueKey('more-entry-source'))).height,
        56,
      );

      // 2) 图 03: ReaderSettingsPanel removes verbose subtitles and keeps inline values.
      await tester.pumpWidget(
        providers(
          MaterialApp(
            theme: iosGlassTheme(Brightness.dark),
            home: const Scaffold(body: ReaderSettingsPanel()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('小说正文的文字大小'), findsNothing);
      expect(find.textContaining('段落中的行间距'), findsNothing);
      expect(find.textContaining('相邻段落之间的额外留白'), findsNothing);
      expect(find.textContaining(' 点'), findsWidgets);
      expect(find.textContaining(' 倍'), findsWidgets);

      // 3) 图 04: SourceSettingsPage groups its 3 rows into one unified 26pt grouped section with indented dividers.
      final savedSource = activeSource.value;
      activeSource.value = SourceId.bili;
      addTearDown(() => activeSource.value = savedSource);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: auth),
            BlocProvider<ApiHostCubit>.value(value: host),
          ],
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.dark),
            home: const SourceSettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final sourceSection = find.byKey(
        const ValueKey('source-settings-section'),
      );
      expect(sourceSection, findsOneWidget);
      final sectionSurface = find.descendant(
        of: sourceSection,
        matching: find.byType(IosGroupedCardSurface),
      );
      expect(sectionSurface, findsOneWidget);
      final sectionRect = tester.getRect(sectionSurface);
      expect(sectionRect.left, 16);
      expect(sectionRect.right, 402 - 16);
      final card1 = tester.getRect(
        find.byKey(const ValueKey('source-card-current')),
      );
      final card2 = tester.getRect(
        find.byKey(const ValueKey('source-card-website')),
      );
      final card3 = tester.getRect(
        find.byKey(const ValueKey('source-card-manage')),
      );
      expect(card1.left, sectionRect.left);
      expect(card2.left, sectionRect.left);
      expect(card3.left, sectionRect.left);
      expect(card1.width, sectionRect.width);
      expect(card2.width, sectionRect.width);
      expect(card3.width, sectionRect.width);
      expect(card1.height, 56);
      expect(card2.height, 56);
      expect(card3.height, 56);
      expect(card2.top - card1.bottom, 1);
      expect(card3.top - card2.bottom, 1);
      expect(
        find.descendant(of: sourceSection, matching: find.byType(Divider)),
        findsNWidgets(2),
      );

      // About draws the update action in the theme accent.
      final customTheme = iosGlassTheme(
        Brightness.light,
        accent: const Color(0xFF8E5CE6),
      );
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<UpdateCubit>.value(value: updates),
            BlocProvider<SettingsPreferencesCubit>.value(value: prefs),
          ],
          child: MaterialApp(theme: customTheme, home: const AboutPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        _pillFill(tester, find.byType(IosAccentPillButton)),
        const Color(0xFF8E5CE6),
      );
      final prose = tester.widget<Text>(
        find.text('LiteTale 是一个使用 Flutter 开发的轻小说文库客户端，提供流畅的阅读体验和丰富的功能。'),
      );
      expect(prose.style?.fontWeight, FontWeight.w400);
      expect(find.text('查看 LiteTale 源代码'), findsOneWidget);
      expect(find.text('查看上游 Wild 项目'), findsOneWidget);
      expect(find.text('查看开源许可'), findsOneWidget);

      // 5) 图 07: BookDetailsHeader renders pre-blurred cover backdrop without BackdropFilter,
      // clears immediately on book switch, and falls back cleanly on missing/failed cover.
      final coverA = _TestCoverProvider();
      final coverB = _TestCoverProvider();
      final failingCover =
          _TestCoverProvider()..errorToThrow = StateError('404');

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: Scaffold(
            body: BookDetailsHeader(
              info: _sampleNovelInfo().copyWithCover(
                'https://example.invalid/a.png',
              ),
              source: SourceId.wenku8,
              coverImageProvider: coverA,
            ),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('ios-detail-cover-backdrop')),
        findsNothing,
      );

      final sampleImg = await _decodeSampleCover(tester);
      coverA.ready.complete(ImageInfo(image: sampleImg));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      final backdropFinder = find.byKey(
        const ValueKey('ios-detail-cover-backdrop'),
      );
      expect(backdropFinder, findsOneWidget);
      expect(
        find.descendant(
          of: backdropFinder,
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      // Verify bounded 160x240 recognizable low-res texture & lightened top-to-mid scrim.
      final backdropRaw = tester.widget<RawImage>(
        find.descendant(of: backdropFinder, matching: find.byType(RawImage)),
      );
      expect(backdropRaw.image?.width, 160);
      expect(backdropRaw.image?.height, 240);
      final backdropScrim = tester.widget<DecoratedBox>(
        find.descendant(
          of: backdropFinder,
          matching: find.byType(DecoratedBox),
        ),
      );
      final scrimGradient =
          (backdropScrim.decoration as BoxDecoration).gradient
              as LinearGradient;
      expect(scrimGradient.colors.first.a, closeTo(0.26, 0.02));
      expect(scrimGradient.colors[1].a, closeTo(0.34, 0.02));
      expect(
        scrimGradient.colors.last,
        iosGlassTheme(Brightness.dark).scaffoldBackgroundColor,
      );

      // Rapidly switch to Book B whose cover has not loaded yet: Book A's backdrop must disappear immediately.
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: Scaffold(
            body: BookDetailsHeader(
              info: NovelInfo(
                title: '第二本书',
                author: '作者B',
                status: '连载',
                finUpdate: '2026-01-01',
                imgUrl: 'https://example.invalid/b.png',
                introduce: '',
                tags: const [],
                heat: '',
                trending: '',
                isAnimated: false,
              ),
              source: SourceId.wenku8,
              coverImageProvider: coverB,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('ios-detail-cover-backdrop')),
        findsNothing,
      );

      // Failed cover falls back cleanly to plain page background.
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            body: BookDetailsHeader(
              info: _sampleNovelInfo().copyWithCover(
                'https://example.invalid/404.png',
              ),
              source: SourceId.wenku8,
              coverImageProvider: failingCover,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ios-detail-cover-backdrop')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'test5图02: 我的 -> 书源与账号 keeps icon, title, and chevron visible behind underlay highlight across tap, hold, drag-cancel, rapid push/pop, and reduceMotion',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);

      final auth = AuthCubit();
      final updates = UpdateCubit();
      final host = ApiHostCubit(
        read: () async => 'https://www.wenku8.net',
        write: (_) async {},
      );
      await host.initialized;
      addTearDown(auth.close);
      addTearDown(updates.close);
      addTearDown(host.close);

      for (final reduceMotion in [false, true]) {
        await tester.pumpWidget(
          MediaQuery(
            key: ValueKey('more-press-mq-$reduceMotion'),
            data: MediaQueryData(
              size: const Size(402, 874),
              disableAnimations: reduceMotion,
            ),
            child: MultiBlocProvider(
              providers: [
                BlocProvider<AuthCubit>.value(value: auth),
                BlocProvider<UpdateCubit>.value(value: updates),
                BlocProvider<ApiHostCubit>.value(value: host),
              ],
              child: MaterialApp(
                key: ValueKey('more-press-app-$reduceMotion'),
                theme: iosGlassTheme(Brightness.light),
                home: const MorePage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final sourceRow = find.byKey(const ValueKey('more-entry-source'));
        final rowFeedback = find.descendant(
          of: sourceRow,
          matching: find.byType(IosPressFeedback),
        );
        expect(tester.widget<IosPressFeedback>(rowFeedback).underlay, isTrue);
        final pressLayer = find.descendant(
          of: rowFeedback,
          matching: find.byType(PressFeedbackLayer),
        );

        PressFeedbackLayer layer() =>
            tester.widget<PressFeedbackLayer>(pressLayer);
        bool rowPressed() => layer().active;
        double rowShortOpacity() =>
            tester
                .widget<AnimatedOpacity>(
                  find
                      .descendant(
                        of: rowFeedback,
                        matching: find.byType(AnimatedOpacity),
                      )
                      .first,
                )
                .opacity;
        Color rowHighlight() => layer().color;

        void expectContentIntact() {
          expect(
            find.descendant(of: sourceRow, matching: find.text('书源与账号')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: sourceRow,
              matching: find.byIcon(CupertinoIcons.person_crop_circle),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: sourceRow,
              matching: find.byType(CupertinoListTileChevron),
            ),
            findsOneWidget,
          );
          // Verify underlay ordering: the radial state layer sits behind content.
          expect(layer().underlay, isTrue);
        }

        expect(rowPressed(), isFalse);
        expect(rowShortOpacity(), 0);
        expectContentIntact();

        // 1) Short press: uniform underlay highlight activates without radial layer.
        final hold = await tester.startGesture(tester.getCenter(sourceRow));
        await tester.pump(const Duration(milliseconds: 80));
        expect(rowShortOpacity(), 1);
        expect(rowPressed(), isFalse);
        expect(rowHighlight().a, lessThan(0.15));
        expectContentIntact();

        // Crossing long-press threshold promotes cleanly into the radial layer.
        await tester.pump(const Duration(milliseconds: 460));
        expect(rowPressed(), isTrue);
        expectContentIntact();

        // 2) Drag-out cancel: highlight clears without navigating.
        await hold.moveBy(const Offset(0, -80));
        await tester.pump();
        await hold.up();
        await tester.pumpAndSettle();
        expect(rowPressed(), isFalse);
        expect(rowShortOpacity(), 0);
        expect(find.byType(SourceSettingsPage), findsNothing);
        expectContentIntact();

        // 3) Tap to enter SourceSettingsPage & rapid pop back: departing and
        // returning MorePage never freezes a grey shell.
        await tester.tap(sourceRow);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.byType(SourceSettingsPage), findsOneWidget);
        await tester.pumpAndSettle();

        await tester.tap(find.byType(IosReaderBackButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expectContentIntact();
        await tester.pumpAndSettle();
        expect(rowPressed(), isFalse);
        expectContentIntact();
      }
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'IosPressFeedback keeps short tap uniform, activates radial layer only on long press, cancels on drag-out, and preserves passive child callbacks',
    (tester) async {
      var taps = 0;
      var longPresses = 0;

      PressFeedbackLayer pressLayer(WidgetTester t) =>
          t.widget<PressFeedbackLayer>(
            find.descendant(
              of: find.byType(IosPressFeedback),
              matching: find.byType(PressFeedbackLayer),
            ),
          );

      double shortOpacity(WidgetTester t) =>
          t
              .widget<AnimatedOpacity>(
                find
                    .descendant(
                      of: find.byType(IosPressFeedback),
                      matching: find.byType(AnimatedOpacity),
                    )
                    .first,
              )
              .opacity;

      bool pressed(WidgetTester t) => pressLayer(t).active;

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            body: ListView(
              children: [
                IosSolidCard(
                  key: const ValueKey('press-card'),
                  onTap: () => taps++,
                  child: const SizedBox(height: 80, child: Text('分组卡片')),
                ),
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      );

      expect(pressed(tester), isFalse);
      expect(shortOpacity(tester), 0);

      // Short tap: only uniform short highlight activates, never radial layer.
      final gesture1 = await tester.startGesture(
        tester.getCenter(find.text('分组卡片')),
      );
      await tester.pump(const Duration(milliseconds: 160));
      expect(shortOpacity(tester), 1);
      expect(pressed(tester), isFalse);

      await gesture1.up();
      await tester.pumpAndSettle();
      expect(shortOpacity(tester), 0);
      expect(pressed(tester), isFalse);
      expect(taps, 1);

      // Long press without onLongPress callback: promotes to radial layer cleanly,
      // cancels on scroll drag-out, and never fires onTap on release.
      final gesture2 = await tester.startGesture(
        tester.getCenter(find.text('分组卡片')),
      );
      await tester.pump(const Duration(milliseconds: 520));
      expect(pressed(tester), isTrue);

      await gesture2.moveBy(const Offset(0, -120));
      await tester.pump();
      await gesture2.up();
      await tester.pumpAndSettle();
      expect(pressed(tester), isFalse);
      expect(taps, 1);

      // Passive card wrapping inner InkWell preserves inner onTap / onLongPress
      // without arena theft or double-firing.
      var innerTaps = 0;
      var innerLongPresses = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                IosSolidCard(
                  key: const ValueKey('passive-card'),
                  pressFeedback: true,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => innerTaps++,
                      onLongPress: () => innerLongPresses++,
                      child: const SizedBox(height: 80, child: Text('被动内层')),
                    ),
                  ),
                ),
                IosSolidCard(
                  key: const ValueKey('active-card'),
                  onTap: () => taps++,
                  onLongPress: () => longPresses++,
                  child: const SizedBox(height: 80, child: Text('主动长按卡片')),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('被动内层'));
      await tester.pumpAndSettle();
      expect(innerTaps, 1);
      expect(innerLongPresses, 0);

      final passiveHold = await tester.startGesture(
        tester.getCenter(find.text('被动内层')),
      );
      await tester.pump(const Duration(milliseconds: 540));
      expect(
        tester
            .widget<PressFeedbackLayer>(
              find.descendant(
                of: find.byKey(const ValueKey('passive-card')),
                matching: find.byType(PressFeedbackLayer),
              ),
            )
            .active,
        isTrue,
      );
      expect(innerLongPresses, 1);
      await passiveHold.up();
      await tester.pumpAndSettle();
      expect(innerTaps, 1);
      expect(innerLongPresses, 1);

      final activeHold = await tester.startGesture(
        tester.getCenter(find.text('主动长按卡片')),
      );
      await tester.pump(const Duration(milliseconds: 540));
      expect(longPresses, 1);
      await activeHold.up();
      await tester.pumpAndSettle();
      expect(taps, 1);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: Scaffold(
              body: IosSolidCard(
                key: const ValueKey('press-card-reduced'),
                onTap: () => taps++,
                child: const SizedBox(height: 80, child: Text('无动画卡片')),
              ),
            ),
          ),
        ),
      );

      final gesture3 = await tester.startGesture(
        tester.getCenter(find.text('无动画卡片')),
      );
      await tester.pump();
      expect(shortOpacity(tester), 1);
      expect(pressed(tester), isFalse);
      await gesture3.up();
      await tester.pump();
      expect(shortOpacity(tester), 0);
      expect(pressed(tester), isFalse);
      expect(taps, 2);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'HorizontalCoverPageRoute preserves iOS edge-swipe back, cancel, and settingsAppBar glass back action',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          HorizontalCoverPageRoute<void>(
                            builder:
                                (ctx) => Scaffold(
                                  appBar: settingsAppBar(ctx, '设置子页'),
                                  body: const Center(child: Text('子页正文')),
                                ),
                          ),
                        );
                      },
                      child: const Text('打开子页'),
                    ),
                  ),
                ),
          ),
        ),
      );

      await tester.tap(find.text('打开子页'));
      await tester.pumpAndSettle();
      expect(find.byType(IosReaderBackButton), findsOneWidget);

      // Edge-swipe cancel stays on pushed route.
      final swipeCancel = await tester.startGesture(const Offset(8, 300));
      await swipeCancel.moveBy(const Offset(110, 0));
      await tester.pump();
      await swipeCancel.moveBy(const Offset(-95, 0));
      await swipeCancel.up();
      await tester.pumpAndSettle();
      expect(find.text('子页正文'), findsOneWidget);

      // Back button tap dismisses cleanly.
      await tester.tap(find.byType(IosReaderBackButton));
      await tester.pumpAndSettle();
      expect(find.text('打开子页'), findsOneWidget);
      expect(
        (novelInfoRoute(const RouteSettings(arguments: 'wenku8:1'))
                as HorizontalCoverPageRoute)
            .cachePageDuringTransition,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'detail title stays pinned while regular iOS pages scroll below the bar',
    (tester) async {
      for (final config in [
        (
          name: 'iphone-light',
          size: const Size(402, 874),
          topInset: 59.0,
          brightness: Brightness.light,
        ),
        (
          name: 'ipad-dark',
          size: const Size(834, 1194),
          topInset: 24.0,
          brightness: Brightness.dark,
        ),
      ]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = config.size;
        addTearDown(tester.view.reset);

        var backTapped = 0;
        var tagTapped = 0;
        Chapter? tappedChapter;

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('app-${config.name}'),
            theme: iosGlassTheme(config.brightness),
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: config.size,
                    padding: EdgeInsets.only(top: config.topInset, bottom: 34),
                    viewPadding: EdgeInsets.only(
                      top: config.topInset,
                      bottom: 34,
                    ),
                  ),
                  child: child!,
                ),
            home: IosTopBarScaffold(
              extendBodyBehindAppBar: true,
              appBar: AppBar(
                title: const Text('小说详情'),
                backgroundColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                scrolledUnderElevation: 0,
                leadingWidth: 60,
                leading: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 16),
                  child: Center(
                    child: IosReaderBackButton(onPressed: () => backTapped++),
                  ),
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 16),
                    child: Center(
                      child: SizedBox(
                        height: 44,
                        child: AppleGlassSurface(
                          capsule: true,
                          child: IconButton(
                            key: const ValueKey('detail-action-tag'),
                            onPressed: () => tagTapped++,
                            icon: const Icon(CupertinoIcons.tag),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              body: BookDetailsView(
                info: _sampleNovelInfo(),
                volumes: _manyVolumes(40),
                source: SourceId.wenku8,
                resumeChapterId: 'c-0-1',
                onBookmark: () async {},
                onRead: (c) => tappedChapter = c,
              ),
            ),
          ),
        );
        await tester.pump();

        // 1) Resting at top (0pt): zero top-bar BackdropFilter mounted, AppBar stays transparent.
        final topBackdrop = find.byKey(
          const ValueKey('ios-progressive-top-bar-backdrop'),
        );
        final appBarBottom = tester.getRect(find.byType(AppBar)).bottom;
        final title = find.text('小说详情');
        final titleRect = tester.getRect(title);
        final backRect = tester.getRect(find.byType(IosReaderBackButton));
        final actionRect = tester.getRect(
          find.byKey(const ValueKey('detail-action-tag')),
        );
        expect(topBackdrop, findsNothing, reason: config.name);
        expect(
          appBarBottom,
          config.topInset + kToolbarHeight,
          reason: config.name,
        );
        expect(
          titleRect.center.dx,
          closeTo(config.size.width / 2, 0.5),
          reason: config.name,
        );
        expect(
          titleRect.center.dy,
          closeTo(backRect.center.dy, 1.0),
          reason: config.name,
        );
        expect(
          titleRect.center.dy,
          closeTo(actionRect.center.dy, 1.0),
          reason: config.name,
        );
        expect(
          titleRect.top,
          greaterThanOrEqualTo(config.topInset),
          reason: config.name,
        );
        expect(
          tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
          Colors.transparent,
          reason: config.name,
        );
        expect(
          tester.getRect(find.byType(BookDetailsHeader)).top,
          closeTo(appBarBottom, 0.5),
          reason: config.name,
        );
        expect(
          tester.getRect(find.byType(CustomScrollView)).top,
          closeTo(appBarBottom, 0.5),
          reason: config.name,
        );

        // 2) Moderate scroll and deep catalog scroll keep CustomScrollView clipped below AppBar.
        await tester.drag(
          find.byKey(const PageStorageKey('book-detail-scroll')),
          const Offset(0, -342),
        );
        await tester.pump();
        expect(topBackdrop, findsNothing, reason: config.name);
        expect(tester.getRect(title), titleRect, reason: config.name);
        expect(
          tester.getRect(find.byType(CustomScrollView)).top,
          closeTo(appBarBottom, 0.5),
          reason: config.name,
        );

        final scrollable = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent * 0.5);
        await tester.pump();
        expect(tester.getRect(title), titleRect, reason: config.name);
        expect(
          tester.getRect(find.byType(CustomScrollView)).top,
          closeTo(appBarBottom, 0.5),
          reason: config.name,
        );
        final scrollClip = tester.getRect(
          find
              .ancestor(
                of: find.byType(CustomScrollView),
                matching: find.byType(ClipRect),
              )
              .first,
        );
        expect(scrollClip.top, closeTo(appBarBottom, 0.5), reason: config.name);

        // Overscroll / rebound keeps scrollable header below AppBar as well.
        scrollable.position.jumpTo(-48);
        await tester.pump();
        expect(tester.getRect(title), titleRect, reason: config.name);
        expect(
          tester.getRect(find.byType(CustomScrollView)).top,
          closeTo(appBarBottom, 0.5),
          reason: config.name,
        );

        await tester.tap(find.byType(IosReaderBackButton));
        await tester.tap(find.byKey(const ValueKey('detail-action-tag')));
        await tester.pump();
        expect(backTapped, 1, reason: config.name);
        expect(tagTapped, 1, reason: config.name);

        // The detail can return to its initial scroll position.
        scrollable.position.jumpTo(0);
        await tester.pump();
        expect(topBackdrop, findsNothing, reason: config.name);
        expect(
          tester.getRect(find.byType(BookDetailsHeader)).top,
          closeTo(appBarBottom, 0.5),
          reason: config.name,
        );

        // Content below remains clickable without interference.
        await tester.ensureVisible(
          find.byKey(const ValueKey('chapter-0-c-0-1')),
        );
        await tester.tap(find.byKey(const ValueKey('chapter-0-c-0-1')));
        await tester.pump();
        expect(tappedChapter?.cid, 'c-0-1', reason: config.name);

        // Settings rows scroll inside the viewport below the bar.
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('sub-app-${config.name}'),
            theme: iosGlassTheme(config.brightness),
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: config.size,
                    padding: EdgeInsets.only(top: config.topInset, bottom: 34),
                    viewPadding: EdgeInsets.only(
                      top: config.topInset,
                      bottom: 34,
                    ),
                  ),
                  child: child!,
                ),
            home: Builder(
              builder:
                  (ctx) => IosTopBarScaffold(
                    appBar: settingsAppBar(ctx, '通用顶栏子页'),
                    body: LeftAlignedScrollView(
                      topInset: 12,
                      child: Column(
                        children: [
                          for (var i = 0; i < 18; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: SettingsCard(
                                key: ValueKey('sub-card-$i'),
                                margin: EdgeInsets.zero,
                                child: IosSettingsRow(
                                  icon: CupertinoIcons.gear,
                                  title: '设置项 $i',
                                  onTap: () {},
                                ),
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
        final subAppBarBottom = tester.getRect(find.byType(AppBar)).bottom;
        expect(
          tester.getRect(find.byKey(const ValueKey('sub-card-0'))).top,
          closeTo(subAppBarBottom + 12, 0.5),
          reason: '${config.name}: initial card rests cleanly below AppBar',
        );
        expect(topBackdrop, findsNothing, reason: config.name);
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -120),
        );
        await tester.pump();
        expect(
          tester.getRect(find.byType(SingleChildScrollView)).top,
          closeTo(subAppBarBottom, 0.5),
          reason: config.name,
        );
        expect(topBackdrop, findsNothing, reason: config.name);
        expect(tester.takeException(), isNull);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'test6阅读三卡: 我的 → 通用 → 阅读 renders one grouped card with 3 solid 56pt rows without upfront sliders/glass and opens scoped section pages while preserving in-reader sheet',
    (tester) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(402, 874);
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          providers(
            MaterialApp(
              key: ValueKey('reader-3card-${brightness.name}'),
              theme: iosGlassTheme(brightness),
              home: const ReaderSettingsPage(),
            ),
          ),
        );
        await tester.pump();

        // 1) Initial open builds ONE grouped section with 3 56pt rows and indented dividers, ZERO sliders or native UiKitViews.
        final readerSection = find.byKey(
          const ValueKey('reader-settings-section'),
        );
        expect(readerSection, findsOneWidget);
        final cardTypography = find.byKey(
          const ValueKey('reader-settings-card-typography'),
        );
        final cardMode = find.byKey(
          const ValueKey('reader-settings-card-mode'),
        );
        final cardAppearance = find.byKey(
          const ValueKey('reader-settings-card-appearance'),
        );
        expect(cardTypography, findsOneWidget);
        expect(cardMode, findsOneWidget);
        expect(cardAppearance, findsOneWidget);
        expect(find.text('排版'), findsOneWidget);
        expect(find.text('阅读方式'), findsOneWidget);
        expect(find.text('阅读器外观'), findsOneWidget);
        expect(find.byType(AppleGlassSlider), findsNothing);
        expect(find.byType(Slider), findsNothing);
        expect(find.byType(UiKitView), findsNothing);

        final r1 = tester.getRect(cardTypography);
        final r2 = tester.getRect(cardMode);
        final r3 = tester.getRect(cardAppearance);
        expect(r1.height, 56);
        expect(r2.height, 56);
        expect(r3.height, 56);
        expect(r2.top - r1.bottom, 1);
        expect(r3.top - r2.bottom, 1);
        expect(
          find.descendant(of: readerSection, matching: find.byType(Divider)),
          findsNWidgets(2),
        );

        final sectionMaterial = tester.widget<Material>(
          find
              .descendant(
                of: find.descendant(
                  of: readerSection,
                  matching: find.byType(IosGroupedCardSurface),
                ),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(sectionMaterial.elevation, 0);
        expect(
          sectionMaterial.color,
          Theme.of(tester.element(readerSection)).colorScheme.surface,
        );
        expect(sectionMaterial.shape, iosGroupedCardShape);

        // Verify native SwiftUI snapshot scoping matches the 3 cards 1:1.
        final rootCtx = tester.element(find.byType(ReaderSettingsPage));
        final fullSections =
            ReaderSettingsBinding(rootCtx).snapshot()['sections']
                as List<Object?>;
        expect(
          fullSections
              .map((s) => (s as Map<String, Object?>)['title'])
              .toList(),
          const ['排版', '阅读方式', '阅读器外观'],
        );
        for (final section in ReaderSettingsSection.values) {
          final scoped =
              ReaderSettingsBinding(rootCtx, section: section).snapshot();
          expect(scoped['title'], section.title);
          expect((scoped['sections'] as List<Object?>).length, 1);
        }

        // 2) Tap `排版`: opens ONLY typography controls; no `阅读方式` or `阅读器外观` controls built.
        await tester.tap(find.text('排版'));
        await tester.pumpAndSettle();
        expect(find.text('字号'), findsOneWidget);
        expect(find.text('上边距'), findsOneWidget);
        expect(find.text('阅读模式'), findsNothing);
        expect(find.text('深浅色'), findsNothing);
        Navigator.of(tester.element(find.text('字号'))).pop();
        await tester.pumpAndSettle();

        // 3) Tap `阅读方式`: opens ONLY reading-mode controls with ZERO sliders.
        await tester.tap(find.text('阅读方式'));
        await tester.pumpAndSettle();
        expect(find.text('阅读模式'), findsOneWidget);
        expect(find.text('翻页效果'), findsOneWidget);
        expect(find.byType(AppleGlassSlider), findsNothing);
        expect(find.text('字号'), findsNothing);
        expect(find.text('深浅色'), findsNothing);
        Navigator.of(tester.element(find.text('阅读模式'))).pop();
        await tester.pumpAndSettle();

        // 4) Tap `阅读器外观`: opens ONLY appearance controls.
        await tester.tap(find.text('阅读器外观'));
        await tester.pumpAndSettle();
        expect(find.text('深浅色'), findsOneWidget);
        expect(find.text('浅色背景'), findsOneWidget);
        expect(find.text('字号'), findsNothing);
        expect(find.text('阅读模式'), findsNothing);
        Navigator.of(tester.element(find.text('深浅色'))).pop();
        await tester.pumpAndSettle();

        // 5) In-reader instant sheet (`showReaderSettingsPanel`) still presents full combined panel.
        late BuildContext launcherCtx;
        await tester.pumpWidget(
          providers(
            MaterialApp(
              key: ValueKey('reader-sheet-${brightness.name}'),
              theme: iosGlassTheme(brightness),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    launcherCtx = ctx;
                    return const SizedBox.expand();
                  },
                ),
              ),
            ),
          ),
        );
        unawaited(
          showReaderSettingsPanel(launcherCtx, onLayoutChanged: () async {}),
        );
        await tester.pumpAndSettle();
        expect(find.text('字号'), findsOneWidget);
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(find.text('阅读模式'), findsOneWidget);
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(find.text('深浅色'), findsOneWidget);
        Navigator.of(launcherCtx).pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'bookshelf source filter matches the neutral Discover glass capsule and still filters sources',
    (tester) async {
      final prevSource = activeSource.value;
      final prevShelf = bookshelfSelectedSource.value;
      final prevComicMode = ComicWorkspaceController.instance.comicModeActive.value;
      addTearDown(() {
        activeSource.value = prevSource;
        bookshelfSelectedSource.value = prevShelf;
        ComicWorkspaceController.instance.setComicMode(prevComicMode);
      });
      activeSource.value = SourceId.wenku8;
      bookshelfSelectedSource.value = SourceId.wenku8.name;
      ComicWorkspaceController.instance.setComicMode(false);
      RustLib.initMock(api: _FakeSourceDb());
      addTearDown(RustLib.dispose);

      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      try {
        for (final config in [
          (
            name: 'light-blue-accent',
            brightness: Brightness.light,
            accent: const Color(0xFF007AFF),
          ),
          (
            name: 'dark-indigo-accent',
            brightness: Brightness.dark,
            accent: const Color(0xFF5E5CE6),
          ),
        ]) {
          bookshelfSelectedSource.value = SourceId.wenku8.name;
          final shelf = BookshelfCubit(
            scope: () => 0,
            localSources: () => const [SourceId.lnovel],
            loadLocal:
                (_) async => const [
                  (
                    book: BookcaseItem(
                      aid: 'lnv:101',
                      bid: 'lnv:101',
                      title: '本地收藏测试卷',
                      author: '作者甲',
                      cid: 'c1',
                      chapterName: '第一章',
                    ),
                    coverUrl: '',
                  ),
                ],
            loadCases: () async => const [Bookcase(id: '0', title: '全部')],
            loadCase:
                ({required caseId}) async => const BookcaseDto(
                  tip: '',
                  items: [
                    BookcaseItem(
                      aid: '1',
                      bid: '10',
                      title: '文库测试书',
                      author: '作者乙',
                      cid: '2',
                      chapterName: '第二章',
                    ),
                  ],
                ),
            loadUnread: (_) async => const {},
          );
          addTearDown(shelf.close);
          await shelf.loadLocalShelves();
          await shelf.loadBookcases();

          final baseTheme = iosGlassTheme(config.brightness);
          final themed = baseTheme.copyWith(
            colorScheme: baseTheme.colorScheme.copyWith(primary: config.accent),
          );

          await tester.pumpWidget(
            BlocProvider.value(
              value: shelf,
              child: MaterialApp(
                key: ValueKey('shelf-${config.name}'),
                theme: themed,
                home: const BookshelfPage(),
              ),
            ),
          );
          await tester.pump();

          final capsuleFinder = find.byKey(
            const ValueKey('bookshelf-source-filter-capsule'),
          );
          expect(capsuleFinder, findsOneWidget, reason: config.name);
          final menu = tester.widget<AppleGlassMenu>(capsuleFinder);
          expect(menu.filled, isFalse);
          expect(menu.sourceStyle, isTrue);
          expect(menu.symbol, 'books.vertical');
          expect(
            tester.getSize(capsuleFinder),
            Size(AppleGlassSourceGeometry.widthFor(390), 44),
          );
          expect(tester.getTopLeft(capsuleFinder).dx, 8);
          expect(menu.selected, SourceId.wenku8.name);
          expect(
            find.descendant(of: find.byType(AppBar), matching: capsuleFinder),
            findsOneWidget,
            reason: config.name,
          );
          final title = find.descendant(
            of: find.byType(AppBar),
            matching: find.text('书架'),
          );
          expect(title, findsOneWidget, reason: config.name);
          expect(
            tester.getCenter(title).dx,
            closeTo(tester.view.physicalSize.width / 2, 1),
            reason: config.name,
          );
          final actions = find.byType(AppleGlassActions);
          expect(
            tester.getCenter(actions).dy,
            closeTo(tester.getCenter(capsuleFinder).dy, 1),
            reason: config.name,
          );
          final glassDecoration =
              tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: capsuleFinder,
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as ShapeDecoration;
          expect(glassDecoration.shape, isA<StadiumBorder>());
          expect(glassDecoration.color, isNot(config.accent));
          expect(
            find.descendant(
              of: capsuleFinder,
              matching: find.byIcon(CupertinoIcons.book),
            ),
            findsOneWidget,
            reason: config.name,
          );
          final filterLabel = find.descendant(
            of: capsuleFinder,
            matching: find.text(SourceId.wenku8.label),
          );
          final line = tester.renderObject<RenderParagraph>(filterLabel);
          expect(line.didExceedMaxLines, isFalse);

          final fallbackPill =
              find
                  .descendant(
                    of: capsuleFinder,
                    matching: find.byType(Semantics),
                  )
                  .first;
          final semNode = tester.getSemantics(fallbackPill);
          expect(
            semNode.getSemanticsData().hasFlag(ui.SemanticsFlag.isButton),
            isTrue,
            reason: config.name,
          );
          expect(
            semNode.label,
            '书架筛选，当前${SourceId.wenku8.label}',
            reason: config.name,
          );

          // The native menu has a checked-popup fallback on non-iOS test hosts.
          await tester.tap(capsuleFinder);
          await tester.pumpAndSettle();
          expect(find.text('全部书源'), findsWidgets);
          await tester.tap(
            find.byWidgetPredicate(
              (widget) =>
                  widget is CheckedPopupMenuItem<String> &&
                  widget.value == 'all',
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.descendant(
              of: capsuleFinder,
              matching: find.text('全部书源'),
            ),
            findsOneWidget,
            reason: config.name,
          );
          expect(
            tester.getSemantics(fallbackPill).label,
            '书架筛选，当前全部书源',
            reason: config.name,
          );

          await tester.tap(capsuleFinder);
          await tester.pumpAndSettle();
          await tester.tap(
            find.byWidgetPredicate(
              (widget) =>
                  widget is CheckedPopupMenuItem<String> &&
                  widget.value == SourceId.wenku8.name,
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.descendant(
              of: capsuleFinder,
              matching: find.text(SourceId.wenku8.label),
            ),
            findsOneWidget,
            reason: config.name,
          );
          expect(
            tester.getSemantics(fallbackPill).label,
            '书架筛选，当前${SourceId.wenku8.label}',
            reason: config.name,
          );
          expect(tester.takeException(), isNull);
        }
      } finally {
        semantics.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'test6图05: 阅读历史章节入口 keeps its solid accent fill under delete confirmation',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        // Verify concise empty-title fallback rules.
        expect(
          historyChapterCapsuleLabel(
            const ReadingHistory(
              novelId: '1',
              novelName: '测试小说',
              volumeId: 'v1',
              volumeName: '第一卷',
              chapterId: 'c1',
              chapterTitle: '  插图  ',
              lastReadAt: 1700000000,
              progress: 0,
              progressPage: 3,
              cover: '',
              author: '作者',
            ),
          ),
          '插图',
        );
        expect(
          historyChapterCapsuleLabel(
            const ReadingHistory(
              novelId: '2',
              novelName: '测试小说',
              volumeId: 'v1',
              volumeName: '第一卷',
              chapterId: 'c2',
              chapterTitle: '   ',
              lastReadAt: 1700000000,
              progress: 0,
              progressPage: 12,
              cover: '',
              author: '作者',
            ),
          ),
          '第 12 页',
        );
        expect(
          historyChapterCapsuleLabel(
            const ReadingHistory(
              novelId: '3',
              novelName: '测试小说',
              volumeId: 'v1',
              volumeName: '第一卷',
              chapterId: '9801',
              chapterTitle: '',
              lastReadAt: 1700000000,
              progress: 0,
              progressPage: 0,
              cover: '',
              author: '作者',
            ),
          ),
          '章节 9801',
        );

        final items = <ReadingHistory>[
          const ReadingHistory(
            novelId: '100',
            novelName: '我买下了与她的每周密会～以五千日圆为借口，共度两人时光～',
            volumeId: 'v1',
            volumeName: '第一卷',
            chapterId: 'c-100',
            chapterTitle: '插图',
            lastReadAt: 1732700000,
            progress: 0,
            progressPage: 1,
            cover: '',
            author: '羽田宇佐',
          ),
          const ReadingHistory(
            novelId: '101',
            novelName: '漫长章节标题压力测试卷',
            volumeId: 'v2',
            volumeName: '第二卷',
            chapterId: 'c-101',
            chapterTitle: '第一卷 漫长旅途的终点与再次启程的黎明序曲 第十二章 在暴风雪停歇之后的边境车站重逢',
            lastReadAt: 1732690000,
            progress: 0,
            progressPage: 6,
            cover: '',
            author: '测试作者',
          ),
          const ReadingHistory(
            novelId: '102',
            novelName: '空章节名回退测试',
            volumeId: 'v3',
            volumeName: '第三卷',
            chapterId: 'c-102',
            chapterTitle: '',
            lastReadAt: 1732680000,
            progress: 0,
            progressPage: 9,
            cover: '',
            author: '测试作者',
          ),
          for (var i = 3; i < 26; i++)
            ReadingHistory(
              novelId: 'lazy-$i',
              novelName: '历史条目 $i',
              volumeId: 'v',
              volumeName: '第一卷',
              chapterId: 'c-$i',
              chapterTitle: '第 $i 章 远端懒加载测试',
              lastReadAt: 1732600000 - i * 60,
              progress: 0,
              progressPage: 1,
              cover: '',
              author: '作者 $i',
            ),
        ];

        for (final config in [
          (
            name: 'iphone-light',
            size: const Size(402, 874),
            brightness: Brightness.light,
            accent: const Color(0xFF007AFF),
          ),
          (
            name: 'narrow-dark',
            size: const Size(320, 690),
            brightness: Brightness.dark,
            accent: const Color(0xFF0A84FF),
          ),
        ]) {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = config.size;
          addTearDown(tester.view.reset);

          final historyCubit = _SeededHistoryCubit(items);
          addTearDown(historyCubit.close);

          final baseTheme = iosGlassTheme(config.brightness);
          final themed = baseTheme.copyWith(
            colorScheme: baseTheme.colorScheme.copyWith(primary: config.accent),
          );

          await tester.pumpWidget(
            BlocProvider<HistoryCubit>.value(
              value: historyCubit,
              child: MaterialApp(
                key: ValueKey('history-${config.name}'),
                theme: themed,
                home: const HistoryPage(),
              ),
            ),
          );
          await tester.pump();

          // 1) Visible capsule shows ONLY chapter title — no book icon, no `继续阅读` or `-` text.
          final firstCapsule = find.byKey(
            const ValueKey('history-chapter-capsule-100'),
          );
          expect(firstCapsule, findsOneWidget, reason: config.name);
          expect(_pillFill(tester, firstCapsule), config.accent);
          expect(find.byType(AppleGlassButton), findsNothing);

          expect(
            find.descendant(of: firstCapsule, matching: find.text('插图')),
            findsOneWidget,
            reason: config.name,
          );
          expect(
            find.textContaining('继续阅读'),
            findsNothing,
            reason: '${config.name}: visible 继续阅读 prefix removed',
          );
          expect(
            find.byIcon(Icons.menu_book_outlined),
            findsNothing,
            reason: '${config.name}: leading book icon removed on iOS',
          );

          // 2) VoiceOver semantics preserves `继续阅读：插图` button meaning.
          final semNode = tester.getSemantics(firstCapsule);
          expect(
            semNode.getSemanticsData().hasFlag(ui.SemanticsFlag.isButton),
            isTrue,
            reason: config.name,
          );
          expect(semNode.label, '继续阅读：插图', reason: config.name);

          final position = tester.getRect(firstCapsule);
          final firstTitle = find.text(items.first.novelName);
          await tester.longPress(firstTitle);
          await tester.pumpAndSettle();
          expect(find.text('删除历史记录'), findsOneWidget);
          expect(firstCapsule.hitTestable(), findsNothing);
          expect(tester.getRect(firstCapsule), position);
          expect(_pillFill(tester, firstCapsule), config.accent);
          await tester.tap(find.text('取消'));
          await tester.pumpAndSettle();
          expect(firstCapsule.hitTestable(), findsOneWidget);

          // 3) Long chapter title & empty-title fallback render cleanly without overflow even at 320pt narrow Dark.
          final longCapsule = find.byKey(
            const ValueKey('history-chapter-capsule-101'),
          );
          expect(longCapsule, findsOneWidget, reason: config.name);
          expect(
            tester.getRect(longCapsule).right,
            lessThanOrEqualTo(config.size.width),
            reason: config.name,
          );

          await tester.ensureVisible(
            find.byKey(const ValueKey('history-chapter-capsule-102')),
          );
          await tester.pump();
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('history-chapter-capsule-102')),
              matching: find.text('第 9 页'),
            ),
            findsOneWidget,
            reason: config.name,
          );

          // 4) Lazy ListView.builder: far offscreen item #25 is NOT pre-built until scrolled.
          expect(
            find.byKey(const ValueKey('history-chapter-capsule-lazy-25')),
            findsNothing,
            reason: '${config.name}: offscreen history pills stay lazy',
          );
          expect(tester.takeException(), isNull);
        }
      } finally {
        semantics.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Android keeps Material actions and grouped settings with a transparent detail header',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            platform: TargetPlatform.android,
            useMaterial3: true,
          ),
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: BookDetailsView(
                    info: _sampleNovelInfo(),
                    volumes: _manyVolumes(2),
                    source: SourceId.wenku8,
                    inShelf: false,
                    onBookmark: () async {},
                    onRead: (_) {},
                  ),
                ),
                const ReaderSettingGroup(
                  key: ValueKey('android-display-section'),
                  children: [
                    ReaderSettingRow(
                      icon: Icons.text_fields,
                      title: '字号',
                      description: '24 点',
                      trailing: SizedBox(width: 80, height: 24),
                    ),
                    ReaderSettingRow(
                      icon: Icons.format_line_spacing,
                      title: '行距',
                      description: '1.7 倍',
                      trailing: SizedBox(width: 80, height: 24),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(FilledButton), findsNWidgets(2));
      expect(
        find.ancestor(
          of: find.byType(BookDetailsHeader),
          matching: find.byType(Card),
        ),
        findsNothing,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('detail-bookmark'))),
        const Size(56, 56),
      );
      final androidDivider = tester.widget<Divider>(
        find.descendant(
          of: find.byKey(const ValueKey('android-display-section')),
          matching: find.byType(Divider),
        ),
      );
      expect(androidDivider.thickness, 0.5);
      expect(
        androidDivider.color,
        ThemeData(
          platform: TargetPlatform.android,
          useMaterial3: true,
        ).colorScheme.onSurface.withValues(alpha: .12),
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Android BookDetailsView keeps white foreground over primary fill when bookmarked',
    (tester) async {
      final theme = ThemeData(
        platform: TargetPlatform.android,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF007AFF)),
      );
      var inShelf = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: StatefulBuilder(
              builder:
                  (context, setState) => BookDetailsView(
                    info: _sampleNovelInfo(),
                    volumes: _manyVolumes(2),
                    source: SourceId.wenku8,
                    inShelf: inShelf,
                    onBookmark: () async => setState(() => inShelf = !inShelf),
                    onRead: (_) {},
                  ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('detail-bookmark')));
      await tester.pumpAndSettle();
      expect(inShelf, isTrue);

      final bookmarkButtonFinder = find.descendant(
        of: find.byKey(const ValueKey('detail-bookmark')),
        matching: find.byType(FilledButton),
      );
      final bookmarkButton = tester.widget<FilledButton>(bookmarkButtonFinder);
      expect(
        bookmarkButton.style?.backgroundColor?.resolve(const {}),
        theme.colorScheme.primary,
      );
      expect(
        bookmarkButton.style?.foregroundColor?.resolve(const {}),
        Colors.white,
      );
      expect(
        IconTheme.of(tester.element(find.byType(MaterialBookmarkGlyph))).color,
        Colors.white,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'iOS HistoryPage omits the single-segment source slider and its height across online sources',
    (tester) async {
      final previousSource = activeSource.value;
      final prevHistory = historySelectedSource.value;
      addTearDown(() {
        activeSource.value = previousSource;
        historySelectedSource.value = prevHistory;
      });

      final items = [
        const ReadingHistory(
          novelId: 'hm:1',
          novelName: '一周一次买下同班同学的那些事',
          volumeId: 'v-1',
          volumeName: '第一卷',
          chapterId: 'c-407',
          chapterTitle: '第407话',
          lastReadAt: 1733188320000,
          progressPage: 1,
          progress: 0,
          cover: '',
          author: '羽田宇佐',
        ),
        const ReadingHistory(
          novelId: 'bili:1',
          novelName: '无职转生',
          volumeId: 'v-1',
          volumeName: '第一卷',
          chapterId: 'c-1',
          chapterTitle: '第1话',
          lastReadAt: 1733188310000,
          progressPage: 1,
          progress: 0,
          cover: '',
          author: '作者乙',
        ),
        const ReadingHistory(
          novelId: 'lnv:1',
          novelName: '轻小说百科测试',
          volumeId: 'v-1',
          volumeName: '第一卷',
          chapterId: 'c-2',
          chapterTitle: '第2话',
          lastReadAt: 1733188300000,
          progressPage: 1,
          progress: 0,
          cover: '',
          author: '作者丙',
        ),
        const ReadingHistory(
          novelId: '1',
          novelName: '文库8测试',
          volumeId: 'v-1',
          volumeName: '第一卷',
          chapterId: 'c-3',
          chapterTitle: '第3话',
          lastReadAt: 1733188290000,
          progressPage: 1,
          progress: 0,
          cover: '',
          author: '作者丁',
        ),
        const ReadingHistory(
          novelId: 'src:sfacg_public:1',
          novelName: 'SF测试',
          volumeId: 'v-1',
          volumeName: '第一卷',
          chapterId: 'c-4',
          chapterTitle: '第4话',
          lastReadAt: 1733188280000,
          progressPage: 1,
          progress: 0,
          cover: '',
          author: '作者戊',
        ),
      ];

      final sfRule = SourceId.rule('sfacg_public', label: 'SF轻小说（公开目录）');
      SourceId.registerRules([sfRule]);
      addTearDown(() => SourceId.registerRules(const []));

      final cases = [
        (source: SourceId.huanmeng, novelId: 'hm:1'),
        (source: SourceId.bili, novelId: 'bili:1'),
        (source: SourceId.lnovel, novelId: 'lnv:1'),
        (source: SourceId.wenku8, novelId: '1'),
        (source: sfRule, novelId: 'src:sfacg_public:1'),
      ];

      for (final testCase in cases) {
        final source = testCase.source;
        historySelectedSource.value = source.name;
        final historyCubit = _SeededHistoryCubit(items);
        addTearDown(historyCubit.close);

        await tester.pumpWidget(
          BlocProvider<HistoryCubit>.value(
            value: historyCubit,
            child: MaterialApp(
              key: ValueKey('history-no-slider-${source.name}'),
              theme: iosGlassTheme(Brightness.light),
              home: const HistoryPage(),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('阅读历史'), findsOneWidget, reason: source.name);
        final historySwitch = find.byKey(const ValueKey('history-source-switch'));
        expect(
          find.descendant(of: find.byType(AppBar), matching: historySwitch),
          findsOneWidget,
          reason: source.name,
        );
        expect(
          find.descendant(
            of: historySwitch,
            matching: find.text(source.label),
          ),
          findsOneWidget,
          reason: source.name,
        );
        expect(
          find.byType(CupertinoSlidingSegmentedControl<dynamic>),
          findsNothing,
          reason: source.name,
        );
        expect(
          find.byType(SegmentedButton<dynamic>),
          findsNothing,
          reason: source.name,
        );
        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(appBar.bottom, isNull, reason: source.name);
        expect(
          find.byKey(ValueKey('history-chapter-capsule-${testCase.novelId}')),
          findsOneWidget,
          reason: source.name,
        );
        expect(tester.takeException(), isNull);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}

class _FakeSourceDb extends Fake implements RustLibApi {
  @override
  Future<void> crateApiDatabaseSaveProperty({
    required String key,
    required String value,
  }) async {}
}
