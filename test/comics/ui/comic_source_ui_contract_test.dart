import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_qjs/flutter_qjs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/app_loading_indicator.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

/// Mock [JSInvokable] for Windows widget tests so QuickJS callback call/free
/// semantics can be verified deterministically without loading native DLLs.
class _MockJsInvokable extends Fake implements JSInvokable {
  _MockJsInvokable(this.handler);

  final Object? Function(List<dynamic> args) handler;
  int calls = 0;
  int frees = 0;
  final List<List<dynamic>> recordedArgs = [];

  @override
  dynamic call(List args) => invoke(args);

  @override
  dynamic invoke(List args, [dynamic thisVal]) {
    calls++;
    recordedArgs.add(List<dynamic>.from(args));
    return handler(args);
  }

  @override
  void free() {
    frees++;
  }
}

void main() {
  testWidgets(
    'showLoading returns sync unique id, stays compact, disables cancel when onCancel is null, and cancelLoading closes only target route without calling onCancel',
    (tester) async {
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const Scaffold(body: Text('底层页面'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Non-cancellable loading returns synchronous int id.
      final id1 = handleComicSourceUi(hostContext, const {
        'function': 'showLoading',
        'onCancel': null,
      });
      expect(id1, isA<int>());
      expect(id1 as int, greaterThan(0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(AppLoadingIndicator), findsOneWidget);
      expect(find.text('取消'), findsNothing);
      final indicatorBox = tester.getSize(
        find.ancestor(
          of: find.byType(AppLoadingIndicator),
          matching: find.byType(Material),
        ).first,
      );
      expect(indicatorBox.width, lessThan(220));
      expect(indicatorBox.height, lessThan(120));

      // Barrier tap does not close non-cancellable loading.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(find.byType(AppLoadingIndicator), findsOneWidget);

      // Push an unrelated route above loading dialog; cancelLoading(id1) must
      // remove only the loading dialog without popping the top dialog.
      final cancelCallback = _MockJsInvokable((_) => null);
      final id2 = handleComicSourceUi(hostContext, {
        'function': 'showLoading',
        'onCancel': cancelCallback,
      });
      expect(id2, isA<int>());
      expect(id2, isNot(id1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('取消'), findsOneWidget);

      unawaited(
        showDialog<void>(
          context: hostContext,
          builder:
              (_) => const AlertDialog(
                key: ValueKey('unrelated-top-dialog'),
                content: Text('上层独立弹窗'),
              ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('unrelated-top-dialog')), findsOneWidget);

      final cancel1 =
          handleComicSourceUi(hostContext, {
                'function': 'cancelLoading',
                'id': id1,
              })
              as Future<Object?>;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await cancel1;
      expect(find.byKey(const ValueKey('unrelated-top-dialog')), findsOneWidget);

      // Programmatic cancelLoading on id2 closes without invoking onCancel and
      // frees callback exactly once.
      final cancel2 =
          handleComicSourceUi(hostContext, {
                'function': 'cancelLoading',
                'id': id2,
              })
              as Future<Object?>;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await cancel2;
      expect(find.byType(AppLoadingIndicator), findsNothing);
      expect(cancelCallback.calls, 0);
      expect(cancelCallback.frees, 1);
      expect(find.byKey(const ValueKey('unrelated-top-dialog')), findsOneWidget);

      // Calling cancelLoading again is a safe no-op.
      await handleComicSourceUi(hostContext, {
        'function': 'cancelLoading',
        'id': id2,
      });
      expect(cancelCallback.calls, 0);
      expect(cancelCallback.frees, 1);

      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'iOS showLoading uses compact Cupertino container and user cancel invokes and frees onCancel once',
    (tester) async {
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const Scaffold(body: Text('底层页面'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cancelCallback = _MockJsInvokable((_) => null);
      final id = handleComicSourceUi(hostContext, {
        'function': 'showLoading',
        'onCancel': cancelCallback,
      });
      expect(id, isA<int>());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoActivityIndicator), findsNothing);
      expect(cancelCallback.calls, 1);
      expect(cancelCallback.frees, 1);

      // Subsequent programmatic cancel after user cancel does not double-free.
      await handleComicSourceUi(hostContext, {
        'function': 'cancelLoading',
        'id': id,
      });
      expect(cancelCallback.calls, 1);
      expect(cancelCallback.frees, 1);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'showSelectDialog returns selected index or null across Android Material bottom sheet and iOS CupertinoActionSheet',
    (tester) async {
      late BuildContext hostContext;
      Future<void> pumpHost(ThemeData theme) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) {
                hostContext = context;
                return const Scaffold(body: Text('宿主'));
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await pumpHost(iosGlassTheme(Brightness.light));
        final future =
            handleComicSourceUi(hostContext, const {
                  'function': 'showSelectDialog',
                  'title': '选择线路',
                  'options': ['主线', '备用一', '备用二'],
                  'initialIndex': 1,
                })
                as Future<Object?>;
        await tester.pumpAndSettle();
        expect(find.byType(CupertinoActionSheet), findsOneWidget);
        expect(find.byIcon(CupertinoIcons.checkmark_alt), findsOneWidget);

        await tester.tap(find.text('备用二'));
        await tester.pumpAndSettle();
        expect(await future, 2);

        final cancelledFuture =
            handleComicSourceUi(hostContext, const {
                  'function': 'showSelectDialog',
                  'title': '选择线路',
                  'options': ['主线', '备用一'],
                })
                as Future<Object?>;
        await tester.pumpAndSettle();
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(await cancelledFuture, isNull);
      } else {
        await pumpHost(materialYouTheme(Brightness.light));
        final future =
            handleComicSourceUi(hostContext, const {
                  'function': 'showSelectDialog',
                  'title': '选择线路',
                  'options': ['主线', '备用一', '备用二'],
                  'initialIndex': 1,
                })
                as Future<Object?>;
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);

        await tester.tap(find.text('备用二'));
        await tester.pumpAndSettle();
        expect(await future, 2);

        final cancelledFuture =
            handleComicSourceUi(hostContext, const {
                  'function': 'showSelectDialog',
                  'title': '选择线路',
                  'options': ['主线', '备用一'],
                })
                as Future<Object?>;
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(await cancelledFuture, isNull);
      }
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'showInputDialog renders memory image, keeps dialog open on validator error, returns text on success, and frees validator once',
    (tester) async {
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: materialYouTheme(Brightness.light),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const Scaffold(body: Text('宿主'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final validator = _MockJsInvokable((args) {
        final value = args.isNotEmpty ? '${args.first}' : '';
        return value == 'valid-code' ? null : '验证码错误，请重试';
      });
      final bytes = Uint8List.fromList(base64Decode(_pngBase64));

      final future =
          handleComicSourceUi(hostContext, {
                'function': 'showInputDialog',
                'title': '输入验证码',
                'hint': '请输入图中的字符',
                'image': bytes,
                'validator': validator,
              })
              as Future<Object?>;
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'bad');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      expect(validator.calls, 1);
      expect(find.text('验证码错误，请重试'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(validator.frees, 0);

      await tester.enterText(find.byType(TextField), 'valid-code');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      expect(await future, 'valid-code');
      expect(validator.calls, 2);
      expect(validator.frees, 1);

      // Cancel frees validator cleanly and returns null.
      final cancelValidator = _MockJsInvokable((_) => 'should not run');
      final cancelFuture =
          handleComicSourceUi(hostContext, {
                'function': 'showInputDialog',
                'title': '输入验证码',
                'validator': cancelValidator,
              })
              as Future<Object?>;
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await cancelFuture, isNull);
      expect(cancelValidator.calls, 0);
      expect(cancelValidator.frees, 1);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'iOS showInputDialog supports Cupertino dialog validation and cancellation while showDialog frees all action callbacks',
    (tester) async {
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const Scaffold(body: Text('宿主'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final validator = _MockJsInvokable(
        (args) => '${args.first}' == 'ok' ? null : '格式无效',
      );
      final inputFuture =
          handleComicSourceUi(hostContext, {
                'function': 'showInputDialog',
                'title': '口令验证',
                'validator': validator,
              })
              as Future<Object?>;
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      await tester.enterText(find.byType(CupertinoTextField), 'no');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('格式无效'), findsOneWidget);

      await tester.enterText(find.byType(CupertinoTextField), 'ok');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(await inputFuture, 'ok');
      expect(validator.frees, 1);

      final pickedCb = _MockJsInvokable((_) => null);
      final skippedCb = _MockJsInvokable((_) => null);
      final dialogFuture =
          handleComicSourceUi(hostContext, {
                'function': 'showDialog',
                'title': '提示',
                'content': '确认操作',
                'actions': [
                  {'text': '取消', 'callback': skippedCb},
                  {'text': '继续', 'callback': pickedCb},
                ],
              })
              as Future<Object?>;
      await tester.pumpAndSettle();
      await tester.tap(find.text('继续'));
      await tester.pumpAndSettle();
      await dialogFuture;

      expect(pickedCb.calls, 1);
      expect(pickedCb.frees, 1);
      expect(skippedCb.calls, 0);
      expect(skippedCb.frees, 1);

      final msgResult = handleComicSourceUi(hostContext, const {
        'function': 'showMessage',
        'message': '操作完成',
      });
      expect(msgResult, isNull);
      await tester.pump();
      expect(find.text('操作完成'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
