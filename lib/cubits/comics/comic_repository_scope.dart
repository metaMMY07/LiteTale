import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/source_access_recovery.dart';

enum ComicReaderMode {
  verticalStrip('纵向条漫'),
  singlePageLtr('单页左→右'),
  singlePageRtl('单页右→左');

  const ComicReaderMode(this.label);
  final String label;
}

class ComicReaderSettings {
  const ComicReaderSettings({
    this.mode = ComicReaderMode.verticalStrip,
    this.reverseCatalog = false,
    this.keepScreenOn = false,
  });

  final ComicReaderMode mode;
  final bool reverseCatalog;
  final bool keepScreenOn;

  ComicReaderSettings copyWith({
    ComicReaderMode? mode,
    bool? reverseCatalog,
    bool? keepScreenOn,
  }) => ComicReaderSettings(
    mode: mode ?? this.mode,
    reverseCatalog: reverseCatalog ?? this.reverseCatalog,
    keepScreenOn: keepScreenOn ?? this.keepScreenOn,
  );
}

class AllComicShelfEntry {
  const AllComicShelfEntry({
    required this.sourceValue,
    required this.sourceLabel,
    required this.bookmark,
    this.repository,
  });

  final String sourceValue;
  final String sourceLabel;
  final ComicBookmark bookmark;
  final ComicRepository? repository;

  String get key =>
      'comic:${bookmark.comic.site.id}:${bookmark.comic.pathWord}';
}

class AllComicHistoryEntry {
  const AllComicHistoryEntry({
    required this.sourceValue,
    required this.sourceLabel,
    required this.progress,
    this.repository,
  });

  final String sourceValue;
  final String sourceLabel;
  final ComicProgress progress;
  final ComicRepository? repository;

  String get key => 'comic-history:${progress.site.id}:${progress.comicId}';
}

/// Shared coordinator for the CopyManga feature slice.
///
/// Allows tests to inject an in-memory [ComicRepository] while production lazily
/// opens the real platform-backed [ComicRepository.open] on first comic entry.
class ComicWorkspaceController {
  ComicWorkspaceController._();
  static final ComicWorkspaceController instance = ComicWorkspaceController._();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final ValueNotifier<bool> comicModeActive = ValueNotifier<bool>(false);
  final ValueNotifier<String> selectedSource = ValueNotifier<String>(
    'comics:copy',
  );
  final ValueNotifier<int> repositoryRevision = ValueNotifier<int>(0);
  int sourceSelectionGeneration = 0;
  final ValueNotifier<int> libraryRevision = ValueNotifier<int>(0);
  final ValueNotifier<ComicReaderSettings> readerSettings =
      ValueNotifier<ComicReaderSettings>(const ComicReaderSettings());

  final SourceSessionAuthority sessionAuthority = SourceSessionAuthority();
  final SourceSessionAuthority _copySessions = SourceSessionAuthority();
  Future<ComicRepository?> Function(String sourceValue)? sourceRepositoryOpener;
  Future<List<AllComicShelfEntry>> Function()? importedBookmarksLoader;
  Future<void> Function(String sourceValue, String comicId)?
  importedBookmarkRemover;
  Future<List<AllComicHistoryEntry>> Function()? importedHistoryLoader;
  Future<void> Function(String sourceValue, String comicId)?
  importedHistoryRemover;
  Future<void> Function(String sourceValue)? importedHistoryClearer;
  ComicRepository? _repository;
  ComicRepository? _copyRepository;
  Future<ComicRepository>? _opening;
  Future<ComicRepository>? _openingCopy;
  Future<void>? _loadingSettings;
  bool _settingsLoaded = false;
  bool Function(SourceAccessIssue issue)? _customValidity;

  ComicRepository? get repositoryIfOpen => _repository;

  /// Mixed library views must keep using Copy's own session even when another
  /// comic source is active. Imported covers use ComicCoverSources instead.
  ComicRepository? repositoryForSiteIfOpen(String siteId) {
    if (_repository?.config.site.id == siteId) return _repository;
    if (_copyRepository?.config.site.id == siteId) return _copyRepository;
    return null;
  }

