import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/comics/venera/source_catalog.dart';
import 'package:wild/pages/comics/comic_catalog_page.dart';

void main() {
  final index = Uri.parse(
    'https://cdn.jsdelivr.net/gh/venera-app/venera-configs@main/index.json?ref=1',
  );
  const record = {
    'name': '包子漫画',
    'key': 'baozi',
    'version': '1.1.6',
    'fileName': 'baozi.js',
  };
  const pixiv =
      '{"bookSourceName":"Pixiv 漫画","bookSourceType":2,"bookSourceUrl":"https://www.pixiv.net"}';

  test('resolves Venera file names in the selected CDN directory', () {
    final item = VeneraCatalogEntry.parse(index, jsonEncode([record]))!.single;
    expect(
      item.url.toString(),
      'https://cdn.jsdelivr.net/gh/venera-app/venera-configs@main/baozi.js',
    );
    expect(item.key, 'baozi');
    expect(item.version, '1.1.6');
    expect(VeneraCatalogEntry.parse(index, pixiv), isNull);
    expect(
      VeneraCatalogEntry.parse(index, 'class X extends ComicSource {}'),
      isNull,
    );
  });

  test(
    'invalid, duplicate and off-site entries fail before any script download',
    () {
      for (final value in [
        [],
        [record, record],
        [record, {}],
        for (final file in [
          '../file.js',
          '%2e%2e/file.js',
          '//other.org/a.js',
          'https://other.org/a.js',
          'other.json',
          'file.js?run=1',
        ])
          [
            {...record, 'fileName': file},
          ],
      ]) {
        expect(
          () => VeneraCatalogEntry.parse(index, jsonEncode(value)),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'a substituted rule cannot replace the source selected in the catalog',
    () async {
      final dir = await Directory.systemTemp.createTemp('litetale_catalog');
      addTearDown(() => dir.delete(recursive: true));
      final registry = ComicSourceRegistry(directory: dir);
      await expectLater(
        registry.importText(pixiv, expectedVeneraKey: 'baozi'),
        throwsFormatException,
      );
      expect(registry.entries, isEmpty);
      expect(dir.listSync(), isEmpty);
      await registry.importSources(pixiv);
      final reloaded = ComicSourceRegistry(directory: dir);
      await reloaded.ensureLoaded();
      expect(reloaded.entries.single.identity, 'pixiv_manga');
    },
  );

  testWidgets(
    'leaving ComicCatalogPage mid-import resets progress so controls recover',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('litetale_catalog_ui');
      addTearDown(() => dir.deleteSync(recursive: true));
      final registry = ComicSourceRegistry(directory: dir);
      final fetchCompleter = Completer<String>();
      final entry =
          VeneraCatalogEntry.parse(index, jsonEncode([record]))!.single;

      await tester.pumpWidget(
        MaterialApp(
          home: ComicCatalogPage(
            entries: [entry],
            registry: registry,
            fetch: (_) => fetchCompleter.future,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('包子漫画'));
      await tester.pump();
      await tester.tap(find.text('导入 (1)'));
      await tester.pump();
      expect(find.text('1 / 1'), findsOneWidget);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push<void>(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('覆盖页'))),
      );
      await tester.pumpAndSettle();

      fetchCompleter.complete('invalid script');
      await tester.pumpAndSettle();

      navigator.pop();
      await tester.pumpAndSettle();

      expect(find.text('1 / 1'), findsNothing);
      expect(find.text('导入 (1)'), findsOneWidget);
      final button = tester.widget<ButtonStyleButton>(
        find.widgetWithText(TextButton, '导入 (1)'),
      );
      expect(button.onPressed, isNotNull);
    },
  );

  test('VeneraCatalogEntry.parse accepts UTF-8 BOM-prefixed JSON', () {
    final bomJson = '\uFEFF${jsonEncode([record])}';
    final entries = VeneraCatalogEntry.parse(index, bomJson);
    expect(entries, isNotNull);
    expect(entries!.single.key, 'baozi');
  });
}
