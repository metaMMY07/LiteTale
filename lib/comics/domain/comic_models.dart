import 'dart:typed_data';

/// Built-in comic sites are explicit identities. This round exposes COPY only;
/// a future HOT connector must have its own hosts, headers and credentials and
/// must never reuse the COPY route or account.
enum ComicSite { copy }

extension ComicSiteMetadata on ComicSite {
  String get id => switch (this) {
    ComicSite.copy => 'copy',
  };
  String get displayName => switch (this) {
    ComicSite.copy => '拷贝漫画',
  };
}

/// COPY's public H5 route, not the separate HOT app API route.
///
/// The public API works without an account. Account-only endpoints receive a
/// token only when the user explicitly invokes an account operation.
class ComicSourceConfig {
  const ComicSourceConfig({
    required this.site,
    required this.apiBase,
    required this.webBase,
    this.platform = 1,
    this.version = '2026.10.16',
    this.region = '0',
    this.userAgent = _copyMobileUserAgent,
    this.loginPath = '/api/kb/web/login',
    this.fullChapterApiBase,
  });

  static const _copyMobileUserAgent =
      'Mozilla/5.0 (Linux; Android 15; 23113RKC6C) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 '
      'Chrome/131.0.6778.200 Mobile Safari/537.36';

  static const copy = ComicSourceConfig(
    site: ComicSite.copy,
    apiBase: 'https://api.copy4000.com',
    webBase: 'https://www.copy4000.com',
    fullChapterApiBase: 'https://api.copy202601.com',
  );

  final ComicSite site;
  final String apiBase;
  final String webBase;
  final int platform;
  final String version;
  final String region;
  final String userAgent;
  final String loginPath;
  final String? fullChapterApiBase;

  Uri get apiUri => Uri.parse(apiBase);
  Uri get webUri => Uri.parse(webBase);

  ComicSourceConfig copyWith({
    String? apiBase,
    String? webBase,
    int? platform,
    String? version,
    String? region,
    String? userAgent,
    String? loginPath,
    String? fullChapterApiBase,
  }) => ComicSourceConfig(
    site: site,
    apiBase: apiBase ?? this.apiBase,
    webBase: webBase ?? this.webBase,
    platform: platform ?? this.platform,
    version: version ?? this.version,
    region: region ?? this.region,
    userAgent: userAgent ?? this.userAgent,
    loginPath: loginPath ?? this.loginPath,
    fullChapterApiBase: fullChapterApiBase ?? this.fullChapterApiBase,
  );
}

enum ComicFailureKind {
  api,
  parse,
  unsupportedSite,
  notFound,
  cancelled,
  storage,
  accountRequired,
}

class ComicException implements Exception {
  const ComicException(
    this.message, {
    this.kind = ComicFailureKind.api,
    this.cause,
  });

  final String message;
  final ComicFailureKind kind;
  final Object? cause;

  @override
  String toString() => message;
}

class ComicAuthor {
  const ComicAuthor({required this.name, this.pathWord = ''});

  final String name;
  final String pathWord;

  factory ComicAuthor.fromJson(Map<String, dynamic> json) => ComicAuthor(
    name: json['name']?.toString() ?? '',
    pathWord: json['path_word']?.toString() ?? '',
  );
}

class ComicTheme {
  const ComicTheme({required this.name, this.pathWord = '', this.count = 0});

  final String name;
  final String pathWord;
  final int count;

  factory ComicTheme.fromJson(Map<String, dynamic> json) => ComicTheme(
    name: json['name']?.toString() ?? '',
    pathWord: json['path_word']?.toString() ?? '',
    count: _int(json['count']),
  );
}

class ComicSummary {
  const ComicSummary({
    required this.site,
    required this.pathWord,
    required this.title,
    required this.coverUrl,
    this.authors = const [],
    this.themes = const [],
    this.popular = 0,
    this.status = '',
    this.freeType = '',
    this.updatedAt = '',
    this.lastChapterId = '',
    this.lastChapterName = '',
  });

  final ComicSite site;
  final String pathWord;
  final String title;
  final String coverUrl;
  final List<ComicAuthor> authors;
  final List<ComicTheme> themes;
  final int popular;
  final String status;
  final String freeType;
  final String updatedAt;
  final String lastChapterId;
  final String lastChapterName;

  String get authorLabel => authors
      .map((author) => author.name)
      .where((name) => name.trim().isNotEmpty)
      .join(' / ');

