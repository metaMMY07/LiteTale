import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/network/comic_cover_provider.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/source_cache_store.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';

final _png = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  ),
);
const _book = ComicSummary(
  site: ComicSite.copy,
  pathWord: 'book',
  title: 'Book',
  coverUrl: '',
);
const _detail = ComicDetail(
  comic: _book,
  brief: '',
  groups: {
    'default': ComicGroup(pathWord: 'default', name: 'Default', count: 30),
  },
);

ComicChapter _chapter(int i) => ComicChapter(
  site: ComicSite.copy,
  comicId: 'book',
  id: 'c$i',
  groupId: 'default',
  index: i,
  name: 'Chapter $i',
);

ComicRepository _repo(
  SourceCacheStore store, {
  ComicSite site = ComicSite.copy,
  ComicApi? api,
}) {
  final config = ComicSourceConfig(
    site: site,
    apiBase: 'https://api.example',
    webBase: 'https://web.example',
  );
  final transport = ComicHttpTransport(
    clientFactory: () => MockClient((_) async => http.Response('offline', 503)),
  );
  return ComicRepository(
    config: config,
    transport: transport,
    api: api,
    account: ComicAccountService(
      config: config,
      transport: transport,
      store: MemoryComicAccountStore(),
    ),
    library: ComicLibraryService(MemoryComicLibraryStore()),
    diskCache: store,
  );
}

class _ShortPageApi extends ComicApi {
  _ShortPageApi({this.total = 30})
    : super(config: ComicSourceConfig.copy, transport: ComicHttpTransport());
  final int total;
  final requested = <int>[];
  @override
  Future<ComicChapterPage> loadChapters(
    String comicId, {
    String group = 'default',
    int page = 0,
    int pageSize = 100,
  }) async {
    requested.add(page);
    final start = page == 0 ? 0 : 6 + (page - 1) * 12;
    final end = (start + (page == 0 ? 6 : 12)).clamp(0, total);
    return ComicChapterPage(
      items: [for (var i = start; i < end; i++) _chapter(i)],
      total: total,
      offset: start,
      limit: 12,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late SourceCacheStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('litetale_pr_review_');
    store = SourceCacheStore();
    await store.initialize(dir.path);
  });
  tearDown(() async {
    await store.flush();
    store.dispose();
    await dir.delete(recursive: true);
  });

  for (final asyncHydration in [false, true]) {
    test(
      'short API pages hydrate exact request keys (async=$asyncHydration)',
      () async {
        final repo = _repo(store);
        await repo.ensureReady();
        final scope = repo.diskCacheScope;
        await store.writeComicDetail(
          siteId: 'copy',
          scope: scope,
          comicId: 'book',
          detail: _detail,
        );
        for (var page = 0; page < 3; page++) {
          final start = page == 0 ? 0 : 6 + (page - 1) * 12;
          final end = page == 0 ? 6 : start + 12;
          await store.writeComicChapterPage(
            siteId: 'copy',
            scope: scope,
            comicId: 'book',
            site: ComicSite.copy,
            group: 'default',
            page: page,
            pageSize: 100,
            chapterPage: ComicChapterPage(
              items: [for (var i = start; i < end; i++) _chapter(i)],
              total: 30,
              offset: start,
              limit: 12,
            ),
          );
        }
        await store.flush();
        if (asyncHydration) {
          await repo.detail('book');
        } else {
          expect(repo.peekDetailBundle('book')!.chapterPages, hasLength(3));
        }
        // Remove the backing bundle without invalidating repository RAM. A cache
        // miss now hits the deliberately offline transport and fails.
        await store.removeComicDetail(
          siteId: 'copy',
          scope: scope,
          comicId: 'book',
        );
        expect((await repo.chapters('book', page: 0)).items.first.id, 'c0');
        expect((await repo.chapters('book', page: 1)).items.first.id, 'c6');
        expect((await repo.chapters('book', page: 2)).items.first.id, 'c18');
        await repo.close();
      },
    );
  }

