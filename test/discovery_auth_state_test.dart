import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/home/index_page.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home_page.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/settings/source_settings_page.dart';
import 'package:wild/src/rust/frb_generated.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';

class _FakeAuthCubit extends AuthCubit {
  _FakeAuthCubit(AuthStatus initialStatus)
    : super(
        login:
            ({
              required username,
              required password,
              required checkcode,
            }) async {},
        preLoginState: () async => false,
        downloadCheckcode: () async => Uint8List(0),
      ) {
    emit(AuthState(status: initialStatus));
  }

  void setStatus(AuthStatus status) => emit(AuthState(status: status));
}

class _FakeRustApi implements RustLibApi {
  static const _feed = [HomeBlock(title: '安全夹具推荐', list: <NovelCover>[])];

  int indexCalls = 0;
  int databaseWrites = 0;
  bool allowSourceSelection = false;

  @override
  Future<String> crateApiWenku8GetApiHost() async => 'https://www.wenku8.net';

  @override
  Future<String> crateApiDatabaseLoadProperty({required String key}) async =>
      '';

  @override
  Future<void> crateApiDatabaseSaveProperty({
    required String key,
    required String value,
  }) async {
    databaseWrites++;
    if (allowSourceSelection && key == 'litetale.active_source') return;
    throw StateError('Database writes are disabled in this widget test.');
  }

  @override
  Future<List<HomeBlock>> crateApiWenku8Index() async {
    indexCalls++;
    return _feed;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw StateError(
      'Unconfigured Rust API ${invocation.memberName} is disabled in this widget test.',
    );
  }
}

class _BlockingHttpClient implements HttpClient {
  int blockedRequests = 0;

  @override
  set connectionTimeout(Duration? value) {}

