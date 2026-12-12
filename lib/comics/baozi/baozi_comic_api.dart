import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:wild/comics/baozi/baozi_comic_settings.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/read_result_cache.dart';
import 'package:wild/services/source_access.dart';

/// Clean first-party connector for Baozi Manga (`venera_baozi`) public web
/// pages and filter endpoints. Preserves legacy `venera_baozi` identity and
/// chapter IDs (`slot` or `group_slot`) for seamless bookshelf/history upgrade.
class BaoziComicApi extends ComicApi {
  BaoziComicApi({
    required super.config,
    required super.transport,
    BaoziComicSettings? settings,
    super.verification,
    super.accountGeneration,
  }) : settings = settings ?? BaoziComicSettings.instance;

  final BaoziComicSettings settings;
  final ReadResultCache<String, List<ComicChapter>> _chapterCache =
      ReadResultCache<String, List<ComicChapter>>(
        maxEntries: 24,
        maxWeight: 24,
        ttl: const Duration(minutes: 30),
        weightOf: (_) => 1,
      );

  String _chapterKey(String comicId) => '${config.effectiveRevision}|$comicId';

  void clearCachedChapters() => _chapterCache.clear();

  @visibleForTesting
  int get cachedChapterEntriesCount => _chapterCache.length;

  static const _categories = <ComicTheme>[
    ComicTheme(name: '全部', pathWord: 'all'),
    ComicTheme(name: '恋爱', pathWord: 'lianai'),
    ComicTheme(name: '纯爱', pathWord: 'chunai'),
    ComicTheme(name: '古风', pathWord: 'gufeng'),
    ComicTheme(name: '异能', pathWord: 'yineng'),
    ComicTheme(name: '悬疑', pathWord: 'xuanyi'),
    ComicTheme(name: '剧情', pathWord: 'juqing'),
    ComicTheme(name: '科幻', pathWord: 'kehuan'),
    ComicTheme(name: '奇幻', pathWord: 'qihuan'),
    ComicTheme(name: '玄幻', pathWord: 'xuanhuan'),
    ComicTheme(name: '穿越', pathWord: 'chuanyue'),
    ComicTheme(name: '冒险', pathWord: 'maoxian'),
    ComicTheme(name: '推理', pathWord: 'tuili'),
    ComicTheme(name: '武侠', pathWord: 'wuxia'),
    ComicTheme(name: '格斗', pathWord: 'gedou'),
    ComicTheme(name: '战争', pathWord: 'zhanzheng'),
    ComicTheme(name: '热血', pathWord: 'rexie'),
    ComicTheme(name: '搞笑', pathWord: 'gaoxiao'),
    ComicTheme(name: '大女主', pathWord: 'danvzhu'),
    ComicTheme(name: '都市', pathWord: 'dushi'),
    ComicTheme(name: '总裁', pathWord: 'zongcai'),
    ComicTheme(name: '后宫', pathWord: 'hougong'),
    ComicTheme(name: '日常', pathWord: 'richang'),
    ComicTheme(name: '韩漫', pathWord: 'hanman'),
    ComicTheme(name: '少年', pathWord: 'shaonian'),
    ComicTheme(name: '百合', pathWord: 'baihe'),
    ComicTheme(name: '其它', pathWord: 'qita'),
  ];

  static const _sourceOptionGroups = <ComicSourceOptionGroup>[
    ComicSourceOptionGroup(
      id: 'region',
      label: '地区',
      defaultValue: 'all',
      options: [
        ComicSortOption(id: 'all', label: '全部'),
        ComicSortOption(id: 'cn', label: '国漫'),
        ComicSortOption(id: 'jp', label: '日本'),
        ComicSortOption(id: 'kr', label: '韩国'),
        ComicSortOption(id: 'en', label: '欧美'),
      ],
    ),
    ComicSourceOptionGroup(
      id: 'state',
      label: '进度',
      defaultValue: 'all',
      options: [
        ComicSortOption(id: 'all', label: '全部'),
        ComicSortOption(id: 'serial', label: '连载中'),
        ComicSortOption(id: 'pub', label: '已完结'),
      ],
    ),
  ];

