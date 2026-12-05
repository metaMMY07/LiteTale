import 'dart:convert';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/services/source_access.dart';

/// Pixiv's attachment is a Legado bundle. Its manga entry is mapped explicitly
/// to Pixiv's website API, rather than pretending Rhino/Java login JS is Venera.
class PixivComicApi extends ComicApi {
  PixivComicApi({required super.config, required super.transport});
  final _infos = <String, Map<String, dynamic>>{};
  SourceAccessIssue? lastAccessIssue;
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
  Future<dynamic> _read(
    String path, [
    Map<String, String> query = const {},
  ]) async {
    final uri = Uri.https('www.pixiv.net', '/ajax/$path', {
      'lang': 'zh',
      ...query,
    });
    const headers = {
      'User-Agent': 'Mozilla/5.0',
      'Referer': 'https://www.pixiv.net/',
      'Accept': 'application/json',
    };
    final response = await transport.get(uri, headers: headers);
    final issue = SourceAccessClassifier.classify(
      statusCode: response.statusCode,
      headers: response.headers,
      resource: SourceAccessResource.other,
      target: uri,
      verificationUri: Uri.parse('https://www.pixiv.net/'),
      body: response.bytes,
      sourceId: config.site.id,
      sourceRevision: config.sourceRevision,
      expectJson: true,
    );
    if (issue != null) {
      final decorated = issue.copyWith(
        expectedContent: SourceExpectedContent.json,
        requestHeaders: headers,
      );
      lastAccessIssue = decorated;
      throw SourceAccessException(decorated);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ComicException('Pixiv 请求失败（HTTP ${response.statusCode}）');
    }
    final json = jsonDecode(response.text);
    if (json is! Map || json['error'] != false) {
      final decorated = SourceAccessIssue(
        kind: SourceAccessKind.loginRequired,
        sourceId: config.site.id,
        sourceRevision: config.sourceRevision,
        resource: SourceAccessResource.other,
        target: uri,
        verificationUri: Uri.parse('https://www.pixiv.net/'),
        expectedContent: SourceExpectedContent.json,
        message:
            json is Map
                ? '${json['message'] ?? '请先在原站登录 Pixiv'}'
                : 'Pixiv 返回了无效数据',
        requestHeaders: headers,
      );
      lastAccessIssue = decorated;
      throw SourceAccessException(decorated);
    }
    return json['body'];
  }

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
    final body =
        await _read('search/illustrations/${Uri.encodeComponent(query)}', {
          'word': query,
          'p': '${page + 1}',
          'type': 'manga',
          'mode': 'safe',
          's_mode': 's_tag_full',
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
    return ComicDetail(
      comic: _summary({...info, 'id': comicId}),
      brief: '${info['description'] ?? ''}',
      groups: const {
        'default': ComicGroup(pathWord: 'default', name: '图页', count: 1),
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
    return ComicChapterPage(
      items:
          page > 0
              ? const []
              : [
                ComicChapter(
                  site: config.site,
                  comicId: comicId,
                  id: comicId,
                  groupId: 'default',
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
        await _read('illust/${Uri.encodeComponent(comicId)}/pages') as List;
    final chapter = (await loadChapters(comicId)).items.first;
    if (result.isEmpty) throw const ComicException('Pixiv 没有返回作品图页');
    return ComicChapterContent(
      chapter: chapter,
      pages: [
        for (var i = 0; i < result.length; i++)
          ComicImage(
            site: config.site,
            comicId: comicId,
            chapterId: comicId,
            index: i,
            url: '${result[i]['urls']['original']}',
            headers: const {
              'Referer': 'https://www.pixiv.net/',
              'User-Agent': 'Mozilla/5.0',
            },
          ),
      ],
    );
  }
}
