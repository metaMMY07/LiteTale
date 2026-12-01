import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/models/book_detail_hint.dart';
import 'package:wild/services/book_cover_preview.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/widgets/book_details_view.dart';
import 'package:wild/widgets/cached_image.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'support/epub_fixture.dart';

class _Image extends ImageProvider<_Image> {
  final ready = Completer<ImageInfo>();
  @override
  Future<_Image> obtainKey(ImageConfiguration c) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(_Image key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(ready.future);
}

class _PreviewSpy extends BookCoverPreviewCache {
  var work = 0;

  @override
  Future<BookCoverPreview?> fromUrl(String key, String url) async {
    work++;
    return null;
  }

  @override
  Future<BookCoverPreview?> capture(String key, ui.Image image) async {
    work++;
    return null;
  }
}

class _LongCatalog extends ListBase<Chapter> {
  var reads = 0;

  @override
  int get length => 10000;
  @override
  set length(int value) => throw UnsupportedError('read-only catalog');

  @override
  Chapter operator [](int index) {
    RangeError.checkValidIndex(index, this);
    reads++;
    return Chapter(title: '章节 $index', cid: 'c$index', aid: 'bili:1', url: '');
  }

  @override
  void operator []=(int index, Chapter value) =>
      throw UnsupportedError('read-only catalog');
}

const info = NovelInfo(
  title: '通用小说',
  author: '',
  status: '',
  finUpdate: '',
  imgUrl: '',
  introduce: '',
  tags: [],
  heat: '',
  trending: '',
  isAnimated: false,
);
const chapters = [
  Chapter(title: '第一章', cid: 'one', aid: 'bili:1', url: ''),
  Chapter(title: '第二章', cid: 'two', aid: 'bili:1', url: ''),
];
const volumes = [
  Volume(id: 'empty', title: '空卷', chapters: []),
  Volume(id: 'main', title: '正文卷', chapters: chapters),
];

Future<ui.Image> _pixels(WidgetTester tester) async {
  late ui.Image result;
  await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(epubFixturePng());
    result = (await codec.getNextFrame()).image;
    codec.dispose();
  });
  return result;
}