  test(
    'history resume loads saved chapter plus next neighbour across short pages',
    () async {
      final api = _ShortPageApi();
      final repo = _repo(store, api: api);
      await repo.ensureReady();
      final chapters = await repo.catalogForResume('book', chapterId: 'c17');
      expect(chapters.map((c) => c.id), containsAll(['c16', 'c17', 'c18']));
      expect(api.requested, [0, 1, 2]);
      await repo.close();
    },
  );

  test('resume crosses 200 short pages and stops after the neighbour', () async {
    final api = _ShortPageApi(total: 2500);
    final repo = _repo(store, api: api);
    addTearDown(repo.close);
    await repo.ensureReady();
    final chapters = await repo.catalogForResume('book', chapterId: 'c2394');
    expect(chapters[2394].id, 'c2394');
    expect(chapters[2395].id, 'c2395');
    expect(api.requested, List.generate(201, (i) => i));
  });

  test(
    'one cancelled image consumer does not cancel another consumer',
    () async {
      final gate = Completer<ComicImageBytes>();
      final started = Completer<void>();
      const page = ComicImage(
        site: ComicSite.copy,
        comicId: 'book',
        chapterId: 'c1',
        index: 0,
        url: 'https://cdn.example/1.png',
      );
      var calls = 0;
      final images = ComicImageRepository(
        config: ComicSourceConfig.copy,
        transport: ComicHttpTransport(),
        diskCache: store,
        loader: (_) {
          calls++;
          started.complete();
          return gate.future;
        },
      );
      final first = ReadRequest();
      final second = ReadRequest();
      final a = ReadRequest.run(first, () => images.load(page));
      final aCheck = expectLater(a, throwsA(isA<ReadCancelled>()));
      await started.future;
      final b = ReadRequest.run(second, () => images.load(page));
      first.cancel();
      gate.complete(
        ComicImageBytes(page: page, bytes: _png, mimeType: 'image/png'),
      );
      expect((await b).bytes, _png);
      await aCheck;
      expect(calls, 1);
      expect(images.hasCached(page), isTrue);
      images.clear();
    },
  );

  testWidgets(
    'mixed shelf Copy cover retains Copy repository after source switch and memory clear preserves disk',
    (tester) async {
      final controller = ComicWorkspaceController.instance;
      final copy = _repo(store);
      final imported = _repo(
        store,
        site: const ComicSite('review-import', label: 'Imported'),
      );
      await tester.runAsync(() async {
        await copy.ensureReady();
        await imported.ensureReady();
        controller.attachRepository(copy, attachDefaultPresenter: false);
        controller.attachRepository(imported, attachDefaultPresenter: false);
        await SourceCacheStore.instance.initialize(dir.path);
        await store.writeComicDetail(
          siteId: 'copy',
          scope: copy.diskCacheScope,
          comicId: 'book',
          detail: _detail,
        );
        await store.flush();
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: SizedBox(
            width: 80,
            height: 120,
            child: ComicCoverImage(url: 'https://cdn.example/cover.png'),
          ),
        ),
      );
      final image = tester.widget<BookCoverImage>(find.byType(BookCoverImage));
      final provider = image.imageProvider! as SourceComicCoverProvider;
      expect(provider.diskScope, copy.diskCacheScope);
      expect(controller.repositoryForSiteIfOpen('copy'), same(copy));
      await tester.runAsync(() => controller.clearCaches());
      await tester.runAsync(() async {
        expect(
          store.readComicDetailBundleSync(
            siteId: 'copy',
            scope: copy.diskCacheScope,
            comicId: 'book',
            site: ComicSite.copy,
          ),
          isNotNull,
        );
        await store.flush();
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await controller.dispose();
        await SourceCacheStore.instance.flush();
        SourceCacheStore.instance.debugReset();
      });
    },
  );
}
