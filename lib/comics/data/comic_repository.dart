import 'dart:async';
import 'package:wild/comics/data/comic_account_service.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/comics/data/comic_image_repository.dart';
import 'package:wild/comics/domain/comic_account.dart';
import 'package:wild/comics/domain/comic_comments.dart';
import 'package:wild/comics/domain/comic_library.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/network/copy_app_protocol.dart';
import 'package:wild/services/read_result_cache.dart';
import 'package:wild/services/source_access.dart';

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
  }) {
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
        );
    this.images =
        images ??
        ComicImageRepository(
          config: config,
          transport: transport,
          refreshPage: refreshImagePage,
          accountGeneration: () => account.generation,
        );
  }

  final ComicSourceConfig config;
  final ComicHttpTransport transport;
  final ComicLibraryService library;
  final ComicAccountService account;
  late final SourceVerificationBroker verification;
  late final ComicApi api;
  late final ComicImageRepository images;
  late final SourceSessionAuthority sessions;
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

  void clearMemoryCaches() {
    _details.clear();
    _chapters.clear();
    _filters.clear();
    _home.clear();
    _comments.clear();
    images.clear();
  }

  final _details = ReadResultCache<String, ComicDetail>(
    maxEntries: 48,
    maxWeight: 48,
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
    );
    if (libraryStore == null) await CopyAppProtocol.instance.prepareIdentity();
    await repository.ensureReady();
    return repository;
  }

  Future<void> ensureReady() async {
    await Future.wait([library.ensureLoaded(), account.ensureLoaded()]);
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

  /// A scoped, unexpired hit lets detail controls join the route's first frame.
  /// This never performs I/O or extends the cache lifetime.
  ComicDetail? peekDetail(String comicId) => _details.peek(_detailKey(comicId));

  Future<ComicDetail> detail(String comicId, {bool refresh = false}) {
    final key = _detailKey(comicId);
    if (refresh) _details.invalidate(key);
    return _details.getOrLoad(
      key,
      () => api.loadDetail(comicId, refresh: refresh),
    );
  }

  Future<ComicChapterPage> chapters(
    String comicId, {
    String group = 'default',
    int page = 0,
    int pageSize = 100,
  }) => api.loadChapters(comicId, group: group, page: page, pageSize: pageSize);

  Future<ComicChapterContent> chapter(
    String comicId,
    String chapterId, {
    bool refresh = false,
  }) {
    final key =
        '${config.site.name}|${config.revision}|${account.generation}|$comicId|$chapterId';
    if (refresh) _chapters.invalidate(key);
    return _chapters.getOrLoad(
      key,
      () => api.loadChapter(comicId, chapterId, refresh: refresh),
    );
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

  Future<bool> toggleBookmark(ComicDetail detail) =>
      library.toggleBookmark(detail.comic);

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

  Future<void> removeBookmark(String comicId) =>
      library.removeBookmark(comicId);
  Future<void> removeHistory(String comicId) => library.removeHistory(comicId);
  Future<void> clearHistory() => library.clearHistory();

  Future<ComicRemoteShelfPage> remoteShelf({int page = 0, int pageSize = 20}) =>
      account.remoteShelf(page: page, pageSize: pageSize);

  /// Explicit user action only; discovery and detail never call this.
  Future<void> setRemoteBookmark(ComicSummary comic, {required bool saved}) =>
      account.setRemoteBookmark(comic, saved: saved);

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    _details.clear();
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
