// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:wild/cubits/font_settings_cubit.dart';
import 'package:wild/cubits/reader_background_cubit.dart';
import 'package:wild/cubits/reader_curl_cubit.dart';
import 'package:wild/cubits/volume_control_cubit.dart';
import 'package:wild/pages/novel/bottom_bar_height_cubit.dart';
import 'package:wild/pages/novel/font_size_cubit.dart';
import 'package:wild/pages/novel/html_reader_cubit.dart';
import 'package:wild/pages/novel/left_padding_cubit.dart';
import 'package:wild/pages/novel/line_height_cubit.dart';
import 'package:wild/pages/novel/paragraph_spacing_cubit.dart';
import 'package:wild/pages/novel/reader_cubit.dart';
import 'package:wild/pages/novel/reader_type_cubit.dart';
import 'package:wild/pages/novel/right_padding_cubit.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/pages/novel/top_bar_height_cubit.dart';
import 'package:wild/services/bili_browser.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/reading_progress.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as api;
import 'package:wild/src/rust/api/wenku8.dart' show PageStatsNovelCover;
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/utils/bili_site_dom.dart';
import 'package:wild/widgets/reader_settings_binding.dart';
import 'package:wild/widgets/reader_settings_panel.dart';
import 'package:wild/widgets/source_website.dart';

const _book = NovelInfo(
  title: '一周一次买下同班同学的那些事',
  author: '羽田宇佐',
  status: '连载',
  finUpdate: '2026-11-26',
  imgUrl: '',
  introduce: '',
  tags: [],
  heat: '',
  trending: '',
  isAnimated: false,
);

const _volumes = [
  Volume(
    id: 'bili:3605:vol:1',
    title: '第一卷',
    chapters: [
      Chapter(
        title: '第三话',
        url: 'bili:3605:101',
        aid: 'bili:3605',
        cid: 'bili:3605:101',
      ),
      Chapter(
        title: '第四话',
        url: 'bili:3605:102',
        aid: 'bili:3605',
        cid: 'bili:3605:102',
      ),
    ],
  ),
];

