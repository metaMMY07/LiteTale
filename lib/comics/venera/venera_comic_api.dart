import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/domain/comic_comments.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/services/source_access.dart';

import 'venera_runtime.dart';

/// Adapts the Venera source contract to the existing detail/reader pipeline.
/// Chapter ids and source identity stay intact through history and bookmarks.
class VeneraComicApi extends ComicApi {
  VeneraComicApi({
    required this.runtime,
    required this.metadata,
    required super.config,
    required super.transport,
  });

  final VeneraRuntime runtime;
  final Map<String, dynamic> metadata;
  final _infos = <String, Map<String, dynamic>>{};
  final _catalogs = <String, List<ComicChapter>>{};
  int get _generation =>
      runtime.accountGeneration?.call() ?? runtime.settingsRevision;
  void clearSourceState() {
    _infos.clear();
    _catalogs.clear();
    _categoryOptionCache.clear();
  }

  @override
  bool get supportsChapterComments => metadata['chapterComments'] == true;
  @override
  bool get supportsRanking => false;
  @override
  bool get supportsTopics => false;
  @override
  Uri verificationPage({
    SourceAccessResource resource = SourceAccessResource.other,
    String? comicId,
    String? chapterId,
  }) => Uri.parse(runtime.baseUrl);

  ComicSummary summary(dynamic raw) {
    final m = Map<String, dynamic>.from(raw as Map);
    return ComicSummary(
      site: config.site,
      pathWord: '${m['id'] ?? ''}',
      title: '${m['title'] ?? ''}',
      coverUrl: '${m['cover'] ?? ''}',
      authors: [
        if ('${m['subtitle'] ?? m['subTitle'] ?? ''}'.isNotEmpty)
          ComicAuthor(name: '${m['subtitle'] ?? m['subTitle']}'),
      ],
    );
  }

  static int? _finiteInt(Object? value) {
    if (value is int) return value;
    if (value is num && value.isFinite) return value.toInt();
    return int.tryParse(value?.toString().trim() ?? '');
  }

  ComicListPage _page(dynamic result, int page, {int pageSize = 20}) {
    final safePage = page < 0 ? 0 : page;
    final safePageSize = pageSize < 1 ? 20 : pageSize;
    final m = result is Map ? result : const {};
    final raw =
        result is List ? result : (m['comics'] ?? m['items'] ?? const []);
    final list = raw is List ? raw : const [];
    final comics =
        list
            .whereType<Map>()
            .map(summary)
            .where((e) => e.pathWord.isNotEmpty && e.title.isNotEmpty)
            .toList();
    final max = _finiteInt(m['maxPage']);
    return ComicListPage(
      items: comics,
      offset: safePage * safePageSize,
      limit: safePageSize,
      total:
          max != null
              ? (safePage + 1 >= max
                  ? safePage * safePageSize + comics.length
                  : max * safePageSize)
              : (safePage * safePageSize +
                  comics.length +
                  (comics.isEmpty ? 0 : safePageSize)),
    );
  }

  Future<dynamic> explore(int index, {int page = 1}) async {
    final sections = metadata['explore'];
    if (sections is! List ||
        index < 0 ||
        index >= sections.length ||
        sections[index] is! Map) {
      throw const ComicException('此漫画源发现分区配置无效', kind: ComicFailureKind.parse);
    }
    final type = (sections[index] as Map)['type'];
    return runtime.call(
      'explore.$index.load',
      type == 'mixed'
          ? [page - 1]
          : type == 'singlePageWithMultiPart'
          ? [null]
          : [page],
    );
  }

