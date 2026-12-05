import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/rules/rule_source_models.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/source_access_recovery.dart';
import 'package:wild/widgets/source_website.dart';
import 'package:wild/widgets/wenku_webview.dart';

class _FakeChallengeWebView extends WenkuWebView {
  _FakeChallengeWebView({
    required this.initialUrl,
    this.probeResponses = const [],
  });

  final String initialUrl;
  final List<String> probeResponses;
  static const String _userAgent = 'Mozilla/5.0 LiteTaleTestUA';
  int _probeIndex = 0;
  String? currentLoadedUrl;
  VoidCallback? _loaded;
  bool Function(String)? allowNavigationCallback;
  VoidCallback? navigationBlockedCallback;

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
    allowNavigationCallback = allowMainFrameNavigation;
    navigationBlockedCallback = onNavigationBlocked;
  }

  @override
  Future<void> loadUrl(String url) async {
    currentLoadedUrl = url;
    _loaded?.call();
  }

  @override
  Future<String> currentUrl() async => currentLoadedUrl ?? initialUrl;

  @override
  Future<String?> captureUserAgent() async => _userAgent;

  @override
  Future<SourceBrowserSession?> captureScopedSession(
    SourceAccessIssue issue, {
    MethodChannel? channel,
  }) async {
    return SourceBrowserSession(
      scope: issue.sessionScope,
      userAgent: _userAgent,
      cookiesByOrigin: {
        for (final origin in issue.trustedOrigins)
          origin.origin: [
            SourceBrowserCookie(
              name: 'cf_clearance',
              value: 'scoped-ok',
              domain: origin.host,
              secure: origin.scheme == 'https',
              httpOnly: true,
            ),
          ],
      },
      capturedAt: DateTime.now(),
    );
  }

  @override
  Future<dynamic> executeScript(String script) async {
    if (probeResponses.isEmpty) return '{"challenge":false,"text":"正常页面"}';
    final idx =
        _probeIndex < probeResponses.length
            ? _probeIndex++
            : probeResponses.length - 1;
    return probeResponses[idx];
  }

  @override
  Future<void> persistSession() async {}

  @override
  Future<void> dispose() async {}

  @override
  Widget buildTransferable() =>
      const SizedBox(key: ValueKey('fake-challenge-webview'));
}

