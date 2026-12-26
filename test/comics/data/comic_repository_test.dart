import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/comics.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('repository adopts the transport session authority and scope', () async {
    final config = ComicSourceConfig.copy;
    final authority = SourceSessionAuthority();
    final transport = ComicHttpTransport(
      sessionAuthority: authority,
      sessionScope:
          () => SourceSessionScope(
            sourceId: config.site.id,
            sourceRevision: 0,
            accountGeneration: 0,
          ),
    );
    final account = ComicAccountService(
      config: config,
      transport: transport,
      store: MemoryComicAccountStore(),
    );
    final repo = ComicRepository(
      config: config,
      transport: transport,
      library: ComicLibraryService(MemoryComicLibraryStore()),
      account: account,
      verification: SourceVerificationBroker(),
    );
    expect(repo.sessions, same(authority));
    expect(repo.verification.sessionAuthority, same(authority));
    expect(transport.sessionAuthority, same(authority));
    await repo.close();
  });

  test(
    'repository keeps public reads real and refreshes an expired image page',
    () async {
      var chapterLoads = 0;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/v3/comic2/book') {
          return _json({
            'code': 200,
            'results': {
              'comic': {'name': 'Book', 'path_word': 'book'},
              'groups': {
                'default': {'path_word': 'default', 'name': '默認', 'count': 1},
              },
            },
          });
        }
        if (path == '/api/v3/comic/book/chapter/chapter') {
          chapterLoads++;
          final refreshed = request.url.queryParameters['_update'] == 'true';
          return _json({
            'code': 200,
            'results': {
              'chapter': {
                'uuid': 'chapter',
                'name': '第01話',
                'comic_path_word': 'book',
                'contents': [
                  {
                    'url':
                        refreshed
                            ? 'https://cdn/refreshed.png'
                            : 'https://cdn/expired.png',
                  },
                ],
                'words': [0],
              },
            },
          });
        }
        if (path == '/api/v3/comic/book/group/default/chapters') {
          return _json({
            'code': 200,
            'results': {
              'total': 1,
              'list': [
                {'uuid': 'chapter', 'name': '第01話'},
              ],
            },
          });
        }
        if (path == '/expired.png') return http.Response('expired', 403);
        if (path == '/refreshed.png') {
          return http.Response.bytes(
            base64Decode(_pngBase64),
            200,
            headers: const {'content-type': 'image/png'},
          );
        }
        return http.Response('missing', 404);
      });
      final config = ComicSourceConfig.copy;
      final transport = ComicHttpTransport(clientFactory: () => client);
      final broker = SourceVerificationBroker();
      final library = ComicLibraryService(MemoryComicLibraryStore());
      final account = ComicAccountService(
        config: config,
        transport: transport,
        store: MemoryComicAccountStore(),
        verification: broker,
      );
      final repo = ComicRepository(
        config: config,
        transport: transport,
        library: library,
        account: account,
        verification: broker,
      );
      await repo.ensureReady();

      expect(repo.peekDetail('book'), isNull);
      final detail = await repo.detail('book');
      expect(repo.peekDetail('book'), same(detail));
      final page = await repo.chapter('book', 'chapter');
      expect(page.pages.single.url, 'https://cdn/expired.png');
      final progress = repo.progressFor(
        detail: detail,
        content: page,
        pageIndex: 2,
      );
      expect(progress.pageIndex, 0);
      expect(progress.pageCount, 1);

      final bytes = await repo.image(page.pages.single);
      expect(bytes.mimeType, 'image/png');
      expect(bytes.page.url, 'https://cdn/refreshed.png');
      expect(chapterLoads, 2);

      expect(await repo.toggleBookmark(detail), isTrue);
      await repo.saveProgress(
        ComicProgress(
          site: config.site,
          comicId: 'book',
          comicTitle: 'Book',
          coverUrl: '',
          chapterId: 'chapter',
          chapterName: '第01話',
          groupId: 'default',
          pageIndex: 0,
          pageCount: 1,
          updatedAt: DateTime.utc(2026, 12, 2),
        ),
      );
      expect(repo.bookmarks.single.comic.pathWord, 'book');
      expect(repo.continueReading?.chapterName, '第01話');
      await account.logout();
      // A previous account's cached detail cannot seed the next route frame.
      expect(repo.peekDetail('book'), isNull);
      await repo.close();
    },
  );

  test(
    'clearHistory loads persisted library first and clears it cleanly',
    () async {
      final config = ComicSourceConfig.copy;
      final store = MemoryComicLibraryStore(
        jsonEncode({
          'version': 2,
          'bookmarks': {},
          'history': {
            'book-1': {
              'site': 'copy',
              'comicId': 'book-1',
              'comicTitle': 'Book 1',
              'coverUrl': '',
              'chapterId': 'ch-1',
              'chapterName': '第1话',
              'groupId': 'default',
              'pageIndex': 0,
              'pageCount': 1,
              'updatedAt': DateTime.utc(2026, 12, 2).toIso8601String(),
            },
          },
          'page_bookmarks': {},
        }),
      );
      final transport = ComicHttpTransport(
        clientFactory: () => MockClient((_) async => http.Response('', 404)),
      );
      final repo = ComicRepository(
        config: config,
        transport: transport,
        library: ComicLibraryService(store),
        account: ComicAccountService(
          config: config,
          transport: transport,
          store: MemoryComicAccountStore(),
        ),
        verification: SourceVerificationBroker(),
      );
      // Call clearHistory before ensureReady() to confirm it loads first.
      await repo.clearHistory();
      expect(repo.history, isEmpty);
      final persisted = jsonDecode(store.value!) as Map;
      expect((persisted['history'] as Map), isEmpty);
      await repo.close();
    },
  );
}
