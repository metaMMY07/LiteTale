import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/network/copy_app_protocol.dart';

Map<String, Object> _chapter(int pages, {int total = 29}) => {
  'code': 200,
  'results': {
    'chapter': {
      'uuid': 'chapter',
      'name': '第九话',
      'size': total,
      'contents': List.generate(pages, (i) => {'url': 'https://cdn/$i.jpg'}),
      'words': List.generate(pages, (i) => i),
    },
  },
};

void main() {
  test(
    'five H5 preview pages expand to all 29 through the normal app channel',
    () async {
      final requests = <http.Request>[];
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient((r) async {
                requests.add(r);
                return http.Response(
                  jsonEncode(
                    _chapter(r.url.path.contains('chapter2') ? 5 : 29),
                  ),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              }),
        ),
      );
      final result = await api.loadChapter('book', 'chapter');
      expect(result.isComplete, true);
      expect(result.pages.length, 29);
      expect(result.pages.last.index, 28);
      expect(requests.length, 2);
      expect(requests.last.url.host, 'api.copy202601.com');
      expect(requests.last.url.path, '/api/v3/comic/book/chapter/chapter');
      expect(requests.last.url.queryParameters, {
        'platform': '3',
        '_update': 'true',
      });
      expect(requests.last.headers['version'], '3.1.1');
      expect(requests.last.headers['versioncode'], '85');
      expect(requests.last.headers['x-auth-signature'], hasLength(64));
      expect(requests.last.headers['dt'], matches(r'^\d{4}\.\d{2}\.\d{2}$'));
      expect(requests.last.headers['authorization']?.trim(), 'Token');
    },
  );

  test(
    'blocked full reads never silently return a successful five-page preview',
    () async {
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient(
                (r) async => http.Response(
                  jsonEncode(
                    r.url.path.contains('chapter2')
                        ? _chapter(5)
                        : {'code': 210, 'message': '原站暂时限制访问，请稍后重试'},
                  ),
                  200,
                  headers: {'content-type': 'application/json'},
                ),
              ),
        ),
      );
      await expectLater(
        api.loadChapter('book', 'chapter'),
        throwsA(isA<ComicException>()),
      );
    },
  );

  test(
    'an incomplete full-route response is not mislabeled as a complete chapter',
    () async {
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient(
                (_) async => http.Response(
                  jsonEncode(_chapter(5)),
                  200,
                  headers: {'content-type': 'application/json'},
                ),
              ),
        ),
      );
      await expectLater(
        api.loadChapter('book', 'chapter'),
        throwsA(isA<ComicException>()),
      );
    },
  );

  test('public protocol identity stays stable and date uses UTC+8', () {
    final protocol = CopyAppProtocol(now: () => DateTime.utc(2026, 12, 4, 17));
    final first = protocol.headers();
    expect(first['dt'], '2026.12.05');
    expect(first['device'], protocol.headers()['device']);
    expect(first['device'], matches(r'^[a-zA-Z0-9]{16}$'));
  });
}
