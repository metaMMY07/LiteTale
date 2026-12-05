import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/comics/venera/pixiv_comic_api.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/comic_account_page.dart';
import 'package:wild/pages/comics/comic_routes.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/sources/book_source.dart' show sourceRevision;
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/source_access_recovery.dart';
import 'package:wild/widgets/source_settings.dart'
    show comicDiscoverySourceHandler;
import 'package:wild/widgets/wenku_webview.dart';

class _FakeContext extends Fake implements BuildContext {
  @override
  bool get mounted => true;

  @override
  T? dependOnInheritedWidgetOfExactType<T extends InheritedWidget>({
    Object? aspect,
  }) => null;
}

class _DirectHttpOverrides extends HttpOverrides {}

class _TestPixivWebView extends WenkuWebView {
  VoidCallback? _loaded;
  String loadedUrl = '';
  bool captureNull = false;

  @override
  Future<void> initialize({
    required VoidCallback onLoaded,
    required void Function(String) onError,
    bool Function(String)? allowMainFrameNavigation,
    VoidCallback? onNavigationBlocked,
    bool normalBrowserUserAgent = false,
    bool iosBiliCompatibility = false,
    bool enableVerificationCookies = false,
  }) async {
    _loaded = onLoaded;
  }

  @override
  Future<void> loadUrl(String url) async {
    loadedUrl = url;
    _loaded?.call();
  }

  @override
  Future<dynamic> executeScript(String script) async => '{"challenge":false}';

  @override
  Future<void> persistSession() async {}

  @override
  Future<SourceBrowserSession?> captureScopedSession(
    SourceAccessIssue issue, {
    MethodChannel channel = const MethodChannel('litetale/web_session'),
  }) async {
    if (captureNull) return null;
    return SourceBrowserSession(
      scope: issue.sessionScope,
      userAgent: 'Mozilla/5.0 TestPixiv',
      capturedAt: DateTime.now(),
      cookiesByOrigin: {
        for (final origin in issue.trustedOrigins)
          origin.origin: [
            SourceBrowserCookie(
              name: 'PHPSESSID',
              value: 'pixiv_ok',
              domain: origin.host,
            ),
          ],
      },
    );
  }

  @override
  Future<void> dispose() async {}

  @override
  Widget buildTransferable() => const SizedBox(key: ValueKey('pixiv-webview'));
}

class _PixivApiWithLastIssue extends PixivComicApi {
  _PixivApiWithLastIssue({
    required super.config,
    required super.transport,
    SourceAccessIssue? issue,
  }) {
    lastAccessIssue = issue;
  }
}

