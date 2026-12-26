import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';

void main() {
  test(
    'real COPY comments follow chapter UUID and support pagination',
    () async {
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(),
      );
      final results = <Map<String, Object?>>[];
      for (final pair in const [
        ('gebidejinglingtaiguolansan', '2a30738b-96d7-11f1-b73d-fa163e02432f'),
        ('shezhangyujiuyuxing', 'b1604eef-5edb-11f0-8731-fa163e02432f'),
      ]) {
        final page = await api.loadChapterComments(pair.$1, pair.$2);
        expect(page.chapterId, pair.$2);
        expect(page.items, isNotEmpty);
        expect(page.items.first.text, isNotEmpty);
        final next =
            page.hasMore
                ? await api.loadChapterComments(
                  pair.$1,
                  pair.$2,
                  offset: page.nextOffset,
                )
                : null;
        if (next != null) {
          expect(next.items, isNotEmpty);
          expect(
            next.items.any((c) => !page.items.any((a) => a.key == c.key)),
            true,
          );
        }
        results.add({
          'book': pair.$1,
          'chapter': pair.$2,
          'total': page.total,
          'firstPageCount': page.items.length,
          'nextPageCount': next?.items.length,
          'nextOffset': next?.offset,
        });
      }
      const path = String.fromEnvironment('LITETALE_LIVE_OUTPUT');
      if (path.isNotEmpty) {
        File('$path/production-comments-live.json').writeAsStringSync(
          const JsonEncoder.withIndent(
            '  ',
          ).convert({'status': 'passed', 'chapters': results}),
        );
      }
      stdout.writeln(jsonEncode(results));
    },
    skip: !const bool.fromEnvironment('LITETALE_LIVE_COMMENTS'),
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