  factory ComicSummary.fromJson(
    Map<String, dynamic> json, {
    required ComicSite site,
  }) {
    final statusJson = json['status'];
    final freeJson = json['free_type'];
    final lastJson = json['last_chapter'];
    return ComicSummary(
      site: site,
      pathWord: json['path_word']?.toString() ?? '',
      title: json['name']?.toString().trim() ?? '',
      coverUrl: json['cover']?.toString() ?? '',
      authors: _objects(
        json['author'],
      ).map(ComicAuthor.fromJson).toList(growable: false),
      themes: _objects(
        json['theme'],
      ).map(ComicTheme.fromJson).toList(growable: false),
      popular: _int(json['popular']),
      status: _label(statusJson) ?? _label(json['status_text']) ?? '',
      freeType: _label(freeJson) ?? _label(json['free_type_text']) ?? '',
      updatedAt: json['datetime_updated']?.toString() ?? '',
      lastChapterId:
          lastJson is Map
              ? (lastJson['uuid']?.toString() ?? '')
              : (json['last_chapter_id']?.toString() ?? ''),
      lastChapterName:
          lastJson is Map
              ? (lastJson['name']?.toString() ?? '')
              : (json['last_chapter_name']?.toString() ?? ''),
    );
  }

  ComicSummary copyWith({
    String? title,
    String? coverUrl,
    List<ComicAuthor>? authors,
    List<ComicTheme>? themes,
    int? popular,
    String? status,
    String? freeType,
    String? updatedAt,
    String? lastChapterId,
    String? lastChapterName,
  }) => ComicSummary(
    site: site,
    pathWord: pathWord,
    title: title ?? this.title,
    coverUrl: coverUrl ?? this.coverUrl,
    authors: authors ?? this.authors,
    themes: themes ?? this.themes,
    popular: popular ?? this.popular,
    status: status ?? this.status,
    freeType: freeType ?? this.freeType,
    updatedAt: updatedAt ?? this.updatedAt,
    lastChapterId: lastChapterId ?? this.lastChapterId,
    lastChapterName: lastChapterName ?? this.lastChapterName,
  );

  Map<String, dynamic> toJson() => {
    'site': site.name,
    'path_word': pathWord,
    'name': title,
    'cover': coverUrl,
    'author': [
      for (final author in authors)
        {'name': author.name, 'path_word': author.pathWord},
    ],
    'theme': [
      for (final theme in themes)
        {'name': theme.name, 'path_word': theme.pathWord, 'count': theme.count},
    ],
    'popular': popular,
    'status': status,
    'free_type': freeType,
    'datetime_updated': updatedAt,
    'last_chapter': {
      if (lastChapterId.isNotEmpty) 'uuid': lastChapterId,
      if (lastChapterName.isNotEmpty) 'name': lastChapterName,
    },
  };
}

class ComicGroup {
  const ComicGroup({
    required this.pathWord,
    required this.name,
    this.count = 0,
  });

  final String pathWord;
  final String name;
  final int count;

  factory ComicGroup.fromJson(String pathWord, Map<String, dynamic> json) =>
      ComicGroup(
        pathWord:
            pathWord.isEmpty
                ? (json['path_word']?.toString() ?? 'default')
                : pathWord,
        name: json['name']?.toString() ?? pathWord,
        count: _int(json['count']),
      );
}

class ComicDetail {
  const ComicDetail({
    required this.comic,
    this.brief = '',
    this.groups = const {},
    this.isLocked = false,
    this.isLoginRequired = false,
    this.isVip = false,
    this.isBanned = false,
  });

  final ComicSummary comic;
  final String brief;
  final Map<String, ComicGroup> groups;
  final bool isLocked;
  final bool isLoginRequired;
  final bool isVip;
  final bool isBanned;

