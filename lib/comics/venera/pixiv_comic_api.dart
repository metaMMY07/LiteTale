import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/pixiv_web_api.dart';

/// Pixiv's attachment is a Legado bundle. Its manga entry is mapped explicitly
/// to Pixiv's website API, rather than pretending Rhino/Java login JS is Venera.
class PixivComicApi extends ComicApi {
  PixivComicApi({required super.config, required super.transport});
  final _infos = <String, Map<String, dynamic>>{};
  static const _maxInfos = 64;
  static const _maxSeriesFirstPages = 32;

  void _putInfo(String key, Map<String, dynamic> value) {
    _infos.remove(key);
    _infos[key] = value;
    while (_infos.length > _maxInfos) {
      _infos.remove(_infos.keys.first);
    }
  }

  void _putSeriesFirst(String key, Map value) {
    _seriesFirstPages.remove(key);
    _seriesFirstPages[key] = value;
    while (_seriesFirstPages.length > _maxSeriesFirstPages) {
      _seriesFirstPages.remove(_seriesFirstPages.keys.first);
    }
  }

  Map<String, dynamic> _asMap(Object? value) {
    if (value is! Map) throw const ComicException('Pixiv 响应格式无效');
    return Map<String, dynamic>.from(value);
  }

  List<dynamic> _asList(Object? value) {
    if (value is! List) throw const ComicException('Pixiv 响应格式无效');
    return value;
  }

  int? _finiteInt(Object? value) {
    if (value is int) return value;
    if (value is num && value.isFinite) return value.toInt();
    return int.tryParse('$value');
  }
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
    if (page < 0) throw const ComicException('页码无效');
    final body = _asMap(
      await _read('search/artworks/${Uri.encodeComponent(query)}', {
        'word': query,
        'p': '${page + 1}',
        'type': 'manga',
        'mode': 'all',
        's_mode': 's_tc',
      }),
    );
    final rawGroup = body['manga'] ?? body['illustManga'] ?? body['illust'];
    final group = rawGroup is Map ? rawGroup : const <String, dynamic>{};
    final raw = group['data'] is List ? group['data'] as List : const [];
    final items =
        raw
            .whereType<Map>()
            .where((m) => m['isAdContainer'] != true)
            .map(_summary)
            .where((s) => s.pathWord.isNotEmpty)
            .toList();
    return ComicListPage(
      items: items,
      total: _finiteInt(group['total']) ?? items.length,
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
    final info = _asMap(await _read('illust/${Uri.encodeComponent(comicId)}'));
    _putInfo(comicId, info);
    final nav = info['seriesNavData'];
    var count = 1;
    if (nav is Map) {
      final seriesId = '${nav['seriesId'] ?? ''}'.trim();
      if (seriesId.isNotEmpty) {
        final first = _asMap(
          await _read('series/${Uri.encodeComponent(seriesId)}', {'p': '1'}),
        );
        _putSeriesFirst(comicId, first);
        final pageObj = first['page'];
        count = pageObj is Map ? (_finiteInt(pageObj['total']) ?? 1) : 1;
      } else {
        _seriesFirstPages.remove(comicId);
      }
    } else {
      _seriesFirstPages.remove(comicId);
    }
    final rawNavTitle = nav is Map ? '${nav['title'] ?? ''}'.trim() : '';
    return ComicDetail(
      comic: _summary({...info, 'id': comicId}),
      brief: '${info['description'] ?? ''}',
      groups: {
        'default': ComicGroup(
          pathWord: 'default',
          name: rawNavTitle.isNotEmpty ? rawNavTitle : '图页',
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
    if (page < 0) {
      return ComicChapterPage(
        items: const [],
        total: 0,
        offset: 0,
        limit: pageSize,
        groupId: group,
      );
    }
    if (!_infos.containsKey(comicId)) await loadDetail(comicId);
    final info = _infos[comicId]!;
    final nav = info['seriesNavData'];
    final rawSeriesId = nav is Map ? '${nav['seriesId'] ?? ''}'.trim() : '';
    if (rawSeriesId.isNotEmpty) {
      final seriesId = Uri.encodeComponent(rawSeriesId);
      final first =
          _seriesFirstPages[comicId] ??
          _asMap(await _read('series/$seriesId', {'p': '1'}));
      _putSeriesFirst(comicId, first);
      final firstPage = first['page'];
      final total =
          firstPage is Map ? (_finiteInt(firstPage['total']) ?? 0) : 0;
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
              : _asMap(await _read('series/$seriesId', {'p': '$remotePage'}));
      final bodyPage = body['page'];
      final ids =
          (bodyPage is Map && bodyPage['series'] is List
                  ? bodyPage['series'] as List
                  : const [])
              .whereType<Map>()
              .toList();
      final thumbRoot = body['thumbnails'];
      final thumbnails = {
        for (final m in (thumbRoot is Map && thumbRoot['illust'] is List
                ? thumbRoot['illust'] as List
                : const [])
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
              index: (_finiteInt(m['order']) ?? 1) - 1,
              name: '${thumbnails['${m['workId']}']?['title'] ?? m['workId']}',
              size:
                  _finiteInt(thumbnails['${m['workId']}']?['pageCount']) ?? 0,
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
                  size: _finiteInt(info['pageCount']) ?? 0,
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
    final result = _asList(
      await _read('illust/${Uri.encodeComponent(chapterId)}/pages'),
    );
    final info =
        !refresh && _infos.containsKey(chapterId)
            ? _infos[chapterId]!
            : _asMap(await _read('illust/${Uri.encodeComponent(chapterId)}'));
    _putInfo(chapterId, info);
    final nav = info['seriesNavData'];
    final prev = nav is Map && nav['prev'] is Map ? nav['prev'] as Map : null;
    final next = nav is Map && nav['next'] is Map ? nav['next'] as Map : null;
    final chapter = ComicChapter(
      site: config.site,
      comicId: comicId,
      id: chapterId,
      groupId: 'default',
      index: nav is Map ? (_finiteInt(nav['order']) ?? 1) - 1 : 0,
      name: '${info['title'] ?? '图页'}',
      size: _finiteInt(info['pageCount']) ?? result.length,
      prevId: prev == null ? '' : '${prev['id'] ?? ''}',
      nextId: next == null ? '' : '${next['id'] ?? ''}',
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
              parsed.host.isNotEmpty &&
              parsed.userInfo.isEmpty) {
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
