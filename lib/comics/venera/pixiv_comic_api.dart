import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/pixiv_web_api.dart';

/// Pixiv's attachment is a Legado bundle. Its manga entry is mapped explicitly
/// to Pixiv's website API, rather than pretending Rhino/Java login JS is Venera.
class PixivComicApi extends ComicApi {
  PixivComicApi({required super.config, required super.transport});
  final _infos = <String, Map<String, dynamic>>{};
  late final PixivWebApi _web = PixivWebApi(
    transport: transport,
    sourceId: config.site.id,
    sourceRevision: () => config.sourceRevision,
  );
  SourceAccessIssue? get lastAccessIssue => _web.lastAccessIssue;
  set lastAccessIssue(SourceAccessIssue? value) => _web.lastAccessIssue = value;
  final _seriesFirstPages = <String, Map>{};
  @override
  Uri verificationPage({
    SourceAccessResource resource = SourceAccessResource.other,
    String? comicId,
    String? chapterId,
  }) => Uri.parse(
    comicId == null
        ? 'https://www.pixiv.net/'
        : 'https://www.pixiv.net/artworks/${Uri.encodeComponent(comicId)}',
  );
  @override
  bool get supportsChapterComments => false;
  @override
  bool get supportsRanking => false;
  @override
  bool get supportsTopics => false;
  Future<dynamic> _read(String path, [Map<String, String> query = const {}]) =>
      _web.read(path, query: query);

  ComicSummary _summary(Map m) => ComicSummary(
    site: config.site,
    pathWord: '${m['id'] ?? m['illustId'] ?? ''}',
    title: '${m['title'] ?? ''}',
    coverUrl:
        '${m['url'] ?? (m['urls'] is Map ? m['urls']['small'] : null) ?? ''}',
    authors: [ComicAuthor(name: '${m['userName'] ?? ''}')],
  );
  @override
  Future<ComicListPage> search(
    String query, {
    int page = 0,
    int pageSize = 20,
  }) async {
    final body = await _read('search/artworks/${Uri.encodeComponent(query)}', {
      'word': query,
      'p': '${page + 1}',
      'type': 'manga',
      'mode': 'all',
      's_mode': 's_tc',
    });
    final group = body['manga'] ?? body['illustManga'] ?? body['illust'] ?? {};
    final raw = group['data'] as List? ?? [];
    final items =
        raw
            .whereType<Map>()
            .where((m) => m['isAdContainer'] != true)
            .map(_summary)
            .where((s) => s.pathWord.isNotEmpty)
            .toList();
    return ComicListPage(
      items: items,
      total: (group['total'] as num?)?.toInt() ?? items.length,
      offset: page * 60,
      limit: 60,
    );
  }

  @override
  Future<ComicHomeFeed> loadHome() async {
    final page = await search('漫画');
    return ComicHomeFeed(recommendations: page.items);
  }

  @override
  Future<ComicFilterOptions> loadFilterOptions() async =>
      const ComicFilterOptions(
        themes: [
          ComicTheme(name: '漫画', pathWord: '漫画'),
          ComicTheme(name: 'オリジナル', pathWord: 'オリジナル'),
          ComicTheme(name: '日常', pathWord: '日常'),
        ],
        orders: [ComicSortOption(id: 'default', label: '默认')],
      );
  @override
  Future<ComicListPage> discover(ComicDiscoverQuery query) =>
      search(query.theme ?? '漫画', page: query.page);
  @override
  Future<List<ComicSummary>> rank(ComicRankQuery query) async =>
      throw const ComicException('Pixiv 排行请在原站查看');
  @override
  Future<List<ComicTopic>> loadTopics({
    int page = 0,
    int pageSize = 18,
  }) async => const [];
  @override
  Future<ComicDetail> loadDetail(String comicId, {bool refresh = false}) async {
    final info = Map<String, dynamic>.from(
      await _read('illust/${Uri.encodeComponent(comicId)}') as Map,
    );
    _infos[comicId] = info;
    final nav = info['seriesNavData'];
    var count = 1;
    if (nav is Map) {
      final seriesId = '${nav['seriesId'] ?? ''}'.trim();
      if (seriesId.isNotEmpty) {
        final first =
            await _read('series/${Uri.encodeComponent(seriesId)}', {'p': '1'})
                as Map;
        _seriesFirstPages[comicId] = first;
        count = int.tryParse('${first['page']?['total']}') ?? 1;
      } else {
        _seriesFirstPages.remove(comicId);
      }
    } else {
      _seriesFirstPages.remove(comicId);
    }
    return ComicDetail(
      comic: _summary({...info, 'id': comicId}),
      brief: '${info['description'] ?? ''}',
      groups: {
        'default': ComicGroup(
          pathWord: 'default',
          name: nav is Map ? '${nav['title']}' : '图页',
          count: count,
        ),
      },
    );
  }