  Future<File> _settingsFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/litetale_comics/reader_settings.json');
  }

  Future<void> ensureSettingsLoaded() {
    if (_settingsLoaded) return Future<void>.value();
    return _loadingSettings ??= _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final file = await _settingsFile();
      if (await file.exists()) {
        final raw = jsonDecode(await file.readAsString());
        if (raw is Map<String, dynamic>) {
          final modeName = raw['mode']?.toString();
          var mode = readerSettings.value.mode;
          if (modeName != null) {
            for (final item in ComicReaderMode.values) {
              if (item.name == modeName) {
                mode = item;
                break;
              }
            }
          }
          final reverse =
              raw['reverseCatalog'] is bool
                  ? raw['reverseCatalog'] as bool
                  : readerSettings.value.reverseCatalog;
          final keepScreen =
              raw['keepScreenOn'] is bool
                  ? raw['keepScreenOn'] as bool
                  : readerSettings.value.keepScreenOn;
          readerSettings.value = ComicReaderSettings(
            mode: mode,
            reverseCatalog: reverse,
            keepScreenOn: keepScreen,
          );
        }
      }
      _settingsLoaded = true;
    } catch (_) {
      // Keep in-memory defaults when app support storage is unavailable (e.g. unit tests).
    } finally {
      _loadingSettings = null;
    }
  }

  Future<ComicRepository> ensureRepository() {
    unawaited(ensureSettingsLoaded());
    final existing = _repository;
    if (existing != null) return Future<ComicRepository>.value(existing);
    return _opening ??= _openDefault();
  }

  /// Ensures CopyManga's own repository without replacing an active non-Copy
  /// source in [_repository].
  Future<ComicRepository> ensureCopyRepository() {
    unawaited(ensureSettingsLoaded());
    final existing = _copyRepository;
    if (existing != null) return Future<ComicRepository>.value(existing);
    return _openingCopy ??= _openCopyRepositoryOnly().whenComplete(() {
      _openingCopy = null;
    });
  }

  Future<ComicRepository> _openCopyRepositoryOnly() async {
    ComicRepository? copyRepo;
    final transport = ComicHttpTransport(
      sessionAuthority: _copySessions,
      sessionScope:
          () => SourceSessionScope(
            sourceId: ComicSite.copy.id,
            sourceRevision: 0,
            accountGeneration: copyRepo?.account.generation ?? 0,
          ),
    );
    final presenter = NavigatorSourceVerificationPresenter(
      navigatorKey: navigatorKey,
      sessionAuthority: _copySessions,
      isStillValid: (issue) {
        if (_customValidity?.call(issue) == false) return false;
        final repo = copyRepo;
        if (repo == null) return true;
        return issue.accountGeneration == repo.account.generation;
      },
    );
    final repo = await ComicRepository.open(
      transport: transport,
      verification: SourceVerificationBroker(
        presenter: presenter,
        sessionAuthority: _copySessions,
      ),
    );
    copyRepo = repo;
    final existing = _copyRepository;
    if (existing != null && !identical(existing, repo)) {
      unawaited(repo.close());
      return existing;
    }
    _copyRepository = repo;
    return repo;
  }

  Future<ComicRepository> _openDefault() async {
    try {
      final target = selectedSource.value;
      if (target != 'comics:copy') {
        final opened = await sourceRepositoryOpener?.call(target);
        if (opened != null) {
          if (_repository == null) {
            _repository = opened;
            libraryRevision.value++;
          }
          return _repository!;
        }
        selectedSource.value = 'comics:copy';
      }
      final repo = await ensureCopyRepository();
      if (_repository == null) {
        _repository = repo;
        libraryRevision.value++;
      }
      return _repository!;
    } finally {
      _opening = null;
    }
  }

  List<AllComicShelfEntry> peekOpenBookmarks() {
    final seenSites = <String>{};
    final byKey = <String, AllComicShelfEntry>{};

    void addRepo(ComicRepository repo) {
      final siteId = repo.config.site.id;
      final sourceValue = 'comics:$siteId';
      final sourceLabel = repo.config.site.displayName;
      seenSites.add(siteId);
      for (final bookmark in repo.bookmarks) {
        final entry = AllComicShelfEntry(
          sourceValue: sourceValue,
          sourceLabel: sourceLabel,
          bookmark: bookmark,
          repository: repo,
        );
        byKey[entry.key] = entry;
      }
    }

    if (_repository case final repo?) {
      addRepo(repo);
    }
    if (_copyRepository case final copyRepo?
        when !identical(copyRepo, _repository)) {
      addRepo(copyRepo);
    }
    final result =
        byKey.values.toList()..sort(
          (a, b) => b.bookmark.createdAt.compareTo(a.bookmark.createdAt),
        );
    return result;
  }

  Future<List<AllComicShelfEntry>> loadAllBookmarks() async {
    final seenSites = <String>{};
    final byKey = <String, AllComicShelfEntry>{};

    void addRepo(ComicRepository repo) {
      final siteId = repo.config.site.id;
      final sourceValue = 'comics:$siteId';
      final sourceLabel = repo.config.site.displayName;
      seenSites.add(siteId);
      for (final bookmark in repo.bookmarks) {
        final entry = AllComicShelfEntry(
          sourceValue: sourceValue,
          sourceLabel: sourceLabel,
          bookmark: bookmark,
          repository: repo,
        );
        byKey[entry.key] = entry;
      }
    }

    if (_repository case final repo?) {
      addRepo(repo);
    }
    if (_copyRepository case final copyRepo?
        when !identical(copyRepo, _repository)) {
      addRepo(copyRepo);
    }
    if (!seenSites.contains(ComicSite.copy.id)) {
      try {
        final store = await FileComicLibraryStore.open();
        final service = ComicLibraryService(store);
        await service.ensureLoaded();
        for (final bookmark in service.bookmarks) {
          final entry = AllComicShelfEntry(
            sourceValue: 'comics:${ComicSite.copy.id}',
            sourceLabel: ComicSite.copy.displayName,
            bookmark: bookmark,
          );
          byKey.putIfAbsent(entry.key, () => entry);
        }
      } catch (_) {
        // Ignore when app support storage is unavailable (e.g. unit tests).
      }
    }
    try {
      final imported =
          await importedBookmarksLoader?.call() ?? const <AllComicShelfEntry>[];
      for (final entry in imported) {
        if (!byKey.containsKey(entry.key) &&
            !seenSites.contains(entry.bookmark.comic.site.id)) {
          byKey[entry.key] = entry;
        }
      }
    } catch (_) {
      // Ignore when imported source metadata/storage is unavailable.
    }

    final result =
        byKey.values.toList()..sort(
          (a, b) => b.bookmark.createdAt.compareTo(a.bookmark.createdAt),
        );
    return result;
  }

  Future<void> removeBookmarkForSource(
    String sourceValue,
    String comicId,
  ) async {
    if (_repository != null &&
        'comics:${_repository!.config.site.id}' == sourceValue) {
      await _repository!.removeBookmark(comicId);
      notifyLibraryChanged();
      return;
    }
    if (sourceValue == 'comics:copy') {
      if (_copyRepository case final copyRepo?) {
        await copyRepo.removeBookmark(comicId);
      } else {
        final store = await FileComicLibraryStore.open();
        final service = ComicLibraryService(store);
        await service.ensureLoaded();
        await service.removeBookmark(comicId);
      }
      notifyLibraryChanged();
      return;
    }
    await importedBookmarkRemover?.call(sourceValue, comicId);
    notifyLibraryChanged();
  }

  List<AllComicHistoryEntry> peekOpenHistory() {
    final byKey = <String, AllComicHistoryEntry>{};

    void addRepo(ComicRepository repo) {
      final siteId = repo.config.site.id;
      final sourceValue = 'comics:$siteId';
      final sourceLabel = repo.config.site.displayName;
      for (final progress in repo.history) {
        final entry = AllComicHistoryEntry(
          sourceValue: sourceValue,
          sourceLabel: sourceLabel,
          progress: progress,
          repository: repo,
        );
        byKey[entry.key] = entry;
      }
    }

    if (_repository case final repo?) {
      addRepo(repo);
    }
    if (_copyRepository case final copyRepo?
        when !identical(copyRepo, _repository)) {
      addRepo(copyRepo);
    }
    final result =
        byKey.values.toList()..sort(
          (a, b) => b.progress.updatedAt.compareTo(a.progress.updatedAt),
        );
    return result;
  }

  Future<List<AllComicHistoryEntry>> loadAllHistory() async {
    final seenSites = <String>{};
    final byKey = <String, AllComicHistoryEntry>{};

    void addRepo(ComicRepository repo) {
      final siteId = repo.config.site.id;
      final sourceValue = 'comics:$siteId';
      final sourceLabel = repo.config.site.displayName;
      seenSites.add(siteId);
      for (final progress in repo.history) {
        final entry = AllComicHistoryEntry(
          sourceValue: sourceValue,
          sourceLabel: sourceLabel,
          progress: progress,
          repository: repo,
        );
        byKey[entry.key] = entry;
      }
    }

    if (_repository case final repo?) {
      addRepo(repo);
    }
    if (_copyRepository case final copyRepo?
        when !identical(copyRepo, _repository)) {
      addRepo(copyRepo);
    }
    if (!seenSites.contains(ComicSite.copy.id)) {
      try {
        final store = await FileComicLibraryStore.open();
        final service = ComicLibraryService(store);
        await service.ensureLoaded();
        for (final progress in service.history) {
          final entry = AllComicHistoryEntry(
            sourceValue: 'comics:${ComicSite.copy.id}',
            sourceLabel: ComicSite.copy.displayName,
            progress: progress,
          );
          byKey.putIfAbsent(entry.key, () => entry);
        }
      } catch (_) {
        // Ignore when app support storage is unavailable (e.g. unit tests).
      }
    }
    try {
      final imported =
          await importedHistoryLoader?.call() ?? const <AllComicHistoryEntry>[];
      for (final entry in imported) {
        if (!byKey.containsKey(entry.key) &&
            !seenSites.contains(entry.progress.site.id)) {
          byKey[entry.key] = entry;
        }
      }
    } catch (_) {
      // Ignore when imported source metadata/storage is unavailable.
    }

    final result =
        byKey.values.toList()..sort(
          (a, b) => b.progress.updatedAt.compareTo(a.progress.updatedAt),
        );
    return result;
  }

  Future<void> removeHistoryForSource(
    String sourceValue,
    String comicId,
  ) async {
    if (_repository != null &&
        'comics:${_repository!.config.site.id}' == sourceValue) {
      await _repository!.removeHistory(comicId);
      notifyLibraryChanged();
      return;
    }
    if (sourceValue == 'comics:copy') {
      if (_copyRepository case final copyRepo?) {
        await copyRepo.removeHistory(comicId);
      } else {
        final store = await FileComicLibraryStore.open();
        final service = ComicLibraryService(store);
        await service.ensureLoaded();
        await service.removeHistory(comicId);
      }
      notifyLibraryChanged();
      return;
    }
    await importedHistoryRemover?.call(sourceValue, comicId);
    notifyLibraryChanged();
  }

  Future<void> clearHistoryForSource(String sourceValue) async {
    if (_repository != null &&
        'comics:${_repository!.config.site.id}' == sourceValue) {
      await _repository!.clearHistory();
      notifyLibraryChanged();
      return;
    }
    if (sourceValue == 'comics:copy') {
      if (_copyRepository case final copyRepo?) {
        await copyRepo.clearHistory();
      } else {
        final store = await FileComicLibraryStore.open();
        final service = ComicLibraryService(store);
        await service.ensureLoaded();
        await service.clearHistory();
      }
      notifyLibraryChanged();
      return;
    }
    await importedHistoryClearer?.call(sourceValue);
    notifyLibraryChanged();
  }

  Future<void> clearAllComicHistory() async {
    var clearedCopy = false;
    if (_repository case final repo?) {
      if (repo.config.site == ComicSite.copy) clearedCopy = true;
      await repo.clearHistory();
    }
    if (_copyRepository case final copyRepo?
        when !identical(copyRepo, _repository)) {
      clearedCopy = true;
      await copyRepo.clearHistory();
    }
    if (!clearedCopy) {
      try {
        final store = await FileComicLibraryStore.open();
        final service = ComicLibraryService(store);
        await service.ensureLoaded();
        await service.clearHistory();
      } catch (_) {
        // Ignore when app support storage is unavailable (e.g. unit tests).
      }
    }
    try {
      await importedHistoryClearer?.call('all');
    } catch (_) {
      // Ignore when imported source storage is unavailable.
    }
    notifyLibraryChanged();
  }

  Future<ComicRepository?> openRepositoryForSource(String sourceValue) async {
    if (_repository != null &&
        'comics:${_repository!.config.site.id}' == sourceValue) {
      return _repository;
    }
    if (sourceValue == 'comics:copy') {
      return ensureCopyRepository();
    }
    return sourceRepositoryOpener?.call(sourceValue);
  }

  /// Replaces the shared repository for isolated UI/integration tests.
  void attachRepository(
    ComicRepository repository, {
    bool attachDefaultPresenter = true,
    bool Function(SourceAccessIssue issue)? isStillValid,
  }) {
    _opening = null;
    _repository = repository;
    repositoryRevision.value++;
    if (repository.config.site == ComicSite.copy) {
      _copyRepository = repository;
      _openingCopy = null;
    }
    _customValidity = isStillValid;
    if (attachDefaultPresenter && repository.verification.presenter == null) {
      repository.verification.presenter = NavigatorSourceVerificationPresenter(
        navigatorKey: navigatorKey,
        isStillValid: (issue) {
          if (_customValidity?.call(issue) == false) return false;
          return issue.accountGeneration == repository.account.generation;
        },
      );
    }
    libraryRevision.value++;
  }

  void notifyLibraryChanged() {
    libraryRevision.value++;
  }

  Future<void> selectCopySource() async {
    final generation = ++sourceSelectionGeneration;
    if (_repository?.config.site == ComicSite.copy) {
      selectedSource.value = 'comics:copy';
      setComicMode(true);
      return;
    }
    final repo = await ensureCopyRepository();
    if (generation != sourceSelectionGeneration) return;
    attachRepository(repo);
    selectedSource.value = 'comics:copy';
    setComicMode(true);
  }

  /// Invalidates active verification prompts and cached browser session grants
  /// for CopyManga when account authentication or scope changes.
  void invalidateCopySession() {
    _copySessions.invalidateSource(ComicSite.copy.id);
    final copyRepo = _copyRepository;
    if (copyRepo != null) {
      if (!identical(copyRepo.sessions, _copySessions)) {
        copyRepo.sessions.invalidateSource(ComicSite.copy.id);
      }
      copyRepo.verification.cancelAll();
      copyRepo.clearMemoryCaches();
      unawaited(copyRepo.clearSourceDiskCache());
    }
  }

  void setComicMode(bool active) {
    sourceSelectionGeneration++;
    if (comicModeActive.value == active) return;
    comicModeActive.value = active;
  }

  void updateReaderSettings(ComicReaderSettings next) {
    readerSettings.value = next;
    _settingsLoaded = true;
    unawaited(_persistSettings(next));
  }

  Future<void> _persistSettings(ComicReaderSettings next) async {
    try {
      final file = await _settingsFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'mode': next.mode.name,
          'reverseCatalog': next.reverseCatalog,
          'keepScreenOn': next.keepScreenOn,
        }),
      );
    } catch (_) {
      // Ignore storage errors in isolated widget tests without path_provider.
    }
  }

  Future<void> clearCaches() async {
    final repo = _repository;
    final copyRepo = _copyRepository;
    repo?.clearMemoryCaches();
    copyRepo?.clearMemoryCaches();
    notifyLibraryChanged();
  }

  Future<void> dispose() async {
    final repo = _repository;
    final copyRepo = _copyRepository;
    _repository = null;
    _copyRepository = null;
    _opening = null;
    _openingCopy = null;
    sessionAuthority.clear();
    if (repo != null) await repo.close();
    if (copyRepo != null && !identical(copyRepo, repo)) {
      await copyRepo.close();
    }
  }
}

