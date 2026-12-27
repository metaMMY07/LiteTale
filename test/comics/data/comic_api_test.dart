import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/source_access.dart';

const _config = ComicSourceConfig.copy;

ComicApi _api(MockClient client) => ComicApi(
  config: _config,
  transport: ComicHttpTransport(clientFactory: () => client),
);

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test(
    'COPY public reads parse real routes without an Authorization header',
    () async {
      final requests = <http.BaseRequest>[];
      final client = MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path == '/api/v3/h5/homeIndex2') {
          return _json({
            'code': 200,
            'results': {
              'recComics': {
                'list': [
                  {
                    'comic': {
                      'name': '推薦',
                      'path_word': 'rec',
                      'cover': 'https://img/rec.jpg',
                      'author': [
                        {'name': '作者'},
                      ],
                    },
                  },
                ],
              },
              'hotComics': [
                {
                  'name': '熱門',
                  'path_word': 'hot',
                  'cover': 'https://img/hot.jpg',
                },
              ],
              'topics': {
                'list': [
                  {'title': '專題', 'path_word': 'topic', 'type': 1},
                ],
              },
              'banners': [
                {
                  'type': 1,
                  'comic': {'name': 'Banner', 'path_word': 'banner'},
                },
              ],
            },
          });
        }
        if (path == '/api/v3/search/comic') {
          return _json({
            'code': 200,
            'results': {
              'total': 41,
              'offset': 10,
              'limit': 10,
              'list': [
                {'name': '搜索', 'path_word': 'search'},
              ],
            },
          });
        }
        if (path == '/api/v3/comic2/book') {
          return _json({
            'code': 200,
            'results': {
              'is_lock': false,
              'comic': {
                'name': '詳情',
                'path_word': 'book',
                'cover': 'https://img/book.jpg',
                'author': [
                  {'name': '作者'},
                ],
              },
              'groups': {
                'default': {'path_word': 'default', 'name': '默認', 'count': 2},
              },
            },
          });
        }
        if (path == '/api/v3/comic/book/group/default/chapters') {
          return _json({
            'code': 200,
            'results': {
              'total': 1,
              'offset': 0,
              'limit': 100,
              'list': [
                {
                  'uuid': 'c1',
                  'name': '第01話',
                  'comic_path_word': 'book',
                  'group_path_word': 'default',
                  'index': 0,
                  'size': 2,
                },
              ],
            },
          });
        }
        if (path == '/api/v3/comic/book/chapter/c1') {
          return _json({
            'code': 200,
            'results': {
              'chapter': {
                'uuid': 'c1',
                'name': '第01話',
                'comic_path_word': 'book',
                'group_path_word': 'default',
                'contents': [
                  {'url': 'https://cdn/2.jpg'},
                  {'url': 'https://cdn/1.jpg'},
                ],
                'words': [1, 0],
                'is_long': false,
              },
            },
          });
        }
        return http.Response('missing', 404);
      });
      final api = _api(client);

      final home = await api.loadHome();
      expect(home.recommendations.single.pathWord, 'rec');
      expect(home.hot.single.pathWord, 'hot');
      expect(home.topics.single.pathWord, 'topic');
      expect(home.banners.single.comic?.pathWord, 'banner');

      final search = await api.search('q', page: 1, pageSize: 10);
      expect(search.total, 41);
      expect(search.offset, 10);
      expect(search.items.single.pathWord, 'search');

      final detail = await api.loadDetail('book');
      expect(detail.comic.title, '詳情');
      expect(detail.groups['default']?.count, 2);

      final chapters = await api.loadChapters('book');
      expect(chapters.items.single.id, 'c1');
      expect(chapters.items.single.size, 2);

      final content = await api.loadChapter('book', 'c1');
      expect(content.pages.map((page) => page.url), [
        'https://cdn/1.jpg',
        'https://cdn/2.jpg',
      ]);
      expect(content.pages.map((page) => page.index), [0, 1]);

      expect(requests, isNotEmpty);
      for (final request in requests) {
        expect(request.headers['authorization'], isNull);
        final reader = request.url.host.startsWith('mapi.hotmanga');
        expect(request.headers['platform'], '3');
        if (reader) {
          expect(request.headers['version'], '2024.04.28');
          expect(request.headers['x-requested-with'], 'com.manga2020.app');
        } else {
          expect(request.headers['source'], 'copyApp');
        }
      }
    },
  );

  test('COPY 401/403/429/200 HTML become typed access requests', () async {
    Future<ComicApi> apiFor(http.Response response) async =>
        _api(MockClient((_) async => response));

    await expectLater(
      (await apiFor(_json({'code': 401, 'message': 'login'}))).loadDetail('x'),
      throwsA(
        isA<SourceAccessException>().having(
          (error) => error.issue.kind,
          'kind',
          SourceAccessKind.loginRequired,
        ),
      ),
    );

    await expectLater(
      (await apiFor(
        http.Response(
          'forbidden',
          403,
          headers: const {'cf-mitigated': 'challenge'},
        ),
      )).loadDetail('x'),
      throwsA(
        isA<SourceAccessException>().having(
          (error) => error.issue.kind,
          'kind',
          SourceAccessKind.verificationRequired,
        ),
      ),
    );

    await expectLater(
      (await apiFor(
        http.Response('slow down', 429, headers: const {'retry-after': '12'}),
      )).search('x'),
      throwsA(
        isA<SourceAccessException>()
            .having(
              (error) => error.issue.kind,
              'kind',
              SourceAccessKind.rateLimited,
            )
            .having(
              (error) => error.issue.retryAfter,
              'retryAfter',
              const Duration(seconds: 12),
            ),
      ),
    );

    await expectLater(
      (await apiFor(
        http.Response(
          '<html><title>Just a moment...</title></html>',
          200,
          headers: const {'content-type': 'text/html'},
        ),
      )).loadHome(),
      throwsA(
        isA<SourceAccessException>().having(
          (error) => error.issue.kind,
          'kind',
          SourceAccessKind.verificationRequired,
        ),
      ),
    );

    await expectLater(
      (await apiFor(
        http.Response(
          '<html><a href="/h5/login">去登录</a></html>',
          200,
          headers: const {'content-type': 'text/html; charset=utf-8'},
        ),
      )).loadHome(),
      throwsA(
        isA<ComicException>().having(
          (error) => error.kind,
          'kind',
          ComicFailureKind.parse,
        ),
      ),
    );
  });

  test(
    'access issues bind the current account generation and exact origins',
    () async {
      final api = ComicApi(
        config: _config,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient(
                (_) async => http.Response(
                  'forbidden',
                  403,
                  headers: const {'cf-mitigated': 'challenge'},
                ),
              ),
        ),
        accountGeneration: () => 7,
      );
      try {
        await api.loadDetail('book');
        fail('expected SourceAccessException');
      } on SourceAccessException catch (error) {
        expect(error.issue.accountGeneration, 7);
        expect(error.issue.expectedContent, SourceExpectedContent.json);
        expect(
          error.issue.allowedOrigins.map((uri) => uri.origin),
          containsAll([_config.apiUri.origin, _config.webUri.origin]),
        );
      }
    },
  );

  test(
    'leading whitespace before HTML error fragment still reports HTML cause',
    () async {
      final api = _api(
        MockClient(
          (_) async => http.Response(
            '\n  <div>error</div>',
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      await expectLater(
        api.loadHome(),
        throwsA(
          isA<ComicException>()
              .having((error) => error.kind, 'kind', ComicFailureKind.parse)
              .having((error) => error.cause, 'cause', 'HTML'),
        ),
      );
    },
  );

  test(
    'search/loadChapters clamp negative page and non-positive pageSize, and comments clamp negative totals',
    () async {
      final seen = <Uri>[];
      final api = _api(
        MockClient((request) async {
          seen.add(request.url);
          if (request.url.path.contains('/roasts')) {
            return http.Response(
              jsonEncode({
                'code': 200,
                'results': {'list': const [], 'total': -5, 'offset': -2},
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'code': 200,
              'results': {'list': const [], 'total': 0},
            }),
            200,
          );
        }),
      );
      await api.search('q', page: -2, pageSize: 0);
      expect(seen.last.queryParameters['offset'], '0');
      expect(seen.last.queryParameters['limit'], '20');

      await api.loadChapters('book', page: -1, pageSize: -10);
      expect(seen.last.queryParameters['offset'], '0');
      expect(seen.last.queryParameters['limit'], '100');

      final comments = await api.loadChapterComments('book', 'ch1', offset: -4);
      expect(comments.total, 0);
      expect(comments.offset, 0);
    },
  );
}
