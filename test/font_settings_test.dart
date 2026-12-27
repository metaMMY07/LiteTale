import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/font_settings_cubit.dart';
import 'package:wild/pages/home/font_settings_page.dart';
import 'package:wild/services/imported_fonts.dart';
import 'package:wild/theme/app_fonts.dart';
import 'package:wild/theme/imported_font_theme.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/ios_solid_surface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List fontBytes;
  late Directory root;
  late FontSettingsCubit cubit;
  late String saved;
  XFile? input;
  var failWrite = false;
  final registrations = <String>[];

  setUpAll(() async {
    fontBytes =
        (await rootBundle.load(
          'lib/assets/fonts/LXGWNeoZhiSongPlus.ttf',
        )).buffer.asUint8List();
  });
  setUp(() async {
    root = await Directory('build/font-tests').create(recursive: true);
    root =
        await Directory(
          '${root.path}/${DateTime.now().microsecondsSinceEpoch}',
        ).create();
    saved = '';
    failWrite = false;
    registrations.clear();
    input = XFile.fromData(fontBytes, name: '用户字体.ttf', path: '用户字体.ttf');
    cubit = FontSettingsCubit(
      store: ImportedFontStore(
        register: (family, bytes) async => registrations.add(family),
      ),
      pick: () async => input,
      read: () async => saved,
      write: (value) async {
        if (failWrite) throw const FileSystemException('disk unavailable');
        saved = value;
      },
    );
    await cubit.initialize(root.path);
  });
  tearDown(() async => cubit.close());

  test(
    'reader browser bytes share validation and reset invalidates the copy',
    () async {
      await cubit.importFont(FontScope.reader);
      final copies = await Future.wait([
        cubit.readerBytes(),
        cubit.readerBytes(),
      ]);
      expect(copies[0], same(copies[1]));
      expect(copies[0], fontBytes);
      await cubit.reset(FontScope.reader);
      expect(await cubit.readerBytes(), isNull);
      await cubit.importFont(FontScope.reader);
      expect(await cubit.readerBytes(), isNot(same(copies[0])));
    },
  );

  test(
    'imports independent fonts, copies bytes, reloads without picker file, resets one scope',
    () async {
      expect(await cubit.importFont(FontScope.app), isTrue);
      final imported = cubit.state.app!;
      expect(cubit.state.reader, isNull);
      expect(cubit.state.readerFamily, appFontFamily);
      final copy = File('${root.path}/imported_fonts/${imported.fileName}');
      expect(await copy.readAsBytes(), fontBytes);
      // Simulate a provider naming a valid binary font .bin.
      input = XFile.fromData(fontBytes, name: '阅读.bin', path: '阅读.bin');
      expect(await cubit.importFont(FontScope.reader), isTrue);
      expect(cubit.state.app!.name, '用户字体.ttf');
      expect(cubit.state.reader!.name, '阅读.bin');
      expect(registrations.length, 1, reason: 'same font bytes load once');
      input = null;
      final restarted = FontSettingsCubit(
        read: () async => saved,
        write: (value) async => saved = value,
        store: ImportedFontStore(
          register: (family, bytes) async {
            expect(bytes, fontBytes);
            registrations.add(family);
          },
        ),
      );
      await restarted.initialize(root.path);
      expect(restarted.state.appFamily, imported.family);
      expect(restarted.state.readerFamily, imported.family);
      expect(registrations.length, 2);
      await restarted.reset(FontScope.app);
      expect(restarted.state.appFamily, isNull);
      expect(restarted.state.readerFamily, imported.family);
      expect(jsonDecode(saved)['app'], isNull);
      expect(jsonDecode(saved)['reader']['digest'], imported.digest);
      await restarted.close();
    },
  );

  test(
    'cancel, corrupt font and failed persistence keep the existing choice',
    () async {
      await cubit.importFont(FontScope.reader);
      final family = cubit.state.readerFamily;
      final previousSaved = saved;
      input = null;
      expect(await cubit.importFont(FontScope.reader), isFalse);
      input = XFile.fromData(Uint8List.fromList([1, 2, 3]), path: 'fake.ttf');
      await expectLater(
        cubit.importFont(FontScope.reader),
        throwsA(isA<FontImportException>()),
      );
      input = XFile.fromData(fontBytes, path: 'valid.ttf');
      failWrite = true;
      await expectLater(
        cubit.importFont(FontScope.app),
        throwsA(isA<FontImportException>()),
      );
      await expectLater(
        cubit.reset(FontScope.reader),
        throwsA(isA<FontImportException>()),
      );
      expect(cubit.state.busy, isNull);
      expect(cubit.state.app, isNull);
      expect(cubit.state.readerFamily, family);
      expect(saved, previousSaved);
    },
  );

  test(
    'rejects invalid table bounds, bad signature, oversized and font collections',
    () {
      expect(inspectFontBytes(fontBytes), matches(RegExp(r'^[a-f0-9]{64}$')));
      final truncated = Uint8List.fromList(
        fontBytes.sublist(0, fontBytes.length ~/ 2),
      );
      expect(
        () => inspectFontBytes(truncated),
        throwsA(isA<FontImportException>()),
      );
      final corrupt = Uint8List.fromList(fontBytes);
      ByteData.sublistView(corrupt).setUint32(20, 0xffffffff);
      expect(
        () => inspectFontBytes(corrupt),
        throwsA(isA<FontImportException>()),
      );
      ByteData.sublistView(corrupt).setUint32(0, 0x74746366);
      expect(
        () => inspectFontBytes(corrupt),
        throwsA(isA<FontImportException>()),
      );
      expect(
        () => inspectFontBytes(Uint8List(maxImportedFontBytes + 1)),
        throwsA(isA<FontImportException>()),
      );
    },
  );

  test(
    'missing or changed private copy falls back without breaking other font',
    () async {
      await cubit.importFont(FontScope.app);
      final app = cubit.state.app!;
      final invalidReader = ImportedFont(
        name: 'missing.otf',
        digest: 'a' * 64,
        extension: 'otf',
      );
      final restarted = FontSettingsCubit(
        read:
            () async =>
                FontSettingsState(app: app, reader: invalidReader).toJson(),
        store: ImportedFontStore(register: (_, _) async {}),
      );
      await restarted.initialize(root.path);
      expect(restarted.state.appFamily, app.family);
      expect(restarted.state.readerFamily, appFontFamily);
      expect(restarted.state.restoreWarning, isNotNull);
      await File(
        '${root.path}/imported_fonts/${app.fileName}',
      ).writeAsBytes([1, 2, 3]);
      await restarted.initialize(root.path);
      expect(restarted.state.appFamily, isNull);
      expect(restarted.state.readerFamily, appFontFamily);
      await restarted.close();
    },
  );

  test(
    'saved path traversal is rejected and source font keeps decoding priority',
    () async {
      const invalid =
          '{"version":1,"app":{"name":"oops.ttf","digest":"../../oops","extension":"ttf"}}';
      final restarted = FontSettingsCubit(read: () async => invalid);
      await restarted.initialize(root.path);
      expect(restarted.state.appFamily, isNull);
      expect(restarted.state.restoreWarning, isNotNull);
      await cubit.importFont(FontScope.reader);
      expect(cubit.state.resolveReaderFamily('ShelfEncoded'), 'ShelfEncoded');
      expect(cubit.state.resolveReaderFamily(null), cubit.state.readerFamily);
      await restarted.close();
    },
  );

  test(
    'concurrent picker/reset is blocked and a late restore cannot replace a new import',
    () async {
      final pendingRead = Completer<String>();
      final pendingPick = Completer<XFile?>();
      final racing = FontSettingsCubit(
        read: () => pendingRead.future,
        pick: () => pendingPick.future,
        write: (_) async {},
        store: ImportedFontStore(register: (_, _) async {}),
      );
      final load = racing.initialize(root.path);
      final importing = racing.importFont(FontScope.reader);
      expect(await racing.importFont(FontScope.app), isFalse);
      expect(await racing.reset(FontScope.reader), isFalse);
      pendingPick.complete(input);
      expect(await importing, isTrue);
      final family = racing.state.readerFamily;
      pendingRead.complete('');
      await load;
      expect(racing.state.readerFamily, family);
      await racing.close();
    },
  );

  test('real Flutter font loader registers imported TTF', () async {
    final store = ImportedFontStore()..initialize(root.path);
    final imported = await store.importFile(input!);
    final painter = TextPainter(
      text: TextSpan(
        text: '山海有故事，LiteTale 0123',
        style: TextStyle(fontFamily: imported.family, fontSize: 20),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(painter.width, greaterThan(0));
    expect(painter.height, greaterThan(0));
    painter.dispose();
  });

  testWidgets(
    'UI provides independent previews, picker cancellation and native theme/Icons survive',
    (tester) async {
      final native = materialYouTheme(Brightness.light);
      final imported = applyImportedAppFont(native, 'UserFont');
      expect(imported.textTheme.bodyMedium!.fontFamily, 'UserFont');
      expect(imported.appBarTheme.titleTextStyle!.fontFamily, 'UserFont');
      expect(
        imported.textTheme.bodyMedium!.fontFamilyFallback,
        contains(appFontFamily),
      );
      expect(applyImportedAppFont(native, null), same(native));
      input = null;
      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(theme: native, home: const FontSettingsPage()),
        ),
      );
      expect(find.text('全局界面字体'), findsOneWidget);
      expect(find.text('小说阅读字体'), findsOneWidget);
      final appPreview = tester.widget<Text>(
        find.byKey(const ValueKey('font-preview-app')),
      );
      final readerPreview = tester.widget<Text>(
        find.byKey(const ValueKey('font-preview-reader')),
      );
      expect(appPreview.style!.fontFamily, isNull);
      expect(appPreview.style!.fontFamilyFallback, isNull);
      expect(readerPreview.style!.fontFamily, appFontFamily);
      expect(Icons.file_open_outlined.fontFamily, 'MaterialIcons');
      await tester.tap(find.byKey(const ValueKey('font-import-app')));
      await tester.pumpAndSettle();
      expect(cubit.state.busy, isNull);
      expect(cubit.state.app, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'test5图03: iOS 字体设置 uses solid accent pills for both import buttons',
    (tester) async {
      final pickGate = Completer<XFile?>();
      final iosCubit = FontSettingsCubit(
        store: ImportedFontStore(
          register: (family, _) async => registrations.add(family),
        ),
        pick: () => pickGate.future,
        read: () async => saved,
        write: (value) async => saved = value,
      );
      await iosCubit.initialize(root.path);
      addTearDown(iosCubit.close);

      const customAccent = Color(0xFF2B6EF2);
      await tester.pumpWidget(
        BlocProvider.value(
          value: iosCubit,
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light, accent: customAccent),
            home: const FontSettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(IosAccentPillButton), findsNWidgets(2));
      for (final scope in ['app', 'reader']) {
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(ValueKey('font-import-$scope')),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is DecoratedBox &&
                  widget.decoration is ShapeDecoration,
            ),
          ),
        );
        final decoration = box.decoration as ShapeDecoration;
        expect(decoration.shape, isA<StadiumBorder>());
        expect(decoration.color, customAccent);
        final resetBtn = find.byKey(ValueKey('font-reset-$scope'));
        expect(
          find.descendant(
            of: resetBtn,
            matching: find.byType(IosAccentPillButton),
          ),
          findsNothing,
        );
      }

      // Start importing app font: app shows 正在处理… and reader import button is also disabled while busy.
      await tester.tap(find.byKey(const ValueKey('font-import-app')));
      await tester.pump();
      expect(find.text('正在处理…'), findsOneWidget);
      final readerCupertinoBtn = tester.widget<CupertinoButton>(
        find.descendant(
          of: find.byKey(const ValueKey('font-import-reader')),
          matching: find.byType(CupertinoButton),
        ),
      );
      expect(readerCupertinoBtn.onPressed, isNull);

      // Complete with invalid font bytes (via runAsync so Isolate/file validation resolves)
      // to verify error SnackBar feedback still works on iOS.
      await tester.runAsync(() async {
        pickGate.complete(
          XFile.fromData(
            Uint8List.fromList([1, 2, 3]),
            name: 'bad.ttf',
            path: 'bad.ttf',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(iosCubit.state.busy, isNull);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  test('ImportedFontStore.bytesFor throws FontImportException when file is missing', () async {
    final dir = Directory.systemTemp.createTempSync('font-missing-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = ImportedFontStore()..initialize(dir.path);
    final missing = ImportedFont(
      name: 'missing.ttf',
      digest: 'b' * 64,
      extension: 'ttf',
    );
    await expectLater(
      store.bytesFor(missing),
      throwsA(isA<FontImportException>()),
    );
  });

  test(
    'ImportedFontStore.importFile fails before initialize, normalizes blank names, and leaves no .tmp',
    () async {
      final uninitialized = ImportedFontStore(register: (_, _) async {});
      await expectLater(
        uninitialized.importFile(XFile.fromData(fontBytes, name: 'a.ttf')),
        throwsA(isA<FontImportException>()),
      );

      final dir = Directory.systemTemp.createTempSync('font-atomic-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = ImportedFontStore(register: (_, _) async {})
        ..initialize(dir.path);
      final imported = await store.importFile(
        XFile.fromData(fontBytes, name: '   '),
      );
      expect(imported.name, isNotEmpty);
      expect(
        ImportedFont.fromJson(imported.toJson())?.toJson(),
        imported.toJson(),
      );
      final fontDir = Directory('${dir.path}/imported_fonts');
      final entries = fontDir.listSync().map((e) => e.path).toList();
      expect(entries.any((p) => p.endsWith('.tmp')), isFalse);
    },
  );
}