  @override
  Future<ComicHomeFeed> loadHome() async {
    final sections = metadata['explore'];
    if (sections is! List || sections.isEmpty) return const ComicHomeFeed();
    final feed = <ComicFeedSection>[];
    void add(String title, dynamic raw, {String? more}) {
      if (raw is List) {
        final comics =
            raw
                .whereType<Map>()
                .where((e) => e['id'] != null)
                .map(summary)
                .toList();
        if (comics.isNotEmpty) {
          feed.add(
            ComicFeedSection(title: title, items: comics, viewMore: more),
          );
        }
      }
    }

    for (var index = 0; index < sections.length; index++) {
      final section = sections[index];
      if (section is! Map) continue;
      final sectionTitle = '${section['title'] ?? runtime.name}';
      final result = await explore(index);
      final payload =
          result is Map && result.containsKey('data') ? result['data'] : result;
      if (payload is Map && payload['comics'] is List) {
        add(sectionTitle, payload['comics']);
      } else if (payload is Map) {
        for (final e in payload.entries) {
          add('${e.key}', e.value);
        }
      } else if (payload is List) {
        for (final group in payload) {
          if (group is Map && group['comics'] is List) {
            add(
              '${group['title'] ?? runtime.name}',
              group['comics'],
              more: group['viewMore']?.toString(),
            );
          } else if (group is List) {
            add(sectionTitle, group);
          } else if (group is Map && group['id'] != null) {
            // multiPageComicList may return the list directly.
            add(sectionTitle, payload);
            break;
          }
        }
      }
    }
    return ComicHomeFeed(sections: feed);
  }

  List<ComicSourceOptionGroup> _groups(dynamic raw) {
    if (raw is! List) return const [];
    return [
      for (final indexed in raw.indexed)
        if (indexed.$2 is Map)
          ComicSourceOptionGroup(
            id: '${indexed.$1}',
            label: '${indexed.$2['label'] ?? '筛选'}',
            options: [
              if (indexed.$2['options'] is List)
                for (final option in indexed.$2['options'] as List)
                  ComicSortOption(
                    id: '$option'.split('-').first,
                    label:
                        '$option'.contains('-')
                            ? '$option'.substring('$option'.indexOf('-') + 1)
                            : '$option',
                  ),
            ],
            defaultValue: indexed.$2['default']?.toString(),
            showWhen:
                indexed.$2['showWhen'] is List
                    ? (indexed.$2['showWhen'] as List)
                        .map((v) => '$v')
                        .toList()
                    : null,
            notShowWhen:
                indexed.$2['notShowWhen'] is List
                    ? (indexed.$2['notShowWhen'] as List)
                        .map((v) => '$v')
                        .toList()
                    : const [],
          ),
    ];
  }
  List<dynamic> _optionValues(
    List<ComicSourceOptionGroup> groups,
    Map<String, String> selected,
  ) => [
    for (final group in groups)
      group.options.any((option) => option.id == selected[group.id])
          ? selected[group.id]
          : group.initialValue,
  ];
  @override
  List<ComicSourceOptionGroup> get searchOptionGroups =>
      _groups(metadata['searchOptions']);

  @override
  Future<ComicListPage> search(
    String query, {
    int page = 0,
    int pageSize = 20,
  }) => searchWithOptions(query, page: page, pageSize: pageSize);
  @override
  Future<ComicListPage> searchWithOptions(
    String query, {
    int page = 0,
    int pageSize = 20,
    Map<String, String> options = const {},
  }) async => _page(
    await runtime.call('search.load', [
      query,
      _optionValues(searchOptionGroups, options),
      page + 1,
    ]),
    page,
    pageSize: pageSize,
  );

  @override
  Future<ComicFilterOptions> loadFilterOptions() async {
    final rawCategory = metadata['category'];
    final category = rawCategory is Map ? rawCategory : const {};
    final rawParts = category['parts'];
    final themes = <ComicTheme>[];
    if (rawParts is List) {
      for (final part in rawParts) {
        if (part is! Map) continue;
        final categories = part['categories'];
        if (categories is! List) continue;
        final params = part['categoryParams'] is List
            ? part['categoryParams'] as List
            : null;
        for (var i = 0; i < categories.length; i++) {
          themes.add(
            ComicTheme(
              name: '${categories[i]}',
              pathWord:
                  '${params != null && i < params.length ? params[i] : categories[i]}',
            ),
          );
        }
      }
    }
    return ComicFilterOptions(
      themes: themes,
      orders: const [],
      sourceOptions: _groups(metadata['categoryOptions']),
    );
  }