String _section(String label, int count) =>
    List.generate(count, (i) => '$label第${i + 1}段：那天的回忆一直留在心底，谁也没有先开口打破沉默。')
        .join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SourceId previousSource;
  late int previousRevision;

  setUp(() {
    previousSource = activeSource.value;
    previousRevision = sourceRevision.value;
    activeSource.value = SourceId.bili;
    sourceRevision.value = 1200;
  });

  tearDown(() {
    activeSource.value = previousSource;
    sourceRevision.value = previousRevision;
  });

  test(
    'recognizes real paragraph-end incomplete markers across variants and ignores normal prose',
    () {
      for (final incomplete in [
        '随着这个小小的声音，宫城的手摸到了吊坠的链子，将藏在衣服里的挂饰拉了出来。然后，她以比那时候命令我……（內容加載失敗！請刷新或更換瀏覽器）',
        '第一段正常文字\n然后，她停下了脚步……( 内容加載失敗 ! \u3000請刷新或更换\u200b瀏覽器 )\u00a0',
        '前文段落\n未完待续﹙內容\n載入失敗，請重新整理\u2060﹚  \n本章结构后缀',
        '前文段落\n截断段尾（内容加载失败！请刷新）\n下一分页残留段落',
      ]) {
        expect(
          biliHasIncompleteChapterNotice(incomplete),
          isTrue,
          reason: incomplete,
        );
      }

      for (final normalProse in [
        '人物说：（內容加載失敗！請刷新或更換瀏覽器）。但故事还在继续。',
        '「（內容加載失敗！請刷新或更換瀏覽器）」她念出手机屏幕上的提示。',
        '屏幕上弹出了内容加载失败，请刷新或更换浏览器的字样。',
        '（内容加载失败大概只是信号不好吧）',
        '「不要。」\n一个冷淡的回答传来。\n今天的晚饭是在家庭餐厅吃的。\n所以剩下的就只有和宫城聊聊今天的回忆了。',
      ]) {
        expect(
          biliHasIncompleteChapterNotice(normalProse),
          isFalse,
          reason: normalProse,
        );
      }
    },
  );

  test(
    'multi-page chapter performs one bounded normal reload on an incomplete subpage and preserves paragraph order',
    () async {
      const p1 = '「不要。」\n今天的晚饭是在家庭餐厅吃的。';
      const p2Incomplete =
          '随着这个小小的声音……然后，她以比那时候命令我……（內容加載失敗！請刷新或更換瀏覽器）';
      const p2Recovered =
          '所以剩下的就只有和宫城聊聊今天的回忆了。\n「不用什么氛围感，今天已经很开心了。」';
      const p3 = '「好。」\n「好。」';
      const u1 = 'https://www.bilinovel.net/novel/3605/101.html';
      const u2 = 'https://www.bilinovel.net/novel/3605/101_2.html';
      const u3 = 'https://www.bilinovel.net/novel/3605/101_3.html';

      final port = _ReloadAwareChapterPort({
        u1: [
          [
            {'ready': true, 'content': p1, 'next': u2},
          ],
        ],
        u2: [
          // First navigation stays incomplete across the entire grace window.
          [
            {'ready': true, 'content': '$p2Incomplete\n结构尾注', 'next': u3},
          ],
          // Second navigation (bounded reload) returns complete prose.
          [
            {'ready': true, 'content': p2Recovered, 'next': u3},
          ],
        ],
        u3: [
          [
            {'ready': true, 'content': p3, 'next': null},
          ],
        ],
      });
      final session = BiliBrowserSession(
        operationTimeout: const Duration(seconds: 1),
        pollInterval: const Duration(milliseconds: 1),
        verificationGrace: const Duration(milliseconds: 4),
      )..attach(port, 0);
      addTearDown(session.dispose);

      final chapter = await session.chapter('bili:3605', 'bili:3605:101');
      expect(chapter.content, '$p1\n$p2Recovered\n$p3');
      expect(port.urls, [u1, u2, u2, u3, 'about:blank']);
    },
  );

  test(
    'persistently incomplete subpage fails the whole chapter after one bounded reload and keeps 403/challenge distinct',
    () async {
      const u1 = 'https://www.bilinovel.net/novel/3605/101.html';
      const u2 = 'https://www.bilinovel.net/novel/3605/101_2.html';
      const u3 = 'https://www.bilinovel.net/novel/3605/101_3.html';
      final port = _ChapterPort(
        {
          u1: [
            {'ready': true, 'content': '第一页正常正文', 'next': u2},
            {'ready': true, 'content': '第一页正常正文', 'next': u2},
          ],
        },
        fallback: (url) => {
          'url': url,
          'ready': false,
          'content': '',
          'contentIncomplete': true,
          'next': u3,
        },
      );
      final session = BiliBrowserSession(
        operationTimeout: const Duration(seconds: 1),
        pollInterval: const Duration(milliseconds: 1),
        verificationGrace: const Duration(milliseconds: 4),
      )..attach(port, 0);
      addTearDown(session.dispose);

      await expectLater(
        session.chapter('bili:3605', 'bili:3605:101'),
        throwsA(
          isA<BiliSiteVerificationRequired>()
              .having((e) => e.contentRequired, 'contentRequired', isTrue)
              .having((e) => e.target.toString(), 'target', u2)
              .having((e) => e.message, 'message', contains('稍后重试')),
        ),
      );
      expect(port.urls.where((u) => u == u2), hasLength(2));
      expect(port.urls, isNot(contains(u3)));

      // Access denial and interactive verification must not trigger content reloads.
      final deniedPort = _ChapterPort(
        const {},
        fallback: (url) => {'url': url, 'ready': false, 'accessDenied': true},
      );
      final deniedSession = BiliBrowserSession(
        operationTimeout: const Duration(seconds: 1),
        pollInterval: const Duration(milliseconds: 1),
        verificationGrace: const Duration(milliseconds: 4),
      )..attach(deniedPort, 0);
      addTearDown(deniedSession.dispose);
      await expectLater(
        deniedSession.chapter('bili:3605', 'bili:3605:101'),
        throwsA(isA<BiliSiteAccessDenied>()),
      );
      expect(deniedPort.urls, [u1, 'about:blank']);
    },
  );

  test(
    'incomplete chapters never enter cache, pre-existing bad cache entries are evicted, and targeted reload keeps healthy chapters',
    () async {
      final original = api.bookSources[SourceId.bili]!;
      final fake = _MutableBiliSource();
      api.bookSources[SourceId.bili] = fake;
      addTearDown(() => api.bookSources[SourceId.bili] = original);

      const badAid = 'bili:3605', badCid = 'bili:3605:101';
      const healthyCid = 'bili:3605:102';

      fake.responses[healthyCid] = const SourceChapter('邻章完整正文');
      final healthy = await api.readerChapter(aid: badAid, cid: healthyCid);
      expect(healthy.content, '邻章完整正文');
      expect(fake.calls[healthyCid], 1);

      // 1. Incomplete chapter is rejected and not cached.
      fake.responses[badCid] = const SourceChapter(
        '前段正常正文\n截断……（內容加載失敗！請刷新或更換瀏覽器）',
      );
      await expectLater(
        api.readerChapter(aid: badAid, cid: badCid),
        throwsA(
          isA<BiliSiteVerificationRequired>().having(
            (e) => e.contentRequired,
            'contentRequired',
            isTrue,
          ),
        ),
      );
      expect(api.debugPeekReaderChapterCache(aid: badAid, cid: badCid), isNull);

      // 2. Even if a corrupt entry already existed in cache, reading evicts it
      //    without disturbing the healthy cached neighbour chapter.
      api.debugSeedReaderChapterCache(
        aid: badAid,
        cid: badCid,
        chapter: const SourceChapter('旧坏缓存（內容加載失敗！請刷新或更換瀏覽器）\n残留段'),
      );
      fake.responses[badCid] = const SourceChapter('恢复后的完整章节正文');
      final recovered = await api.readerChapter(aid: badAid, cid: badCid);
      expect(recovered.content, '恢复后的完整章节正文');
      expect(fake.calls[badCid], 2);
      expect(
        await api.readerChapter(aid: badAid, cid: healthyCid),
        same(healthy),
      );
      expect(fake.calls[healthyCid], 1);

      // 3. Explicit single-chapter refresh bypasses only the targeted chapter.
      fake.responses[badCid] = const SourceChapter('再次重读后的最新完整正文');
      final refreshed = await api.readerChapter(
        aid: badAid,
        cid: badCid,
        refresh: true,
      );
      expect(refreshed.content, '再次重读后的最新完整正文');
      expect(fake.calls[badCid], 3);
      expect(
        await api.readerChapter(aid: badAid, cid: healthyCid),
        same(healthy),
      );
      expect(fake.calls[healthyCid], 1);
    },
  );

  for (final paginated in [true, false]) {
    final mode = paginated ? 'paginated' : 'scroll';

    test(
      '$mode reader preserves logical anchor across repeated incomplete failures and in-place chapter reload',
      () async {
        final prefix = '${_section('前文', 12)}\n「不要。」\n今天的晚饭是在家庭餐厅吃的。';
        final anchorOffset = prefix.indexOf('「不要。」');
        final partial =
            '$prefix\n随着这个小小的声音……（內容加載失敗！請刷新或更換瀏覽器）\n${_section('残余', 6)}';
        final complete =
            '$prefix\n所以剩下的就只有和宫城聊聊今天的回忆了。\n${_section('完整续文', 20)}';

        final incompleteError = BiliSiteVerificationRequired(
          target: Uri.parse('https://www.bilinovel.net/novel/3605/101.html'),
          kind: BiliProbeKind.chapter,
          revision: sourceRevision.value,
          contentRequired: true,
        );

        var attempt = 0;
        final saved = <ReadingProgress>[];
        final progress = ReadingProgressQueue(write: (p) async => saved.add(p));

        if (paginated) {
          final cubit = ReaderCubit(
            novelInfo: _book,
            initialAid: 'bili:3605',
            initialCid: 'bili:3605:101',
            initialVolumes: _volumes,
            fontSizeCubit: FontSizeCubit(),
            paragraphSpacingCubit: ParagraphSpacingCubit(),
            lineHeightCubit: LineHeightCubit(),
            topBarHeightCubit: TopBarHeightCubit(),
            bottomBarHeightCubit: BottomBarHeightCubit(),
            leftPaddingCubit: LeftPaddingCubit(),
            rightPaddingCubit: RightPaddingCubit(),
            fontSettingsCubit: FontSettingsCubit(),
            progress: progress,
            sessionGeneration: (_) => 0,
            read: ({required aid, required cid}) async {
              attempt++;
              if (attempt <= 2) throw incompleteError;
              return SourceChapter(attempt == 3 ? partial : complete);
            },
          );
          addTearDown(cubit.close);

          // Fail twice at the requested anchor, then recover on third attempt.
          await cubit.loadChapter(initialSourceOffset: anchorOffset);
          expect(
            (cubit.state as ReaderError).cause,
            same(incompleteError),
          );
          await cubit.loadChapter(refresh: true);
          expect(
            (cubit.state as ReaderError).cause,
            same(incompleteError),
          );
          await cubit.loadChapter(refresh: true);
          final firstLoaded = cubit.state as ReaderLoaded;
          final anchorPage = firstLoaded.currentPageIndex;
          expect(anchorPage, greaterThan(0));
          expect(
            firstLoaded.pages[anchorPage].content,
            isNotEmpty,
          );

          // In-place reloadCurrentChapter expands page count while keeping the anchor.
          await cubit.reloadCurrentChapter();
          final reloaded = cubit.state as ReaderLoaded;
          expect(reloaded.pages.length, greaterThan(firstLoaded.pages.length));
          expect(reloaded.currentPageIndex, anchorPage);
        } else {
          final cubit = HtmlReaderCubit(
            novelInfo: _book,
            initialAid: 'bili:3605',
            initialCid: 'bili:3605:101',
            initialVolumes: _volumes,
            initialTextOffset: anchorOffset,
            progress: progress,
            sessionGeneration: (_) => 0,
            read: ({required aid, required cid}) async {
              attempt++;
              if (attempt <= 2) throw incompleteError;
              return SourceChapter(attempt == 3 ? partial : complete);
            },
          );
          addTearDown(cubit.close);

          await cubit.loadChapter();
          expect(
            (cubit.state as HtmlReaderError).cause,
            same(incompleteError),
          );
          await cubit.retryChapter(refresh: true);
          expect(
            (cubit.state as HtmlReaderError).cause,
            same(incompleteError),
          );
          await cubit.retryChapter(refresh: true);
          final firstLoaded = cubit.state as HtmlReaderLoaded;
          expect(firstLoaded.initialOffset, anchorOffset);

          cubit.recordVisibleOffset('bili:3605', 'bili:3605:101', anchorOffset + 12);
          await cubit.reloadCurrentChapter();
          final reloaded = cubit.state as HtmlReaderLoaded;
          expect(reloaded.rawContent, complete);
          expect(reloaded.initialOffset, anchorOffset + 12);
        }
      },
    );

    test(
      '$mode reader cancels in-flight chapter reload on chapter switch and drops late results',
      () async {
        final slowFirst = Completer<SourceChapter>();
        var firstCancelled = false;
        final saved = <ReadingProgress>[];
        final progress = ReadingProgressQueue(write: (p) async => saved.add(p));

        Future<SourceChapter> read({
          required String aid,
          required String cid,
        }) {
          if (cid == 'bili:3605:101') {
            ReadRequest.current?.onCancel((_) => firstCancelled = true);
            return slowFirst.future;
          }
          return Future.value(const SourceChapter('第四话正常完整正文'));
        }

        if (paginated) {
          final cubit = ReaderCubit(
            novelInfo: _book,
            initialAid: 'bili:3605',
            initialCid: 'bili:3605:101',
            initialVolumes: _volumes,
            fontSizeCubit: FontSizeCubit(),
            paragraphSpacingCubit: ParagraphSpacingCubit(),
            lineHeightCubit: LineHeightCubit(),
            topBarHeightCubit: TopBarHeightCubit(),
            bottomBarHeightCubit: BottomBarHeightCubit(),
            leftPaddingCubit: LeftPaddingCubit(),
            rightPaddingCubit: RightPaddingCubit(),
            fontSettingsCubit: FontSettingsCubit(),
            progress: progress,
            sessionGeneration: (_) => 0,
            read: read,
          );
          addTearDown(cubit.close);

          final pending = cubit.loadChapter(initialSourceOffset: 80);
          await Future<void>.delayed(Duration.zero);
          await cubit.loadChapter(
            aid: 'bili:3605',
            cid: 'bili:3605:102',
            initialPage: 0,
          );
          expect(firstCancelled, isTrue);
          slowFirst.complete(const SourceChapter('迟到的第三话旧正文'));
          await pending;
          await progress.flush();

          final loaded = cubit.state as ReaderLoaded;
          expect(loaded.cid, 'bili:3605:102');
          expect(saved.every((p) => p.chapterId == 'bili:3605:102'), isTrue);
        } else {
          final cubit = HtmlReaderCubit(
            novelInfo: _book,
            initialAid: 'bili:3605',
            initialCid: 'bili:3605:101',
            initialVolumes: _volumes,
            initialTextOffset: 80,
            progress: progress,
            sessionGeneration: (_) => 0,
            read: read,
          );
          addTearDown(cubit.close);

          final pending = cubit.loadChapter();
          await Future<void>.delayed(Duration.zero);
          await cubit.loadChapter(aid: 'bili:3605', cid: 'bili:3605:102');
          expect(firstCancelled, isTrue);
          slowFirst.complete(const SourceChapter('迟到的第三话旧正文'));
          await pending;
          await progress.flush();

          final loaded = cubit.state as HtmlReaderLoaded;
          expect(loaded.cid, 'bili:3605:102');
          expect(saved.every((p) => p.chapterId == 'bili:3605:102'), isTrue);
        }
      },
    );
  }

  testWidgets(
    'reading settings keeps marks first and triggers reloadCurrentChapter for online books only',
    (tester) async {
      var reloads = 0;
      late ReaderSettingsBinding onlineBinding;
      late ReaderSettingsBinding localBinding;

      Widget wrap(Widget child) => MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => FontSizeCubit()),
          BlocProvider(create: (_) => LineHeightCubit()),
          BlocProvider(create: (_) => ParagraphSpacingCubit()),
          BlocProvider(create: (_) => TopBarHeightCubit()),
          BlocProvider(create: (_) => BottomBarHeightCubit()),
          BlocProvider(create: (_) => LeftPaddingCubit()),
          BlocProvider(create: (_) => RightPaddingCubit()),
          BlocProvider(create: (_) => ReaderTypeCubit()),
          BlocProvider(create: (_) => ThemeCubit()),
          BlocProvider(create: (_) => ReaderBackgroundCubit()),
          BlocProvider(create: (_) => ReaderCurlCubit()),
          BlocProvider(create: (_) => VolumeControlCubit()),
        ],
        child: MaterialApp(home: Scaffold(body: child)),
      );

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) {
              onlineBinding = ReaderSettingsBinding(
                context,
                includeMarks: true,
                includeReloadChapter: true,
              );
              localBinding = ReaderSettingsBinding(
                context,
                includeMarks: true,
                includeReloadChapter: true,
                localEpub: true,
              );
              return ElevatedButton(
                onPressed:
                    () => showReaderSettingsPanel(
                      context,
                      includeMarks: true,
                      onReloadChapter: () async {
                        reloads++;
                      },
                    ),
                child: const Text('打开设置'),
              );
            },
          ),
        ),
      );

      final topRows =
          ((onlineBinding.snapshot()['sections'] as List).first as Map)['rows']
              as List;
      expect(topRows.map((r) => (r as Map)['id']), ['marks', 'reloadChapter']);
      final localTopRows =
          ((localBinding.snapshot()['sections'] as List).first as Map)['rows']
              as List;
      expect(localTopRows.map((r) => (r as Map)['id']), ['marks']);

      await tester.tap(find.text('打开设置'));
      await tester.pumpAndSettle();
      final marksRect = tester.getRect(
        find.byKey(const ValueKey('reader-settings-marks')),
      );
      final reloadRect = tester.getRect(
        find.byKey(const ValueKey('reader-settings-reload-chapter')),
      );
      expect(marksRect.top, lessThan(reloadRect.top));

      await tester.tap(
        find.byKey(const ValueKey('reader-settings-reload-chapter')),
      );
      await tester.pumpAndSettle();
      expect(reloads, 1);
    },
  );

  testWidgets(
    'persistent incomplete error links directly to the normal Bili chapter URL',
    (tester) async {
      final previousLauncher = UrlLauncherPlatform.instance;
      final launcher = _RecordingLauncher();
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = previousLauncher);

      final target = Uri.parse(
        'https://www.bilinovel.net/novel/3605/101_2.html',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SourceWebsiteLink(
              source: SourceId.bili,
              readError: BiliSiteVerificationRequired(
                target: target,
                kind: BiliProbeKind.chapter,
                revision: sourceRevision.value,
                contentRequired: true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('$target'), findsOneWidget);
      await tester.tap(find.text('在浏览器打开原站章节'));
      await tester.pump();
      expect(launcher.urls, ['$target']);
    },
  );
}