  @override
  Future<HttpClientRequest> getUrl(Uri url) {
    blockedRequests++;
    return Future.error(StateError('Network is blocked in this widget test.'));
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    blockedRequests++;
    return Future.error(StateError('Network is blocked in this widget test.'));
  }

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw StateError(
      'HttpClient.${invocation.memberName} is disabled in this widget test.',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final rustApi = _FakeRustApi();
  setUpAll(() => RustLib.initMock(api: rustApi));
  setUp(() {
    rustApi.indexCalls = 0;
    rustApi.databaseWrites = 0;
  });

  testWidgets(
    'iOS source selection updates the original discovery toolbar and segments',
    (tester) async {
      final previousSource = activeSource.value;
      final previousGlass = appleGlassPlatformViews;
      activeSource.value = SourceId.wenku8;
      appleGlassPlatformViews = true;
      rustApi.allowSourceSelection = true;
      addTearDown(() {
        activeSource.value = previousSource;
        appleGlassPlatformViews = previousGlass;
        rustApi.allowSourceSelection = false;
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final auth = _FakeAuthCubit(AuthStatus.unauthenticated);
      final updates = UpdateCubit();
      final shelf = BookshelfCubit(localSources: () => const []);
      addTearDown(auth.close);
      addTearDown(updates.close);
      addTearDown(shelf.close);
      final messenger = tester.binding.defaultBinaryMessenger;
      const codec = StandardMethodCodec();
      final ids = <String, int>{};
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') {
          final args = call.arguments as Map;
          final params =
              const StandardMessageCodec().decodeMessage(
                    ByteData.sublistView(args['params'] as Uint8List),
                  )
                  as Map;
          ids[params['kind'] as String] = args['id'] as int;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        ),
      );
      Future<void> sendAction(int id, String action, [String? value]) async {
        await messenger.handlePlatformMessage(
          'litetale/apple_glass/$id',
          codec.encodeMethodCall(
            MethodCall('action', {'action': action, 'value': value}),
          ),
          (_) {},
        );
      }

      await HttpOverrides.runZoned(() async {
        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider<AuthCubit>.value(value: auth),
              BlocProvider<BookshelfCubit>.value(value: shelf),
              BlocProvider<UpdateCubit>.value(value: updates),
            ],
            child: MaterialApp(
              navigatorKey: navigator,
              theme: iosGlassTheme(Brightness.light),
              home: const HomePage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final toolbar = find.descendant(
          of: find.byType(AppleGlassToolbar),
          matching: find.byType(UiKitView),
        );
        final segments = find.descendant(
          of: find.byType(AppleGlassSegments),
          matching: find.byType(UiKitView),
        );
        final originalToolbar = tester.widget<UiKitView>(toolbar);
        final originalSegments = tester.widget<UiKitView>(segments);
        final toolbarId = ids['toolbar']!;
        final channel = MethodChannel('litetale/apple_glass/$toolbarId');
        final toolbarUpdates = <Map>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'update') {
            toolbarUpdates.add(call.arguments as Map);
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        await sendAction(toolbarId, 'source');
        await tester.pumpAndSettle();
        expect(find.byType(SourceSettingsPage), findsOneWidget);
        await sendAction(ids['menu']!, 'select', SourceId.lnovel.name);
        await tester.pump(const Duration(milliseconds: 100));
        expect(activeSource.value, SourceId.lnovel);
        expect(toolbarUpdates.last['source'], SourceId.lnovel.label);
        navigator.currentState!.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.widget<UiKitView>(toolbar), same(originalToolbar));
        expect(tester.widget<UiKitView>(segments), same(originalSegments));
        final chromePreview = find.byKey(const ValueKey('glass-preview'));
        for (final chrome in [AppleGlassToolbar, AppleGlassSegments]) {
          expect(
            find.descendant(of: find.byType(chrome), matching: chromePreview),
            findsNothing,
          );
        }
        await tester.pumpAndSettle();
        expect(ids['toolbar'], toolbarId);
      }, createHttpClient: (_) => _BlockingHttpClient());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final width in [320.0, 1280.0]) {
    testWidgets(
      'Android top-left source entry opens the source chooser at width $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.reset);
        final auth = _FakeAuthCubit(AuthStatus.unauthenticated);
        final host = ApiHostCubit(read: () async => '', write: (_) async {});
        await host.initialized;
        addTearDown(auth.close);
        addTearDown(host.close);
        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider<AuthCubit>.value(value: auth),
              BlocProvider<ApiHostCubit>.value(value: host),
            ],
            child: MaterialApp(
              theme: materialYouTheme(Brightness.light),
              home: const IndexPage(),
            ),
          ),
        );
        final entry = find.byKey(const ValueKey('discovery-source-switch'));
        expect(entry, findsOneWidget);
        expect(tester.getCenter(entry).dx, lessThan(width / 2));
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(find.byType(SourceSettingsPage), findsOneWidget);
        expect(find.text('原站登录'), findsOneWidget);
        expect(find.text('https://www.wenku8.net/'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('source-picker-button')));
        await tester.pumpAndSettle();
        expect(find.text('选择书源'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('source-option-bili')),
          findsOneWidget,
        );
        expect(rustApi.indexCalls, 0);
        expect(rustApi.databaseWrites, 0);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'the mounted Wenku8 discovery page follows login and logout state',
    (tester) async {
      final auth = _FakeAuthCubit(AuthStatus.unauthenticated);
      final httpClient = _BlockingHttpClient();
      final pageKey = GlobalKey();
      addTearDown(auth.close);

      await HttpOverrides.runZoned(() async {
        await tester.pumpWidget(
          BlocProvider<AuthCubit>.value(
            value: auth,
            child: MaterialApp(home: IndexPage(key: pageKey)),
          ),
        );
        await tester.pump();

        final mountedPage = tester.element(find.byKey(pageKey));
        expect(find.text('选择书源后即可开始；需要账号的书源可在同一页面登录。'), findsOneWidget);
        expect(find.byType(TabBarView), findsNothing);

        auth.setStatus(AuthStatus.authenticated);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          identical(tester.element(find.byKey(pageKey)), mountedPage),
          isTrue,
        );
        expect(find.byType(TabBarView), findsOneWidget);
        expect(find.text('安全夹具推荐'), findsOneWidget);
        expect(rustApi.indexCalls, 1);

        auth.setStatus(AuthStatus.unauthenticated);
        await tester.pump();

        expect(
          identical(tester.element(find.byKey(pageKey)), mountedPage),
          isTrue,
        );
        expect(find.text('选择书源后即可开始；需要账号的书源可在同一页面登录。'), findsOneWidget);
        expect(find.byType(TabBarView), findsNothing);
        expect(find.text('安全夹具推荐'), findsNothing);
        expect(rustApi.databaseWrites, 0);
        expect(tester.takeException(), isNull);
      }, createHttpClient: (_) => httpClient);
    },
  );
}