void main() {
  testWidgets(
    'bare 403 still offers original-site review without claiming a CF challenge',
    (tester) async {
      final issue = SourceAccessIssue(
        sourceId: 'huanmeng',
        resource: SourceAccessResource.detail,
        kind: SourceAccessKind.hardDenied,
        statusCode: 403,
        target: Uri.parse(
          'https://www.huanmengacg.com/index.php/bookapi/detail?id=1',
        ),
        verificationUri: Uri.parse('https://www.huanmengacg.com/'),
        message: '原站拒绝访问（HTTP 403）',
      );
      SourceAccessIssue? reviewed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SourceAccessRecoveryCard(
              error: SourceAccessException(issue),
              onRetry: () async {},
              verifyOverride: (_, original) async {
                reviewed = original;
                return false;
              },
            ),
          ),
        ),
      );
      expect(find.text('原站验证'), findsOneWidget);
      expect(find.textContaining('Cloudflare'), findsNothing);
      expect(find.byType(SourceReloadIconButton), findsOneWidget);
      await tester.tap(find.text('原站验证'));
      await tester.pump();
      expect(reviewed, same(issue));
      expect(reviewed!.kind, SourceAccessKind.hardDenied);
    },
  );

  testWidgets(
    'verification pill and single circular reload stay on the same row at large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final issue = SourceAccessIssue(
        sourceId: 'huanmeng',
        resource: SourceAccessResource.detail,
        kind: SourceAccessKind.verificationRequired,
        target: Uri.parse(
          'https://www.huanmengacg.com/index.php/bookapi/detail?id=1',
        ),
        verificationUri: Uri.parse('https://www.huanmengacg.com/'),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.65)),
                child: child!,
              ),
          home: Scaffold(
            body: SourceErrorActions(
              source: SourceId.huanmeng,
              readError: SourceAccessException(issue),
              onReload: () {},
            ),
          ),
        ),
      );
      final reload = find.byType(SourceReloadIconButton);
      expect(reload, findsOneWidget);
      expect(find.text('重试'), findsNothing);
      expect(find.text('打开原网站'), findsNothing);
      final pill = tester.getRect(find.text('原站验证'));
      final circle = tester.getRect(reload);
      expect(circle.size, const Size(48, 48));
      expect(circle.center.dy, closeTo(pill.center.dy, 4));
      expect(circle.left, greaterThan(pill.right));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('a verification result from an old source cannot trigger retry', (
    tester,
  ) async {
    final previousSource = activeSource.value;
    final previousRevision = sourceRevision.value;
    addTearDown(() {
      activeSource.value = previousSource;
      sourceRevision.value = previousRevision;
    });
    activeSource.value = SourceId.huanmeng;
    final result = Completer<bool>();
    var retries = 0;
    final issue = SourceAccessIssue(
      sourceId: 'huanmeng',
      resource: SourceAccessResource.detail,
      kind: SourceAccessKind.verificationRequired,
      target: Uri.parse(
        'https://www.huanmengacg.com/index.php/bookapi/detail?id=1',
      ),
      verificationUri: Uri.parse('https://www.huanmengacg.com/'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SourceAccessRecoveryCard(
            error: SourceAccessException(issue),
            onRetry: () async {
              retries++;
            },
            verifyOverride: (_, _) => result.future,
          ),
        ),
      ),
    );
    await tester.tap(find.text('原站验证'));
    await tester.pump();
    activeSource.value = SourceId.bili;
    sourceRevision.value++;
    result.complete(true);
    await tester.pump();
    expect(retries, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'SourceErrorActions surfaces RuleSourceAccessException recovery card and cancels cleanly on close',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      var retried = 0;
      final targetUri = Uri.parse('https://example.com/book/1');
      final issue = SourceAccessIssue(
        sourceId: 'rule:demo',
        resource: SourceAccessResource.detail,
        kind: SourceAccessKind.verificationRequired,
        statusCode: 403,
        target: targetUri,
        verificationUri: targetUri,
        message: '规则书源遇到 Cloudflare 验证，请在应用内完成。',
      );
      final error = RuleSourceAccessException('rule:demo', issue);

      final webView = _FakeChallengeWebView(
        initialUrl: 'https://example.com/book/1',
      );
      final presenter = NavigatorSourceVerificationPresenter(
        navigatorKey: navigatorKey,
        webViewFactory: () => webView,
      );
      final broker = SourceVerificationBroker(presenter: presenter);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          theme: materialYouTheme(Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                SourceErrorActions(
                  source: SourceId.wenku8,
                  readError: error,
                  onReload: () => retried++,
                ),
                const SizedBox(height: 8),
                SourceAccessRecoveryCard(
                  error: error,
                  broker: broker,
                  onRetry: () async => retried++,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('原站验证'), findsNWidgets(2));
      await tester.tap(find.text('原站验证').last);
      await tester.pumpAndSettle();

      // Closing verification without explicit confirmation never triggers retry.
      expect(find.byType(SourceAccessVerificationPage), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(retried, 0);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'SourceAccessVerificationPage rejects unresolved challenge, retries only after confirmation, and honors source switch invalidation on iOS with disableAnimations',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      var stillValid = true;
      var retried = 0;

      final webView = _FakeChallengeWebView(
        initialUrl: 'https://example.com/verify',
        probeResponses: const [
          '{"challenge":true,"title":"Just a moment...","text":""}',
          '{"challenge":true,"title":"Just a moment...","text":""}',
          '{"challenge":false,"title":"书源详情","text":"章节列表"}',
          '{"challenge":false,"title":"书源详情","text":"章节列表"}',
        ],
      );

      final authority = SourceSessionAuthority(
        probe: HttpSourceSessionProbe(
          clientFactory:
              () => MockClient(
                (_) async => http.Response(
                  '<html><body>章节列表</body></html>',
                  200,
                  headers: const {'content-type': 'text/html; charset=utf-8'},
                ),
              ),
        ),
      );
      final presenter = NavigatorSourceVerificationPresenter(
        navigatorKey: navigatorKey,
        sessionAuthority: authority,
        isStillValid: (_) => stillValid,
        webViewFactory: () => webView,
      );
      final broker = SourceVerificationBroker(
        presenter: presenter,
        sessionAuthority: authority,
      );

      final verifyUri = Uri.parse('https://example.com/verify');
      final error = RuleSourceAccessException(
        'rule:demo',
        SourceAccessIssue(
          sourceId: 'rule:demo',
          resource: SourceAccessResource.chapter,
          kind: SourceAccessKind.verificationRequired,
          statusCode: 403,
          target: verifyUri,
          verificationUri: verifyUri,
          message: '规则章节请求触发验证',
        ),
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            navigatorKey: navigatorKey,
            theme: iosGlassTheme(Brightness.dark),
            home: Scaffold(
              body: SourceAccessRecoveryCard(
                error: error,
                broker: broker,
                sessionAuthority: authority,
                fallbackWebsiteUrl: 'https://example.com/',
                onRetry: () async => retried++,
              ),
            ),
          ),
        ),
      );

      // Open verification sheet
      await tester.tap(find.text('原站验证'));
      await tester.pumpAndSettle();
      expect(find.byType(SourceAccessVerificationPage), findsOneWidget);

      // Still on Cloudflare challenge page -> confirming shows error and keeps page open
      await tester.tap(find.text('我已完成，继续请求'));
      await tester.pumpAndSettle();
      expect(find.textContaining('页面仍停留在验证挑战中'), findsOneWidget);
      expect(retried, 0);

      // Now challenge has cleared -> confirming closes page and triggers retry once
      await tester.tap(find.text('我已完成，继续请求'));
      await tester.pumpAndSettle();
      expect(find.byType(SourceAccessVerificationPage), findsNothing);
      expect(retried, 1);

      // Stale request guard: if source changes before confirmation completes, verify returns false
      stillValid = false;
      final staleResult = await broker.verify(error.issue);
      expect(staleResult, isFalse);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'SourceAccessVerificationPage enforces exact origins, fails closed on probe failure, and requires passing SourceSessionAuthority HTTP probe',
    (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      var probeAllowed = false;
      final client = MockClient((request) async {
        expect(request.headers['User-Agent'], 'Mozilla/5.0 LiteTaleTestUA');
        expect(request.headers['Cookie'], 'cf_clearance=scoped-ok');
        if (!probeAllowed) {
          return http.Response('{"code":403}', 403);
        }
        return http.Response(
          '{"code":200,"results":{"ok":true}}',
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final authority = SourceSessionAuthority(
        probe: HttpSourceSessionProbe(clientFactory: () => client),
      );
      final webView = _FakeChallengeWebView(
        initialUrl: 'https://www.site.co.uk/verify',
        probeResponses: const [
          'malformed-not-json',
          'malformed-not-json',
          '{"challenge":false,"href":"https://www.site.co.uk/verify","title":"OK"}',
          '{"challenge":false,"href":"https://www.site.co.uk/verify","title":"OK"}',
          '{"challenge":false,"href":"https://www.site.co.uk/verify","title":"OK"}',
        ],
      );
      final presenter = NavigatorSourceVerificationPresenter(
        navigatorKey: navigatorKey,
        sessionAuthority: authority,
        webViewFactory: () => webView,
      );
      final broker = SourceVerificationBroker(
        presenter: presenter,
        sessionAuthority: authority,
      );

      final issue = SourceAccessIssue(
        sourceId: 'novel-demo',
        sourceRevision: 0,
        accountGeneration: 1,
        resource: SourceAccessResource.detail,
        kind: SourceAccessKind.verificationRequired,
        statusCode: 403,
        target: Uri.parse('https://api.site.co.uk/api/book/a'),
        verificationUri: Uri.parse('https://www.site.co.uk/verify'),
        expectedContent: SourceExpectedContent.json,
        message: '请完成验证',
      );
      final error = SourceAccessException(issue);
      var retried = 0;

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          theme: materialYouTheme(Brightness.light),
          home: Scaffold(
            body: SourceAccessRecoveryCard(
              error: error,
              broker: broker,
              sessionAuthority: authority,
              onRetry: () async => retried++,
            ),
          ),
        ),
      );

      await tester.tap(find.text('原站验证'));
      await tester.pumpAndSettle();

      // Exact origin guard rejects unrelated hosts sharing only the last two segments (.co.uk).
      final allowNav = webView.allowNavigationCallback!;
      expect(allowNav('about:blank'), isTrue);
      expect(allowNav('https://www.site.co.uk/next'), isTrue);
      expect(allowNav('https://api.site.co.uk/v3'), isTrue);
      expect(allowNav('https://evil.co.uk/login'), isFalse);
      expect(allowNav('https://unrelated.site.co.uk/login'), isFalse);

      // Malformed DOM probe fails closed rather than treating script failure as verified.
      await tester.tap(find.text('我已完成，继续请求'));
      await tester.pumpAndSettle();
      expect(find.textContaining('探测失败'), findsOneWidget);
      expect(authority.hasGrant(issue), isFalse);
      expect(retried, 0);

      // Valid DOM + captured session whose HTTP probe still returns 403 stays open and rejects grant.
      await tester.tap(find.text('我已完成，继续请求'));
      await tester.pumpAndSettle();
      expect(find.textContaining('原站复核仍未通过'), findsOneWidget);
      expect(authority.hasGrant(issue), isFalse);
      expect(retried, 0);

      // Once HTTP probe returns expected 200 JSON, grant is stored and retry fires.
      probeAllowed = true;
      await tester.tap(find.text('我已完成，继续请求'));
      await tester.pumpAndSettle();
      expect(find.byType(SourceAccessVerificationPage), findsNothing);
      expect(authority.hasGrant(issue), isTrue);
      expect(retried, 1);
      final grantedHeaders = authority.headersFor(
        issue.sessionScope,
        issue.target,
      );
      expect(grantedHeaders?.cookieHeader, 'cf_clearance=scoped-ok');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  test(
    'MethodChannelSourceBrowserSessionReader sends exact origins and drops unapproved origins',
    () async {
      const channel = MethodChannel('litetale/web_session_test');
      String? capturedMethod;
      Map<Object?, Object?>? capturedArgs;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            capturedMethod = call.method;
            capturedArgs = call.arguments as Map<Object?, Object?>?;
            return <String, Object?>{
              'userAgent': 'Mozilla/5.0 RealWebView',
              'cookiesByOrigin': <String, Object?>{
                'https://api.example.org': [
                  <String, Object?>{
                    'name': 'cf_clearance',
                    'value': 'secret-cf',
                    'domain': '.example.org',
                    'path': '/',
                    'secure': true,
                    'httpOnly': true,
                  },
                ],
                'https://www.wenku8.net': [
                  <String, Object?>{
                    'name': 'PHPSESSID',
                    'value': 'should-be-dropped',
                    'domain': 'www.wenku8.net',
                  },
                ],
              },
            };
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      final reader = MethodChannelSourceBrowserSessionReader(channel: channel);
      final issue = SourceAccessIssue(
        sourceId: 'novel-demo',
        sourceRevision: 0,
        accountGeneration: 2,
        resource: SourceAccessResource.detail,
        kind: SourceAccessKind.verificationRequired,
        statusCode: 403,
        target: Uri.parse('https://api.example.org/api/book/a'),
        verificationUri: Uri.parse('https://www.example.org/h5/details/a'),
      );
      final session = await reader.read(issue);
      expect(capturedMethod, 'captureScopedSession');
      expect(capturedArgs?['origins'], [
        'https://api.example.org',
        'https://www.example.org',
      ]);
      expect(session, isNotNull);
      expect(session!.userAgent, 'Mozilla/5.0 RealWebView');
      expect(session.cookiesByOrigin.keys, ['https://api.example.org']);
      expect(
        session.cookiesByOrigin.containsKey('https://www.wenku8.net'),
        isFalse,
      );
      expect(
        session.cookiesByOrigin['https://api.example.org']!.single.httpOnly,
        isTrue,
      );
    },
  );
}
