import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/venera/venera_runtime.dart';
import 'package:wild/comics/venera/venera_comic_api.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'fixtures/venera_scripts.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  debugPrint('LIVE_VENERA_REGISTERED');
  const enabled = bool.fromEnvironment('LITETALE_LIVE_VENERA');
  for (final entry in {'baozi': baoziScript, 'jm': jmScript}.entries) {
    testWidgets(
      'live ${entry.key} source reads home, detail and a complete chapter',
      (tester) async {
        debugPrint('LIVE_VENERA_START ${entry.key}');
        final runtime = VeneraRuntime(
          transport: ComicHttpTransport(),
          data:
              entry.key == 'jm'
                  ? {
                    'settings': {'refreshDomainsOnStart': false},
                  }
                  : {},
        );
        try {
          final metadata = await runtime.load(entry.value);
          await runtime.initializeSource();
          final config = ComicSourceConfig(
            site: ComicSite('venera_${entry.key}'),
            apiBase: runtime.baseUrl,
            webBase: runtime.baseUrl,
          );
          final api = VeneraComicApi(
            runtime: runtime,
            metadata: metadata,
            config: config,
            transport: runtime.transport,
          );
          final home = await api.loadHome();
          final items = home.sections.expand((s) => s.items).toList();
          expect(items, isNotEmpty);
          final book = items.first;
          final detail = await api.loadDetail(book.pathWord);
          final chapters = await api.loadChapters(
            book.pathWord,
            group: detail.groups.keys.first,
          );
          expect(chapters.items, isNotEmpty);
          final chapter = await api.loadChapter(
            book.pathWord,
            chapters.items.first.id,
          );
          expect(chapter.pages, isNotEmpty);
          // Report counts only; never print cookies, account data, image URLs,
          // script body, or source catalogue titles into device/test logs.
          debugPrint(
            'LIVE_VENERA_RESULT ${jsonEncode({'source': entry.key, 'homeItems': items.length, 'chapters': chapters.total, 'pages': chapter.pages.length, 'ok': true})}',
          );
        } finally {
          await runtime.close();
        }
      },
      skip: !enabled,
    );
  }
}