ComicRepository _buildCustomRepo({
  required ComicSite site,
  SourceSessionAuthority? authority,
  ComicApi Function(ComicSourceConfig, ComicHttpTransport)? apiBuilder,
}) {
  final config = ComicSourceConfig(
    site: site,
    apiBase: site == ComicSite.copy
        ? 'https://api.copy2000.online'
        : 'https://www.pixiv.net',
    webBase: site == ComicSite.copy
        ? 'https://www.copy2000.online'
        : 'https://www.pixiv.net',
  );
  final sessions = authority ?? SourceSessionAuthority();
  final transport = ComicHttpTransport(
    clientFactory: () => MockClient((_) async => http.Response('{}', 200)),
    sessionAuthority: sessions,
  );
  final broker = SourceVerificationBroker(sessionAuthority: sessions);
  return ComicRepository(
    config: config,
    transport: transport,
    library: ComicLibraryService(MemoryComicLibraryStore()),
    account: ComicAccountService(
      config: config,
      transport: transport,
      store: MemoryComicAccountStore(),
      verification: broker,
    ),
    verification: broker,
    api: apiBuilder?.call(config, transport),
    sessionAuthority: sessions,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  const secureChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  late Directory tempDir;
  late Map<String, String> secureStore;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('litetale_comic_iso_');
    secureStore = <String, String>{};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathChannel, (call) async {
      switch (call.method) {
        case 'getApplicationSupportDirectory':
        case 'getApplicationDocumentsDirectory':
        case 'getTemporaryDirectory':
          return tempDir.path;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(secureChannel, (call) async {
      final args =
          (call.arguments as Map?)?.cast<Object?, Object?>() ?? const {};
      final key = args['key']?.toString();
      switch (call.method) {
        case 'read':
          return key == null ? null : secureStore[key];
        case 'write':
          if (key != null) secureStore[key] = args['value']?.toString() ?? '';
          return null;
        case 'delete':
          if (key != null) secureStore.remove(key);
          return null;
        case 'readAll':
          return Map<String, String>.from(secureStore);
        case 'deleteAll':
          secureStore.clear();
          return null;
      }
      return null;
    });
  });

  tearDown(() async {
    final controller = ComicWorkspaceController.instance;
    controller.setComicMode(false);
    controller.selectedSource.value = 'comics:copy';
    await controller.dispose();

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathChannel, null);
    messenger.setMockMethodCallHandler(secureChannel, null);
    if (await tempDir.exists()) {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    }
  });

  test(
    'ensureCopyRepository returns isolated Copy repo without replacing active non-Copy repository',
    () async {
      final controller = ComicWorkspaceController.instance;
      final veneraRepo = _buildCustomRepo(
        site: const ComicSite('venera_demo', label: '测试漫画源'),
        authority: controller.sessionAuthority,
      );
      controller.attachRepository(veneraRepo);
      final libraryRevisionBefore = controller.libraryRevision.value;

      final copyRepo = await controller.ensureCopyRepository();

      expect(copyRepo.config.site, ComicSite.copy);
      expect(identical(controller.repositoryIfOpen, veneraRepo), isTrue);
      expect(controller.libraryRevision.value, libraryRevisionBefore);

      final secondCall = await controller.ensureCopyRepository();
      expect(identical(secondCall, copyRepo), isTrue);
    },
  );

  test(
    'selectCopySource respects sourceSelectionGeneration when superseded before Copy open resolves',
    () async {
      final controller = ComicWorkspaceController.instance;
      final veneraRepo = _buildCustomRepo(
        site: const ComicSite('venera_demo', label: '测试漫画源'),
        authority: controller.sessionAuthority,
      );
      controller.attachRepository(veneraRepo);
      controller.selectedSource.value = 'comics:venera_demo';
      controller.setComicMode(false);

      final pending = controller.selectCopySource();
      // Simulate user switching away before async Copy repository opens.
      controller.setComicMode(false);
      await pending;

      expect(identical(controller.repositoryIfOpen, veneraRepo), isTrue);
      expect(controller.selectedSource.value, 'comics:venera_demo');
      expect(controller.comicModeActive.value, isFalse);
    },
  );

  testWidgets(
    'openComicAccountPage routes no-arg to Copy account even on non-Copy active source, and routes explicit non-Copy repo to ImportedComicSourceSettingsPage',
    (tester) async {
      final controller = ComicWorkspaceController.instance;
      final pixivRepo = _buildCustomRepo(
        site: const ComicSite('pixiv_manga', label: 'Pixiv 漫画'),
        authority: controller.sessionAuthority,
        apiBuilder: (c, t) => PixivComicApi(config: c, transport: t),
      );
      controller.attachRepository(pixivRepo);

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: Column(
                    children: [
                      TextButton(
                        key: const ValueKey('open-copy-account'),
                        onPressed:
                            () => unawaited(openComicAccountPage(context)),
                        child: const Text('打开拷贝账号'),
                      ),
                      TextButton(
                        key: const ValueKey('open-pixiv-settings'),
                        onPressed:
                            () => unawaited(
                              openComicAccountPage(
                                context,
                                repository: pixivRepo,
                              ),
                            ),
                        child: const Text('打开Pixiv设置'),
                      ),
                    ],
                  ),
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pre-open Copy's isolated repository and ensure registry is loaded in
      // runAsync (disk IO cannot run in FakeAsync), verifying active
      // _repository stays on Pixiv.
      final openedCopy = await tester.runAsync(() async {
        await ComicSourceRegistry.instance.ensureLoaded();
        return controller.ensureCopyRepository();
      });
      expect(openedCopy?.config.site, ComicSite.copy);
      expect(identical(controller.repositoryIfOpen, pixivRepo), isTrue);

      try {
        // Calling openComicAccountPage(context) with no repository opens Copy's
        // ComicAccountPage and leaves active _repository on Pixiv.
        await tester.tap(find.byKey(const ValueKey('open-copy-account')));
        await tester.pumpAndSettle();

        final accountPage = tester.widget<ComicAccountPage>(
          find.byType(ComicAccountPage),
        );
        expect(accountPage.repository.config.site, ComicSite.copy);
        expect(identical(controller.repositoryIfOpen, pixivRepo), isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.runAsync(() => controller.dispose());
      }
    },
  );

  testWidgets(
    'openComicAccountPage routes explicit non-Copy repository to ImportedComicSourceSettingsPage instead of ComicAccountPage',
    (tester) async {
      final controller = ComicWorkspaceController.instance;
      final pixivRepo = _buildCustomRepo(
        site: const ComicSite('pixiv_manga', label: 'Pixiv 漫画'),
        authority: controller.sessionAuthority,
        apiBuilder: (c, t) => PixivComicApi(config: c, transport: t),
      );
      controller.attachRepository(pixivRepo);

      await tester.runAsync(() => ComicSourceRegistry.instance.ensureLoaded());

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: TextButton(
                    key: const ValueKey('open-pixiv-settings'),
                    onPressed:
                        () => unawaited(
                          openComicAccountPage(context, repository: pixivRepo),
                        ),
                    child: const Text('打开Pixiv设置'),
                  ),
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      try {
        await tester.tap(find.byKey(const ValueKey('open-pixiv-settings')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pumpAndSettle();

        expect(find.byType(ComicAccountPage), findsNothing);
        expect(find.byType(ImportedComicSourceSettingsPage), findsOneWidget);
        expect(
          find.byKey(const ValueKey('comic-source-pixiv-verify')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.runAsync(() => controller.dispose());
      }
    },
  );

  testWidgets(
    'Pixiv single-source settings opens SourceAccessVerificationPage with lastAccessIssue and never marks logged in on dismiss',
    (tester) async {
      final controller = ComicWorkspaceController.instance;
      const entry = ImportedComicSource(
        key: 'manga',
        name: 'Pixiv 漫画',
        version: '1',
        kind: 'pixiv',
        digest: 'pixiv-1',
      );
      final customIssue = SourceAccessIssue(
        kind: SourceAccessKind.loginRequired,
        sourceId: 'pixiv_manga',
        resource: SourceAccessResource.other,
        target: Uri.parse(
          'https://www.pixiv.net/ajax/top/manga?mode=all&lang=zh',
        ),
        verificationUri: Uri.parse('https://www.pixiv.net/'),
        expectedContent: SourceExpectedContent.json,
        message: '请完成 Pixiv 验证',
      );
      final pixivRepo = _buildCustomRepo(
        site: const ComicSite('pixiv_manga', label: 'Pixiv 漫画'),
        authority: controller.sessionAuthority,
        apiBuilder:
            (c, t) => _PixivApiWithLastIssue(
              config: c,
              transport: t,
              issue: customIssue,
            ),
      );
      final opened = OpenComicSource(entry, pixivRepo);

      var confirmCalls = 0;
      var confirmResult = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: ImportedComicSourceSettingsPage(
            source: opened,
            verificationWebViewFactory: _TestPixivWebView.new,
            onConfirmVerificationSession: (issue, web) async {
              confirmCalls++;
              return confirmResult;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('comic-source-account-row')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('comic-source-pixiv-verify')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('comic-source-pixiv-verify')));
      await tester.pumpAndSettle();

      final verifyPage = tester.widget<SourceAccessVerificationPage>(
        find.byType(SourceAccessVerificationPage),
      );
      expect(
        verifyPage.issue.verificationUri.toString(),
        'https://www.pixiv.net/',
      );
      expect(verifyPage.issue.expectedContent, SourceExpectedContent.json);
      expect(verifyPage.issue.target, customIssue.target);

      // Dismissing without confirmation does not show verified feedback.
      await tester.tap(find.byTooltip('取消'));
      await tester.pumpAndSettle();
      expect(confirmCalls, 0);
      expect(find.text('已完成原站验证'), findsNothing);

      // Reopen, fail verification probe first (stays on page), then pass.
      await tester.tap(find.byKey(const ValueKey('comic-source-pixiv-verify')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('我已完成，继续请求'));
      await tester.pumpAndSettle();
      expect(confirmCalls, 1);
      expect(find.byType(SourceAccessVerificationPage), findsOneWidget);

      confirmResult = true;
      await tester.tap(find.text('我已完成，继续请求'));
      await tester.pumpAndSettle();
      expect(confirmCalls, 2);
      expect(find.byType(SourceAccessVerificationPage), findsNothing);
      expect(find.text('已完成原站验证'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Bridge deduplicates concurrent opens, invalidates and retires on digest update or removal, and bumps sourceRevision only',
    () async {
      final registry = ComicSourceRegistry.instance;
      final controller = ComicWorkspaceController.instance;
      final libBefore = controller.libraryRevision.value;
      var sourceRevChanges = 0;
      void onSourceRev() => sourceRevChanges++;
      sourceRevision.addListener(onSourceRev);
      addTearDown(() => sourceRevision.removeListener(onSourceRev));
      final hostContext = _FakeContext();

      installComicSourceIntegration();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) {
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'error': false, 'body': {'ok': true}}))
          ..close();
      });

      final pixivJsonV1 = jsonEncode([
        {
          'bookSourceName': 'Pixiv 漫画',
          'bookSourceType': 2,
          'bookSourceUrl': 'https://www.pixiv.net',
          'lastUpdateTime': 1,
        },
      ]);
      final pixivJsonV2 = jsonEncode([
        {
          'bookSourceName': 'Pixiv 漫画',
          'bookSourceType': 2,
          'bookSourceUrl': 'https://www.pixiv.net',
          'lastUpdateTime': 2,
        },
      ]);

      final importedV1 = await registry.importText(pixivJsonV1);
      expect(sourceRevChanges, greaterThan(0));
      expect(controller.libraryRevision.value, libBefore);

      // Concurrent opens for same (identity, digest) coalesce cleanly.
      final f1 = openImportedComicSource(hostContext, importedV1.single);
      final f2 = openImportedComicSource(hostContext, importedV1.single);
      final opened1 = await f1;
      final opened2 = await f2;
      expect(identical(opened1, opened2), isTrue);

      // Seed a verified session grant for pixiv_manga and retain repository as
      // if a reader/detail route held it.
      final localUri = Uri.parse('http://127.0.0.1:${server.port}/ajax/top');
      final probeIssue = SourceAccessIssue(
        kind: SourceAccessKind.loginRequired,
        sourceId: 'pixiv_manga',
        resource: SourceAccessResource.other,
        target: localUri,
        verificationUri: localUri,
        expectedContent: SourceExpectedContent.json,
      );
      final accepted = await HttpOverrides.runWithHttpOverrides(
        () => controller.sessionAuthority.confirmSession(
          probeIssue,
          SourceBrowserSession(
            scope: probeIssue.sessionScope,
            userAgent: 'UA',
            capturedAt: DateTime.now(),
            cookiesByOrigin: {
              localUri.origin: [
                SourceBrowserCookie(
                  name: 'PHPSESSID',
                  value: 'test',
                  domain: localUri.host,
                  secure: false,
                ),
              ],
            },
          ),
        ),
        _DirectHttpOverrides(),
      );
      expect(accepted, isTrue);
      expect(controller.sessionAuthority.hasGrant(probeIssue), isTrue);
      opened1.repository.retain();

      // Updating digest imports v2; listener prunes v1 -> invalidates grant and
      // calls retire() safely while active retainer keeps it alive until release.
      final importedV2 = await registry.importText(pixivJsonV2);
      expect(controller.sessionAuthority.hasGrant(probeIssue), isFalse);
      expect(
        () => opened1.repository.retain(),
        throwsA(isA<ComicException>()),
      );
      opened1.repository.release();

      final openedV2 = await openImportedComicSource(
        hostContext,
        importedV2.single,
      );
      expect(identical(openedV2, opened1), isFalse);

      // Removing source bumps sourceRevision (not libraryRevision), invalidates,
      // and retires openedV2.
      final revBeforeRemove = sourceRevChanges;
      openedV2.repository.retain();
      await registry.remove(importedV2.single);
      expect(sourceRevChanges, greaterThan(revBeforeRemove));
      expect(controller.libraryRevision.value, libBefore);
      expect(
        () => openedV2.repository.retain(),
        throwsA(isA<ComicException>()),
      );
      openedV2.repository.release();
    },
  );

  test(
    'Stale open after source re-import/removal is retired without caching, and discovery handler respects selection generation',
    () async {
      installComicSourceIntegration();
      final registry = ComicSourceRegistry.instance;
      final controller = ComicWorkspaceController.instance;
      final hostContext = _FakeContext();

      final pixivJsonV1 = jsonEncode([
        {
          'bookSourceName': 'Pixiv 漫画',
          'bookSourceType': 2,
          'bookSourceUrl': 'https://www.pixiv.net',
          'lastUpdateTime': 11,
        },
      ]);
      final pixivJsonV2 = jsonEncode([
        {
          'bookSourceName': 'Pixiv 漫画',
          'bookSourceType': 2,
          'bookSourceUrl': 'https://www.pixiv.net',
          'lastUpdateTime': 12,
        },
      ]);

      final importedV1 = await registry.importText(pixivJsonV1);
      // Re-import v2 before v1 finishes opening: v1's content-addressed file
      // opens on disk, then post-open registry verification rejects & retires v1.
      final importedV2 = await registry.importText(pixivJsonV2);
      await expectLater(
        openImportedComicSource(hostContext, importedV1.single),
        throwsA(isA<StateError>()),
      );

      // Opening current v2 works and caches cleanly.
      final openedV2 = await openImportedComicSource(
        hostContext,
        importedV2.single,
      );
      expect(openedV2.entry.digest, importedV2.single.digest);

      // If selection generation advances while handler awaits open/activation,
      // handler does not overwrite repository/selectedSource/comicModeActive.
      controller.setComicMode(false);
      controller.selectedSource.value = 'comics:copy';
      final future = comicDiscoverySourceHandler!(
        hostContext,
        'comics:${importedV2.single.identity}',
      );
      controller.setComicMode(false);
      await future;
      expect(controller.comicModeActive.value, isFalse);
      expect(controller.selectedSource.value, 'comics:copy');

      // Remove v2 so cleanup retires openedV2.
      await registry.remove(importedV2.single);
    },
  );
}
