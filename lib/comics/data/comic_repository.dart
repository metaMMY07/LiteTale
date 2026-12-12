import 'dart:async';
import 'package:wild/comics/data/comic_account_service.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/data/comic_image_repository.dart';
import 'package:wild/comics/domain/comic_account.dart';
import 'package:wild/comics/domain/comic_comments.dart';
import 'package:wild/comics/domain/comic_library.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/network/comic_network_settings.dart';
import 'package:wild/comics/network/copy_app_protocol.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/read_result_cache.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/services/source_cache_store.dart';

/// The core service Neon binds to. Every method returns real network or local
/// state; there are no UI-only stubs.
class ComicRepository {
  ComicRepository({
    required this.config,
    required this.transport,
    required this.library,
    required this.account,
    SourceVerificationBroker? verification,
    ComicApi? api,
    ComicImageRepository? images,
    SourceSessionAuthority? sessionAuthority,
    SourceCacheStore? diskCache,
    ComicNetworkSettings? networkSettings,
  }) : _diskCache = diskCache ?? SourceCacheStore.instance {
    ComicSourceConfig.register(config);
    final broker =
        verification ?? account.verification ?? SourceVerificationBroker();
    this.verification = broker;
    final authority =
        sessionAuthority ??
        transport.sessionAuthority ??
        broker.sessionAuthority ??
        SourceSessionAuthority();
    sessions = authority;
    broker.sessionAuthority = authority;
    transport.sessionAuthority = authority;
    transport.sessionScope ??=
        () => SourceSessionScope(
          sourceId: config.site.id,
          sourceRevision: config.sourceRevision,
          accountGeneration: account.generation,
        );
    this.api =
        api ??
        ComicApi(
          config: config,
          transport: transport,
          verification: broker,
          accountGeneration: () => account.generation,
          readerBases:
              networkSettings == null
                  ? null
                  : () => networkSettings.readerBases,
          readerNetworkRevision:
              networkSettings == null
                  ? null
                  : () => networkSettings.networkRevision,
        );
    this.images =
        images ??
        ComicImageRepository(
          config: config,
          transport: transport,
          refreshPage: refreshImagePage,
          accountGeneration: () => account.generation,
          diskCache: _diskCache,
          diskScope: () => diskCacheScope,
        );
    _lastAuthGeneration = account.generation;
    _lastDetailsClearEpoch = _diskCache?.detailsClearEpoch ?? 0;
    _lastChaptersClearEpoch = _diskCache?.chaptersClearEpoch ?? 0;
    _lastImagesClearEpoch = _diskCache?.imagesClearEpoch ?? 0;
  }

  final ComicSourceConfig config;
  final ComicHttpTransport transport;
  final ComicLibraryService library;
  final ComicAccountService account;
  final SourceCacheStore? _diskCache;
  late final SourceVerificationBroker verification;
  late final ComicApi api;
  late final ComicImageRepository images;
  late final SourceSessionAuthority sessions;
  int _lastAuthGeneration = 0;
  int _lastDetailsClearEpoch = 0;
  int _lastChaptersClearEpoch = 0;
  int _lastImagesClearEpoch = 0;
  int _retainers = 0;
  bool _retired = false;
  Future<void> Function()? _afterRetire;
  Completer<void>? _retirement;
  Future<void>? _closing;
  Future<void>? _retiring;
  void retain() {
    if (_retired) throw const ComicException('此漫画源已更新或移除，请从发现页重新打开');
    _retainers++;
  }

  void release() {
    if (_retainers > 0) _retainers--;
    if (_retired && _retainers == 0) unawaited(_finishRetirement());
  }

  Future<void> retire({Future<void> Function()? afterClose}) {
    _retired = true;
    _afterRetire ??= afterClose;
    _retirement ??= Completer<void>();
    if (_retainers == 0) unawaited(_finishRetirement());
    return _retirement!.future;
  }

  Future<void> _finishRetirement() async {
    if (_retiring != null) return _retiring;
    _retiring = _retireOnce();
    return _retiring;
  }

  Future<void> _retireOnce() async {
    final done = _retirement;
    if (done == null || done.isCompleted) return;
    try {
      await close();
      await _afterRetire?.call();
      if (!done.isCompleted) done.complete();
    } catch (e, s) {
      if (!done.isCompleted) done.completeError(e, s);
    }
  }