  final _categoryOptionCache = <String, List<ComicSourceOptionGroup>>{};
  @override
  Future<List<ComicSourceOptionGroup>> loadSourceCategoryOptions(
    String? theme,
  ) async {
    if (metadata['categoryOptionLoader'] != true ||
        metadata['categoryOptions'] is List) {
      return _groups(metadata['categoryOptions']);
    }
    final filters = await loadFilterOptions();
    if (filters.themes.isEmpty) return const [];
    final selected = filters.themes.firstWhere(
      (t) => t.pathWord == theme,
      orElse: () => filters.themes.first,
    );
    final generation = _generation;
    final cached = _categoryOptionCache[selected.pathWord];
    if (cached != null) return cached;
    final groups = _groups(
      await runtime.call('categoryComics.optionLoader', [
        selected.name,
        selected.pathWord,
      ]),
    );
    if (generation != _generation) {
      throw const ComicException(
        '漫画源状态已变化，请重新加载',
        kind: ComicFailureKind.cancelled,
      );
    }
    if (_categoryOptionCache.length >= 64) {
      _categoryOptionCache.remove(_categoryOptionCache.keys.first);
    }
    return _categoryOptionCache[selected.pathWord] = groups;
  }

  @override
  Future<ComicListPage> discover(ComicDiscoverQuery query) async {
    final filters = await loadFilterOptions();
    if (filters.themes.isEmpty) throw const ComicException('此漫画源没有分类接口');
    final theme = filters.themes.firstWhere(
      (t) => t.pathWord == query.theme,
      orElse: () => filters.themes.first,
    );
    return _page(
      await runtime.call('categoryComics.load', [
        theme.name,
        theme.pathWord,
        _optionValues(
          await loadSourceCategoryOptions(theme.pathWord),
          query.sourceOptions,
        ),
        query.page + 1,
      ]),
      query.page,
      pageSize: query.pageSize,
    );
  }

  @override
  Future<List<ComicSummary>> rank(ComicRankQuery query) async {
    throw const ComicException('请在此漫画源的分类中查看排行');
  }

  @override
  Future<List<ComicTopic>> loadTopics({
    int page = 0,
    int pageSize = 18,
  }) async => const [];

  @override
  Future<ComicDetail> loadDetail(String comicId, {bool refresh = false}) async {
    final generation = _generation;
    final rawInfo = await runtime.call('comic.loadInfo', [comicId]);
    if (rawInfo is! Map) {
      throw const ComicException('此漫画源返回了无效的漫画详情', kind: ComicFailureKind.parse);
    }
    final info = Map<String, dynamic>.from(rawInfo);
    if (generation != _generation) {
      throw const ComicException(
        '漫画源状态已变化，请重新加载',
        kind: ComicFailureKind.cancelled,
      );
    }
    _infos[comicId] = info;
    if (_infos.length > 24) _infos.remove(_infos.keys.first);
    final raw = info['chapters'];
    final chapters = <ComicChapter>[];
    void append(Map<dynamic, dynamic> group, String id) {
      for (final e in group.entries) {
        chapters.add(
          ComicChapter(
            site: config.site,
            comicId: comicId,
            id: '${e.key}',
            groupId: id,
            index: chapters.length,
            name: '${e.value}',
          ),
        );
      }
    }

    if (raw is Map && raw.values.any((v) => v is Map)) {
      for (final e in raw.entries) {
        if (e.value is Map) append(e.value as Map, '${e.key}');
      }
    } else if (raw is Map) {
      append(raw, 'default');
    }
    if (chapters.isEmpty) {
      chapters.add(
        ComicChapter(
          site: config.site,
          comicId: comicId,
          id: comicId,
          groupId: 'default',
          index: 0,
          name: '第1话',
        ),
      );
    }
    _catalogs[comicId] = chapters;
    if (_catalogs.length > 24) _catalogs.remove(_catalogs.keys.first);
    final groups = <String, ComicGroup>{};
    for (final c in chapters) {
      groups[c.groupId] = ComicGroup(
        pathWord: c.groupId,
        name: c.groupId == 'default' ? '目录' : c.groupId,
        count: chapters.where((e) => e.groupId == c.groupId).length,
      );
    }
    final tags = info['tags'] is Map ? info['tags'] as Map : const {};
    final authors = tags['作者'] ?? tags['Author'] ?? [info['subtitle'] ?? ''];
    final labels = tags['标签'] ?? tags['Tag'] ?? const [];
    return ComicDetail(
      comic: ComicSummary(
        site: config.site,
        pathWord: comicId,
        title: '${info['title'] ?? ''}',
        coverUrl: '${info['cover'] ?? ''}',
        authors: [
          for (final a in _asList(authors))
            if ('$a'.isNotEmpty) ComicAuthor(name: '$a'),
        ],
        themes: [
          for (final t in _asList(labels))
            ComicTheme(name: '$t', pathWord: '$t'),
        ],
        updatedAt: '${info['updateTime'] ?? ''}',
      ),
      brief: '${info['description'] ?? ''}',
      groups: groups,
    );
  }

