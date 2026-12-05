import 'package:html/parser.dart' as html;
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/src/rust/api/wenku8.dart' show PageStatsNovelCover;
import 'package:wild/src/rust/wenku8/models.dart';
import 'book_source.dart';
import 'pixiv_web_api.dart';
import 'rule_book_source.dart';
import 'rules/rule_source.dart';

/// Executes Pixiv's native protocol, never the bundle's Java/Rhino JavaScript.
/// Keeping RuleBookSource identity preserves existing novel settings/history.
class PixivBookSource extends RuleBookSource {
  PixivBookSource(
    super.definition, {
    ComicHttpTransport? transport,
    SourceSessionAuthority? sessions,
  }) {
    final http = transport ?? ComicHttpTransport();
    http.sessionAuthority = sessions ?? SourceSessionAuthority.instance;
    http.sessionScope =
        () => SourceSessionScope(
          sourceId: definition.id,
          sourceRevision: engine.sessionRevision,
          accountGeneration: 0,
        );
    api = PixivWebApi(
      transport: http,
      sourceId: definition.id,
      sourceRevision: () => engine.sessionRevision,
    );
  }
  late final PixivWebApi api;
  @override
  bool get hasSearch => true;

  Future<dynamic> _read(
    String path, {
    Map<String, String> query = const {},
    SourceAccessResource resource = SourceAccessResource.other,
    Uri? page,
  }) async {
    try {
      return await api.read(
        path,
        query: query,
        resource: resource,
        verificationPage: page ?? Uri.parse('https://www.pixiv.net/novel/'),
      );
    } on SourceAccessException catch (error) {
      throw RuleSourceAccessException(definition.id, error.issue);
    }
  }

  String _url(String id) => 'https://www.pixiv.net/novel/show.php?id=$id';
  String _id(String url, {bool series = false}) {
    final uri = Uri.parse(url);
    if (uri.origin != 'https://www.pixiv.net' || uri.userInfo.isNotEmpty) {
      throw const FormatException('Pixiv 作品地址无效');
    }
    final match = RegExp(
      series ? r'^/(?:ajax/)?novel/series/(\d+)/?$' : r'^/ajax/novel/(\d+)/?$',
    ).firstMatch(uri.path);
    final value =
        match?[1] ??
        (!series && uri.path == '/novel/show.php'
            ? uri.queryParameters['id']
            : null);
    if (value == null || !RegExp(r'^\d+$').hasMatch(value)) {
      throw const FormatException('Pixiv 作品编号无效');
    }
    return value;
  }

  NovelCover _cover(Map value) => NovelCover(
    aid: ruleBookId(definition.id, _url('${value['id']}')),
    title: '${value['title'] ?? ''}',
    img: '${value['url'] ?? ''}',
    detailUrl: _url('${value['id']}'),
  );

  @override
  Future<PageStatsNovelCover> search(
    String keyword,
    String type,
    int page,
  ) async {
    if (page < 1) throw const FormatException('页码无效');
    final body = await _read(
      'search/novels/${Uri.encodeComponent(keyword)}',
      query: {
        'word': keyword,
        'order': 'date_d',
        'mode': 'all',
        'p': '$page',
        's_mode': 's_tag',
        'gs': '0',
      },
      resource: SourceAccessResource.search,
    );
    final group = body['novel'] as Map? ?? const {};
    final records =
        (group['data'] as List? ?? const [])
            .whereType<Map>()
            .where(
              (m) =>
                  RegExp(r'^\d+$').hasMatch('${m['id']}') &&
                  m['isAdContainer'] != true,
            )
            .map(_cover)
            .toList();
    final total = int.tryParse('${group['total']}') ?? records.length;
    return PageStatsNovelCover(
      currentPage: page,
      maxPage: total == 0 ? page : (total / 30).ceil(),
      records: records,
    );
  }

  @override
  Future<List<HomeBlock>> discover() async => [
    HomeBlock(
      title: definition.name,
      list: (await search('小説', '', 1)).records,
    ),
  ];
  @override
  Future<PageStatsNovelCover> listPage(int page) => search('小説', '', page);