  factory ComicDetail.fromJson(
    Map<String, dynamic> results, {
    required ComicSite site,
  }) {
    final rawComic = results['comic'];
    final comic = ComicSummary.fromJson(
      rawComic is Map
          ? Map<String, dynamic>.from(rawComic)
          : <String, dynamic>{},
      site: site,
    );
    final groups = <String, ComicGroup>{};
    final rawGroups = results['groups'];
    if (rawGroups is Map) {
      for (final entry in rawGroups.entries) {
        if (entry.value is Map) {
          groups[entry.key.toString()] = ComicGroup.fromJson(
            entry.key.toString(),
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    final rawBrief = rawComic is Map ? rawComic['brief'] : null;
    if (groups.isEmpty) {
      groups['default'] = const ComicGroup(pathWord: 'default', name: '默认');
    }
    return ComicDetail(
      comic: comic,
      brief: rawBrief?.toString() ?? '',
      groups: groups,
      isLocked: _bool(results['is_lock']),
      isLoginRequired: _bool(results['is_login']),
      isVip: _bool(results['is_vip']),
      isBanned: _bool(results['is_banned']),
    );
  }
}

class ComicChapter {
  const ComicChapter({
    required this.site,
    required this.comicId,
    required this.id,
    required this.groupId,
    required this.index,
    required this.name,
    this.size = 0,
    this.count = 0,
    this.prevId = '',
    this.nextId = '',
    this.ordered = 0,
  });

  final ComicSite site;
  final String comicId;
  final String id;
  final String groupId;
  final int index;
  final String name;
  final int size;
  final int count;
  final String prevId;
  final String nextId;

  final int ordered;

  factory ComicChapter.fromJson(
    Map<String, dynamic> json, {
    required ComicSite site,
    required String comicId,
    String groupId = 'default',
  }) => ComicChapter(
    site: site,
    comicId:
        json['comic_path_word']?.toString().isNotEmpty == true
            ? json['comic_path_word'].toString()
            : comicId,
    id: json['uuid']?.toString() ?? '',
    groupId: json['group_path_word']?.toString() ?? groupId,
    index: _int(json['index']),
    name: json['name']?.toString() ?? '',
    size: _int(json['size']),
    count: _int(json['count']),
    prevId: json['prev']?.toString() ?? '',
    nextId: json['next']?.toString() ?? '',
    ordered: _int(json['ordered']),
  );
}

class ComicListPage {
  const ComicListPage({
    required this.items,
    required this.total,
    required this.offset,
    required this.limit,
  });

  final List<ComicSummary> items;
  final int total;
  final int offset;
  final int limit;
  bool get hasMore => offset + items.length < total;
}

class ComicChapterPage {
  const ComicChapterPage({
    required this.items,
    required this.total,
    required this.offset,
    required this.limit,
    this.groupId = 'default',
  });

  final List<ComicChapter> items;
  final int total;
  final int offset;
  final int limit;
  final String groupId;
  bool get hasMore => offset + items.length < total;
}

class ComicImage {
  const ComicImage({
    required this.site,
    required this.comicId,
    required this.chapterId,
    required this.index,
    required this.url,
    this.headers = const {},
  });

  final ComicSite site;
  final String comicId;
  final String chapterId;
  final int index;
  final String url;
  final Map<String, String> headers;

  String get cacheKey => '${site.name}|$comicId|$chapterId|$index';

  ComicImage copyWith({
    String? url,
    Map<String, String>? headers,
    int? index,
  }) => ComicImage(
    site: site,
    comicId: comicId,
    chapterId: chapterId,
    index: index ?? this.index,
    url: url ?? this.url,
    headers: headers ?? this.headers,
  );
}

class ComicChapterContent {
  const ComicChapterContent({
    required this.chapter,
    required this.pages,
    this.isLong = false,
    this.prevId = '',
    this.nextId = '',
  });

  final ComicChapter chapter;
  final List<ComicImage> pages;
  final bool isLong;
  final String prevId;
  final String nextId;

  bool get isComplete => chapter.size <= 0 || pages.length >= chapter.size;

  factory ComicChapterContent.fromJson(
    Map<String, dynamic> results, {
    required ComicSite site,
    required String comicId,
    required String chapterId,
    Map<String, String> pageHeaders = const {},
  }) {
    final rawChapter = results['chapter'];
    final json =
        rawChapter is Map
            ? Map<String, dynamic>.from(rawChapter)
            : Map<String, dynamic>.from(results);
    final chapter = ComicChapter.fromJson(
      json,
      site: site,
      comicId: comicId,
      groupId: json['group_path_word']?.toString() ?? 'default',
    );
    final contents = json['contents'];
    final words = json['words'];
    final urls = <String>[];
    if (contents is List) {
      for (final item in contents) {
        final value =
            item is Map
                ? item['url']?.toString() ?? ''
                : item?.toString() ?? '';
        if (value.trim().isNotEmpty) urls.add(value.trim());
      }
    }
    final indices = <int>[];
    if (words is List) {
      for (final word in words) {
        indices.add(_int(word));
      }
    }
    final ordered = <ComicImage>[];
    final validPermutation =
        indices.length == urls.length &&
        indices.toSet().length == urls.length &&
        indices.every((index) => index >= 0 && index < urls.length);
    if (validPermutation) {
      final slots = List<ComicImage?>.filled(urls.length, null);
      for (var i = 0; i < urls.length; i++) {
        final index = indices[i];
        slots[index] = ComicImage(
          site: site,
          comicId: comicId,
          chapterId: chapterId,
          index: index,
          url: urls[i],
          headers: pageHeaders,
        );
      }
      for (final page in slots) {
        if (page != null) ordered.add(page);
      }
    } else {
      for (var i = 0; i < urls.length; i++) {
        ordered.add(
          ComicImage(
            site: site,
            comicId: comicId,
            chapterId: chapterId,
            index: i,
            url: urls[i],
            headers: pageHeaders,
          ),
        );
      }
    }
    return ComicChapterContent(
      chapter: chapter,
      pages: ordered,
      isLong: json['is_long'] == true,
      prevId: json['prev']?.toString() ?? chapter.prevId,
      nextId: json['next']?.toString() ?? chapter.nextId,
    );
  }
}

class ComicImageBytes {
  const ComicImageBytes({
    required this.page,
    required this.bytes,
    required this.mimeType,
    this.fromCache = false,
  });

  final ComicImage page;
  final Uint8List bytes;
  final String mimeType;
  final bool fromCache;
}

class ComicBanner {
  const ComicBanner({required this.type, required this.comic, this.brief = ''});

  final int type;
  final ComicSummary? comic;
  final String brief;

  factory ComicBanner.fromJson(
    Map<String, dynamic> json, {
    required ComicSite site,
  }) {
    final rawComic = json['comic'];
    return ComicBanner(
      type: _int(json['type']),
      comic:
          rawComic is Map
              ? ComicSummary.fromJson(
                Map<String, dynamic>.from(rawComic),
                site: site,
              )
              : null,
      brief: json['brief']?.toString() ?? '',
    );
  }
}

class ComicTopic {
  const ComicTopic({
    required this.pathWord,
    required this.title,
    required this.coverUrl,
    this.period = '',
    this.brief = '',
    this.type = 0,
  });

  final String pathWord;
  final String title;
  final String coverUrl;
  final String period;
  final String brief;
  final int type;

  factory ComicTopic.fromJson(Map<String, dynamic> json) => ComicTopic(
    pathWord: json['path_word']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    coverUrl: json['cover']?.toString() ?? '',
    period: json['period']?.toString() ?? '',
    brief: json['brief']?.toString() ?? '',
    type: _int(json['type']),
  );
}

class ComicHomeFeed {
  const ComicHomeFeed({
    this.banners = const [],
    this.recommendations = const [],
    this.rankDay = const [],
    this.rankWeek = const [],
    this.rankMonth = const [],
    this.hot = const [],
    this.newest = const [],
    this.finished = const [],
    this.topics = const [],
  });

  final List<ComicBanner> banners;
  final List<ComicSummary> recommendations;
  final List<ComicSummary> rankDay;
  final List<ComicSummary> rankWeek;
  final List<ComicSummary> rankMonth;
  final List<ComicSummary> hot;
  final List<ComicSummary> newest;
  final List<ComicSummary> finished;
  final List<ComicTopic> topics;
}

class ComicSortOption {
  const ComicSortOption({required this.id, required this.label});
  final String id;
  final String label;
}

class ComicFilterOptions {
  const ComicFilterOptions({
    this.themes = const [],
    this.tops = const [],
    this.orders = defaultOrders,
  });

  static const defaultOrders = [
    ComicSortOption(id: 'popular', label: '人气'),
    ComicSortOption(id: 'datetime_updated', label: '更新'),
  ];

  final List<ComicTheme> themes;
  final List<ComicTheme> tops;
  final List<ComicSortOption> orders;

  factory ComicFilterOptions.fromJson(Map<String, dynamic> json) {
    List<ComicTheme> list(String key) => _objects(json[key])
        .map(ComicTheme.fromJson)
        .where((theme) => theme.pathWord.isNotEmpty)
        .toList(growable: false);
    return ComicFilterOptions(
      themes: list('theme'),
      tops: list('top'),
      orders: defaultOrders,
    );
  }
}

class ComicDiscoverQuery {
  const ComicDiscoverQuery({
    this.ordering = 'popular',
    this.theme,
    this.top,
    this.page = 0,
    this.pageSize = 21,
  });

  final String ordering;
  final String? theme;
  final String? top;
  final int page;
  final int pageSize;

  int get offset => page * pageSize;

  ComicDiscoverQuery copyWith({
    String? ordering,
    String? theme,
    String? top,
    int? page,
    int? pageSize,
  }) => ComicDiscoverQuery(
    ordering: ordering ?? this.ordering,
    theme: theme ?? this.theme,
    top: top ?? this.top,
    page: page ?? this.page,
    pageSize: pageSize ?? this.pageSize,
  );
}

class ComicRankQuery {
  const ComicRankQuery({
    this.dateType = 'day',
    this.audienceType = 'male',
    this.page = 0,
    this.pageSize = 21,
  });

  final String dateType;
  final String audienceType;
  final int page;
  final int pageSize;
  int get offset => page * pageSize;
}

List<Map<String, dynamic>> _objects(Object? value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList(growable: false);
}

String? _label(Object? value) {
  if (value is Map) {
    final label = value['display']?.toString().trim() ?? '';
    return label.isEmpty ? null : label;
  }
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool _bool(Object? value) =>
    value == true || value == 1 || value?.toString() == 'true';