class _ReloadAwareChapterPort implements BiliBrowserPort {
  _ReloadAwareChapterPort(this.navigations);

  final Map<String, List<List<Map<String, dynamic>>>> navigations;
  final urls = <String>[];
  String current = 'about:blank';
  List<Map<String, dynamic>>? _activeLoad;

  @override
  Future<void> loadUrl(String url) async {
    current = url;
    urls.add(url);
    final loads = navigations[url];
    if (loads != null && loads.isNotEmpty) {
      _activeLoad = List<Map<String, dynamic>>.from(loads.removeAt(0));
    } else {
      _activeLoad = null;
    }
  }

  @override
  Future<void> setDesktopSite(bool enabled) async {}

  @override
  Future<dynamic> executeScript(String script) async {
    final active = _activeLoad;
    if (active != null && active.isNotEmpty) {
      final item = active.length > 1 ? active.removeAt(0) : active.first;
      return {'url': current, ...item};
    }
    return {'url': current, 'ready': false};
  }
}

class _ChapterPort implements BiliBrowserPort {
  _ChapterPort(this.pages, {this.fallback});

  final Map<String, List<Map<String, dynamic>>> pages;
  final Map<String, dynamic> Function(String url)? fallback;
  final urls = <String>[];
  String current = 'about:blank';