  @override
  Future<ComicChapterPage> loadChapters(
    String comicId, {
    String group = 'default',
    int page = 0,
    int pageSize = 100,
  }) async {
    if (!_infos.containsKey(comicId)) await loadDetail(comicId);
    final info = _infos[comicId]!;
    final nav = info['seriesNavData'];
    if (nav is Map) {
      final seriesId = Uri.encodeComponent('${nav['seriesId']}');
      final first =
          _seriesFirstPages[comicId] ??
          await _read('series/$seriesId', {'p': '1'}) as Map;
      _seriesFirstPages[comicId] = first;
      final total = int.tryParse('${first['page']?['total']}') ?? 0;
      if (total < 1) throw const ComicException('Pixiv 系列目录为空');
      const limit = 12;
      final pages = (total / limit).ceil();
      final remotePage = pages - page;
      if (remotePage < 1) {
        return ComicChapterPage(
          items: const [],
          total: total,
          offset: total,
          limit: limit,
          groupId: group,
        );
      }
      final body =
          remotePage == 1
              ? first
              : await _read('series/$seriesId', {'p': '$remotePage'}) as Map;
      final ids =
          (body['page']?['series'] as List? ?? const [])
              .whereType<Map>()
              .toList();
      final thumbnails = {
        for (final m
            in (body['thumbnails']?['illust'] as List? ?? const [])
                .whereType<Map>())
          '${m['id']}': m,
      };
      if (ids.isEmpty) throw const ComicException('Pixiv 系列目录不完整');
      final tailCount = total - (pages - 1) * limit;
      final offset = page == 0 ? 0 : tailCount + (page - 1) * limit;
      return ComicChapterPage(
        total: total,
        offset: offset,
        limit: limit,
        groupId: group,
        items: [
          for (final m in ids.reversed)
            ComicChapter(
              site: config.site,
              comicId: comicId,
              id: '${m['workId']}',
              groupId: group,
              index: (int.tryParse('${m['order']}') ?? 1) - 1,
              name: '${thumbnails['${m['workId']}']?['title'] ?? m['workId']}',
              size:
                  int.tryParse(
                    '${thumbnails['${m['workId']}']?['pageCount']}',
                  ) ??
                  0,
            ),
        ],
      );
    }
    return ComicChapterPage(
      items:
          page > 0
              ? const []
              : [
                ComicChapter(
                  site: config.site,
                  comicId: comicId,
                  id: comicId,
                  groupId: group,
                  index: 0,
                  name: '${info['title'] ?? '图页'}',
                  size: (info['pageCount'] as num?)?.toInt() ?? 0,
                ),
              ],
      total: 1,
      offset: page * pageSize,
      limit: pageSize,
      groupId: group,
    );
  }

  @override
  Future<ComicChapterContent> loadChapter(
    String comicId,
    String chapterId, {
    bool refresh = false,
  }) async {
    final result =
        await _read('illust/${Uri.encodeComponent(chapterId)}/pages') as List;
    final info =
        !refresh && _infos.containsKey(chapterId)
            ? _infos[chapterId]!
            : Map<String, dynamic>.from(
              await _read('illust/${Uri.encodeComponent(chapterId)}') as Map,
            );
    _infos[chapterId] = info;
    final nav = info['seriesNavData'];
    final chapter = ComicChapter(
      site: config.site,
      comicId: comicId,
      id: chapterId,
      groupId: 'default',
      index: nav is Map ? (int.tryParse('${nav['order']}') ?? 1) - 1 : 0,
      name: '${info['title'] ?? '图页'}',
      size: (info['pageCount'] as num?)?.toInt() ?? result.length,
      prevId: nav is Map ? '${nav['prev']?['id'] ?? ''}' : '',
      nextId: nav is Map ? '${nav['next']?['id'] ?? ''}' : '',
    );
    if (result.isEmpty || result.length < chapter.size) {
      throw const ComicException('Pixiv 没有返回完整作品图页');
    }
    final pages = <ComicImage>[];
    for (var i = 0; i < result.length; i++) {
      final entry = result[i];
      final urls = entry is Map ? entry['urls'] : null;
      String? imageUrl;
      if (urls is Map) {
        for (final raw in [urls['original'], urls['regular']]) {
          if (raw is! String || raw.trim().isEmpty) continue;
          final parsed = Uri.tryParse(raw.trim());
          if (parsed != null &&
              parsed.scheme == 'https' &&
              parsed.host.isNotEmpty) {
            imageUrl = raw.trim();
            break;
          }
        }
      }
      if (imageUrl == null) {
        throw const ComicException('Pixiv 没有返回完整作品图页');
      }
      pages.add(
        ComicImage(
          site: config.site,
          comicId: comicId,
          chapterId: chapterId,
          index: i,
          url: imageUrl,
          headers: const {
            'Referer': 'https://www.pixiv.net/',
            'User-Agent': 'Mozilla/5.0',
          },
        ),
      );
    }
    return ComicChapterContent(chapter: chapter, pages: pages);
  }
}