Widget _cover(
  _Image provider,
  BookCoverPreviewCache cache, {
  String url = 'https://example.invalid/a.png',
  bool reduced = false,
}) => MaterialApp(
  theme: materialYouTheme(Brightness.light, seedColor: Colors.green),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Scaffold(
      body: SizedBox(
        width: 120,
        height: 180,
        child: BookCoverImage(
          url: url,
          source: SourceId.bili,
          imageProvider: provider,
          previewCache: cache,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'landed book detail keeps the decoded cover while its own image loads',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      final image = await _pixels(tester);
      final flight = BookCoverFlight(Object(), image);
      final waitingCover = _Image();
      final platform = defaultTargetPlatform;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: ThemeData(platform: platform),
          home: const Scaffold(),
        ),
      );
      navigator.currentState!.push(
        BookCoverRoute<void>(
          settings: const RouteSettings(name: '/novel/info'),
          flight: flight,
          builder:
              (_) => Scaffold(
                body: BookDetailsHeader(
                  source: SourceId.bili,
                  coverImageProvider: waitingCover,
                  renderBackdrop: false,
                ),
              ),
        ),
      );
      await tester.pumpAndSettle();
      const landing = ValueKey('cover-landing-image');
      expect(tester.widget<RawImage>(find.byKey(landing)).image, same(image));

      waitingCover.ready.complete(ImageInfo(image: await _pixels(tester)));
      await tester.pumpAndSettle();
      expect(find.byKey(landing), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'iOS synopsis stays in place when the current chapter first appears',
    (tester) async {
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
      Widget detail(String? chapter) => MaterialApp(
        theme: iosGlassTheme(Brightness.light),
        home: Scaffold(
          body: BookDetailsView(
            info: book,
            volumes: volumes,
            source: SourceId.bili,
            resumeChapterId: chapter,
            onRead: (_) {},
          ),
        ),
      );
      await tester.pumpWidget(detail(null));
      final synopsis = find.text('简介');
      final initial = tester.getRect(synopsis);
      expect(find.text('开始阅读'), findsOneWidget);
      await tester.pumpWidget(detail('one'));
      expect(tester.getRect(synopsis), initial);
      expect(find.text('继续阅读'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'the synopsis opens at half height and expands without shifting the detail page',
    (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final introduction = List.filled(18, '<p>这是一段小说简介。</p>').join();
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            body: BookDetailsView(
              info: NovelInfo(
                title: '通用小说',
                author: '',
                status: '',
                finUpdate: '',
                imgUrl: '',
                introduce: '$introduction<p>完整简介的最后一段。</p>',
                tags: const [],
                heat: '',
                trending: '',
                isAnimated: false,
              ),
              volumes: volumes,
              source: SourceId.bili,
              onRead: (_) {},
            ),
          ),
        ),
      );
      final preview = find.byKey(const ValueKey('detail-introduction'));
      final previewRect = tester.getRect(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      final sheet = find.byType(DraggableScrollableSheet);
      expect(tester.getSize(sheet).height, closeTo(437, 2));
      // Start on the header so the same scroll controller can expand the sheet.
      final start = tester.getTopLeft(sheet) + const Offset(130, 40);
      await tester.dragFrom(start, const Offset(0, -310));
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, closeTo(874, 2));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(tester.getRect(preview), previewRect);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('opening a long volume builds the nearby chapters only', (
    tester,
  ) async {
    final long = _LongCatalog();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BookDetailsView(
            info: info,
            volumes: [
              volumes.first,
              Volume(id: 'long', title: '长卷', chapters: long),
            ],
            source: SourceId.bili,
            onRead: (_) {},
          ),
        ),
      ),
    );
    final volume = find.byKey(const ValueKey('volume-1'));
    await tester.ensureVisible(volume);
    await tester.tap(volume);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-1-c0')), findsOneWidget);
    expect(long.reads, lessThan(100));
  });

  testWidgets(
    'a ready grid decode serves detail without Android preview work',
    (tester) async {
      const url = 'https://example.invalid/open-book.png';
      final coverCache = _PreviewSpy();
      final imageCache = PaintingBinding.instance.imageCache;
      final gridProvider = ResizeImage(
        CachedImageProvider(url, source: SourceId.bili),
        width: 320,
      );
      final image = await _pixels(tester);
      final key = await gridProvider.obtainKey(ImageConfiguration.empty);
      imageCache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(
          SynchronousFuture(ImageInfo(image: image)),
        ),
      );
      addTearDown(() => imageCache.evict(key));
      coverCache.reveal('bili:${sourceRevision.value}:$url', pixels: 320);
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(
            Brightness.light,
          ).copyWith(platform: TargetPlatform.android),
          home: Scaffold(
            body: BookCoverImage(
              source: SourceId.bili,
              url: url,
              width: 112,
              height: 168,
              cacheWidth: 128,
              preferPaintedSize: true,
              previewCache: coverCache,
            ),
          ),
        ),
      );
      final raw = tester.widget<RawImage>(find.byType(RawImage));
      expect(raw.image, isNotNull);
      expect(
        find.byKey(const ValueKey('cover-android-placeholder')),
        findsNothing,
      );
      expect(coverCache.work, 0);
    },
  );

  testWidgets('loaded detail updates the same header and cover elements', (
    tester,
  ) async {
    const hint = BookDetailHint(title: '列表标题', coverUrl: '');
    final ready = ValueNotifier(false);
    addTearDown(ready.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: ready,
            builder:
                (context, loaded, _) =>
                    loaded
                        ? BookDetailsView(
                          info: info,
                          hint: hint,
                          volumes: volumes,
                          source: SourceId.bili,
                          onRead: (_) {},
                        )
                        : const BookDetailsView.loading(
                          source: SourceId.bili,
                          hint: hint,
                          loading: Center(child: Text('等待详情')),
                        ),
          ),
        ),
      ),
    );
    final header = tester.state(find.byType(BookDetailsHeader));
    final cover = tester.element(find.byType(BookCoverImage));
    expect(find.text('列表标题'), findsOneWidget);
    ready.value = true;
    await tester.pump();
    expect(find.text(info.title), findsOneWidget);
    expect(find.text('等待详情'), findsNothing);
    expect(tester.state(find.byType(BookDetailsHeader)), same(header));
    expect(tester.element(find.byType(BookCoverImage)), same(cover));
  });

  testWidgets(
    'new cover fades in place; a previously displayed memory hit is immediate',
    (tester) async {
      final cache = BookCoverPreviewCache(), provider = _Image();
      await tester.pumpWidget(_cover(provider, cache));
      final frame = tester.getRect(find.byType(BookCoverImage));
      final pixels = await _pixels(tester);
      provider.ready.complete(ImageInfo(image: pixels));
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<FadeTransition>(find.byKey(const ValueKey('cover-reveal')))
            .opacity
            .value,
        lessThan(1),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final opacity =
          tester
              .widget<FadeTransition>(
                find.byKey(const ValueKey('cover-reveal')),
              )
              .opacity
              .value;
      expect(opacity, greaterThan(0));
      expect(opacity, lessThan(1));
      expect(tester.getRect(find.byType(BookCoverImage)), frame);
      await tester.pump(const Duration(milliseconds: 450));
      expect(
        find.byKey(const ValueKey('cover-android-placeholder')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_cover(provider, cache));
      expect(
        tester
            .widget<FadeTransition>(find.byKey(const ValueKey('cover-reveal')))
            .opacity
            .value,
        1,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('recycled cover ignores a late frame from the previous book', (
    tester,
  ) async {
    final cache = BookCoverPreviewCache(), previous = _Image(), next = _Image();
    await tester.pumpWidget(_cover(previous, cache));
    await tester.pumpWidget(
      _cover(next, cache, url: 'https://example.invalid/b.png'),
    );
    final pixels = await _pixels(tester);
    final nextPixels = pixels.clone();
    previous.ready.complete(ImageInfo(image: pixels));
    await tester.pump();
    expect(find.byKey(const ValueKey('cover-reveal')), findsNothing);
    next.ready.complete(ImageInfo(image: nextPixels));
    // A replaced provider delivers on a microtask after the current frame;
    // build the frame scheduled by its listener before inspecting the tree.
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('cover-reveal')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'reduced motion displays the first frame without a delayed reveal',
    (tester) async {
      final provider = _Image();
      await tester.pumpWidget(
        _cover(provider, BookCoverPreviewCache(), reduced: true),
      );
      provider.ready.complete(ImageInfo(image: await _pixels(tester)));
      await tester.pump();
      expect(
        tester
            .widget<FadeTransition>(find.byKey(const ValueKey('cover-reveal')))
            .opacity
            .value,
        1,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'missing metadata, resume and volume controls work across sources on $platform',
      (tester) async {
        tester.view.physicalSize = const Size(390, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        for (final source in [
          SourceId.wenku8,
          SourceId.lightNovelShelf,
          SourceId.lnovel,
          SourceId.bili,
          SourceId.huanmeng,
          SourceId.rule('sfacg_public'),
        ]) {
          String? selected;
          await tester.pumpWidget(
            MaterialApp(
              theme:
                  platform == TargetPlatform.iOS
                      ? iosGlassTheme(Brightness.light)
                      : materialYouTheme(Brightness.light),
              home: Scaffold(
                body: BookDetailsView(
                  key: ValueKey(source),
                  info: info,
                  volumes: volumes,
                  source: source,
                  resumeChapterId: 'two',
                  onRead: (c) => selected = c.cid,
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('简介'), findsNothing);
          expect(find.textContaining('作者：'), findsNothing);
          expect(find.text('书评'), findsNothing);
          await tester.tap(find.byKey(const ValueKey('detail-read')));
          await tester.pump();
          expect(selected, 'two');
          await tester.ensureVisible(find.byKey(const ValueKey('volume-1')));
          await tester.tap(find.byKey(const ValueKey('volume-1')));
          await tester.pump();
          expect(find.byKey(const ValueKey('chapter-1-two')), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'empty directory cannot start reading and large text stays within a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: Scaffold(
              body: BookDetailsView(
                info: info,
                volumes: const [],
                source: SourceId.bili,
                onRead: (_) => fail('No chapter exists'),
              ),
            ),
          ),
        ),
      );
      final button = tester.widget<AppButton>(
        find.byKey(const ValueKey('detail-read')),
      );
      expect(button.onPressed, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mobile detail backdrop survives hint-to-loaded transition, stays behind fixed top bar, and updates on cover or source changes',
    (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const urlA = 'https://example.invalid/cover-a.png';
      const urlB = 'https://example.invalid/cover-b.png';
      final imageCache = PaintingBinding.instance.imageCache;
      final imgA = await _pixels(tester);
      final imgB = imgA.clone();
      final keyA = await ResizeImage(
        CachedImageProvider(urlA, source: SourceId.bili),
        width: 128,
      ).obtainKey(ImageConfiguration.empty);
      final keyB = await ResizeImage(
        CachedImageProvider(urlB, source: SourceId.bili),
        width: 128,
      ).obtainKey(ImageConfiguration.empty);
      imageCache.putIfAbsent(
        keyA,
        () => OneFrameImageStreamCompleter(
          SynchronousFuture(ImageInfo(image: imgA)),
        ),
      );
      imageCache.putIfAbsent(
        keyB,
        () => OneFrameImageStreamCompleter(
          SynchronousFuture(ImageInfo(image: imgB)),
        ),
      );
      addTearDown(() {
        imageCache.evict(keyA);
        imageCache.evict(keyB);
      });

      const hintA = BookDetailHint(title: '预览书名', coverUrl: urlA);
      const loadedSame = NovelInfo(
        title: '正式书名',
        author: '作者',
        status: '连载',
        finUpdate: '2026-11-27',
        imgUrl: urlA,
        introduce: '简介内容',
        tags: [],
        heat: '',
        trending: '',
        isAnimated: false,
      );
      const loadedOther = NovelInfo(
        title: '正式书名',
        author: '作者',
        status: '连载',
        finUpdate: '2026-11-27',
        imgUrl: urlB,
        introduce: '简介内容',
        tags: [],
        heat: '',
        trending: '',
        isAnimated: false,
      );

      Widget buildDetail({
        NovelInfo? detail,
        BookDetailHint? hint = hintA,
        bool inShelf = true,
      }) => MaterialApp(
        theme:
            defaultTargetPlatform == TargetPlatform.iOS
                ? iosGlassTheme(Brightness.light)
                : materialYouTheme(Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(
            padding: EdgeInsets.only(top: 59),
            disableAnimations: true,
          ),
          child: Scaffold(
            extendBodyBehindAppBar: true,
            appBar: AppBar(
              title: const Text('小说详情'),
              backgroundColor: Colors.transparent,
            ),
            body:
                detail == null
                    ? BookDetailsView.loading(
                      key: const ValueKey('detail-view'),
                      source: SourceId.bili,
                      hint: hint,
                      loading: const Center(child: Text('等待详情')),
                    )
                    : BookDetailsView(
                      key: const ValueKey('detail-view'),
                      info: detail,
                      hint: hint,
                      volumes: volumes,
                      source: SourceId.bili,
                      inShelf: inShelf,
                      onBookmark: () async {},
                      onRead: (_) {},
                    ),
          ),
        ),
      );

      await tester.pumpWidget(buildDetail(detail: null));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      await tester.pump();

      final backdrop = find.byKey(
        ValueKey(
          defaultTargetPlatform == TargetPlatform.iOS
              ? 'ios-detail-cover-backdrop'
              : 'android-detail-cover-backdrop',
        ),
      );
      expect(backdrop, findsOneWidget);
      expect(tester.getRect(backdrop).top, 0);

      // Transition from loading hint to loaded info with the same cover URL:
      // the backdrop must remain intact instead of disappearing.
      await tester.pumpWidget(buildDetail(detail: loadedSame));
      await tester.pump();
      expect(backdrop, findsOneWidget);
      expect(tester.getRect(backdrop).top, 0);

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        // Colored shelf bookmark glass action keeps tint + white icon.
        final bookmark = tester.widget<ReaderRoundAction>(
          find.byKey(const ValueKey('detail-bookmark')),
        );
        expect(bookmark.preserveTint, isTrue);
        expect(
          bookmark.tint,
          iosGlassTheme(Brightness.light).colorScheme.primary,
        );
        expect(
          bookmark.color,
          iosGlassTheme(Brightness.light).colorScheme.onPrimary,
        );
      }

      // Scrollable header starts below the fixed top bar.
      final scrollRect = tester.getRect(find.byType(CustomScrollView));
      expect(scrollRect.top, greaterThan(59));
      expect(
        tester.getRect(find.text('小说详情')).bottom,
        lessThanOrEqualTo(scrollRect.top),
      );

      // Changing cover URL updates to the new cover backdrop cleanly.
      await tester.pumpWidget(buildDetail(detail: loadedOther));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      await tester.pump();
      expect(backdrop, findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  test('Android uses layered surfaces without replacing the selected seed', () {
    final theme = materialYouTheme(Brightness.dark, seedColor: Colors.teal);
    expect(
      theme.scaffoldBackgroundColor,
      theme.colorScheme.surfaceContainerLow,
    );
    expect(theme.cardTheme.color, theme.colorScheme.surfaceContainerHigh);
    expect(
      theme.searchBarTheme.backgroundColor?.resolve({}),
      theme.colorScheme.secondaryContainer,
    );
    expect(
      theme.colorScheme,
      ColorScheme.fromSeed(seedColor: Colors.teal, brightness: Brightness.dark),
    );
  });
}
