import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:path_provider/path_provider.dart';
import '../test/support/epub_fixture.dart';
import '../test/support/pdf_page_fixture.dart';
import '../test/support/huanmeng_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/pages/comics/comic_reader_page.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/network/copy_app_protocol.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/app_launch_screen.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/services/reader_page_controller.dart';
import 'package:wild/services/source_import_file.dart';
import 'package:wild/settings/rule_source_manager.dart';
import 'package:wild/sources/rule_source_registry.dart';
import 'package:wild/services/huanmeng_api_session.dart';
import 'package:wild/services/huanmeng_http_transport.dart';
import 'package:wild/sources/huanmeng_source.dart';
import 'package:wild/widgets/wenku_webview.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as api;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('iOS PDF fits small scans without zooming ordinary pages', (tester) async {
    const channel = MethodChannel('methods');
    final root = await channel.invokeMethod<String>('dataRoot');
    final name = '.probe_pdf_${DateTime.now().microsecondsSinceEpoch}';
    final probe = File('$root/local_epub/$name');
    await probe.parent.create(recursive: true);
    await probe.create(exclusive: true);
    addTearDown(() => probe.delete());
    await probe.writeAsBytes(localPdfPageFixture(), flush: true);
    for (final page in <int?>[null, 0, 1, 2, 3, 4]) {
      final result = await channel.invokeMapMethod<String, Object>('localPdf', {
        'file': name,
        if (page != null) 'page': page,
      });
      expect(result?['count'], 5);
      final codec = await ui.instantiateImageCodec(result!['image'] as Uint8List);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      try {
        final ratio = image.width / image.height;
        if (page == null || page < 2) {
          expect(ratio, closeTo(page == 1 ? 1.31 : 0.76, 0.03));
          expect(page == 1 ? image.width : image.height, page == null ? 600 : 2400);
          final rgba = (await image.toByteData())!;
          // A mirrored crop would lose the scan despite the correct aspect ratio.
          for (final fraction in [0.1, 0.5, 0.9]) {
            final x = (image.width * fraction).floor();
            final y = (image.height * fraction).floor();
            expect(rgba.getUint8((y * image.width + x) * 4), lessThan(30));
          }
        } else {
          expect(ratio, closeTo(612 / 792, 0.002));
        }
      } finally {
        image.dispose();
      }
    }
  });

  testWidgets(
    'iOS Copy image requests follow CDN redirects and decode',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      server.listen((request) async {
        if (request.uri.path == '/redirect') {
          await request.response.redirect(Uri(path: '/page.png'));
        } else {
          request.response.headers.contentType = ContentType('image', 'png');
          request.response.contentLength = png.length;
          request.response.add(png);
          await request.response.close();
        }
      });
      final entry = Uri.http('127.0.0.1:${server.port}', '/redirect');
      final transport = ComicHttpTransport();
      final response = await transport.get(entry, copyImage: true);
      expect(response.statusCode, 200);
      expect(response.finalUri.path, '/page.png');
      final codec = await ui.instantiateImageCodec(response.bytes);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 1);
      frame.image.dispose();
      codec.dispose();
      await expectLater(
        transport.get(entry, copyImage: true, requestMaxBytes: png.length - 1),
        throwsA(isA<ComicHttpException>()),
      );
    },
    skip: !Platform.isIOS,
  );
  testWidgets(
    'iOS Copy opens the actual recommendation, detail and reader widgets',
    (tester) async {
      final repository = await ComicRepository.open(
        accountStore: MemoryComicAccountStore(),
        libraryStore: MemoryComicLibraryStore(),
      );
      addTearDown(repository.close);
      Future<void> waitFor(Finder target) async {
        final elapsed = Stopwatch()..start();
        while (target.evaluate().isEmpty &&
            elapsed.elapsed < const Duration(seconds: 45)) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(target, findsWidgets);
      }

      await tester.pumpWidget(
        BlocProvider(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: ComicHomePage(repository: repository),
          ),
        ),
      );
      final cards = find.byType(ComicCoverCard);
      await waitFor(cards);
      // The feed changes over time. The next test pins the reported book ID.
      final card = cards.first;
      final book = tester.widget<ComicCoverCard>(card).comic;
      await tester.ensureVisible(card);
      final reveal = find.descendant(
        of: card,
        matching: find.byKey(const ValueKey('cover-reveal')),
      );
      await waitFor(reveal);
      await tester.pump(const Duration(milliseconds: 500));
      final tileImage = tester.element(reveal);
      await tester.tap(card);
      final detail = find.byType(AppleDetailGlass);
      await waitFor(detail);
      final previews = find.descendant(
        of: detail,
        matching: find.byKey(const ValueKey('glass-preview')),
      );
      for (var frame = 0; frame < 24; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(previews, findsNothing);
      }
      await waitFor(find.text('开始阅读'));
      await tester.pump(const Duration(milliseconds: 650));
      expect(
        find.descendant(of: detail, matching: find.byType(UiKitView)),
        findsAtLeastNWidgets(3),
      );
      final route = ModalRoute.of(tester.element(detail))!;
      Navigator.of(tester.element(detail)).pop();
      await tester.pump(const Duration(milliseconds: 650));
      await route.completed.timeout(const Duration(seconds: 5));
      await tester.pump();
      expect(tester.element(reveal), same(tileImage));
      expect(tester.widget<FadeTransition>(reveal).opacity.value, 1);
      debugPrint('COPY iOS return: original cover retained, native controls mounted');

      await tester.tap(card);
      await waitFor(find.text('开始阅读'));
      final read = find.byKey(const ValueKey('comic-detail-read'));
      await tester.ensureVisible(read);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(read);
      final reader = find.byType(ComicReaderPage);
      await waitFor(reader);
      final page = tester.widget<ComicReaderPage>(reader);
      expect(page.detail.comic.pathWord, book.pathWord);
      expect(page.chapters, isNotEmpty);
      await waitFor(find.descendant(
        of: reader,
        matching: find.byWidgetPredicate(
          (w) => w is RawImage && w.image != null && w.image!.width > 100,
        ),
      ));
      debugPrint('COPY iOS UI ${book.pathWord}: ${page.chapters.length} '
          'chapters, opened first image');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 300));
    },
    skip: !Platform.isIOS || !const bool.fromEnvironment('COPY_LIVE_TEST'),
  );
  testWidgets(
    'iOS Copy opens a recommended book and decodes the first and last page',
    (tester) async {
      const id = 'bachushengjiandeyongzhebianchenglenvhaizi';
      const config = ComicSourceConfig.copy;
      final transport = ComicHttpTransport();
      await CopyAppProtocol.instance.prepareIdentity();
      final reader = ComicApi(config: config, transport: transport);
      final detail = await reader.loadDetail(id);
      expect(detail.comic.pathWord, id);
      expect(detail.comic.title, isNotEmpty);
      final catalog = await reader.loadChapters(id);
      expect(catalog.items, isNotEmpty);
      final chapter = await reader.loadChapter(id, catalog.items.first.id);
      expect(chapter.isComplete, isTrue);
      expect(chapter.pages.length, greaterThan(5));
      final images = ComicImageRepository(config: config, transport: transport);
      addTearDown(images.clear);
      for (final page in [chapter.pages.first, chapter.pages.last]) {
        final image = await images.load(page);
        final codec = await ui.instantiateImageCodec(image.bytes);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, greaterThan(0));
        frame.image.dispose();
        codec.dispose();
      }
      debugPrint('COPY iOS $id: ${catalog.total} chapters, '
          '${chapter.pages.length} pages, first and last decoded');
    },
    skip: !Platform.isIOS || !const bool.fromEnvironment('COPY_LIVE_TEST'),
  );
  testWidgets(
    'iOS native Copy alternate origin returns real reader JSON',
    (tester) async {
      const id = 'bachushengjiandeyongzhebianchenglenvhaizi';
      final response = await ComicHttpTransport().get(
        Uri.parse('https://api.copy4000.com/api/v3/comic2/$id?platform=3'),
        headers: CopyAppProtocol.instance.headers(),
        copyReader: true,
      );
      expect(response.statusCode, 200);
      expect(jsonDecode(response.text)['results']['comic']['path_word'], id);
    },
    skip: !Platform.isIOS || !const bool.fromEnvironment('COPY_LIVE_TEST'),
  );
  testWidgets(
    'built-in Huanmeng uses direct HTTP on iOS and reads real public chapters',
    (tester) async {
      expect(Platform.isIOS, isTrue);
      expect(api.availableSources, contains(SourceId.huanmeng));
      expect(api.availableSources, isNot(contains(SourceId.esj)));
      final source = api.huanmengSource;
      expect(source.transport, isA<HuanmengHttpTransport>());
      final stopwatch = Stopwatch()..start();
      final first = await source.list();
      final second = await source.list(page: 2);
      expect(first.records, isNotEmpty);
      expect(
        second.records.any(
          (book) => !first.records.any((a) => a.aid == book.aid),
        ),
        isTrue,
      );
      final search = await source.search('败北', 'title', 1);
      expect(search.records.any((book) => book.aid == 'hm:4799'), isTrue);
      final detail = await source.detail('hm:4799');
      final chapters = detail.volumes.expand((volume) => volume.chapters);
      expect(chapters.any((chapter) => chapter.cid == 'hm:4799:1841'), isTrue);
      final chapter = await source.chapter('hm:4799', 'hm:4799:1841');
      expect(chapter.content.length, greaterThan(200));
      expect(chapter.content, isNot(contains('接口密码错误')));
      expect(chapter.content, isNot(contains('书籍下架通知')));
      final result = {
        'platform': 'iOS simulator native Dart HTTP',
        'list': first.records.length,
        'next': second.records.length,
        'search': search.records.length,
        'chapters': chapters.length,
        'chapterCharacters': chapter.content.length,
        'elapsedMs': stopwatch.elapsedMilliseconds,
      };
      stdout.writeln('HUANMENG_IOS_LIVE_RESULT=${jsonEncode(result)}');
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            appBar: AppBar(title: const Text('幻梦轻小说')),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('原站公开接口：搜索、目录、正文通过'),
                Text('书名：${detail.info.title}'),
                Text('目录：${chapters.length}章'),
                Text('正文：${chapter.content.length}字符'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await binding.takeScreenshot('huanmeng-ios-direct-api-live');
      expect(tester.takeException(), isNull);
    },
    skip: !const bool.fromEnvironment('HUANMENG_LIVE_TEST'),
    timeout: const Timeout(Duration(seconds: 90)),
  );
  testWidgets(
    'native Huanmeng browser protocol handles JSON, 429 and byte bounds with offline fixtures',
    (tester) async {
      expect(api.availableSources, contains(SourceId.huanmeng));
      final web = WenkuWebView();
      try {
        await web.initialize(
          onLoaded: () {},
          onError: (_) {},
          normalBrowserUserAgent: true,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: Scaffold(body: web.build()),
          ),
        );
        await web.loadUrl('about:blank');
        await tester.pump(const Duration(milliseconds: 300));
        final uri = Uri.parse(
          'https://www.huanmengacg.com/index.php/bookapi/content?password=${HuanmengSource.publicApiKey}&bid=7&cid=11',
        );
        // Only the app-authored request/probe runs in real WebKit. Fetch is stubbed;
        // no successful live-source request or Cloudflare clearance is implied.
        Future<Map<String, dynamic>> readFixture(
          String response,
          String token,
        ) async {
          await web.executeScript(
            'window.fetch=async(url,options)=>{window.__fixtureRequest={url,credentials:options.credentials,redirect:options.redirect};return $response;};true;',
          );
          await web.executeScript(HuanmengApiSession.fetchScript(uri, token));
          for (var i = 0; i < 35; i++) {
            final result = HuanmengApiSession.decodeProbe(
              await web.executeScript(HuanmengApiSession.fetchProbe),
            );
            if (result['token'] == token && result['done'] == true) {
              return result;
            }
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          throw StateError('Offline WebKit protocol fixture did not complete');
        }

        final data = {
          'data': {'content': '<p>离线协议测试</p>'},
        };
        final normal = await readFixture(
          'new Response(${jsonEncode(jsonEncode(data))},{status:200,headers:{"Content-Type":"application/json"}})',
          'native_json',
        );
        expect(HuanmengApiSession.decodeEnvelope(normal['text']), data);
        final request = HuanmengApiSession.decodeProbe(
          await web.executeScript('JSON.stringify(window.__fixtureRequest)'),
        );
        expect(request, {
          'url': uri.toString(),
          'credentials': 'same-origin',
          'redirect': 'error',
        });
        final limited = await readFixture(
          'new Response(new ReadableStream({start(){}}),{status:429,headers:{"Retry-After":"240"}})',
          'native_429',
        );
        expect(limited['status'], 429);
        expect(limited['retryAfter'], '240');
        final large = await readFixture(
          'new Response(new Uint8Array(2097153),{status:200})',
          'native_size',
        );
        expect(large['tooLarge'], isTrue);
        expect(large['text'], isNull);
        final text = jsonEncode({
          'data': {
            'content': 'Sorry, you have been blocked; 429 Too Many Requests',
          },
        });
        await web.executeScript(
          'document.body.textContent=${jsonEncode(text)};true;',
        );
        final document = HuanmengApiSession.decodeProbe(
          await web.executeScript(HuanmengApiSession.documentProbe),
        );
        expect(document['challenge'], isFalse);
        expect(document['rateLimited'], isFalse);
        expect(
          HuanmengApiSession.decodeEnvelope(document['text'])['data'],
          isA<Map>(),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: Scaffold(
              body: Column(
                children: [
                  AppleGlassSegments(
                    index: 2,
                    lastLabel: '全部',
                    thirdLabel: '完结',
                    onSelect: (_) {},
                  ),
                  const Text('幻梦：离线 WebKit 协议检查通过'),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await binding.takeScreenshot('huanmeng-offline-webkit-protocol');
        expect(tester.takeException(), isNull);
      } finally {
        await web.dispose();
      }
    },
  );
  testWidgets(
    'native JSON document picker imports original Huanmeng source and reloads',
    (tester) async {
      var saved = '';
      final registry = RuleSourceRegistry(
        read: () async => saved,
        write: (value) async => saved = value,
      );
      addTearDown(registry.dispose);
      await registry.load(builtIns: []);
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            appBar: AppBar(title: const Text('书源与账号')),
            body: CustomScrollView(
              slivers: [RuleSourceManager(registry: registry)],
            ),
          ),
        ),
      );
      final root = await getApplicationSupportDirectory();
      final file = File('${root.path}/ios-source-import-fixture.json');
      await file.writeAsString(huanmengSourceJson);
      addTearDown(() async {
        if (await file.exists()) await file.delete();
      });
      await tester.tap(find.text('本地文件'));
      await tester.pump();
      const methods = MethodChannel('methods');
      var visible = false;
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        visible =
            await methods.invokeMethod<bool>('testSourceDocumentPicker') ??
            false;
        if (visible) break;
      }
      expect(visible, isTrue);
      await Future<void>.delayed(const Duration(seconds: 2));
      await binding.takeScreenshot('ios-source-json-native-picker');
      expect(
        await methods.invokeMethod<bool>('testSourceDocumentPicker', {
          'selectPath': file.path,
        }),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(find.text('确认导入书源'), findsOneWidget);
      expect(find.text('幻梦轻小说'), findsOneWidget);
      expect(saved, isEmpty);
      await binding.takeScreenshot('ios-source-import-preview');
      await tester.ensureVisible(find.text('导入所选书源'));
      await tester.tap(find.text('导入所选书源'));
      await tester.pumpAndSettle();
      expect(registry.entries.single.definition.name, '幻梦轻小说');
      final reload = RuleSourceRegistry(
        read: () async => saved,
        write: (_) async {},
      );
      addTearDown(reload.dispose);
      await reload.load(builtIns: []);
      expect(
        reload.entries.single.definition.importKey,
        'https://www.huanmengacg.com',
      );
      expect(
        reload.entries.single.definition.catalogRule?.next?.legado,
        isNotNull,
      );
      await binding.takeScreenshot('ios-source-installed');
      final canceled = pickSourceImportFile();
      visible = false;
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        visible =
            await methods.invokeMethod<bool>('testSourceDocumentPicker') ??
            false;
        if (visible) break;
      }
      expect(visible, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await methods.invokeMethod<bool>('testSourceDocumentPicker', {
        'cancel': true,
      });
      expect(await canceled, isNull);
      expect(reload.entries, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('native glass and theme overlay survive a real theme change', (
    tester,
  ) async {
    final brightness = ValueNotifier(Brightness.light);
    addTearDown(brightness.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder<Brightness>(
        valueListenable: brightness,
        builder:
            (_, value, __) => MaterialApp(
              themeAnimationDuration: Duration.zero,
              theme: iosGlassTheme(value),
              home: Scaffold(
                backgroundColor:
                    value == Brightness.light ? Colors.white : Colors.black,
                body: Column(
                  children: [
                    AppleGlassToolbar(
                      source: '哔哩轻小说',
                      onSource: () {},
                      onSearch: () {},
                      onTheme: () {},
                    ),
                    const AppleGlassCard(
                      child: ListTile(
                        title: Text('主题与纸张'),
                        subtitle: Text('原生玻璃分组'),
                      ),
                    ),
                    AppleGlassMenu(
                      label: '分类',
                      items: const [
                        {'group': '日常', 'label': '校园', 'value': 'school'},
                      ],
                      onSelect: (_) {},
                    ),
                    const Text('主题切换期间正文保留在原位'),
                  ],
                ),
                bottomNavigationBar: AppleGlassBottomBar(
                  index: 0,
                  onSelect: (_) {},
                ),
              ),
            ),
      ),
    );
    await tester.pumpAndSettle();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await binding.takeScreenshot('ios-native-glass');
    const reveal = MethodChannel('litetale/theme_reveal');
    expect(await reveal.invokeMethod<bool>('prepare'), isTrue);
    expect(await reveal.invokeMethod<bool>('status'), isTrue);
    brightness.value = Brightness.dark;
    await tester.pump();
    expect(
      await reveal.invokeMethod<bool>('status'),
      isTrue,
      reason: 'Changing the theme must preserve the frozen overlay',
    );
    await reveal.invokeMethod<void>('animate');
    final details = await reveal.invokeMapMethod<String, dynamic>('details');
    expect(details!['visible'], isTrue);
    if (details['reducedMotion'] != true) {
      expect(details['maskWidth'], details['width']);
      expect(details['animating'], isTrue);
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (details['reducedMotion'] != true) {
      expect(await reveal.invokeMethod<bool>('freezeForCapture'), isTrue);
    }
    final middle = await binding.takeScreenshot('ios-theme-mid');
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(middle));
    final frame = await codec.getNextFrame();
    final rgba = (await frame.image.toByteData())!;
    var light = 0;
    for (var i = 0; i < rgba.lengthInBytes; i += 4) {
      if (rgba.getUint8(i) > 240 &&
          rgba.getUint8(i + 1) > 240 &&
          rgba.getUint8(i + 2) > 240) {
        light++;
      }
    }
    if (details['reducedMotion'] != true) {
      expect(light / (frame.image.width * frame.image.height), greaterThan(.4));
    }
    frame.image.dispose();
    codec.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(await reveal.invokeMethod<bool>('status'), isFalse);
    await binding.takeScreenshot('ios-theme-dark');
  });

  testWidgets('startup shows the book and ordinary themed spinner', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: iosGlassTheme(Brightness.light),
        home: const AppLaunchScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await binding.takeScreenshot('ios-startup-book');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('iOS controls and ordinary paging use system colors', (
    tester,
  ) async {
    await IosSystemColors.initialize();
    const palette = MethodChannel('litetale/apple_palette');
    final native = await palette.invokeMapMethod<String, dynamic>('colors');
    expect(
      IosSystemColors.color('ios-blue', Brightness.light).toARGB32(),
      (native!['light'] as Map)['ios-blue'],
    );
    final controller = ReaderPageController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: iosGlassTheme(Brightness.light),
        home: Scaffold(
          body: Column(
            children: [
              const AppleGlassCard(child: ListTile(title: Text('系统颜色与玻璃卡片'))),
              AppButton.filledIcon(
                onPressed: () {},
                icon: const Icon(Icons.book),
                label: const Text('继续阅读'),
              ),
              AppSwitchListTile(
                title: const Text('使用纸张背景'),
                value: true,
                onChanged: (_) {},
              ),
              AppSlider(value: .5, onChanged: (_) {}),
              AppTextFormField(
                decoration: const InputDecoration(labelText: '用户名'),
                autofillHints: const [AutofillHints.username],
              ),
              AppleGlassFilterBar(
                labels: const ['更新', '发布', '总访问', '总推荐', '总收藏', '月访问'],
                index: 2,
                onSelect: (_) {},
              ),
              Expanded(
                child: PageView(
                  controller: controller,
                  children: const [
                    Center(child: Text('普通分页：第一页')),
                    Center(child: Text('普通分页：第二页')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // UIKit platform views finish composition after Flutter's last scheduled frame.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 50));
    final bar = tester.getRect(find.byType(AppleGlassFilterBar));
    final screen = tester.getSize(find.byType(Scaffold));
    final screenshot = await binding.takeScreenshot('ios-unified-controls');
    final codec = await ui.instantiateImageCodec(
      Uint8List.fromList(screenshot),
    );
    final frame = await codec.getNextFrame();
    final rgba =
        (await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List();
    final scale = frame.image.width / screen.width;
    var labelPixels = 0;
    for (
      var y = ((bar.top + 8) * scale).round();
      y < ((bar.bottom - 8) * scale).round();
      y++
    ) {
      for (
        var x = ((bar.left + 16) * scale).round();
        x < ((bar.right - 16) * scale).round();
        x++
      ) {
        final offset = (y * frame.image.width + x) * 4;
        if (rgba[offset] < 100 &&
            rgba[offset + 1] < 100 &&
            rgba[offset + 2] < 100) {
          labelPixels++;
        }
      }
    }
    frame.image.dispose();
    codec.dispose();
    expect(
      labelPixels,
      greaterThan(50),
      reason:
          'UIKit selector text must be visible in the actual composited frame',
    );
    final scroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(AppleGlassFilterBar),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.drag(find.byType(AppleGlassFilterBar), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(
      scroll.position.pixels,
      greaterThan(0),
      reason: 'Native selector must let horizontal pans scroll the strip',
    );
    await controller.turn(1);
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'system EPUB handoff presents and cancellation keeps the original',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: const Scaffold(body: Center(child: Text('在系统菜单中选择图书'))),
        ),
      );
      await tester.pumpAndSettle();
      final root = await getTemporaryDirectory();
      final file = File('${root.path}/litetale-books-acceptance.epub');
      final bytes = buildEpubFixture();
      await file.writeAsBytes(bytes);
      const books = MethodChannel('litetale/apple_books');
      final opening = books.invokeMapMethod<String, dynamic>('open', {
        'path': file.path,
        'title': '原书样式测试',
      });
      var visible = false;
      for (var i = 0; i < 30; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        visible = await books.invokeMethod<bool>('status') ?? false;
        if (visible) break;
      }
      expect(visible, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await binding.takeScreenshot('ios-books-handoff');
      await books.invokeMethod<void>('cancel');
      expect((await opening)?['completed'], isFalse);
      expect(await file.readAsBytes(), bytes);
      await file.delete();
    },
  );
}