  @override
  Future<void> loadUrl(String url) async {
    current = url;
    urls.add(url);
  }

  @override
  Future<void> setDesktopSite(bool enabled) async {}

  @override
  Future<dynamic> executeScript(String script) async {
    final queue = pages[current];
    if (queue != null && queue.isNotEmpty) {
      return {'url': current, ...queue.removeAt(0)};
    }
    if (fallback != null) return fallback!(current);
    return {'url': current, 'ready': false};
  }
}

class _MutableBiliSource implements BookSource {
  @override
  SourceId get id => SourceId.bili;
  final responses = <String, SourceChapter>{};
  final calls = <String, int>{};

  @override
  Future<SourceChapter> chapter(String bookId, String chapterId) async {
    calls[chapterId] = (calls[chapterId] ?? 0) + 1;
    return responses[chapterId]!;
  }

  @override
  Future<SourceBookDetail> detail(String bookId) => throw UnimplementedError();

  @override
  Future<List<HomeBlock>> discover() => throw UnimplementedError();

  @override
  Future<PageStatsNovelCover> search(String keyword, String type, int page) =>
      throw UnimplementedError();
}

class _RecordingLauncher extends UrlLauncherPlatform {
  final urls = <String>[];

  @override
  get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(url);
    return true;
  }
}
