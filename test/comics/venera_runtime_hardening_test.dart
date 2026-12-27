import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/venera/venera_account_service.dart';
import 'package:wild/comics/venera/venera_comic_api.dart';
import 'package:wild/comics/venera/venera_host_primitives.dart';
import 'package:wild/comics/venera/venera_runtime.dart';

void main() {
  test('VeneraRuntime.isCookieDomainAllowed matches case-insensitively on label boundaries', () {
    expect(VeneraRuntime.isCookieDomainAllowed(null, 'example.com'), isTrue);
    expect(VeneraRuntime.isCookieDomainAllowed('', 'example.com'), isTrue);
    expect(
      VeneraRuntime.isCookieDomainAllowed('.EXAMPLE.COM', 'sub.example.com'),
      isTrue,
    );
    expect(
      VeneraRuntime.isCookieDomainAllowed('Example.Com', 'example.com'),
      isTrue,
    );
    expect(
      VeneraRuntime.isCookieDomainAllowed('example.com', 'notexample.com'),
      isFalse,
    );
    expect(
      VeneraRuntime.isCookieDomainAllowed('other.com', 'example.com'),
      isFalse,
    );
  });

  test('VeneraRuntime.randomInRange guards inverted ranges and keeps types', () {
    final rng = Random(42);
    expect(
      VeneraRuntime.randomInRange(5, 5, isDouble: false, rng: rng),
      5,
    );
    expect(
      VeneraRuntime.randomInRange(10, 2, isDouble: true, rng: rng),
      10.0,
    );
    final intValue = VeneraRuntime.randomInRange(3, 8, isDouble: false, rng: rng);
    expect(intValue, isA<int>());
    expect(intValue, inInclusiveRange(3, 7));
    final doubleValue = VeneraRuntime.randomInRange(1, 2, isDouble: true, rng: rng);
    expect(doubleValue, isA<double>());
    expect(doubleValue, inInclusiveRange(1.0, 2.0));
  });

  test('VeneraComicApi handles scalar tags and rejects empty image URLs', () async {
    var images = <Object?>[null];
    final runtime = _FakeVeneraRuntime((method, args) async {
      if (method == 'comic.loadInfo') {
        return {
          'title': '测试漫画',
          'cover': 'https://example.com/c.jpg',
          'tags': {'作者': '单一作者', '标签': '校园'},
          'chapters': {'ch1': '第1话'},
        };
      }
      if (method == 'comic.loadEp') {
        return {'images': images};
      }
      return null;
    });
    final api = VeneraComicApi(
      runtime: runtime,
      metadata: const {},
      config: const ComicSourceConfig(
        site: ComicSite('venera_test'),
        apiBase: 'https://example.com',
        webBase: 'https://example.com',
      ),
      transport: runtime.transport,
    );

    final detail = await api.loadDetail('c1');
    expect(detail.comic.authors.map((a) => a.name), ['单一作者']);
    expect(detail.comic.themes.map((t) => t.name), ['校园']);

    await expectLater(
      api.loadChapter('c1', 'ch1'),
      throwsA(isA<ComicException>()),
    );

    images = ['   '];
    await expectLater(
      api.loadChapter('c1', 'ch1'),
      throwsA(isA<ComicException>()),
    );

    images = ['https://example.com/p1.jpg'];
    final content = await api.loadChapter('c1', 'ch1');
    expect(content.pages.single.url, 'https://example.com/p1.jpg');
  });

  test('VeneraAccountService.logout completes local cleanup when script logout throws', () async {
    final runtime = _FakeVeneraRuntime((method, args) async {
      if (method == 'account.logout') {
        throw StateError('offline');
      }
      return null;
    });
    runtime.data['__logged'] = true;
    runtime.data['__username'] = 'alice';
    const config = ComicSourceConfig(
      site: ComicSite('venera_test'),
      apiBase: 'https://example.com',
      webBase: 'https://example.com',
    );
    final api = VeneraComicApi(
      runtime: runtime,
      metadata: const {},
      config: config,
      transport: runtime.transport,
    );
    final account = VeneraAccountService(
      runtime: runtime,
      api: api,
      config: config,
      transport: runtime.transport,
    );
    final beforeGen = account.generation;
    expect(account.isLoggedIn, isTrue);

    await account.logout();

    expect(account.isLoggedIn, isFalse);
    expect(account.account, isNull);
    expect(account.generation, greaterThan(beforeGen));
  });

  test('VeneraAccountService.remoteShelf handles non-Map payloads and final-page totals', () async {
    Object? response = 'not a map';
    final runtime = _FakeVeneraRuntime((method, args) async {
      if (method == 'favorites.loadComics') return response;
      return null;
    });
    runtime.data['__logged'] = true;
    const config = ComicSourceConfig(
      site: ComicSite('venera_test'),
      apiBase: 'https://example.com',
      webBase: 'https://example.com',
    );
    final api = VeneraComicApi(
      runtime: runtime,
      metadata: const {},
      config: config,
      transport: runtime.transport,
    );
    final account = VeneraAccountService(
      runtime: runtime,
      api: api,
      config: config,
      transport: runtime.transport,
    );

    final empty = await account.remoteShelf(page: 0, pageSize: 20);
    expect(empty.items, isEmpty);
    expect(empty.total, 0);

    response = {
      'comics': [
        {
          'id': 'c1',
          'title': '书1',
          'cover': 'https://example.com/1.jpg',
        },
        {
          'id': 'c2',
          'title': '书2',
          'cover': 'https://example.com/2.jpg',
        },
      ],
      'maxPage': 2,
    };
    final lastPage = await account.remoteShelf(page: 1, pageSize: 20);
    expect(lastPage.items, hasLength(2));
    expect(lastPage.total, 22);

    final firstPage = await account.remoteShelf(page: 0, pageSize: 20);
    expect(firstPage.items, hasLength(2));
    expect(firstPage.total, 40);
  });

  test('VeneraHostPrimitives guards invalid DOM handles and replaces existing doc keys', () {
    final host = VeneraHostPrimitives();
    host.handleHtmlCallback({
      'function': 'parse',
      'key': 1,
      'data': '<div>old</div>',
    });
    host.handleHtmlCallback({
      'function': 'parse',
      'key': 1,
      'data': '<p>new</p>',
    });
    final el = host.handleHtmlCallback({
      'function': 'querySelector',
      'key': 1,
      'query': 'p',
    }) as int;
    expect(
      host.handleHtmlCallback({
        'function': 'getText',
        'doc': 1,
        'key': el,
      }),
      'new',
    );
    expect(
      () => host.handleHtmlCallback({
        'function': 'getText',
        'doc': 1,
        'key': -1,
      }),
      throwsFormatException,
    );
    expect(
      () => host.handleHtmlCallback({
        'function': 'getText',
        'doc': 1,
        'key': 99,
      }),
      throwsFormatException,
    );
    expect(
      () => host.handleHtmlCallback({
        'function': 'node_text',
        'doc': 1,
        'key': 99,
      }),
      throwsFormatException,
    );
  });

  test('VeneraHostPrimitives validates parse inputs, block ciphers, and aes-ofb IV', () {
    final host = VeneraHostPrimitives();
    expect(
      () => host.handleHtmlCallback({'function': 'parse', 'key': 'bad', 'data': '<p/>'}),
      throwsFormatException,
    );
    expect(
      () => host.handleHtmlCallback({'function': 'parse', 'key': 1, 'data': 123}),
      throwsFormatException,
    );

    final key = Uint8List.fromList(List.generate(16, (i) => i + 1));
    final iv1 = Uint8List.fromList(List.generate(16, (i) => i + 10));
    final iv2 = Uint8List.fromList(List.generate(16, (i) => i + 20));
    final plain = Uint8List.fromList(List.generate(16, (i) => i * 3));

    final enc1 =
        host.convert({
              'type': 'aes-ofb',
              'isEncode': true,
              'key': key,
              'iv': iv1,
              'blockSize': 16,
              'value': plain,
            })
            as Uint8List;
    final enc2 =
        host.convert({
              'type': 'aes-ofb',
              'isEncode': true,
              'key': key,
              'iv': iv2,
              'blockSize': 16,
              'value': plain,
            })
            as Uint8List;
    expect(enc1, isNot(equals(enc2)));
    final dec1 =
        host.convert({
              'type': 'aes-ofb',
              'isEncode': false,
              'key': key,
              'iv': iv1,
              'blockSize': 16,
              'value': enc1,
            })
            as Uint8List;
    expect(dec1, equals(plain));

    expect(
      () => host.convert({
        'type': 'aes-ecb',
        'isEncode': true,
        'key': key,
        'value': Uint8List(10),
      }),
      throwsFormatException,
    );
    expect(
      () => host.convert({
        'type': 'aes-cbc',
        'isEncode': true,
        'key': key,
        'iv': iv1,
        'value': Uint8List(10),
      }),
      throwsFormatException,
    );
    expect(
      () => host.convert({
        'type': 'aes-cfb',
        'isEncode': true,
        'key': key,
        'iv': iv1,
        'blockSize': 0,
        'value': plain,
      }),
      throwsFormatException,
    );
    expect(
      () => host.convert({
        'type': 'aes-ofb',
        'isEncode': true,
        'key': key,
        'iv': iv1,
        'blockSize': 0,
        'value': plain,
      }),
      throwsFormatException,
    );
  });

  test('VeneraComicApi guards malformed script payloads and clamps comment offsets', () async {
    Object? searchResponse = {'comics': 'not-a-list', 'maxPage': double.nan};
    Object? infoResponse = 'bad-info';
    Object? epResponse = 'bad-ep';
    Object? commentsResponse = 'bad-comments';
    final runtime = _FakeVeneraRuntime((method, args) async {
      switch (method) {
        case 'search.load':
          return searchResponse;
        case 'comic.loadInfo':
          return infoResponse;
        case 'comic.loadEp':
          return epResponse;
        case 'comic.loadChapterComments':
          return commentsResponse;
        default:
          return const {};
      }
    });
    final api = VeneraComicApi(
      runtime: runtime,
      metadata: const {'chapterComments': true},
      config: const ComicSourceConfig(
        site: ComicSite('venera_test'),
        apiBase: 'https://example.com',
        webBase: 'https://example.com',
      ),
      transport: runtime.transport,
    );

    final searchPage = await api.search('q', page: -1, pageSize: 0);
    expect(searchPage.items, isEmpty);
    expect(searchPage.offset, 0);
    expect(searchPage.limit, 20);

    await expectLater(
      api.loadDetail('c1'),
      throwsA(
        isA<ComicException>().having(
          (e) => e.kind,
          'kind',
          ComicFailureKind.parse,
        ),
      ),
    );

    infoResponse = {
      'title': 'T',
      'cover': 'https://example.com/c.jpg',
      'chapters': {'ch1': '第1话'},
    };
    await api.loadDetail('c1');
    await expectLater(
      api.loadChapter('c1', 'ch1'),
      throwsA(
        isA<ComicException>().having(
          (e) => e.kind,
          'kind',
          ComicFailureKind.parse,
        ),
      ),
    );

    await expectLater(
      api.loadChapterComments('c1', 'ch1'),
      throwsA(
        isA<ComicException>().having(
          (e) => e.kind,
          'kind',
          ComicFailureKind.parse,
        ),
      ),
    );

    commentsResponse = {'comments': 'not-a-list', 'maxPage': '3'};
    final comments = await api.loadChapterComments('c1', 'ch1', offset: -10);
    expect(comments.items, isEmpty);
    expect(comments.offset, 0);
    expect(comments.total, 10);
  });

  test('VeneraRuntime.randomInRange guards non-finite bounds and close survives failed save', () async {
    for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
      expect(VeneraRuntime.randomInRange(bad, 10, isDouble: false), 0);
      expect(VeneraRuntime.randomInRange(1, bad, isDouble: true), 0.0);
    }

    final runtime = VeneraRuntime(
      transport: ComicHttpTransport(),
      onSave: (_) async => throw StateError('disk full'),
    );
    await expectLater(runtime.setLoggedIn(true), throwsStateError);
    await runtime.close();
  });
}

class _FakeVeneraRuntime extends VeneraRuntime {
  _FakeVeneraRuntime(this._handler) : super(transport: ComicHttpTransport()) {
    baseUrl = 'https://example.com';
  }

  final Future<dynamic> Function(String method, List<dynamic> args) _handler;

  @override
  Future<dynamic> call(String method, [List<dynamic> args = const []]) =>
      _handler(method, args);
}
