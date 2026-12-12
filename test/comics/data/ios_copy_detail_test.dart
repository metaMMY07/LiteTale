import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_detail_cubit.dart';

const book = ComicSummary(
  site: ComicSite.copy,
  pathWord: 'bachushengjiandeyongzhebianchenglenvhaizi',
  title: '拔出聖劍的勇者變成了女孩子',
  coverUrl: 'https://example.com/cover',
);

http.Response reply(Object? data, {int code = 200}) => http.Response(
  jsonEncode({'code': code, 'results': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  final requests = <http.Request>[];
  setUp(() {
    requests.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);
  Future<ComicDetailCubit> load(
    http.Response Function(http.Request) handler,
  ) async {
    final repo = await ComicRepository.open(
      accountStore: MemoryComicAccountStore(),
      libraryStore: MemoryComicLibraryStore(),
      transport: ComicHttpTransport(
        clientFactory:
            () => MockClient((request) async {
              requests.add(request);
              return handler(request);
            }),
      ),
    );
    addTearDown(repo.close);
    final cubit = ComicDetailCubit(
      repository: repo,
      comicId: book.pathWord,
      initialComic: book,
    );
    addTearDown(cubit.close);
    await cubit.load();
    return cubit;
  }

  final catalog = {
    'list': [
      {'uuid': 'ch1', 'name': '第1话'},
    ],
    'total': 1,
  };
  test(
    'iOS retries a null detail on the second COPY API and reuses it for catalog',
    () async {
      final cubit = await load((r) {
        if (r.url.host == 'api.copy202601.com') return reply(null);
        return reply(
          r.url.path.endsWith('/chapters') ? catalog : {'comic': book.toJson()},
        );
      });
      expect(requests.map((r) => r.url.host), [
        'api.copy202601.com',
        'api.copy4000.com',
        'api.copy4000.com',
      ]);
      expect(
        requests.every((r) => r.headers['authorization'] == 'Token'),
        isTrue,
      );
      expect(requests.every((r) => !r.headers.containsKey('cookie')), isTrue);
      expect(cubit.state.activeGroup.items.single.id, 'ch1');
      expect(cubit.state.error, isNull);
    },
  );
  test(
    'iOS empty detail can still open a verified, paginated catalog without caching synthetic metadata',
    () async {
      final cubit = await load(
        (r) => reply(
          r.url.path.endsWith('/chapters') ? {...catalog, 'total': 101} : null,
        ),
      );
      expect(cubit.state.detail?.comic.title, book.title);
      expect(cubit.state.activeGroup.items.single.id, 'ch1');
      expect(cubit.state.activeGroup.hasMore, isTrue);
      expect(
        requests.where((r) => r.url.path.endsWith('/chapters')),
        hasLength(1),
      );
      await expectLater(
        cubit.repository.detail(book.pathWord),
        throwsA(isA<ComicException>()),
      );
    },
  );
  for (final list in [
    [],
    [
      {'uuid': ''},
    ],
    [
      {'uuid': 'other', 'comic_path_word': 'wrong'},
    ],
  ]) {
    test('iOS rejects unusable recovery catalog $list', () async {
      final cubit = await load(
        (r) => reply(
          r.url.path.endsWith('/chapters')
              ? {'list': list, 'total': list.length}
              : null,
        ),
      );
      expect(cubit.state.detail, isNull);
      expect(cubit.state.error, isA<ComicException>());
    });
  }
  for (final code in [401, 403, 429]) {
    test('iOS keeps source access failure $code visible', () async {
      final cubit = await load((r) => reply(null, code: code));
      expect(cubit.state.detail, isNull);
      expect(cubit.state.error, isA<SourceAccessException>());
      expect(requests.any((r) => r.url.path.endsWith('/chapters')), isFalse);
      if (code == 429) expect(requests, hasLength(1));
    });
  }
  test('Android keeps the existing reader order and error', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final cubit = await load((r) => reply(null));
    expect(requests.map((r) => r.url.host), [
      'mapi.hotmangasg.com',
      'mapi.hotmangasd.com',
      'mapi.hotmangasf.com',
      'api.copy202601.com',
    ]);
    expect(cubit.state.detail, isNull);
    expect(cubit.state.error, isA<ComicException>());
  });
}