  List<dynamic> _asList(dynamic value) =>
      value is List ? value : (value == null ? const [] : [value]);

  @override
  Future<ComicChapterPage> loadChapters(
    String comicId, {
    String group = 'default',
    int page = 0,
    int pageSize = 100,
  }) async {
    if (!_catalogs.containsKey(comicId)) await loadDetail(comicId);
    final cached = _catalogs[comicId];
    if (cached == null) {
      throw const ComicException(
        '漫画源状态已变化，请重新加载',
        kind: ComicFailureKind.cancelled,
      );
    }
    final all = cached.where((e) => e.groupId == group).toList();
    return ComicChapterPage(
      items: all.skip(page * pageSize).take(pageSize).toList(),
      total: all.length,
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
    var chapters = _catalogs[comicId];
    if (refresh ||
        chapters == null ||
        !chapters.any((e) => e.id == chapterId)) {
      await loadDetail(comicId, refresh: refresh);
      chapters = _catalogs[comicId];
    }
    if (chapters == null) {
      throw const ComicException(
        '漫画源状态已变化，请重新加载',
        kind: ComicFailureKind.cancelled,
      );
    }
    final index = chapters.indexWhere((e) => e.id == chapterId);
    if (index < 0) throw const ComicException('此漫画源目录中未找到该话');
    final result = await runtime.call('comic.loadEp', [comicId, chapterId]);
    if (result is! Map) {
      throw const ComicException('此漫画源未返回有效章节数据', kind: ComicFailureKind.parse);
    }
    final urls = result['images'];
    if (urls is! List || urls.isEmpty) {
      throw const ComicException('此漫画源未返回本话图页');
    }
    final pages = <ComicImage>[];
    for (var i = 0; i < urls.length; i++) {
      final rawUrl = urls[i]?.toString().trim() ?? '';
      if (rawUrl.isEmpty) {
        throw const ComicException('此漫画源未返回有效图页地址');
      }
      pages.add(
        ComicImage(
          site: config.site,
          comicId: comicId,
          chapterId: chapterId,
          index: i,
          url: rawUrl,
          headers: {'Referer': '${runtime.baseUrl}/'},
        ),
      );
    }
    return ComicChapterContent(
      chapter: chapters[index],
      pages: pages,
      prevId: index > 0 ? chapters[index - 1].id : '',
      nextId: index + 1 < chapters.length ? chapters[index + 1].id : '',
    );
  }

  @override
  Future<ComicChapterCommentsPage> loadChapterComments(
    String comicId,
    String chapterId, {
    int offset = 0,
    int pageSize = 10,
  }) async {
    if (!supportsChapterComments) throw const ComicException('此漫画源未提供按话评论');
    final safePageSize = pageSize < 1 ? 10 : pageSize;
    final safeOffset = offset < 0 ? 0 : offset;
    final page = safeOffset ~/ safePageSize;
    final result = await runtime.call('comic.loadChapterComments', [
      comicId,
      chapterId,
      page + 1,
      null,
    ]);
    if (result is! Map) {
      throw const ComicException('此漫画源返回了无效评论数据', kind: ComicFailureKind.parse);
    }
    final raw = result['comments'] is List ? result['comments'] as List : const [];
    final comments = [
      for (final c in raw.whereType<Map>())
        ComicChapterComment(
          id: '${c['id'] ?? ''}',
          text: '${c['content'] ?? ''}',
          userName: '${c['userName'] ?? ''}',
          createdAt: '${c['time'] ?? ''}',
        ),
    ];
    final max = _finiteInt(result['maxPage']) ?? page + 1;
    return ComicChapterCommentsPage(
      chapterId: chapterId,
      items: comments,
      total:
          page + 1 >= max
              ? safeOffset + comments.length
              : (safeOffset + comments.length + safePageSize),
      offset: safeOffset,
    );
  }
}
