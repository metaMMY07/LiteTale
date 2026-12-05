import 'dart:convert';

import 'package:wild/comics/domain/comic_comments.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_headers.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/network/copy_app_protocol.dart';
import 'package:wild/services/source_access.dart';

/// Public COPY H5 API. No account token is attached to discovery, search,
/// detail, chapter or image requests. Account writes live in
/// `ComicAccountService` and require an explicit user action.
class ComicApi {
  ComicApi({
    required this.config,
    required this.transport,
    SourceVerificationBroker? verification,
    this.accountGeneration,
  }) : verification = verification ?? SourceVerificationBroker();

  final ComicSourceConfig config;
  final ComicHttpTransport transport;
  final SourceVerificationBroker verification;
  final int Function()? accountGeneration;

  int get _accountGeneration => accountGeneration?.call() ?? 0;

  List<Uri> get _allowedOrigins => [
    config.apiUri,
    config.webUri,
    if (config.fullChapterApiBase != null)
      Uri.parse(config.fullChapterApiBase!),
  ];

  Future<ComicHomeFeed> loadHome() async {
    final data = await _get('/api/v3/h5/homeIndex2', {
      'platform': '${config.platform}',
    });
    final results = _results(data);
    return ComicHomeFeed(
      banners: _mapList(
        results['banners'],
        (json) => ComicBanner.fromJson(json, site: config.site),
      ),
      recommendations: _comicSection(results['recComics']),
      rankDay: _comicSection(results['rankDayComics']),
      rankWeek: _comicSection(results['rankWeekComics']),
      rankMonth: _comicSection(results['rankMonthComics']),
      hot: _comicSection(results['hotComics']),
      newest: _comicSection(results['newComics']),
      finished: _comicSection(results['finishComics']),
      topics: _mapList(
        results['topics'] is Map
            ? (results['topics'] as Map)['list']
            : results['topics'],
        ComicTopic.fromJson,
      ),
    );
  }

  Future<ComicChapterCommentsPage> loadChapterComments(
    String comicId,
    String chapterId, {
    int offset = 0,
    int pageSize = 10,
  }) async {
    final data = await _get(
      '/api/v3/roasts',
      {
        'chapter_id': chapterId,
        'limit': '${pageSize.clamp(1, 30)}',
        'offset': '${offset < 0 ? 0 : offset}',
        '_update': 'true',
      },
      resource: SourceAccessResource.other,
      comicId: comicId,
      chapterId: chapterId,
      headersOverride: {
        ...comicPublicHeaders(config),
        'sec-fetch-site': 'same-site',
      },
    );
    final result = _results(data);
    final raw = result['list'];
    if (raw is! List) {
      throw const ComicException(
        '原站评论数据格式异常，请重试。',
        kind: ComicFailureKind.parse,
      );
    }
    final items = <ComicChapterComment>[];
    for (final value in raw) {
      if (value is Map) {
        items.add(
          ComicChapterComment.fromJson(Map<String, dynamic>.from(value)),
        );
      }
    }
    return ComicChapterCommentsPage(
      chapterId: chapterId,
      items: List.unmodifiable(items),
      total: _int(result['total']) ?? items.length,
      offset: _int(result['offset']) ?? (offset < 0 ? 0 : offset),
    );
  }

  Future<ComicFilterOptions> loadFilterOptions() async {
    final data = await _get('/api/v3/h5/filter/comic/tags', {
      'type': '1',
      'platform': '${config.platform}',
    });
    return ComicFilterOptions.fromJson(_results(data));
  }

  Future<ComicListPage> discover(ComicDiscoverQuery query) async {
    final data = await _get('/api/v3/comics', {
      'free_type': '1',
      'limit': '${query.pageSize}',
      'offset': '${query.offset}',
      'ordering': query.ordering,
      if (query.theme != null && query.theme!.isNotEmpty) 'theme': query.theme!,
      if (query.top != null && query.top!.isNotEmpty) 'top': query.top!,
      'platform': '${config.platform}',
    });
    return _listPage(data, query.offset, query.pageSize);
  }

  Future<ComicListPage> search(
    String query, {
    int page = 0,
    int pageSize = 20,
  }) async {
    final data = await _get('/api/v3/search/comic', {
      'q': query,
      'free_type': '1',
      'limit': '$pageSize',
      'offset': '${page * pageSize}',
      'platform': '${config.platform}',
    });
    return _listPage(data, page * pageSize, pageSize);
  }

  Future<List<ComicSummary>> rank(ComicRankQuery query) async {
    final data = await _get('/api/v3/ranks', {
      'type': '1',
      'date_type': query.dateType,
      'audience_type': query.audienceType,
      'limit': '${query.pageSize}',
      'offset': '${query.offset}',
      'platform': '${config.platform}',
    });
    return _comicSection(_results(data));
  }

