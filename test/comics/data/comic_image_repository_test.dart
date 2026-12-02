import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/data/comic_image_repository.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

ComicImage _page(String url) => ComicImage(
  site: ComicSite.copy,
  comicId: 'book',
  chapterId: 'chapter',
  index: 0,
  url: url,
  headers: const {'Referer': 'https://www.copy4000.com/'},
);

void main() {
  test(
    'loads image bytes, caches them, and refreshes an expired URL once',
    () async {
      var requests = 0;
      final refreshed = _page('https://cdn/fresh.png');
      final repo = ComicImageRepository(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient((request) async {
                requests++;
                if (request.url.host == 'expired') {
                  return http.Response('expired', 403);
                }
                return http.Response.bytes(
                  base64Decode(_pngBase64),
                  200,
                  headers: const {'content-type': 'image/png'},
                );
              }),
        ),
        refreshPage: (page) async => refreshed,
      );

      final first = await repo.load(_page('https://expired/a.jpg'));
      expect(first.mimeType, 'image/png');
      expect(first.fromCache, isFalse);
      expect(first.page.url, refreshed.url);
      expect(requests, 2);

      final second = await repo.load(_page('https://expired/a.jpg'));
      expect(second.fromCache, isTrue);
      expect(requests, 2);
    },
  );

  test('HTML or invalid image bytes are never cached as success', () async {
    var requests = 0;
    final repo = ComicImageRepository(
      config: ComicSourceConfig.copy,
      transport: ComicHttpTransport(
        clientFactory:
            () => MockClient((_) async {
              requests++;
              return http.Response(
                '<html><title>Just a moment...</title></html>',
                200,
                headers: const {'content-type': 'text/html'},
              );
            }),
      ),
    );
    await expectLater(
      repo.load(_page('https://cdn/html.jpg')),
      throwsA(isA<ComicImageException>()),
    );
    await expectLater(
      repo.load(_page('https://cdn/html.jpg')),
      throwsA(isA<ComicImageException>()),
    );
    expect(requests, 2);
  });
}
