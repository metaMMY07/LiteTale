import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/services/read_request.dart';

const page = ComicImage(
  site: ComicSite.copy,
  comicId: 'book',
  chapterId: 'chapter',
  index: 0,
  url: 'https://cdn.example/page.png',
);
http.Response png() => http.Response.bytes(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  ),
  200,
);
void main() {
  for (final network in [true, false]) {
    test(
      'image transient ${network ? 'network' : '503'} retries once and keeps exact page',
      () async {
        var calls = 0;
        final images = ComicImageRepository(
          config: ComicSourceConfig.copy,
          transport: ComicHttpTransport(
            clientFactory:
                () => MockClient((r) async {
                  calls++;
                  if (calls == 1) {
                    if (network) throw http.ClientException('temporary');
                    return http.Response('temporary', 503);
                  }
                  return png();
                }),
          ),
        );
        final result = await images.load(page);
        expect(result.page.cacheKey, page.cacheKey);
        expect(result.mimeType, 'image/png');
        expect(calls, 2);
      },
    );
  }
  test('access challenge is not automatically retried', () async {
    var calls = 0;
    final images = ComicImageRepository(
      config: ComicSourceConfig.copy,
      transport: ComicHttpTransport(
        clientFactory:
            () => MockClient((r) async {
              calls++;
              return http.Response('forbidden', 403);
            }),
      ),
    );
    await expectLater(images.load(page), throwsA(isA<ComicImageException>()));
    expect(calls, 1);
  });
  test(
    'cancel during retry delay never sends a second image request',
    () async {
      var calls = 0;
      final first = Completer<void>();
      final request = ReadRequest();
      final images = ComicImageRepository(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient((r) async {
                calls++;
                first.complete();
                return http.Response('temporary', 503);
              }),
        ),
      );
      final future = ReadRequest.run(request, () => images.load(page));
      final checked = expectLater(future, throwsA(isA<ReadCancelled>()));
      await first.future;
      request.cancel();
      await checked;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(calls, 1);
    },
  );
}
