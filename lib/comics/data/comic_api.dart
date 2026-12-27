import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:wild/comics/domain/comic_comments.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_headers.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/network/copy_app_protocol.dart';
import 'package:wild/comics/network/kira_reader_protocol.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/source_access.dart';

/// COPY discovery API plus Kira's complete reader route. No account token is attached to discovery, search,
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
  bool get supportsChapterComments => true;
  bool get supportsRanking => true;
  bool get supportsTopics => true;
  List<ComicSourceOptionGroup> get searchOptionGroups => const [];
  Future<List<ComicSourceOptionGroup>> loadSourceCategoryOptions(
    String? theme,
  ) async => const [];
  Future<ComicListPage> searchWithOptions(
    String query, {
    int page = 0,
    int pageSize = 20,
    Map<String, String> options = const {},
  }) => search(query, page: page, pageSize: pageSize);

  int get _accountGeneration => accountGeneration?.call() ?? 0;

  List<Uri> get _allowedOrigins => [
    config.apiUri,
    config.accountApiUri,
    config.webUri,
    if (config.discoveryApiBase != null)
      if (Uri.tryParse(config.discoveryApiBase!) case final uri?) uri,
    if (config.fullChapterApiBase != null)
      if (Uri.tryParse(config.fullChapterApiBase!) case final uri?) uri,
    for (final base in config.readerApiBases)
      if (Uri.tryParse(base) case final uri?) uri,
    if (_iosCopy)
      for (final base in kiraReaderRouteTwo)
        if (Uri.tryParse(base) case final uri?) uri,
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
    final safeOffset = offset < 0 ? 0 : offset;
    final parsedTotal = _int(result['total']);
    final parsedOffset = _int(result['offset']);
    return ComicChapterCommentsPage(
      chapterId: chapterId,
      items: List.unmodifiable(items),
      total: parsedTotal != null && parsedTotal >= 0 ? parsedTotal : items.length,
      offset: parsedOffset != null && parsedOffset >= 0 ? parsedOffset : safeOffset,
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

  // Kira v1.7.8 uses the COPY recommendation and update endpoints for
  // these expanded sections. The homepage's hot feed is a finite snapshot.
  Future<ComicListPage> loadCopyFeedSection(
    CopyFeedSection section, {
    required int page,
    int pageSize = 21,
  }) async {
    final safePage = page < 0 ? 0 : page;
    final safePageSize = pageSize < 1 ? 21 : pageSize;
    final offset = safePage * safePageSize;
    final query = {
      'limit': '$safePageSize',
      'offset': '$offset',
      'platform': '${config.platform}',
    };
    switch (section) {
      case CopyFeedSection.recommendations:
        final data = await _get('/api/v3/recs', {...query, 'pos': '3200102'});
        return _listPage(data, offset, safePageSize);
      case CopyFeedSection.newest:
        final data = await _get('/api/v3/update/newest', {
          ...query,
          'date': '',
        });
        return _listPage(data, offset, safePageSize);
      case CopyFeedSection.finished:
        return discover(
          ComicDiscoverQuery(
            page: safePage,
            pageSize: safePageSize,
            top: 'finish',
            ordering: '-datetime_updated',
          ),
        );
      case CopyFeedSection.hot:
        final items = safePage == 0 ? (await loadHome()).hot : <ComicSummary>[];
        return ComicListPage(
          items: items,
          total: items.length,
          offset: offset,
          limit: items.length,
        );
    }
  }

  Future<ComicListPage> search(
    String query, {
    int page = 0,
    int pageSize = 20,
  }) async {
    final safePage = page < 0 ? 0 : page;
    final safePageSize = pageSize < 1 ? 20 : pageSize;
    final data = await _get('/api/v3/search/comic', {
      'q': query,
      'free_type': '1',
      'limit': '$safePageSize',
      'offset': '${safePage * safePageSize}',
      'platform': '${config.platform}',
    });
    return _listPage(data, safePage * safePageSize, safePageSize);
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
    final safePage = page < 0 ? 0 : page;
    final safePageSize = pageSize < 1 ? 18 : pageSize;
    final data = await _get('/api/v3/topics', {
      'type': '1',
      'limit': '$safePageSize',
      'offset': '${safePage * safePageSize}',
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
    final safePage = page < 0 ? 0 : page;
    final safePageSize = pageSize < 1 ? 20 : pageSize;
    final data =
        await _get('/api/v3/topic/${Uri.encodeComponent(topicId)}/contents', {
          'type': '1',
          'limit': '$safePageSize',
          'offset': '${safePage * safePageSize}',
          'platform': '${config.platform}',
        });
    return _listPage(data, safePage * safePageSize, safePageSize);
  }

  Future<ComicDetail> loadDetail(String comicId, {bool refresh = false}) async {
    final data = await _readerGet(
      '/api/v3/comic2/${Uri.encodeComponent(comicId)}',
      {'platform': '3', if (refresh) '_update': 'true'},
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
    final safePage = page < 0 ? 0 : page;
    final safePageSize = pageSize < 1 ? 100 : pageSize;
    final data = await _readerGet(
      '/api/v3/comic/${Uri.encodeComponent(comicId)}'
      '/group/${Uri.encodeComponent(group)}/chapters',
      {'limit': '$safePageSize', 'offset': '${safePage * safePageSize}', 'platform': '3'},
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
    final offset = _int(results['offset']) ?? safePage * safePageSize;
    final limit = _int(results['limit']) ?? safePageSize;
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
    // Match Kira's complete reader directly. A web preview, web detail failure
    // or five-page response must never gate access to the actual reader route.
    final full = ComicChapterContent.fromJson(
      _results(
        await _readerGet(
          '/api/v3/comic/${Uri.encodeComponent(comicId)}'
          '/chapter/${Uri.encodeComponent(chapterId)}',
          {'platform': '3', if (refresh) '_update': 'true'},
          resource: SourceAccessResource.chapter,
          comicId: comicId,
          chapterId: chapterId,
        ),
      ),
      site: config.site,
      comicId: comicId,
      chapterId: chapterId,
      pageHeaders: comicImageHeaders(config),
    );
    if (!full.isComplete) {
      throw const ComicException('原站只返回了章节预览，请稍后重试。');
    }
    return full;
  }

  // Keep the app protocol scoped to the two built-in COPY origins.
  bool get _iosCopy =>
      defaultTargetPlatform == TargetPlatform.iOS &&
      identical(config, ComicSourceConfig.copy);

  String? _readerBase;
  Future<Map<String, dynamic>> _readerGet(
    String path,
    Map<String, String> query, {
    required SourceAccessResource resource,
    required String comicId,
    String? chapterId,
  }) async {
    final bases = <String>{
      if (_readerBase != null) _readerBase!,
      if (_iosCopy) ...kiraReaderRouteTwo,
      if (_iosCopy) config.fullChapterApiBase!,
      if (_iosCopy) config.apiBase,
      ...config.readerApiBases,
      if (config.fullChapterApiBase != null) config.fullChapterApiBase!,
      if (config.readerApiBases.isEmpty && config.fullChapterApiBase == null)
        config.apiBase,
    };
    ComicException? emptyDetail;
    var emptyNodes = 0;
    var networkErrors = 0;
    Object? lastError;
    StackTrace? lastStack;
    SourceAccessException? accessFailure;
    StackTrace? accessStack;
    for (final base in bases) {
      try {
        ReadRequest.current?.check();
        final routeTwo = _iosCopy && kiraReaderRouteTwo.contains(base);
        // Kira sends platform in the header only for catalog pagination.
        final params =
            routeTwo && resource == SourceAccessResource.chapters
                ? (Map.of(query)..remove('platform'))
                : query;
        final data = await _get(
          path,
          params,
          resource: resource,
          comicId: comicId,
          chapterId: chapterId,
          baseOverride: base,
          headersOverride:
              base == config.fullChapterApiBase ||
                      (_iosCopy && base == config.apiBase)
                  ? {
                    ...CopyAppProtocol.instance.headers(),
                    // COPY requires the anonymous scheme even without account
                    // data. Avoid trailing whitespace in the iOS request.
                    if (_iosCopy) 'Authorization': 'Token',
                  }
                  : routeTwo
                  ? kiraRouteTwoHeaders
                  : kiraReaderHeaders,
        );
        final result = _results(data);
        if (resource == SourceAccessResource.detail &&
            (result['comic'] is! Map ||
                '${result['comic']['name'] ?? ''}'.isEmpty)) {
          throw const ComicException(
            '阅读节点未返回漫画详情',
            kind: ComicFailureKind.emptyResponse,
          );
        }
        if (_iosCopy &&
            resource == SourceAccessResource.chapters &&
            (result['list'] is! List ||
                ((result['list'] as List).isEmpty &&
                    (_int(result['total']) ?? 0) >
                        (_int(query['offset']) ?? 0)))) {
          throw const ComicException(
            '阅读节点未返回目录',
            kind: ComicFailureKind.emptyResponse,
          );
        }
        if (resource == SourceAccessResource.chapter &&
            !ComicChapterContent.fromJson(
              result,
              site: config.site,
              comicId: comicId,
              chapterId: chapterId ?? '',
            ).isComplete) {
          throw const ComicException(
            '阅读节点未返回完整图页',
            kind: ComicFailureKind.emptyResponse,
          );
        }
        _readerBase = base;
        return data;
      } on ReadCancelled {
        rethrow;
      } catch (e, s) {
        if (e is ComicException && e.kind == ComicFailureKind.notFound) rethrow;
        if (e is SourceAccessException &&
            e.issue.kind == SourceAccessKind.rateLimited) {
          rethrow;
        }
        if (e is! ComicException &&
            e is! ComicHttpException &&
            e is! TimeoutException &&
            e is! SourceAccessException) {
          rethrow;
        }
        if (_iosCopy &&
            resource == SourceAccessResource.detail &&
            e is ComicException &&
            e.kind == ComicFailureKind.emptyResponse) {
          emptyDetail = e;
          emptyNodes++;
        }
        if (e is ComicHttpException || e is TimeoutException) networkErrors++;
        lastError = e;
        lastStack = s;
        if (e is SourceAccessException && accessFailure == null) {
          accessFailure = e;
          accessStack = s;
        }
      }
    }
    if (accessFailure == null &&
        emptyDetail != null &&
        (lastError is ComicHttpException ||
            lastError is TimeoutException ||
            lastError == emptyDetail)) {
      // Only report aggregate outcomes. Do not expose URLs, IDs or headers.
      throw ComicException(
        '拷贝漫画详情暂不可用。$emptyNodes 个节点返回空数据，$networkErrors 个连接失败。',
        kind: ComicFailureKind.emptyResponse,
        cause: emptyDetail,
      );
    }
    Error.throwWithStackTrace(
      accessFailure ?? lastError ?? const ComicException('没有可用的漫画阅读节点'),
      accessStack ?? lastStack ?? StackTrace.current,
    );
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
      '${baseOverride ?? config.discoveryApiBase ?? config.apiBase}$path',
    ).replace(queryParameters: query);
    // Kira route 2 uses the Dart transport, including its original headers.
    // The iOS native fallback accepts only the previous fixed host list.
    final routeTwo = _iosCopy && kiraReaderRouteTwo.contains(baseOverride);
    final response = await transport.get(
      uri,
      headers: headersOverride ?? comicPublicHeaders(config),
      copyReader:
          _iosCopy &&
          baseOverride != null &&
          !routeTwo &&
          baseOverride != config.fullChapterApiBase,
      requestTimeout:
          routeTwo
              ? const Duration(seconds: 4)
              : _iosCopy && baseOverride != null
              ? const Duration(seconds: 6)
              : null,
      requestMaxBytes: 6 * 1024 * 1024,
    );
    final verification =
        routeTwo || config.readerApiBases.contains(baseOverride)
            ? uri
            : verificationPage(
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
      if (config.site == ComicSite.copy &&
          response.statusCode == 200 &&
          (access.kind == SourceAccessKind.loginRequired ||
              access.kind == SourceAccessKind.unexpectedContent)) {
        // COPY can redirect a failed public API request to its homepage. A
        // login link on that page is not an authentication challenge.
        throw const ComicException(
          '拷贝节点返回了网页，未取得漫画数据。请稍后重试。',
          kind: ComicFailureKind.parse,
        );
      }
      throw SourceAccessException(
        access.copyWith(
          accountGeneration: _accountGeneration,
          verificationUri:
              access.kind == SourceAccessKind.loginRequired
                  ? config.webLoginUri
                  : null,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
          requestHeaders: headersOverride ?? comicPublicHeaders(config),
        ),
      );
    }
    final decoded = _decode(response);
    if (decoded == null) {
      throw ComicException(
        '拷贝漫画返回了无效数据。',
        kind: ComicFailureKind.parse,
        cause: response.text.trimLeft().startsWith('<') ? 'HTML' : null,
      );
    }
    final code = decoded['code'];
    if (code == 200 || code?.toString() == '200') {
      final results = decoded['results'];
      if (results is Map) return decoded;
      throw ComicException(
        resource == SourceAccessResource.detail
            ? '拷贝漫画暂未返回这部作品的详情，请稍后重试。'
            : '拷贝漫画返回的内容为空。',
        kind: ComicFailureKind.emptyResponse,
      );
    }
    if (code == 401 || code?.toString() == '401') {
      throw SourceAccessException(
        SourceAccessIssue(
          kind: SourceAccessKind.loginRequired,
          sourceId: config.site.id,
          resource: resource,
          target: response.finalUri,
          verificationUri: config.webLoginUri,
          statusCode: response.statusCode,
          accountGeneration: _accountGeneration,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
          requestHeaders: headersOverride ?? comicPublicHeaders(config),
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
          requestHeaders: headersOverride ?? comicPublicHeaders(config),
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
          requestHeaders: headersOverride ?? comicPublicHeaders(config),
          message: '原站请求过于频繁，请稍后重试。',
        ),
      );
    }
    final detail = decoded['results'];
    final reason = detail is Map ? detail['detail']?.toString() : null;
    throw ComicException(
      reason?.trim().isNotEmpty == true
          ? reason!
          : decoded['message']?.toString().trim().isNotEmpty == true
          ? decoded['message'].toString()
          : '拷贝漫画请求失败（code: $code）。',
      kind:
          reason != null && (reason.contains('下架') || reason.contains('合并'))
              ? ComicFailureKind.notFound
              : ComicFailureKind.api,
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
  if (value is num && value.isFinite) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}
