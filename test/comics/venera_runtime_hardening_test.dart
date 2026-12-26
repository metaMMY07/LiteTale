import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/venera/venera_comic_api.dart';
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
