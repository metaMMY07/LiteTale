import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String pixivBundle(String name) => jsonEncode([
    {
      'bookSourceUrl': 'https://www.pixiv.net/manga',
      'bookSourceType': 2,
      'bookSourceName': name,
      'lastUpdateTime': 1,
    },
  ]);

  test('remove on a fresh registry loads index first and preserves siblings', () async {
    final dir = Directory.systemTemp.createTempSync('comic-reg-remove-');
    addTearDown(() => dir.deleteSync(recursive: true));

    final digestA = sha256.convert(utf8.encode('source-a')).toString();
    final digestB = sha256.convert(utf8.encode('source-b')).toString();
    final entryA = ImportedComicSource(
      key: 'alpha',
      name: 'Alpha',
      version: '1',
      kind: 'venera',
      digest: digestA,
    );
    final entryB = ImportedComicSource(
      key: 'beta',
      name: 'Beta',
      version: '1',
      kind: 'venera',
      digest: digestB,
    );
    File('${dir.path}/index.json').writeAsStringSync(
      jsonEncode([entryA.toJson(), entryB.toJson()]),
    );

    final fresh = ComicSourceRegistry(directory: dir);
    addTearDown(fresh.dispose);
    await fresh.remove(entryA);

    expect(fresh.entries.map((e) => e.identity), [entryB.identity]);
    final files =
        dir
            .listSync()
            .map((e) => e.path.split(Platform.pathSeparator).last)
            .toList();
    expect(files, ['index.json']);

    final reopened = ComicSourceRegistry(directory: dir);
    addTearDown(reopened.dispose);
    await reopened.ensureLoaded();
    expect(reopened.entries.map((e) => e.identity), [entryB.identity]);
  });

  test('importText strips UTF-8 BOM from Pixiv manga JSON bundles', () async {
    final dir = Directory.systemTemp.createTempSync('comic-reg-bom-');
    addTearDown(() => dir.deleteSync(recursive: true));

    final registry = ComicSourceRegistry(directory: dir);
    addTearDown(registry.dispose);
    final imported = await registry.importText('\uFEFF${pixivBundle('Pixiv BOM')}');

    expect(imported, hasLength(1));
    expect(imported.single.kind, 'pixiv');
    expect(imported.single.name, 'Pixiv BOM');
    expect(registry.entries, hasLength(1));
  });

  test('corrupt index.json throws FormatException and leaves entries empty', () async {
    final dir = Directory.systemTemp.createTempSync('comic-reg-corrupt-');
    addTearDown(() => dir.deleteSync(recursive: true));

    File('${dir.path}/index.json').writeAsStringSync('{"not":"a-list"}');
    final registry = ComicSourceRegistry(directory: dir);
    addTearDown(registry.dispose);

    await expectLater(registry.ensureLoaded(), throwsA(isA<FormatException>()));
    expect(registry.entries, isEmpty);
  });

  test('importText rejects non-HTTPS/credentialed Pixiv URLs, deduplicates entries, and guards dispose', () async {
    final dir = Directory.systemTemp.createTempSync('comic-reg-harden-');
    addTearDown(() => dir.deleteSync(recursive: true));

    final registry = ComicSourceRegistry(directory: dir);
    await expectLater(
      registry.importText(
        jsonEncode([
          {
            'bookSourceName': 'HTTP Pixiv',
            'bookSourceUrl': 'http://www.pixiv.net/novel',
            'bookSourceType': 2,
          },
          {
            'bookSourceName': 'Cred Pixiv',
            'bookSourceUrl': 'https://user:pass@www.pixiv.net/novel',
            'bookSourceType': 2,
          },
        ]),
      ),
      throwsA(isA<FormatException>()),
    );

    final dupes = jsonEncode([
      {
        'bookSourceName': 'Pixiv A',
        'bookSourceUrl': 'https://www.pixiv.net/manga',
        'bookSourceType': 2,
        'lastUpdateTime': 1,
      },
      {
        'bookSourceName': 'Pixiv B',
        'bookSourceUrl': 'https://www.pixiv.net/manga',
        'bookSourceType': 2,
        'lastUpdateTime': 2,
      },
    ]);
    final imported = await registry.importText(dupes);
    expect(imported, hasLength(1));
    expect(imported.single.name, 'Pixiv B');

    registry.dispose();
    final removed = registry.remove(imported.single);
    await removed;
  });
}
