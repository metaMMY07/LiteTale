import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/comics/venera/pixiv_comic_api.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/pixiv_book_source.dart';
import 'package:wild/sources/rule_book_source.dart';
import 'package:wild/sources/rule_source_registry.dart';
import 'package:wild/sources/rules/rule_source.dart';

Map<String, dynamic> rule(String path, {int type = 0}) => {
  'bookSourceUrl': 'https://www.pixiv.net$path',
  'bookSourceType': type,
  'bookSourceName': 'Pixiv $path',
  'lastUpdateTime': 42,
  'jsLib': 'throw new Error("must never execute Legado Java JS")',
};
ComicHttpTransport transport(FutureOr<dynamic> Function(Uri uri) handler) =>
    ComicHttpTransport(
      clientFactory:
          () => MockClient(
            (r) async => http.Response(
              jsonEncode({'error': false, 'body': await handler(r.url)}),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
    );
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'two novel identities survive persistence, rename and normal import preview',
    () {
      final items = inspectSourceImport(jsonEncode([rule('/novel'), rule('')]));
      expect(
        items.map((i) => i.status),
        everyElement(SourceImportStatus.added),
      );
      final a = items[0].definition!;
      final b = items[1].definition!;
      expect(a.id, isNot(b.id));
      expect(a.nativeAdapter, 'pixiv-novel');
      expect(a.capabilities.content, true);
      final restored = RuleSourceDefinition.fromJson(
        a.toJson(),
      ).withIdentity(name: 'changed');
      expect(restored.nativeAdapter, 'pixiv-novel');
      expect(restored.ruleFingerprint, a.ruleFingerprint);
      final spoof = a.toJson();
      (spoof['source'] as Map)['baseUrl'] = 'https://example.org/';
      expect(
        () => RuleSourceDefinition.fromJson(spoof),
        throwsA(isA<RuleSourceException>()),
      );
    },
  );
  test(
    'combined bundle actually persists one manga and both novels, reimport is idempotent',
    () async {
      final dir = await Directory.systemTemp.createTemp('pixiv-import-');
      addTearDown(() => dir.delete(recursive: true));
      var saved = '';
      final novels = RuleSourceRegistry(
        read: () async => saved,
        write: (s) async {
          saved = s;
        },
      );
      await novels.load(builtIns: []);
      final registry = ComicSourceRegistry(
        directory: dir,
        novelRegistry: novels,
      );
      final bundle = jsonEncode([
        rule('/novel'),
        rule(''),
        rule('/manga', type: 2),
      ]);
      final result = await registry.importSources(bundle);
      expect(result.novels, 2);
      expect(result.comics, hasLength(1));
      expect(novels.entries, hasLength(2));
      expect(registry.entries, hasLength(1));
      await registry.importSources(bundle);
      expect(novels.entries, hasLength(2));
      final reopened = RuleSourceRegistry(
        read: () async => saved,
        write: (_) async {},
      );
      await reopened.load(builtIns: []);
      expect(
        reopened.entries.map((e) => e.definition.nativeAdapter),
        everyElement('pixiv-novel'),
      );
    },
  );
  test('novel write failure does not claim a successful import', () async {
    final dir = await Directory.systemTemp.createTemp('pixiv-fail-');
    addTearDown(() => dir.delete(recursive: true));
    final novels = RuleSourceRegistry(
      read: () async => '',
      write: (_) async => throw StateError('disk full'),
    );
    await novels.load(builtIns: []);
    final registry = ComicSourceRegistry(directory: dir, novelRegistry: novels);
    await expectLater(
      registry.importSources(jsonEncode([rule('/novel')])),
      throwsStateError,
    );
    expect(novels.entries, isEmpty);
  });
  test(
    'localized Pixiv links and missing artwork keep multilingual prose readable',
    () async {
      final definition = RuleSourceDefinition.fromLegadoJson(rule('/novel'));
      final source = PixivBookSource(
        definition,
        transport: transport((uri) {
          expect(uri.path, '/ajax/novel/42');
          return {
            'title': '日本語',
            'seriesNavData': {},
            'content':
                '\uFEFF夜明け\r\n[[rb:朝 > あさ]][uploadedimage:9]English 繁體 𠮷',
          };
        }),
      );
      final aid = ruleBookId(
        definition.id,
        'https://www.pixiv.net/ja/novel/show.php?id=42',
      );
      final detail = await source.detail(aid);
      final chapter = await source.chapter(
        aid,
        detail.volumes.single.chapters.single.cid,
      );
      expect(chapter.content, '夜明け\n朝（あさ）\n[插图不可用]\nEnglish 繁體 𠮷');
    },
  );
  test(
    'official novel search, complete series and text with embedded image',
    () async {
      final paths = <String>[];
      final definition = RuleSourceDefinition.fromLegadoJson(rule('/novel'));
      final source = PixivBookSource(
        definition,
        transport: transport((u) {
          paths.add(u.path);
          if (u.path.startsWith('/ajax/search/novels/')) {
            return {
              'novel': {
                'total': 1,
                'data': [
                  {'id': '11', 'title': 'first', 'url': ''},
                ],
              },
            };
          }
          if (u.path == '/ajax/novel/series/99/content_titles') {
            return [
              {'id': '11', 'title': 'first'},
              {'id': '12', 'title': 'second'},
            ];
          }
          if (u.path == '/ajax/novel/series/99') {
            return {
              'title': 'series',
              'userName': 'author',
              'total': 2,
              'isConcluded': true,
            };
          }
          return {
            'id': '11',
            'title': 'first',
            'seriesNavData': {'seriesId': 99},
            'content':
                '[chapter:One]\nHello[newpage]World[[rb:字 > じ]][uploadedimage:7]',
            'textEmbeddedImages': {
              '7': {
                'urls': {'original': 'https://i.pximg.net/a.png'},
              },
            },
          };
        }),
      );
      final hits = await source.search('小説', '', 1);
      expect(paths.first, '/ajax/search/novels/%E5%B0%8F%E8%AA%AC');
      final book = hits.records.single.aid;
      final detail = await source.detail(book);
      expect(detail.info.title, 'series');
      expect(detail.volumes.single.chapters, hasLength(2));
      final chapter = await source.chapter(
        book,
        detail.volumes.single.chapters.first.cid,
      );
      expect(chapter.content, contains('Hello\n\nWorld字（じ）'));
      expect(
        chapter.content,
        contains('<!--image-->https://i.pximg.net/a.png<!--image-->'),
      );
      final other = ruleBookId(
        'different-source',
        'https://www.pixiv.net/novel/show.php?id=11',
      );
      await expectLater(source.chapter(book, other), throwsFormatException);
      expect(paths, contains('/ajax/novel/series/99/content_titles'));
    },
  );
  test(
    'incomplete series is rejected instead of silently truncating its catalog',
    () async {
      final source = PixivBookSource(
        RuleSourceDefinition.fromLegadoJson(rule('/novel')),
        transport: transport(
          (u) =>
              u.path.endsWith('content_titles')
                  ? [
                    {'id': '11', 'title': 'first'},
                  ]
                  : {'id': '99', 'title': 'series', 'total': 2},
        ),
      );
      await expectLater(
        source.detail(
          ruleBookId(
            source.definition.id,
            'https://www.pixiv.net/novel/series/99',
          ),
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'manga uses the bundle artwork endpoint and returns all pages',
    () async {
      final paths = <Uri>[];
      final api = PixivComicApi(
        config: const ComicSourceConfig(
          site: ComicSite('pixiv_manga'),
          apiBase: 'https://www.pixiv.net',
          webBase: 'https://www.pixiv.net',
        ),
        transport: transport((u) {
          paths.add(u);
          if (u.path.startsWith('/ajax/search/artworks/')) {
            return {
              'illustManga': {
                'total': 1,
                'data': [
                  {'id': '88', 'title': 'manga'},
                ],
              },
            };
          }
          if (u.path.endsWith('/pages')) {
            return List.generate(
              9,
              (i) => {
                'urls': {'original': 'https://i.pximg.net/$i.jpg'},
              },
            );
          }
          return {'id': '88', 'title': 'manga', 'pageCount': 9};
        }),
      );
      expect((await api.search('漫画')).items, hasLength(1));
      expect(paths.first.path, startsWith('/ajax/search/artworks/'));
      expect(paths.first.queryParameters['type'], 'manga');
      expect((await api.loadChapter('88', '88')).pages, hasLength(9));
    },
  );
  test(
    'timeout is a scoped network failure, never a false login challenge',
    () async {
      final source = PixivBookSource(
        RuleSourceDefinition.fromLegadoJson(rule('/novel')),
        transport: transport((_) => throw TimeoutException('offline')),
      );
      try {
        await source.search('test', '', 1);
        fail('expected failure');
      } on RuleSourceAccessException catch (e) {
        expect(e.issue.kind, SourceAccessKind.network);
        expect(e.issue.sourceId, source.definition.id);
        expect(e.issue.message, isNot(contains('TimeoutException')));
      }
    },
  );
  test(
    'manga series pages retain chronological order and the selected chapter identity',
    () async {
      final api = PixivComicApi(
        config: const ComicSourceConfig(
          site: ComicSite('pixiv_manga'),
          apiBase: 'https://www.pixiv.net',
          webBase: 'https://www.pixiv.net',
        ),
        transport: transport((u) {
          if (u.path == '/ajax/series/7') {
            final ids =
                u.queryParameters['p'] == '2'
                    ? [1, 0]
                    : List.generate(12, (i) => 13 - i);
            return {
              'page': {
                'total': 14,
                'series': [
                  for (final i in ids) {'workId': '$i', 'order': i + 1},
                ],
              },
              'thumbnails': {
                'illust': [
                  for (final i in ids)
                    {'id': '$i', 'title': 'chapter $i', 'pageCount': 2},
                ],
              },
            };
          }
          if (u.path.endsWith('/pages')) {
            return [
              for (var i = 0; i < 2; i++)
                {
                  'urls': {'original': 'https://i.pximg.net/$i.jpg'},
                },
            ];
          }
          final id = u.path.split('/').last;
          return {
            'id': id,
            'title': 'chapter $id',
            'pageCount': 2,
            'seriesNavData': {'seriesId': '7', 'title': 'series', 'order': 1},
          };
        }),
      );
      final first = await api.loadChapters('13');
      final second = await api.loadChapters('13', page: 1);
      expect(first.items.map((c) => c.id), ['0', '1']);
      expect(first.hasMore, true);
      expect(second.hasMore, false);
      expect(
        [...first.items, ...second.items].map((c) => c.id).toSet(),
        hasLength(14),
      );
      final content = await api.loadChapter('13', '0');
      expect(content.chapter.id, '0');
      expect(content.pages.every((p) => p.chapterId == '0'), true);
    },
  );
  test(
    'Pixiv chapter verification requires actual content, not merely an empty JSON object',
    () async {
      final target = Uri.parse('https://www.pixiv.net/ajax/novel/11?lang=zh');
      final issue = SourceAccessIssue(
        kind: SourceAccessKind.loginRequired,
        sourceId: 'pixiv',
        resource: SourceAccessResource.chapter,
        target: target,
        verificationUri: target,
        expectedContent: SourceExpectedContent.json,
      );
      final now = DateTime.now();
      final grant = SourceSessionGrant(
        scope: issue.sessionScope,
        userAgent: 'browser',
        cookiesByOrigin: const {},
        allowedOrigins: {target.origin},
        issuedAt: now,
        expiresAt: now.add(const Duration(minutes: 1)),
      );
      for (final body in [
        {},
        {'id': '11', 'content': ''},
        {'id': '11', 'content': 'real text'},
      ]) {
        final probe = HttpSourceSessionProbe(
          clientFactory:
              () => MockClient(
                (_) async => http.Response(
                  jsonEncode({'error': false, 'body': body}),
                  200,
                  headers: {'content-type': 'application/json'},
                ),
              ),
        );
        expect(
          await probe.verify(issue, grant),
          body['content'] == 'real text',
        );
      }
    },
  );

  test(
    'PixivComicApi.loadChapter refreshes cached metadata and rejects invalid image URLs',
    () async {
      var detailFetches = 0;
      var returnNullUrl = false;
      final api = PixivComicApi(
        config: const ComicSourceConfig(
          site: ComicSite('pixiv_manga'),
          apiBase: 'https://www.pixiv.net',
          webBase: 'https://www.pixiv.net',
        ),
        transport: transport((u) {
          if (u.path.endsWith('/pages')) {
            return [
              {
                'urls': {
                  'original':
                      returnNullUrl ? null : 'https://i.pximg.net/0.jpg',
                },
              },
            ];
          }
          detailFetches++;
          return {
            'id': '88',
            'title': 'title-$detailFetches',
            'pageCount': 1,
          };
        }),
      );

      final first = await api.loadChapter('88', '88');
      expect(first.chapter.name, 'title-1');
      expect(detailFetches, 1);

      final cached = await api.loadChapter('88', '88');
      expect(cached.chapter.name, 'title-1');
      expect(detailFetches, 1);

      final refreshed = await api.loadChapter('88', '88', refresh: true);
      expect(refreshed.chapter.name, 'title-2');
      expect(detailFetches, 2);

      returnNullUrl = true;
      await expectLater(
        api.loadChapter('88', '88'),
        throwsA(isA<ComicException>()),
      );
    },
  );

  test(
    'novel degrades missing pixivimage in prose, fails image-only chapter, and guards search payload',
    () async {
      var contentText = '正文开始[pixivimage:555]正文结束';
      var searchResponse = <String, dynamic>{
        'novel': {'total': 5, 'data': []},
      };
      var nonMapSearch = false;
      final source = PixivBookSource(
        RuleSourceDefinition.fromLegadoJson(rule('/novel')),
        transport: transport((u) {
          if (u.path.endsWith('/pages')) {
            throw StateError('deleted illustration');
          }
          if (u.path.contains('/search/novels/')) {
            return nonMapSearch ? ['bad'] : searchResponse;
          }
          return {'id': '11', 'title': 't', 'content': contentText};
        }),
      );
      final id = ruleBookId(
        source.definition.id,
        'https://www.pixiv.net/novel/show.php?id=11',
      );

      final proseChapter = await source.chapter(id, id);
      expect(proseChapter.content, contains('[插图不可用]'));

      contentText = '[pixivimage:555]';
      await expectLater(
        source.chapter(id, id),
        throwsA(isA<RuleSourceAccessException>()),
      );

      final page2 = await source.search('小説', '', 2);
      expect(page2.currentPage, 2);
      expect(page2.maxPage, 2);

      nonMapSearch = true;
      await expectLater(source.search('小説', '', 1), throwsFormatException);
    },
  );

  test(
    'PixivComicApi and PixivBookSource reject malformed payloads, null seriesId, and credentialed image URLs',
    () async {
      var mode = 'bad-search';
      final comicApi = PixivComicApi(
        config: const ComicSourceConfig(
          site: ComicSite('pixiv_manga'),
          apiBase: 'https://www.pixiv.net',
          webBase: 'https://www.pixiv.net',
        ),
        transport: transport((u) {
          if (u.path.startsWith('/ajax/series/')) {
            fail('must not request /ajax/series/ when seriesId is null');
          }
          if (mode == 'bad-search') return ['not-a-map'];
          if (mode == 'null-series') {
            return {
              'id': '99',
              'title': 'Single',
              'pageCount': 1,
              'seriesNavData': {'seriesId': null, 'title': null},
            };
          }
          if (u.path.endsWith('/pages')) {
            return [
              {
                'urls': {'original': 'https://user:pass@i.pximg.net/0.jpg'},
              },
            ];
          }
          return {'id': '99', 'title': 'Single', 'pageCount': 1};
        }),
      );

      await expectLater(
        comicApi.search('漫画', page: -1),
        throwsA(isA<ComicException>()),
      );
      await expectLater(
        comicApi.search('漫画'),
        throwsA(isA<ComicException>()),
      );

      mode = 'null-series';
      final detail = await comicApi.loadDetail('99');
      expect(detail.groups['default']?.name, '图页');
      final chapters = await comicApi.loadChapters('99');
      expect(chapters.items.single.id, '99');

      mode = 'cred-image';
      await expectLater(
        comicApi.loadChapter('99', '99'),
        throwsA(isA<ComicException>()),
      );

      final novelSource = PixivBookSource(
        RuleSourceDefinition.fromLegadoJson(rule('/novel')),
        transport: transport((u) {
          if (u.path.contains('/search/novels/')) {
            return {'novel': 'not-a-map'};
          }
          return {
            'id': '12',
            'title': 'Novel',
            'userName': 'Author',
            'firstEpisode': 'not-a-map',
          };
        }),
      );
      final search = await novelSource.search('test', '', 1);
      expect(search.records, isEmpty);
      final bookId = ruleBookId(
        novelSource.definition.id,
        'https://www.pixiv.net/novel/show.php?id=12',
      );
      final novelDetail = await novelSource.detail(bookId);
      expect(novelDetail.info.imgUrl, isEmpty);
    },
  );
}
