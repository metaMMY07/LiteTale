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

  Map _asMap(Object? value) {
    if (value is! Map) throw const FormatException('Pixiv 响应格式无效');
    return value;
  }

  String _url(String id) => 'https://www.pixiv.net/novel/show.php?id=$id';
  String _id(String url, {bool series = false}) {
    final uri = Uri.parse(url);
    if (uri.origin != 'https://www.pixiv.net' || uri.userInfo.isNotEmpty) {
      throw const FormatException('Pixiv 作品地址无效');
    }
    final path = uri.path.replaceFirst(
      RegExp(r'^/(?:en|ja|zh(?:-tw|-cn)?|ko)(?=/novel/)', caseSensitive: false),
      '',
    );
    final match = RegExp(
      series ? r'^/(?:ajax/)?novel/series/(\d+)/?$' : r'^/ajax/novel/(\d+)/?$',
    ).firstMatch(path);
    final value =
        match?[1] ??
        (!series && path == '/novel/show.php'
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
    final body = _asMap(
      await _read(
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
      ),
    );
    final rawNovel = body['novel'];
    final group = rawNovel is Map ? rawNovel : const {};
    final records =
        (group['data'] is List ? group['data'] as List : const [])
            .whereType<Map>()
            .where(
              (m) =>
                  RegExp(r'^\d+$').hasMatch('${m['id']}') &&
                  m['isAdContainer'] != true,
            )
            .map(_cover)
            .toList();
    final total = int.tryParse('${group['total']}') ?? records.length;
    final computedMax = total <= 0 ? page : (total + 29) ~/ 30;
    return PageStatsNovelCover(
      currentPage: page,
      maxPage: computedMax < page ? page : computedMax,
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
    final info = _asMap(
      await _read(
        isSeries ? 'novel/series/$work' : 'novel/$work',
        resource: SourceAccessResource.detail,
        page: uri,
      ),
    );
    final nav = info['seriesNavData'];
    final seriesId =
        isSeries
            ? work
            : nav is Map && RegExp(r'^[1-9]\d*$').hasMatch("${nav['seriesId']}")
            ? '${nav['seriesId']}'
            : null;
    final series =
        seriesId == null
            ? info
            : isSeries
            ? info
            : _asMap(
              await _read(
                'novel/series/$seriesId',
                resource: SourceAccessResource.detail,
                page: Uri.parse(
                  'https://www.pixiv.net/novel/series/$seriesId',
                ),
              ),
            );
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
      chapters =
          titles
              .whereType<Map>()
              .where((c) => RegExp(r'^\d+$').hasMatch("${c['id']}"))
              .toList();
      if (chapters.isEmpty || chapters.length != titles.length) {
        throw const FormatException('Pixiv 系列目录不完整，请重试');
      }
      final expected = int.tryParse('${series['total']}') ?? chapters.length;
      if (chapters.length < expected) {
        throw const FormatException('Pixiv 系列目录不完整，请重试');
      }
    } else {
      chapters = [
        {...info, 'id': work},
      ];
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
        imgUrl:
            '${info['coverUrl'] ?? (series['firstEpisode'] is Map ? (series['firstEpisode'] as Map)['url'] : null) ?? ''}',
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
    final info = _asMap(
      await _read(
        'novel/$work',
        resource: SourceAccessResource.chapter,
        page: Uri.parse(url),
      ),
    );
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
        .replaceFirst(RegExp(r'^\uFEFF'), '')
        .replaceAll(RegExp(r'\r\n?'), '\n')
        .replaceAll('<!--image-->', '&lt;!--image--&gt;')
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
          RegExp(r'\[\[?jumpuri:([^>]+)>\s*([^\]]+)\]\]?'),
          (m) => '${m[1]!.trim()}（${m[2]!.trim()}）',
        );
    final images = info['textEmbeddedImages'];
    final pattern = RegExp(r'\[(uploadedimage|pixivimage):(\d+)(?:-(\d+))?\]');
    final tokens = pattern.allMatches(output).toList();
    if (tokens.isEmpty) return output;
    final hasText = output.replaceAll(pattern, '').trim().isNotEmpty;
    final illustrations = <String, dynamic>{};
    final replacements = <String, String>{};
    RuleSourceAccessException? accessError;
    var resolved = 0;
    for (final token in tokens) {
      final key = token[0]!;
      if (replacements.containsKey(key)) continue;
      final id = token[2]!;
      dynamic data;
      if (token[1] == 'uploadedimage') {
        if (images is Map) data = images[id];
      } else if (!illustrations.containsKey(id) &&
          illustrations.length < 100 &&
          accessError == null) {
        try {
          illustrations[id] = await _read(
            'illust/$id/pages',
            resource: SourceAccessResource.image,
          );
        } on RuleSourceAccessException catch (e) {
          illustrations[id] = null;
          accessError = e;
        } on Object {
          illustrations[id] = null;
        }
      }
      if (token[1] == 'pixivimage') {
        final pages = illustrations[id];
        final index = (int.tryParse(token[3] ?? '1') ?? 0) - 1;
        if (pages is List && index >= 0 && index < pages.length) {
          data = pages[index];
        }
      }
      final urls = data is Map ? data['urls'] : null;
      Uri? image;
      if (urls is Map) {
        for (final size in ['original', 'large', 'regular', 'medium']) {
          final raw = urls[size];
          if (raw is! String) continue;
          final uri = Uri.tryParse(raw);
          if (uri != null &&
              uri.scheme == 'https' &&
              uri.userInfo.isEmpty &&
              (uri.host == 'pximg.net' || uri.host.endsWith('.pximg.net'))) {
            image = uri;
            break;
          }
        }
      }
      if (image != null) resolved++;
      replacements[key] =
          image == null ? '\n[插图不可用]\n' : '\n<!--image-->$image<!--image-->\n';
    }
    if (!hasText && resolved == 0) {
      throw accessError ?? const FormatException('Pixiv 小说插图信息不完整，请重试');
    }
    output = output.replaceAllMapped(pattern, (m) => replacements[m[0]]!);
    return output;
  }
}