/// Renders [builder] immediately when the shared [ComicRepository] is already
/// available, or opens it lazily while keeping loading and error states local.
class ComicRepositoryBuilder extends StatefulWidget {
  const ComicRepositoryBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, ComicRepository repository)
  builder;

  @override
  State<ComicRepositoryBuilder> createState() => _ComicRepositoryBuilderState();
}

class _ComicRepositoryBuilderState extends State<ComicRepositoryBuilder> {
  Future<ComicRepository>? _future;
  void _repositoryChanged() {
    if (!mounted) return;
    setState(() => _future = null);
  }

  void _ensureFuture() {
    final controller = ComicWorkspaceController.instance;
    if (controller.repositoryIfOpen == null) {
      _future ??= controller.ensureRepository();
    }
  }

  @override
  void initState() {
    super.initState();
    ComicWorkspaceController.instance.repositoryRevision.addListener(
      _repositoryChanged,
    );
    _ensureFuture();
  }

  @override
  void dispose() {
    ComicWorkspaceController.instance.repositoryRevision.removeListener(
      _repositoryChanged,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ComicWorkspaceController.instance;
    final openRepo = controller.repositoryIfOpen;
    if (openRepo != null) {
      return KeyedSubtree(
        key: ObjectKey(openRepo),
        child: widget.builder(context, openRepo),
      );
    }
    _ensureFuture();
    return FutureBuilder<ComicRepository>(
      future: _future,
      builder: (context, snapshot) {
        final repo = snapshot.data ?? controller.repositoryIfOpen;
        if (repo != null) {
          return KeyedSubtree(
            key: ObjectKey(repo),
            child: widget.builder(context, repo),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('拷贝漫画初始化失败：${snapshot.error}'),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    onPressed: () {
                      setState(() {
                        _future = controller.ensureRepository();
                      });
                    },
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          );
        }
        return const Center(child: CenteredLoadingIndicator());
      },
    );
  }
}