  @override
  bool get supportsChapterComments => false;

  @override
  bool get supportsRanking => false;

  @override
  bool get supportsTopics => false;

  List<Uri> get _baoziAllowedOrigins => [
    config.webUri,
    Uri.parse(settings.baseUrl),
    for (final lang in const ['cn', 'tw'])
      for (final domain in {
        ...BaoziComicSettings.supportedDomains,
        settings.domain,
      })
        Uri.parse('https://$lang.$domain'),
    for (final cdn in BaoziComicSettings.supportedCdnDomains)
      if (cdn.id.isNotEmpty) Uri.parse('https://${cdn.id}'),
    if (settings.cdnDomain.isNotEmpty)
      Uri.parse('https://${settings.cdnDomain}'),
  ];

  Map<String, String> get _pageHeaders => {
    'User-Agent': config.userAgent,
    'Referer': '${config.webBase}/',
    'Accept-Language':
        settings.language == 'tw' ? 'zh-TW,zh;q=0.9' : 'zh-CN,zh;q=0.9',
  };

  Map<String, String> get imageHeaders => {
    'User-Agent': config.userAgent,
    'Referer': '${config.webBase}/',
  };

  @override
  Uri verificationPage({
    SourceAccessResource resource = SourceAccessResource.other,
    String? comicId,
    String? chapterId,
  }) {
    final base = config.webBase;
    if (comicId != null && comicId.isNotEmpty) {
      if (chapterId != null && chapterId.isNotEmpty) {
        final slug = _chapterUrlSlug(chapterId);
        return Uri.parse(
          '$base/comic/chapter/${Uri.encodeComponent(comicId)}/$slug',
        );
      }
      return Uri.parse('$base/comic/${Uri.encodeComponent(comicId)}');
    }
    if (resource == SourceAccessResource.search) {
      return Uri.parse('$base/search');
    }
    return Uri.parse('$base/');
  }

  Future<ComicHttpResponse> _request(
    Uri uri, {
    required SourceAccessResource resource,
    String? comicId,
    String? chapterId,
    bool expectJson = false,
  }) async {
    ReadRequest.current?.check();
    await settings.ensureLoaded();
    final headers = _pageHeaders;
    final response = await transport.get(
      uri,
      headers: headers,
      requestMaxBytes: 8 * 1024 * 1024,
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
      expectJson: expectJson,
    );
    if (access != null) {
      throw SourceAccessException(
        access.copyWith(
          sourceRevision: config.effectiveRevision,
          accountGeneration: accountGeneration?.call() ?? 0,
          allowedOrigins: _baoziAllowedOrigins,
          expectedContent:
              expectJson
                  ? SourceExpectedContent.json
                  : SourceExpectedContent.html,
          requestHeaders: headers,
        ),
      );
    }
    if (response.statusCode == 404 || response.statusCode == 410) {
      throw const ComicException(
        '未找到对应的包子漫画内容或章节',
        kind: ComicFailureKind.notFound,
      );
    }
    if (response.statusCode >= 400) {
      throw ComicException('包子漫画请求失败（HTTP ${response.statusCode}）');
    }
    return response;
  }

  @override
  Future<ComicHomeFeed> loadHome() async {
    await settings.ensureLoaded();
    final response = await _request(
      Uri.parse('${config.webBase}/'),
      resource: SourceAccessResource.discovery,
    );
    final document = html_parser.parse(response.text);
    final sections = <ComicFeedSection>[];
    final containers = document.querySelectorAll('div.index-recommend-items');
    for (final container in containers) {
      final rawTitle =
          container.querySelector('.catalog-title')?.text.trim() ?? '';
      final title = rawTitle.isEmpty ? '推荐漫画' : rawTitle;
      final cards = container.querySelectorAll('div.comics-card');
      final items = _parseCards(cards);
      if (items.isNotEmpty) {
        sections.add(ComicFeedSection(title: title, items: items));
      }
    }
    if (sections.isEmpty) {
      final fallbackCards = document.querySelectorAll('div.comics-card');
      final items = _parseCards(fallbackCards);
      if (items.isEmpty) {
        throw const ComicException(
          '包子漫画首页未返回可显示的漫画条目。',
          kind: ComicFailureKind.emptyResponse,
        );
      }
      sections.add(ComicFeedSection(title: '热门推荐', items: items));
    }
    return ComicHomeFeed(
      recommendations: sections.first.items,
      sections: sections,
    );
  }