  Future<List<ComicTopic>> loadTopics({int page = 0, int pageSize = 18}) async {
    final data = await _get('/api/v3/topics', {
      'type': '1',
      'limit': '$pageSize',
      'offset': '${page * pageSize}',
      'platform': '${config.platform}',
    });
    final results = _results(data);
    return _mapList(results['list'], ComicTopic.fromJson);
  }

  Future<ComicListPage> loadTopicComics(
    String topicId, {
    int page = 0,
    int pageSize = 20,
  }) async {
    final data =
        await _get('/api/v3/topic/${Uri.encodeComponent(topicId)}/contents', {
          'type': '1',
          'limit': '$pageSize',
          'offset': '${page * pageSize}',
          'platform': '${config.platform}',
        });
    return _listPage(data, page * pageSize, pageSize);
  }

  Future<ComicDetail> loadDetail(String comicId, {bool refresh = false}) async {
    final data = await _get(
      '/api/v3/comic2/${Uri.encodeComponent(comicId)}',
      {'platform': '${config.platform}', if (refresh) '_update': 'true'},
      resource: SourceAccessResource.detail,
      comicId: comicId,
    );
    return ComicDetail.fromJson(_results(data), site: config.site);
  }

  Future<ComicChapterPage> loadChapters(
    String comicId, {
    String group = 'default',
    int page = 0,
    int pageSize = 100,
  }) async {
    final data = await _get(
      '/api/v3/comic/${Uri.encodeComponent(comicId)}'
      '/group/${Uri.encodeComponent(group)}/chapters',
      {
        'limit': '$pageSize',
        'offset': '${page * pageSize}',
        'platform': '${config.platform}',
      },
      resource: SourceAccessResource.chapters,
      comicId: comicId,
    );
    final results = _results(data);
    final items = _mapList(
      results['list'],
      (json) => ComicChapter.fromJson(
        json,
        site: config.site,
        comicId: comicId,
        groupId: group,
      ),
    );
    final offset = _int(results['offset']) ?? page * pageSize;
    final limit = _int(results['limit']) ?? pageSize;
    return ComicChapterPage(
      items: items,
      total: _int(results['total']) ?? items.length,
      offset: offset,
      limit: limit,
      groupId: group,
    );
  }

  Future<ComicChapterContent> loadChapter(
    String comicId,
    String chapterId, {
    bool refresh = false,
  }) async {
    final data = await _get(
      '/api/v3/comic/${Uri.encodeComponent(comicId)}'
      '/chapter2/${Uri.encodeComponent(chapterId)}',
      {'platform': '${config.platform}', if (refresh) '_update': 'true'},
      resource: SourceAccessResource.chapter,
      comicId: comicId,
      chapterId: chapterId,
    );
    ComicChapterContent parse(Map<String, dynamic> response) =>
        ComicChapterContent.fromJson(
          _results(response),
          site: config.site,
          comicId: comicId,
          chapterId: chapterId,
          pageHeaders: comicImageHeaders(config),
        );
    final preview = parse(data);
    if (preview.isComplete) return preview;

    // H5 chapter2 can return five preview images for a 29-page chapter.
    // Read COPY's normal full chapter route, using its app protocol envelope.
    // A preview is never cached or presented as a complete chapter.
    final full = parse(
      await _get(
        '/api/v3/comic/${Uri.encodeComponent(comicId)}'
        '/chapter/${Uri.encodeComponent(chapterId)}',
        {'platform': '3', '_update': 'true'},
        resource: SourceAccessResource.chapter,
        comicId: comicId,
        chapterId: chapterId,
        baseOverride: config.fullChapterApiBase,
        headersOverride: CopyAppProtocol.instance.headers(),
      ),
    );
    if (!full.isComplete) {
      throw const ComicException('原站仅返回了章节预览，未取得完整图页，请完成原站登录或稍后重试。');
    }
    return full;
  }