  String get diskCacheScope {
    final acct = account.account;
    final authPart =
        account.isLoggedIn
            ? 'auth:${acct?.userId.isNotEmpty == true ? acct!.userId : (acct?.username ?? '')}'
            : 'anon';
    return '${config.sourceRevision}|${config.apiBase}|$authPart';
  }

  void _syncCacheState() {
    final authGen = account.generation;
    if (authGen != _lastAuthGeneration) {
      _lastAuthGeneration = authGen;
      clearMemoryCaches();
      final store = _diskCache;
      if (store != null && store.isInitialized) {
        unawaited(store.clearComicSource(config.site.id));
      }
    }
    final store = _diskCache;
    if (store == null) return;
    if (store.detailsClearEpoch != _lastDetailsClearEpoch) {
      _lastDetailsClearEpoch = store.detailsClearEpoch;
      _details.clear();
      _chapterPages.clear();
    }
    if (store.chaptersClearEpoch != _lastChaptersClearEpoch) {
      _lastChaptersClearEpoch = store.chaptersClearEpoch;
      _chapters.clear();
    }
    if (store.imagesClearEpoch != _lastImagesClearEpoch) {
      _lastImagesClearEpoch = store.imagesClearEpoch;
      images.clear();
    }
  }

  void clearMemoryCaches() {
    _details.clear();
    _chapterPages.clear();
    _chapters.clear();
    _filters.clear();
    _home.clear();
    _comments.clear();
    images.clear();
  }