  @override
  Future<SourceBookDetail> detail(String bookId) async {
    final url = ruleBookUrl(bookId, definition.id);
    final uri = Uri.parse(url);
    final isSeries = uri.path.contains('/series/');
    final work = _id(url, series: isSeries);
    final Map info =
        await _read(
              isSeries ? 'novel/series/$work' : 'novel/$work',
              resource: SourceAccessResource.detail,
              page: uri,
            )
            as Map;
    final nav = info['seriesNavData'];
    final seriesId =
        isSeries
            ? work
            : nav is Map
            ? '${nav['seriesId']}'
            : null;
    final Map series =
        seriesId == null
            ? info
            : isSeries
            ? info
            : await _read(
                  'novel/series/$seriesId',
                  resource: SourceAccessResource.detail,
                  page: Uri.parse(
                    'https://www.pixiv.net/novel/series/$seriesId',
                  ),
                )
                as Map;
    final List<Map> chapters;
    if (seriesId != null) {
      final titles = await _read(
        'novel/series/$seriesId/content_titles',
        resource: SourceAccessResource.chapters,
        page: Uri.parse('https://www.pixiv.net/novel/series/$seriesId'),
      );
      if (titles is! List || titles.isEmpty) {
        throw const FormatException('Pixiv 系列目录为空');
      }
      chapters = titles.whereType<Map>().toList();
      final expected = int.tryParse('${series['total']}') ?? chapters.length;
      if (chapters.length < expected) {
        throw const FormatException('Pixiv 系列目录不完整，请重试');
      }
    } else {
      chapters = [info];
    }
    final tags = series['tags'];
    final names =
        tags is List
            ? tags.map((v) => '$v').toList()
            : tags is Map && tags['tags'] is List
            ? (tags['tags'] as List)
                .whereType<Map>()
                .map((v) => '${v['tag']}')
                .toList()
            : <String>[];
    return SourceBookDetail(
      NovelInfo(
        title: '${series['title'] ?? ''}',
        author: '${series['userName'] ?? info['userName'] ?? ''}',
        status:
            series['isConcluded'] == true || seriesId == null ? '已完结' : '连载中',
        finUpdate: '${series['updateDate'] ?? info['uploadDate'] ?? ''}',
        imgUrl: '${info['coverUrl'] ?? series['firstEpisode']?['url'] ?? ''}',
        introduce:
            html
                .parseFragment(
                  '${series['caption'] ?? info['description'] ?? ''}',
                )
                .text ??
            '',
        tags: names,
        heat: '',
        trending: '',
        isAnimated: false,
      ),
      [
        Volume(
          id: '$bookId:catalog',
          title: '目录',
          chapters: [
            for (final c in chapters)
              Chapter(
                aid: bookId,
                cid: ruleBookId(definition.id, _url('${c['id']}')),
                title: '${c['title'] ?? ''}',
                url: _url('${c['id']}'),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Future<SourceChapter> chapter(String bookId, String chapterId) async {
    ruleBookUrl(bookId, definition.id); // enforce source identity on both IDs
    final url = ruleBookUrl(chapterId, definition.id);
    final work = _id(url);
    final Map info =
        await _read(
              'novel/$work',
              resource: SourceAccessResource.chapter,
              page: Uri.parse(url),
            )
            as Map;
    final text = info['content'];
    if (text is! String || text.trim().isEmpty) {
      throw RuleSourceAccessException(
        definition.id,
        SourceAccessIssue(
          kind: SourceAccessKind.loginRequired,
          sourceId: definition.id,
          sourceRevision: engine.sessionRevision,
          resource: SourceAccessResource.chapter,
          target: Uri.parse('https://www.pixiv.net/ajax/novel/$work?lang=zh'),
          verificationUri: Uri.parse(url),
          expectedContent: SourceExpectedContent.json,
          requestHeaders: PixivWebApi.headers,
          message: '请在原站登录后读取这篇 Pixiv 小说。',
        ),
      );
    }
    return SourceChapter(await _render(text, info));
  }

  Future<String> _render(String text, Map info) async {
    var output = text
        .replaceAll('[newpage]', '\n\n')
        .replaceAllMapped(
          RegExp(r'\[chapter:([^\]]+)\]'),
          (m) => '\n\n${m[1]}\n\n',
        )
        .replaceAllMapped(
          RegExp(r'\[\[rb:(.*?)\s*>\s*(.*?)\]\]'),
          (m) => '${m[1]}（${m[2]}）',
        )
        .replaceAllMapped(
          RegExp(r'\[jumpuri:([^>]+)>\s*([^\]]+)\]'),
          (m) => '${m[1]!.trim()}（${m[2]!.trim()}）',
        );
    final images = info['textEmbeddedImages'];
    final tokens =
        RegExp(
          r'\[(uploadedimage|pixivimage):([\d-]+)\]',
        ).allMatches(output).map((m) => (m[0]!, m[1]!, m[2]!)).toList();
    if (tokens.length > 100) throw const FormatException('Pixiv 小说插图数量超限');
    for (final token in tokens) {
      String? image;
      if (token.$2 == 'uploadedimage' && images is Map) {
        final data = images[token.$3];
        if (data is Map && data['urls'] is Map) {
          image = data['urls']['original'] as String?;
        }
      } else if (token.$2 == 'pixivimage') {
        final parts = token.$3.split('-');
        final pages = await _read(
          'illust/${parts.first}/pages',
          resource: SourceAccessResource.image,
        );
        final index =
            (int.tryParse(parts.length > 1 ? parts[1] : '1') ?? 1) - 1;
        if (pages is List && index >= 0 && index < pages.length) {
          image = pages[index]['urls']['original'] as String?;
        }
      }
      final uri = Uri.tryParse(image ?? '');
      if (uri?.scheme != 'https' ||
          !(uri!.host == 'pximg.net' || uri.host.endsWith('.pximg.net'))) {
        throw const FormatException('Pixiv 小说插图信息不完整，请重试');
      }
      output = output.replaceAll(
        token.$1,
        '\n<!--image-->$image<!--image-->\n',
      );
    }
    return output;
  }
}
