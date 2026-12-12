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
  test('the complete Kira reader never requests the H5 preview', () async {
    final paths = <String>[];
    final api = ComicApi(
      config: ComicSourceConfig.copy,
      transport: ComicHttpTransport(
        clientFactory:
            () => MockClient((r) async {
              paths.add(r.url.path);
              return http.Response(
                jsonEncode(
                  r.url.path.contains('chapter2')
                      ? {'code': 200, 'results': null}
                      : _chapter(29),
                ),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }),
      ),
    );
    final chapter = await api.loadChapter('book', 'chapter');
    expect(chapter.pages.length, 29);
    expect(paths, ['/api/v3/comic/book/chapter/chapter']);
  });
  test(
    'removed works retain the original reason instead of an empty response',
    () async {
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient(
                (_) async => http.Response(
                  jsonEncode({
                    'code': 210,
                    'message': 'error',
                    'results': {'detail': '该作品已下架或已合并'},
                  }),
                  210,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                ),
              ),
        ),
      );
      await expectLater(
        api.loadDetail('old-book'),
        throwsA(
          isA<ComicException>()
              .having((e) => e.message, 'reason', contains('已下架'))
              .having((e) => e.kind, 'kind', ComicFailureKind.notFound),
        ),
      );
    },
  );
  test(
    'Kira reader returns all 29 pages directly with its original protocol',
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
      expect(requests.length, 1);
      expect(requests.last.url.host, 'mapi.hotmangasg.com');
      expect(requests.last.url.path, '/api/v3/comic/book/chapter/chapter');
      expect(requests.last.url.queryParameters, {'platform': '3'});
      expect(requests.last.headers['version'], '2024.04.28');
      expect(requests.last.headers['platform'], '3');
      expect(requests.last.headers['x-requested-with'], 'com.manga2020.app');
      expect(requests.last.headers.containsKey('authorization'), false);
      expect(requests.every((r) => !r.url.path.contains('/chapter2/')), true);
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
  test(
    'reader challenge opens the affected node and survives a later fallback timeout',
    () async {
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient((r) async {
                if (r.url.host == 'api.copy202601.com')
                  throw http.ClientException('offline');
                return http.Response(
                  '<html>Just a moment...</html>',
                  403,
                  headers: {
                    'content-type': 'text/html',
                    'cf-mitigated': 'challenge',
                  },
                );
              }),
        ),
      );
      await expectLater(
        api.loadDetail('book'),
        throwsA(
          isA<SourceAccessException>()
              .having((e) => e.issue.target.host, 'node', 'mapi.hotmangasg.com')
              .having(
                (e) => e.issue.verificationUri,
                'same endpoint',
                Uri.parse(
                  'https://mapi.hotmangasg.com/api/v3/comic2/book?platform=3',
                ),
              ),
        ),
      );
    },
  );
  test(
    'detail, catalog and chapter all use the same Kira reader node',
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
                    r.url.path.contains('/comic2/')
                        ? {
                          'code': 200,
                          'results': {
                            'comic': {'name': 'Book', 'path_word': 'book'},
                          },
                        }
                        : r.url.path.endsWith('/chapters')
                        ? {
                          'code': 200,
                          'results': {'list': [], 'total': 0},
                        }
                        : _chapter(29),
                  ),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              }),
        ),
      );
      await api.loadDetail('book');
      await api.loadChapters('book');
      await api.loadChapter('book', 'chapter', refresh: true);
      expect(requests.length, 3);
      expect(
        requests.every(
          (r) =>
              r.url.host == 'mapi.hotmangasg.com' &&
              r.headers['platform'] == '3',
        ),
        true,
      );
      expect(requests.last.url.queryParameters['_update'], 'true');
    },
  );
  test(
    'empty web-independent detail retries other reader nodes and then app protocol',
    () async {
      final requests = <http.Request>[];
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient((r) async {
                requests.add(r);
                return http.Response(
                  jsonEncode({
                    'code': 200,
                    'results':
                        r.url.host == 'api.copy202601.com'
                            ? {
                              'comic': {'name': 'Book', 'path_word': 'book'},
                            }
                            : null,
                  }),
                  200,
                  headers: {'content-type': 'application/json'},
                );
              }),
        ),
      );
      expect((await api.loadDetail('book')).comic.title, 'Book');
      expect(requests.map((r) => r.url.host), [
        'mapi.hotmangasg.com',
        'mapi.hotmangasd.com',
        'mapi.hotmangasf.com',
        'mapi.elfgjfghkk.club',
        'mapi.fgjfghkkcenter.club',
        'mapi.fgjfghkk.club',
        'api.copy202601.com',
      ]);
      expect(requests.last.headers['x-auth-signature'], hasLength(64));
      expect(requests.every((r) => r.url.host != 'api.copy4000.com'), true);
    },
  );

  test(
    'changing the network choice replaces a previously successful node',
    () async {
      var revision = 0;
      final nodes = [
        'https://mapi.hotmangasg.com',
        'https://mapi.elfgjfghkk.club',
      ];
      final requests = <http.Request>[];
      final api = ComicApi(
        config: ComicSourceConfig.copy,
        readerBases: () => [nodes[revision]],
        readerNetworkRevision: () => revision,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient((request) async {
                requests.add(request);
                return http.Response(
                  jsonEncode({
                    'code': 200,
                    'results': {
                      'comic': {'name': 'Book', 'path_word': 'book'},
                    },
                  }),
                  200,
                );
              }),
        ),
      );
      await api.loadDetail('book');
      revision++;
      await api.loadDetail('book');
      expect(requests.map((request) => request.url.origin), nodes);
      expect(
        requests.every((request) => request.headers['authorization'] == null),
        isTrue,
      );
    },
  );
}