  Future<void> clearSourceDiskCache() async {
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      await store.clearComicSource(config.site.id);
    }
  }

  final _details = ReadResultCache<String, ComicDetail>(
    maxEntries: 48,
    maxWeight: 48,
    ttl: const Duration(minutes: 30),
    weightOf: (_) => 1,
  );
  final _chapterPages = ReadResultCache<String, ComicChapterPage>(
    maxEntries: 96,
    maxWeight: 96,
    ttl: const Duration(minutes: 30),
    weightOf: (_) => 1,
  );
  final _chapters = ReadResultCache<String, ComicChapterContent>(
    maxEntries: 32,
    maxWeight: 64,
    ttl: const Duration(hours: 1),
    weightOf: (content) => 1 + content.pages.length,
  );
  final _filters = ReadResultCache<String, ComicFilterOptions>(
    maxEntries: 1,
    maxWeight: 1,
    ttl: const Duration(minutes: 15),
    weightOf: (_) => 1,
  );
  final _home = ReadResultCache<String, ComicHomeFeed>(
    maxEntries: 1,
    maxWeight: 1,
    ttl: const Duration(minutes: 2),
    weightOf: (_) => 1,
  );
  final _comments = ReadResultCache<String, ComicChapterCommentsPage>(
    maxEntries: 24,
    maxWeight: 512 * 1024,
    ttl: const Duration(minutes: 2),
    weightOf:
        (page) =>
            1 +
            page.items.fold<int>(
              0,
              (n, comment) => n + comment.text.length * 2 + 128,
            ),
  );

  static Future<ComicRepository> open({
    ComicSourceConfig config = ComicSourceConfig.copy,
    ComicAccountStore? accountStore,
    ComicLibraryStore? libraryStore,
    ComicHttpTransport? transport,
    SourceVerificationBroker? verification,
    SourceSessionAuthority? sessionAuthority,
    ComicNetworkSettings? networkSettings,
  }) async {
    final broker = verification ?? SourceVerificationBroker();
    final http = transport ?? ComicHttpTransport();
    final library = ComicLibraryService(
      libraryStore ?? await FileComicLibraryStore.open(),
    );
    final account = ComicAccountService(
      config: config,
      transport: http,
      store: accountStore ?? SecureComicAccountStore(),
      verification: broker,
    );
    final repository = ComicRepository(
      config: config,
      transport: http,
      library: library,
      account: account,
      verification: broker,
      sessionAuthority: sessionAuthority,
      networkSettings: networkSettings,
    );
    if (libraryStore == null) await CopyAppProtocol.instance.prepareIdentity();
    await repository.ensureReady();
    return repository;
  }

  Future<void> ensureReady() async {
    await Future.wait([library.ensureLoaded(), account.ensureLoaded()]);
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      unawaited(
        store.syncComicShelfBooks(
          config.site.id,
          library.bookmarks
              .where((b) => b.comic.site == config.site)
              .map((b) => b.comic.pathWord),
        ),
      );
    }
  }

  Future<ComicHomeFeed> home({bool refresh = false}) {
    if (refresh) _home.clear();
    return _home.getOrLoad(
      '${config.site.name}|${config.revision}|${account.generation}|home',
      api.loadHome,
    );
  }

  Future<ComicFilterOptions> filters({bool refresh = false}) {
    if (refresh) _filters.clear();
    return _filters.getOrLoad(
      '${config.site.name}|${config.revision}|${account.generation}|filters',
      api.loadFilterOptions,
    );
  }

  Future<ComicFilterOptions> categoryFilters(String? theme) async {
    final base = await filters();
    final dynamicOptions = await api.loadSourceCategoryOptions(theme);
    return ComicFilterOptions(
      themes: base.themes,
      tops: base.tops,
      orders: base.orders,
      sourceOptions:
          dynamicOptions.isEmpty ? base.sourceOptions : dynamicOptions,
    );
  }

  Future<ComicListPage> discover(ComicDiscoverQuery query) =>
      api.discover(query);

  Future<ComicListPage> search(
    String query, {
    int page = 0,
    int pageSize = 20,
    Map<String, String> options = const {},
  }) => api.searchWithOptions(
    query,
    page: page,
    pageSize: pageSize,
    options: options,
  );

  Future<List<ComicSummary>> rank(ComicRankQuery query) => api.rank(query);

  Future<List<ComicTopic>> topics({int page = 0, int pageSize = 18}) =>
      api.loadTopics(page: page, pageSize: pageSize);

  Future<ComicListPage> topicComics(
    String topicId, {
    int page = 0,
    int pageSize = 20,
  }) => api.loadTopicComics(topicId, page: page, pageSize: pageSize);

  String _detailKey(String comicId) =>
      '${config.site.name}|${config.revision}|${account.generation}|$comicId';

  String _chapterPageKey(
    String comicId,
    String group,
    int page,
    int pageSize, {
    int? generation,
  }) =>
      '${config.site.name}|${config.revision}|${generation ?? account.generation}|$comicId|$group|$page|$pageSize';

  String _chapterKey(String comicId, String chapterId, {int? generation}) =>
      '${config.site.name}|${config.revision}|${generation ?? account.generation}|$comicId|$chapterId';

  /// A scoped, unexpired hit lets detail controls join the route's first frame.
  /// This never performs I/O or extends the cache lifetime.
  ComicDetail? peekDetail(String comicId) => peekDetailBundle(comicId)?.detail;

  void _hydrateCatalogPages(
    String comicId,
    Map<String, ComicChapterPage> pages, {
    int? generation,
  }) {
    for (final entry in pages.entries) {
      final request = ComicDetailCacheBundle.parsePageKey(entry.key);
      if (request == null) continue;
      _chapterPages.put(
        _chapterPageKey(
          comicId,
          request.group,
          request.page,
          request.pageSize,
          generation: generation,
        ),
        entry.value,
      );
    }
  }

  /// Synchronously hydrates detail and any already-cached catalog pages from
  /// RAM or disk for the current session scope.
  ComicDetailCacheBundle? peekDetailBundle(String comicId) {
    _syncCacheState();
    final key = _detailKey(comicId);
    final ramDetail = _details.peek(key);
    final store = _diskCache;
    if (ramDetail != null) {
      final pages = <String, ComicChapterPage>{};
      for (final groupKey in ramDetail.groups.keys) {
        for (var page = 0; page < 50; page++) {
          final cachedPage = _chapterPages.peek(
            _chapterPageKey(comicId, groupKey, page, 100),
          );
          if (cachedPage == null) break;
          pages[ComicDetailCacheBundle.pageKey(groupKey, page, 100)] =
              cachedPage;
        }
      }
      if (pages.isEmpty && store != null && store.isInitialized) {
        final diskBundle = store.readComicDetailBundleSync(
          siteId: config.site.id,
          scope: diskCacheScope,
          comicId: comicId,
          site: config.site,
        );
        if (diskBundle != null) {
          _hydrateCatalogPages(comicId, diskBundle.chapterPages);
          pages.addAll(diskBundle.chapterPages);
        }
      }
      return ComicDetailCacheBundle(detail: ramDetail, chapterPages: pages);
    }
    if (store != null && store.isInitialized) {
      final diskBundle = store.readComicDetailBundleSync(
        siteId: config.site.id,
        scope: diskCacheScope,
        comicId: comicId,
        site: config.site,
      );
      if (diskBundle != null) {
        _details.put(key, diskBundle.detail);
        _hydrateCatalogPages(comicId, diskBundle.chapterPages);
        return diskBundle;
      }
    }
    return null;
  }

  Future<ComicDetail> detail(String comicId, {bool refresh = false}) {
    _syncCacheState();
    final gen = account.generation;
    final scope = diskCacheScope;
    final key = _detailKey(comicId);
    final store = _diskCache;
    if (refresh) {
      _details.invalidate(key);
      _chapterPages.invalidateWhere(
        (k) => k.startsWith(
          '${config.site.name}|${config.revision}|$gen|$comicId|',
        ),
      );
      if (store != null && store.isInitialized) {
        unawaited(
          store.removeComicDetail(
            siteId: config.site.id,
            scope: scope,
            comicId: comicId,
          ),
        );
      }
    }
    return _details.getOrLoad(key, () async {
      if (!refresh && store != null && store.isInitialized) {
        final bundle = await store.readComicDetailBundle(
          siteId: config.site.id,
          scope: scope,
          comicId: comicId,
          site: config.site,
        );
        ReadRequest.current?.check();
        if (bundle != null && account.generation == gen) {
          _hydrateCatalogPages(comicId, bundle.chapterPages, generation: gen);
          return bundle.detail;
        }
      }
      final loaded = await api.loadDetail(comicId, refresh: refresh);
      ReadRequest.current?.check();
      if (store != null && store.isInitialized && account.generation == gen) {
        await store.writeComicDetail(
          siteId: config.site.id,
          scope: scope,
          comicId: comicId,
          detail: loaded,
        );
      }
      return loaded;
    });
  }

  Future<ComicChapterPage> chapters(
    String comicId, {
    String group = 'default',
    int page = 0,
    int pageSize = 100,
    bool refresh = false,
  }) {
    _syncCacheState();
    final gen = account.generation;
    final scope = diskCacheScope;
    final key = _chapterPageKey(
      comicId,
      group,
      page,
      pageSize,
      generation: gen,
    );
    final store = _diskCache;
    if (refresh) _chapterPages.invalidate(key);
    return _chapterPages.getOrLoad(key, () async {
      if (!refresh && store != null && store.isInitialized) {
        final bundle = await store.readComicDetailBundle(
          siteId: config.site.id,
          scope: scope,
          comicId: comicId,
          site: config.site,
        );
        ReadRequest.current?.check();
        final cachedPage =
            bundle?.chapterPages[ComicDetailCacheBundle.pageKey(
              group,
              page,
              pageSize,
            )];
        if (cachedPage != null && account.generation == gen) {
          return cachedPage;
        }
      }
      final loaded = await api.loadChapters(
        comicId,
        group: group,
        page: page,
        pageSize: pageSize,
      );
      ReadRequest.current?.check();
      if (store != null &&
          store.isInitialized &&
          account.generation == gen &&
          (loaded.items.isNotEmpty || loaded.total == 0)) {
        await store.writeComicChapterPage(
          siteId: config.site.id,
          scope: scope,
          comicId: comicId,
          site: config.site,
          group: group,
          page: page,
          pageSize: pageSize,
          chapterPage: loaded,
          fallbackDetail: _details.peek(_detailKey(comicId)),
        );
      }
      return loaded;
    });
  }

  /// Restore enough catalog for the saved chapter and its next neighbour,
  /// including sources that cap their own page size below the requested size.
  Future<List<ComicChapter>> catalogForResume(
    String comicId, {
    required String chapterId,
    String group = 'default',
    bool Function()? isStillCurrent,
  }) async {
    final items = <ComicChapter>[];
    final seen = <String>{};
    for (var page = 0; ; page++) {
      final batch = await chapters(comicId, group: group, page: page);
      ReadRequest.current?.check();
      if (isStillCurrent?.call() == false) throw const ReadCancelled();
      final before = items.length;
      items.addAll(batch.items.where((chapter) => seen.add(chapter.id)));
      final index = items.indexWhere((chapter) => chapter.id == chapterId);
      if (!batch.hasMore ||
          (index >= 0 && index + 1 < items.length) ||
          items.length == before) {
        return items;
      }
    }
  }

  ComicChapterContent? peekChapter(String comicId, String chapterId) {
    _syncCacheState();
    return _chapters.peek(_chapterKey(comicId, chapterId));
  }

  bool hasCachedChapter(String comicId, String chapterId) {
    _syncCacheState();
    if (_chapters.peek(_chapterKey(comicId, chapterId)) != null) return true;
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      return store.hasComicChapterSync(
        siteId: config.site.id,
        scope: diskCacheScope,
        comicId: comicId,
        chapterId: chapterId,
      );
    }
    return false;
  }

  Future<ComicChapterContent> chapter(
    String comicId,
    String chapterId, {
    bool refresh = false,
    bool isPrefetch = false,
  }) {
    _syncCacheState();
    final gen = account.generation;
    final scope = diskCacheScope;
    final key = _chapterKey(comicId, chapterId, generation: gen);
    final store = _diskCache;
    if (!isPrefetch) {
      touchRecentComic(comicId);
    }
    if (refresh) {
      _chapters.invalidate(key);
      if (store != null && store.isInitialized) {
        unawaited(
          store.removeComicChapter(
            siteId: config.site.id,
            scope: scope,
            comicId: comicId,
            chapterId: chapterId,
          ),
        );
      }
    }
    return _chapters.getOrLoad(key, () async {
      if (!refresh && store != null && store.isInitialized) {
        final cached = await store.readComicChapter(
          siteId: config.site.id,
          scope: scope,
          comicId: comicId,
          chapterId: chapterId,
          site: config.site,
        );
        ReadRequest.current?.check();
        if (cached != null &&
            cached.isComplete &&
            cached.pages.isNotEmpty &&
            account.generation == gen) {
          return cached;
        }
      }
      final loaded = await api.loadChapter(
        comicId,
        chapterId,
        refresh: refresh,
      );
      ReadRequest.current?.check();
      if (store != null &&
          store.isInitialized &&
          loaded.isComplete &&
          loaded.pages.isNotEmpty &&
          account.generation == gen) {
        await store.writeComicChapter(
          siteId: config.site.id,
          scope: scope,
          comicId: comicId,
          chapterId: chapterId,
          content: loaded,
        );
      }
      return loaded;
    });
  }

  Future<void> invalidateChapterImages(String comicId, String chapterId) =>
      images.invalidateChapter(comicId, chapterId);

  void touchRecentComic(String comicId) {
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      unawaited(
        store.touchRecentBook(
          SourceCacheStore.comicBookKey(config.site.id, comicId),
        ),
      );
    }
  }

  void updateReadingWindow(String comicId, List<String> chapterIds) {
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      unawaited(
        store.updateReadingWindow(
          SourceCacheStore.comicBookKey(config.site.id, comicId),
          chapterIds,
        ),
      );
    }
  }

  Future<ComicChapterCommentsPage> chapterComments(
    String comicId,
    String chapterId, {
    int offset = 0,
    bool refresh = false,
  }) {
    final key =
        '${config.site.name}|${config.revision}|${account.generation}|$comicId|$chapterId|$offset';
    if (refresh) _comments.invalidate(key);
    return _comments.getOrLoad(
      key,
      () => api.loadChapterComments(comicId, chapterId, offset: offset),
    );
  }

  /// Reloads the chapter to obtain fresh signed image URLs and maps the stable
  /// page index back into the new chapter. A missing index is a content error,
  /// not a silent page reorder.
  Future<ComicImage> refreshImagePage(ComicImage page) async {
    final content = await chapter(page.comicId, page.chapterId, refresh: true);
    for (final candidate in content.pages) {
      if (candidate.index == page.index) return candidate;
    }
    throw ComicException(
      '刷新后未找到第 ${page.index + 1} 页图片。',
      kind: ComicFailureKind.parse,
    );
  }

  Future<ComicImageBytes> image(ComicImage page, {bool forceRefresh = false}) =>
      images.load(page, forceRefresh: forceRefresh);

  Future<bool> toggleBookmark(ComicDetail detail) async {
    final saved = await library.toggleBookmark(detail.comic);
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      final bookKey = SourceCacheStore.comicBookKey(
        config.site.id,
        detail.comic.pathWord,
      );
      if (saved) {
        unawaited(store.pinShelfBook(bookKey));
      } else {
        unawaited(store.unpinShelfBook(bookKey));
      }
    }
    return saved;
  }

  Future<bool> isBookmarked(String comicId) async {
    await library.ensureLoaded();
    return library.bookmarkFor(comicId) != null;
  }

  bool isPageBookmarked(String comicId, String chapterId, int pageIndex) =>
      library.pageBookmarkFor(config.site, comicId, chapterId, pageIndex) !=
      null;

  List<ComicPageBookmark> pageBookmarks(String comicId) =>
      library.pageBookmarksFor(config.site, comicId);

  Future<bool> togglePageBookmark(ComicProgress location) =>
      library.togglePageBookmark(location);

  List<ComicBookmark> get bookmarks => library.bookmarks;
  List<ComicProgress> get history => library.history;
  ComicProgress? get continueReading => library.continueReading;

  Future<void> saveProgress(ComicProgress progress) =>
      library.recordProgress(progress);

  /// Builds the exact local progress record from a loaded detail/chapter. UI
  /// should call this only after a real page change so source/account switches
  /// cannot write a stale page.
  ComicProgress progressFor({
    required ComicDetail detail,
    required ComicChapterContent content,
    required int pageIndex,
  }) {
    final count = content.pages.length;
    final safeIndex = count <= 0 ? pageIndex : pageIndex.clamp(0, count - 1);
    return ComicProgress(
      site: detail.comic.site,
      comicId: detail.comic.pathWord,
      comicTitle: detail.comic.title,
      coverUrl: detail.comic.coverUrl,
      chapterId: content.chapter.id,
      chapterName: content.chapter.name,
      groupId: content.chapter.groupId,
      pageIndex: safeIndex,
      pageCount: count,
      updatedAt: DateTime.now(),
      isLong: content.isLong,
    );
  }

  Future<void> removeBookmark(String comicId) async {
    await library.removeBookmark(comicId);
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      unawaited(
        store.unpinShelfBook(
          SourceCacheStore.comicBookKey(config.site.id, comicId),
        ),
      );
    }
  }

  Future<void> removeHistory(String comicId) async {
    await library.removeHistory(comicId);
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      unawaited(
        store.forgetRecentBook(
          SourceCacheStore.comicBookKey(config.site.id, comicId),
        ),
      );
    }
  }

  Future<void> clearHistory() async {
    final removedIds =
        library.history
            .where((entry) => entry.site == config.site)
            .map((entry) => entry.comicId)
            .toSet();
    await library.clearHistory();
    final store = _diskCache;
    if (store != null && store.isInitialized) {
      for (final comicId in removedIds) {
        unawaited(
          store.forgetRecentBook(
            SourceCacheStore.comicBookKey(config.site.id, comicId),
          ),
        );
      }
    }
  }

  Future<ComicRemoteShelfPage> remoteShelf({int page = 0, int pageSize = 20}) =>
      account.remoteShelf(page: page, pageSize: pageSize);

  /// Explicit user action only; discovery and detail never call this.
  Future<void> setRemoteBookmark(ComicSummary comic, {required bool saved}) =>
      account.setRemoteBookmark(comic, saved: saved);

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    _details.clear();
    _chapterPages.clear();
    _chapters.clear();
    _filters.clear();
    _home.clear();
    _comments.clear();
    images.clear();
    sessions.invalidateScope(
      SourceSessionScope(
        sourceId: config.site.id,
        sourceRevision: config.sourceRevision,
        accountGeneration: account.generation,
      ),
    );
    verification.cancelAll();
    await library.close();
  }
}