  @override
  Future<ComicFilterOptions> loadFilterOptions() async =>
      const ComicFilterOptions(
        themes: _categories,
        orders: [],
        sourceOptions: _sourceOptionGroups,
      );

  @override
  Future<List<ComicSourceOptionGroup>> loadSourceCategoryOptions(
    String? theme,
  ) async => _sourceOptionGroups;

  @override
  Future<ComicListPage> discover(ComicDiscoverQuery query) async {
    await settings.ensureLoaded();
    final limit = query.pageSize <= 0 ? 36 : query.pageSize;
    final theme =
        query.theme == null || query.theme!.trim().isEmpty
            ? 'all'
            : query.theme!.trim();
    final region = query.sourceOptions['region']?.trim();
    final state = query.sourceOptions['state']?.trim();
    final uri = Uri.parse('${config.webBase}/api/bzmhq/amp_comic_list').replace(
      queryParameters: {
        'type': theme,
        'region': region != null && region.isNotEmpty ? region : 'all',
        'state': state != null && state.isNotEmpty ? state : 'all',
        'filter': '*',
        'page': '${query.page + 1}',
        'limit': '$limit',
        'language': settings.language,
        '__amp_source_origin': config.webBase,
      },
    );
    final response = await _request(
      uri,
      resource: SourceAccessResource.discovery,
      expectJson: true,
    );
    final Map<String, dynamic> decoded;
    try {
      final raw = jsonDecode(response.text);
      if (raw is! Map) {
        throw const FormatException('expected map');
      }
      decoded = Map<String, dynamic>.from(raw);
    } on FormatException {
      throw const ComicException(
        '包子漫画分类接口返回格式异常。',
        kind: ComicFailureKind.parse,
      );
    }
    final rawItems = decoded['items'];
    final items = <ComicSummary>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final id =
            (raw['comic_id'] ?? raw['path_word'] ?? '').toString().trim();
        final title = (raw['name'] ?? raw['title'] ?? '').toString().trim();
        if (id.isEmpty || title.isEmpty) continue;
        final author = (raw['author'] ?? '').toString().trim();
        final rawCover =
            (raw['topic_img'] ?? raw['cover'] ?? '').toString().trim();
        final coverUrl = settings.normalizeImageUrl(
          rawCover,
          isListCoverPath:
              !rawCover.contains('://') && !rawCover.startsWith('/'),
        );
        final tags = <ComicTheme>[];
        final typeNames = raw['type_names'];
        if (typeNames is List) {
          for (final tag in typeNames) {
            final label = tag?.toString().trim() ?? '';
            if (label.isNotEmpty) {
              tags.add(ComicTheme(name: label, pathWord: label));
            }
          }
        } else if (typeNames is String && typeNames.trim().isNotEmpty) {
          for (final part in typeNames.split(RegExp(r'[,，/]'))) {
            final label = part.trim();
            if (label.isNotEmpty) {
              tags.add(ComicTheme(name: label, pathWord: label));
            }
          }
        }
        items.add(
          ComicSummary(
            site: config.site,
            pathWord: id,
            title: title,
            coverUrl: coverUrl,
            authors: author.isEmpty ? const [] : [ComicAuthor(name: author)],
            themes: tags,
          ),
        );
      }
    }
    final nextVal = decoded['next'];
    final hasNext =
        decoded['has_next'] == true ||
        (nextVal != null &&
            nextVal.toString().trim().isNotEmpty &&
            nextVal.toString().trim() != 'null' &&
            nextVal != false) ||
        items.length >= limit;
    final offset = query.page * limit;
    final total =
        hasNext && items.isNotEmpty
            ? (query.page + 2) * limit
            : offset + items.length;
    return ComicListPage(
      items: items,
      total: total,
      offset: offset,
      limit: limit,
    );
  }

  @override
  Future<ComicListPage> search(
    String query, {
    int page = 0,
    int pageSize = 20,
  }) async {
    await settings.ensureLoaded();
    final trimmed = query.trim();
    if (trimmed.isEmpty || page > 0) {
      return ComicListPage(
        items: const [],
        total: 0,
        offset: page * pageSize,
        limit: pageSize,
      );
    }
    final uri = Uri.parse(
      '${config.webBase}/search',
    ).replace(queryParameters: {'q': trimmed});
    final response = await _request(uri, resource: SourceAccessResource.search);
    final document = html_parser.parse(response.text);
    final items = _parseCards(document.querySelectorAll('div.comics-card'));
    return ComicListPage(
      items: items,
      total: items.length,
      offset: 0,
      limit: math.max(pageSize, items.length),
    );
  }

  @override
  Future<ComicDetail> loadDetail(String comicId, {bool refresh = false}) async {
    await settings.ensureLoaded();
    if (refresh) _chapterCache.invalidate(_chapterKey(comicId));
    final response = await _request(
      Uri.parse('${config.webBase}/comic/${Uri.encodeComponent(comicId)}'),
      resource: SourceAccessResource.detail,
      comicId: comicId,
    );
    final document = html_parser.parse(response.text);
    final title = _cleanText(
      document.querySelector('h1.comics-detail__title')?.text ??
          document
              .querySelector('meta[property="og:title"]')
              ?.attributes['content'] ??
          '',
    );
    if (title.isEmpty) {
      throw const ComicException(
        '未能解析该漫画详情，原站可能已移除或页面结构变化。',
        kind: ComicFailureKind.notFound,
      );
    }

    final coverEl = document.querySelector(
      'div.l-content amp-img, div.l-content img, div.comics-detail amp-img, div.comics-detail img',
    );
    final pickedCover = coverEl != null ? _pickImageAttr(coverEl) : '';
    final rawCover =
        pickedCover.isNotEmpty
            ? pickedCover
            : (document
                    .querySelector('meta[property="og:image"]')
                    ?.attributes['content'] ??
                '');
    final coverUrl = settings.normalizeImageUrl(rawCover);

    final authorRaw = _cleanText(
      document.querySelector('h2.comics-detail__author')?.text ?? '',
    );
    final authors = <ComicAuthor>[
      for (final part in authorRaw.split(RegExp(r'[,，/]')))
        if (part.trim().isNotEmpty) ComicAuthor(name: part.trim()),
    ];

    var status = '';
    final themes = <ComicTheme>[];
    for (final span in document.querySelectorAll('div.tag-list > span')) {
      final text = _cleanText(span.text);
      if (text.isEmpty) continue;
      if (status.isEmpty &&
          (text.contains('连载') ||
              text.contains('連載') ||
              text.contains('完结') ||
              text.contains('完結'))) {
        status = text;
        continue;
      }
      themes.add(ComicTheme(name: text, pathWord: text));
    }

    var lastChapterName = '';
    var updatedAt = '';
    for (final em in document.querySelectorAll('div.supporting-text em')) {
      final text = _cleanText(em.text);
      if (text.isEmpty) continue;
      if (lastChapterName.isEmpty && !RegExp(r'^\d{4}[-/]').hasMatch(text)) {
        lastChapterName = text;
      } else if (updatedAt.isEmpty) {
        updatedAt = text;
      }
    }

    final brief = _cleanText(
      document.querySelector('p.comics-detail__desc')?.text ?? '',
    );

    final chapters = _extractChapters(document, comicId);
    _chapterCache.put(_chapterKey(comicId), chapters);

    final lastChapter = chapters.isEmpty ? null : chapters.last;
    final resolvedLastName =
        lastChapterName.isNotEmpty
            ? lastChapterName
            : (lastChapter?.name ?? '');

    return ComicDetail(
      comic: ComicSummary(
        site: config.site,
        pathWord: comicId,
        title: title,
        coverUrl: coverUrl,
        authors: authors,
        themes: themes,
        status: status,
        updatedAt: updatedAt,
        lastChapterId: lastChapter?.id ?? '',
        lastChapterName: resolvedLastName,
      ),
      brief: brief,
      groups: {
        'default': ComicGroup(
          pathWord: 'default',
          name: '目录',
          count: chapters.length,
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
    await settings.ensureLoaded();
    var cached = _chapterCache.peek(_chapterKey(comicId));
    if (cached == null) {
      await loadDetail(comicId);
      cached = _chapterCache.peek(_chapterKey(comicId));
    }
    final all = cached ?? const <ComicChapter>[];
    final safeSize = pageSize <= 0 ? 100 : pageSize;
    final offset = page * safeSize;
    final slice =
        offset >= all.length
            ? const <ComicChapter>[]
            : all.sublist(offset, math.min(offset + safeSize, all.length));
    return ComicChapterPage(
      items: slice,
      total: all.length,
      offset: offset,
      limit: safeSize,
      groupId: group,
    );
  }

  @override
  Future<ComicChapterContent> loadChapter(
    String comicId,
    String chapterId, {
    bool refresh = false,
  }) async {
    await settings.ensureLoaded();
    final slug = _chapterUrlSlug(chapterId);
    final baseChapterUri = Uri.parse(
      '${config.webBase}/comic/chapter/${Uri.encodeComponent(comicId)}/$slug',
    );
    final visited = <String>{};
    final imageUrls = <String>[];
    final seenUrls = <String>{};
    String pageTitle = '';

    Uri? nextUri = baseChapterUri;
    var guard = 0;
    while (nextUri != null && guard < 50) {
      final key = nextUri.toString();
      if (!visited.add(key)) break;
      guard++;
      final response = await _request(
        nextUri,
        resource: SourceAccessResource.chapter,
        comicId: comicId,
        chapterId: chapterId,
      );
      final document = html_parser.parse(response.text);
      if (pageTitle.isEmpty) {
        pageTitle = _cleanText(
          document.querySelector('span.title')?.text ??
              document.querySelector('h1')?.text ??
              '',
        );
      }
      final containers = document.querySelectorAll('.comic-contain__item');
      final elements = <dom.Element>[];
      if (containers.isNotEmpty) {
        for (final node in containers) {
          if (node.localName == 'img' || node.localName == 'amp-img') {
            elements.add(node);
          } else {
            final nested =
                node.querySelector('amp-img') ?? node.querySelector('img');
            if (nested != null) elements.add(nested);
          }
        }
      } else {
        elements.addAll(
          document.querySelectorAll(
            '.comic-contain amp-img, .comic-contain img',
          ),
        );
      }
      final before = imageUrls.length;
      for (final img in elements) {
        if (img.attributes['height']?.trim() == '1' ||
            img.attributes['width']?.trim() == '1') {
          continue;
        }
        final rawSrc = _pickImageAttr(img);
        if (rawSrc.isEmpty) continue;
        final url = settings.normalizeImageUrl(rawSrc, applyQuality: true);
        if (url.isEmpty || !seenUrls.add(url)) continue;
        imageUrls.add(url);
      }
      if (imageUrls.length == before) {
        throw const ComicException(
          '包子漫画有一段分页没有返回图页，请重试。',
          kind: ComicFailureKind.emptyResponse,
        );
      }

      final nextLink = document.querySelector('a#next-chapter');
      nextUri = _resolveNextSubpageUri(
        nextLink: nextLink,
        currentUri: response.finalUri,
        comicId: comicId,
        slugPrefix: slug.replaceAll('.html', ''),
        visited: visited,
      );
    }

    if (nextUri != null) {
      throw const ComicException(
        '包子漫画章节分页超过读取上限，未取得完整图页。',
        kind: ComicFailureKind.emptyResponse,
      );
    }

    final cachedChapters =
        _chapterCache.peek(_chapterKey(comicId)) ?? const <ComicChapter>[];
    ComicChapter? known;
    for (final chapter in cachedChapters) {
      if (chapter.id == chapterId) {
        known = chapter;
        break;
      }
    }
    final headers = imageHeaders;
    final chapter = ComicChapter(
      site: config.site,
      comicId: comicId,
      id: chapterId,
      groupId: known?.groupId ?? 'default',
      index: known?.index ?? 0,
      name:
          (known?.name.isNotEmpty == true)
              ? known!.name
              : (pageTitle.isNotEmpty ? pageTitle : '第$chapterId话'),
      size: imageUrls.length,
      count: imageUrls.length,
      prevId: known?.prevId ?? '',
      nextId: known?.nextId ?? '',
      ordered: known?.ordered ?? 0,
    );

    return ComicChapterContent(
      chapter: chapter,
      pages: [
        for (var i = 0; i < imageUrls.length; i++)
          ComicImage(
            site: config.site,
            comicId: comicId,
            chapterId: chapterId,
            index: i,
            url: imageUrls[i],
            headers: headers,
          ),
      ],
      prevId: chapter.prevId,
      nextId: chapter.nextId,
    );
  }

  Uri? _resolveNextSubpageUri({
    required dom.Element? nextLink,
    required Uri currentUri,
    required String comicId,
    required String slugPrefix,
    required Set<String> visited,
  }) {
    if (nextLink == null) return null;
    final href = nextLink.attributes['href']?.trim() ?? '';
    if (href.isEmpty) return null;
    final text = _cleanText(nextLink.text);
    if (text.contains('下一章') || text.contains('下一话') || text.contains('下一話')) {
      return null;
    }
    final resolved = currentUri.resolve(href);
    if (!{'http', 'https'}.contains(resolved.scheme) || resolved.host.isEmpty) {
      return null;
    }
    final sameOrigin =
        resolved.scheme == currentUri.scheme &&
        resolved.host.toLowerCase() == currentUri.host.toLowerCase() &&
        resolved.port == currentUri.port;
    if (!sameOrigin) return null;
    final decodedPath = Uri.decodeComponent(resolved.path);
    final sameComicChapterSubpage = RegExp(
      '^/comic/chapter/${RegExp.escape(comicId)}/${RegExp.escape(slugPrefix)}_\\d+\\.html\$',
    ).hasMatch(decodedPath);
    if (!sameComicChapterSubpage) return null;
    if (visited.contains(resolved.toString())) return null;
    return resolved;
  }

  static String _pickImageAttr(dom.Element element) {
    for (final attr in const ['data-src', 'data-original', 'data-url', 'src']) {
      final raw = element.attributes[attr]?.trim() ?? '';
      if (raw.isEmpty) continue;
      final lower = raw.toLowerCase();
      if (lower.startsWith('data:') ||
          lower.startsWith('javascript:') ||
          lower.startsWith('about:')) {
        continue;
      }
      if (lower.contains('placeholder') ||
          lower.contains('loading.') ||
          lower.contains('/spacer') ||
          lower.endsWith('blank.gif')) {
        continue;
      }
      return raw;
    }
    return '';
  }

  List<ComicSummary> _parseCards(List<dom.Element> cards) {
    final items = <ComicSummary>[];
    final seenIds = <String>{};
    for (final card in cards) {
      final link =
          card.querySelector('a.comics-card__poster') ??
          card.querySelector('a[href*="/comic/"]') ??
          card.querySelector('a[href]');
      final href = link?.attributes['href']?.trim() ?? '';
      final comicId = _extractComicId(href);
      if (comicId.isEmpty || !seenIds.add(comicId)) continue;
      final img =
          (card.localName == 'img' || card.localName == 'amp-img')
              ? card
              : (card.querySelector('amp-img') ?? card.querySelector('img'));
      final rawTitle =
          card.querySelector('.comics-card__title')?.text ??
          link?.attributes['title'] ??
          img?.attributes['alt'] ??
          '';
      final title = _cleanText(rawTitle);
      if (title.isEmpty) continue;

      final rawCover = img != null ? _pickImageAttr(img) : '';
      final coverUrl = settings.normalizeImageUrl(rawCover);

      final authorText = _cleanText(
        card.querySelector('.comics-card__info > small')?.text ??
            card.querySelector('.comics-card__author')?.text ??
            '',
      );
      final tags = <ComicTheme>[];
      for (final tab in card.querySelectorAll('.tabs > span.tab')) {
        final label = _cleanText(tab.text);
        if (label.isNotEmpty) {
          tags.add(ComicTheme(name: label, pathWord: label));
        }
      }
      items.add(
        ComicSummary(
          site: config.site,
          pathWord: comicId,
          title: title,
          coverUrl: coverUrl,
          authors:
              authorText.isEmpty ? const [] : [ComicAuthor(name: authorText)],
          themes: tags,
        ),
      );
    }
    return items;
  }

  List<ComicChapter> _extractChapters(dom.Document document, String comicId) {
    var anchors = document.querySelectorAll(
      '#chapter-items .comics-chapters > a, #chapters_other_list .comics-chapters > a',
    );
    if (anchors.isEmpty) {
      anchors = document.querySelectorAll('.comics-chapters > a');
    }
    final parsed = <({String id, String name})>[];
    final seen = <String>{};
    for (final anchor in anchors) {
      final href = anchor.attributes['href']?.trim() ?? '';
      final chapterId = _parseChapterId(href);
      if (chapterId.isEmpty || !seen.add(chapterId)) continue;
      final name = _cleanText(anchor.text);
      parsed.add((id: chapterId, name: name.isEmpty ? chapterId : name));
    }
    return [
      for (var i = 0; i < parsed.length; i++)
        ComicChapter(
          site: config.site,
          comicId: comicId,
          id: parsed[i].id,
          groupId: 'default',
          index: i,
          name: parsed[i].name,
          prevId: i > 0 ? parsed[i - 1].id : '',
          nextId: i + 1 < parsed.length ? parsed[i + 1].id : '',
          ordered: i,
        ),
    ];
  }

  static String _extractComicId(String href) {
    if (href.isEmpty) return '';
    final uri = Uri.tryParse(href);
    final segments = (uri?.pathSegments ?? href.split('/'))
        .where((s) => s.trim().isNotEmpty)
        .toList(growable: false);
    if (segments.isEmpty) return '';
    final comicIdx = segments.indexOf('comic');
    if (comicIdx >= 0 && comicIdx + 1 < segments.length) {
      return segments[comicIdx + 1];
    }
    return segments.last;
  }

  static String _parseChapterId(String href) {
    if (href.isEmpty) return '';
    final uri = Uri.tryParse(href);
    if (uri != null) {
      final slot = uri.queryParameters['chapter_slot']?.trim() ?? '';
      if (slot.isNotEmpty) {
        final group = uri.queryParameters['section_slot']?.trim() ?? '0';
        return group == '0' || group.isEmpty ? slot : '${group}_$slot';
      }
      final match = RegExp(r'(\d+)_(\d+)(?:_\d+)?\.html$').firstMatch(uri.path);
      if (match != null) {
        final group = match.group(1)!;
        final slotVal = match.group(2)!;
        return group == '0' ? slotVal : '${group}_$slotVal';
      }
    }
    return '';
  }

  static String _chapterUrlSlug(String chapterId) {
    final trimmed = chapterId.trim();
    final idx = trimmed.indexOf('_');
    if (idx > 0 && idx + 1 < trimmed.length) {
      final group = trimmed.substring(0, idx);
      final slot = trimmed.substring(idx + 1);
      return '${group}_$slot.html';
    }
    return '0_$trimmed.html';
  }

  static String _cleanText(String raw) =>
      raw.replaceAll(RegExp(r'\s+'), ' ').trim();
}