  Uri verificationPage({
    SourceAccessResource resource = SourceAccessResource.other,
    String? comicId,
    String? chapterId,
  }) {
    final base = config.webBase;
    if (comicId != null && comicId.isNotEmpty) {
      return Uri.parse(
        '$base/h5/details/comic/${Uri.encodeComponent(comicId)}',
      );
    }
    if (resource == SourceAccessResource.search) {
      return Uri.parse('$base/h5/search');
    }
    return Uri.parse('$base/h5');
  }

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> query, {
    SourceAccessResource resource = SourceAccessResource.discovery,
    String? comicId,
    String? chapterId,
    String? baseOverride,
    Map<String, String>? headersOverride,
  }) async {
    final uri = Uri.parse(
      '${baseOverride ?? config.apiBase}$path',
    ).replace(queryParameters: query);
    final response = await transport.get(
      uri,
      headers: headersOverride ?? comicPublicHeaders(config),
      requestMaxBytes: 6 * 1024 * 1024,
    );
    final verification = verificationPage(
      resource: resource,
      comicId: comicId,
      chapterId: chapterId,
    );
    final access = SourceAccessClassifier.classify(
      statusCode: response.statusCode,
      headers: response.headers,
      resource: resource,
      target: response.finalUri,
      verificationUri: verification,
      body: response.bytes,
      sourceId: config.site.id,
      expectJson: true,
    );
    if (access != null) {
      throw SourceAccessException(
        access.copyWith(
          accountGeneration: _accountGeneration,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
        ),
      );
    }
    final decoded = _decode(response);
    if (decoded == null) {
      throw ComicException(
        '拷贝漫画返回了无效数据。',
        kind: ComicFailureKind.parse,
        cause: response.text.startsWith('<') ? 'HTML' : null,
      );
    }
    final code = decoded['code'];
    if (code == 200 || code?.toString() == '200') {
      final results = decoded['results'];
      if (results is Map) return decoded;
      throw ComicException(
        '拷贝漫画返回的内容为空。',
        kind:
            resource == SourceAccessResource.detail
                ? ComicFailureKind.notFound
                : ComicFailureKind.parse,
      );
    }
    if (code == 401 || code?.toString() == '401') {
      throw SourceAccessException(
        SourceAccessIssue(
          kind: SourceAccessKind.loginRequired,
          sourceId: config.site.id,
          resource: resource,
          target: response.finalUri,
          verificationUri: Uri.parse(
            '${config.webBase}/web/login/loginByAccount',
          ),
          statusCode: response.statusCode,
          accountGeneration: _accountGeneration,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
          message: '需要登录拷贝漫画账号。',
        ),
      );
    }
    if (code == 403 || code?.toString() == '403') {
      throw SourceAccessException(
        SourceAccessIssue(
          kind: SourceAccessKind.verificationRequired,
          sourceId: config.site.id,
          resource: resource,
          target: response.finalUri,
          verificationUri: verification,
          statusCode: response.statusCode,
          accountGeneration: _accountGeneration,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
          message: '原站要求完成浏览器验证。',
        ),
      );
    }
    if (code == 429 || code?.toString() == '429') {
      throw SourceAccessException(
        SourceAccessIssue(
          kind: SourceAccessKind.rateLimited,
          sourceId: config.site.id,
          resource: resource,
          target: response.finalUri,
          verificationUri: verification,
          statusCode: response.statusCode,
          accountGeneration: _accountGeneration,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
          message: '原站请求过于频繁，请稍后重试。',
        ),
      );
    }
    throw ComicException(
      decoded['message']?.toString().trim().isNotEmpty == true
          ? decoded['message'].toString()
          : '拷贝漫画请求失败（code: $code）。',
    );
  }

  Map<String, dynamic>? _decode(ComicHttpResponse response) {
    try {
      final value = jsonDecode(response.text);
      return value is Map ? Map<String, dynamic>.from(value) : null;
    } on FormatException {
      return null;
    }
  }

  static Map<String, dynamic> _results(Map<String, dynamic> data) {
    final value = data['results'];
    if (value is Map) return Map<String, dynamic>.from(value);
    throw ComicException('拷贝漫画响应缺少 results。', kind: ComicFailureKind.parse);
  }

  ComicListPage _listPage(
    Map<String, dynamic> data,
    int fallbackOffset,
    int fallbackLimit,
  ) {
    final results = _results(data);
    final items = _comicSection(results);
    final offset = _int(results['offset']) ?? fallbackOffset;
    final limit = _int(results['limit']) ?? fallbackLimit;
    return ComicListPage(
      items: items,
      total: _int(results['total']) ?? items.length,
      offset: offset,
      limit: limit,
    );
  }

  List<ComicSummary> _comicSection(Object? value) {
    final Object? raw;
    if (value is Map) {
      final results = Map<String, dynamic>.from(value);
      raw = results['list'] ?? results['comics'] ?? results['items'];
    } else if (value is List) {
      raw = value;
    } else {
      return const [];
    }
    if (raw is! List) return const [];
    final items = <ComicSummary>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final nested = entry['comic'];
      final map =
          nested is Map
              ? Map<String, dynamic>.from(nested)
              : Map<String, dynamic>.from(entry);
      final summary = ComicSummary.fromJson(map, site: config.site);
      if (summary.pathWord.isNotEmpty && summary.title.isNotEmpty) {
        items.add(summary);
      }
    }
    return items;
  }

  List<T> _mapList<T>(Object? value, T Function(Map<String, dynamic>) convert) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((entry) => convert(Map<String, dynamic>.from(entry)))
        .toList(growable: false);
  }
}

int? _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}
