import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/services/read_request.dart';

class ComicPageImageState {
  const ComicPageImageState({
    this.data,
    this.loading = false,
    this.error,
    this.issue,
  });

  final ComicImageBytes? data;
  final bool loading;
  final Object? error;
  final SourceAccessIssue? issue;
}

class ComicReaderState {
  const ComicReaderState({
    this.loading = false,
    this.content,
    this.pageIndex = 0,
    this.pages = const {},
    this.error,
    this.prefetchPausedIssue,
  });

  final bool loading;
  final ComicChapterContent? content;
  final int pageIndex;
  final Map<int, ComicPageImageState> pages;
  final Object? error;
  final SourceAccessIssue? prefetchPausedIssue;

  int get pageCount => content?.pages.length ?? 0;

  String get prevChapterId {
    final c = content;
    if (c == null) return '';
    return c.prevId.isNotEmpty ? c.prevId : c.chapter.prevId;
  }

  String get nextChapterId {
    final c = content;
    if (c == null) return '';
    return c.nextId.isNotEmpty ? c.nextId : c.chapter.nextId;
  }

  ComicReaderState copyWith({
    bool? loading,
    ComicChapterContent? content,
    int? pageIndex,
    Map<int, ComicPageImageState>? pages,
    Object? Function()? error,
    SourceAccessIssue? Function()? prefetchPausedIssue,
  }) => ComicReaderState(
    loading: loading ?? this.loading,
    content: content ?? this.content,
    pageIndex: pageIndex ?? this.pageIndex,
    pages: pages ?? this.pages,
    error: error != null ? error() : this.error,
    prefetchPausedIssue:
        prefetchPausedIssue != null
            ? prefetchPausedIssue()
            : this.prefetchPausedIssue,
  );
}

class ComicReaderCubit extends Cubit<ComicReaderState> {
  ComicReaderCubit({
    required this.repository,
    required this.detail,
    required String initialChapterId,
    int initialPageIndex = 0,
    this.chaptersFallback = const [],
    this.onProgressSaved,
    this.nextChapterPrefetchDelay = const Duration(milliseconds: 900),
    this.nextChapterPrefetchStepDelay = const Duration(milliseconds: 250),
    this.nextChapterPrefetchPages = 2,
  }) : _chapterId = initialChapterId,
       _pendingInitialPage = initialPageIndex,
       _accountGeneration =
           repository is ComicRepository ? repository.account.generation : null,
       super(const ComicReaderState(loading: true));

  final ComicReaderSource repository;
  ComicRepository? get _online =>
      repository is ComicRepository ? repository as ComicRepository : null;
  final ComicDetail detail;
  final List<ComicChapter> chaptersFallback;
  final void Function()? onProgressSaved;
  final Duration nextChapterPrefetchDelay;
  final Duration nextChapterPrefetchStepDelay;
  final int nextChapterPrefetchPages;

  String _chapterId;
  int _pendingInitialPage;
  final int? _accountGeneration;
  int _generation = 0;
  ReadRequest? _activeChapterRequest;
  ReadRequest? _nextChapterPrefetchRequest;
  Timer? _nextChapterPrefetchTimer;
  final Map<int, ReadRequest> _imageRequests = {};
  bool _prefetchPaused = false;
  static const _windowRadius = 10;

  String get comicId => detail.comic.pathWord;
  String get currentChapterId => _chapterId;

  bool get _sessionValid =>
      !isClosed && _online?.account.generation == _accountGeneration;

  Future<void> loadChapter({
    String? chapterId,
    int? initialPageIndex,
    bool refresh = false,
  }) async {
    if (!_sessionValid) return;
    if (chapterId != null) {
      _chapterId = chapterId;
      _pendingInitialPage = initialPageIndex ?? 0;
    } else if (initialPageIndex != null) {
      _pendingInitialPage = initialPageIndex;
    }
    _cancelAllRequests();
    _prefetchPaused = false;
    final request = _activeChapterRequest = ReadRequest();
    final generation = ++_generation;

    emit(
      ComicReaderState(
        loading: true,
        pageIndex: _pendingInitialPage < 0 ? 0 : _pendingInitialPage,
      ),
    );
    try {
      if (refresh) {
        await _online?.invalidateChapterImages(comicId, _chapterId);
        if (!_sessionValid ||
            generation != _generation ||
            request.isCancelled) {
          return;
        }
      }
      final content = await ReadRequest.run(
        request,
        () => repository.chapter(comicId, _chapterId, refresh: refresh),
      );
      if (!_sessionValid || generation != _generation || request.isCancelled) {
        return;
      }
      final safePage =
          content.pages.isEmpty
              ? 0
              : _pendingInitialPage.clamp(0, content.pages.length - 1);
      final seededPages = <int, ComicPageImageState>{};
      final images = _online?.images;
      for (
        var i = safePage - _windowRadius;
        images != null && i <= safePage + _windowRadius;
        i++
      ) {
        if (i < 0 || i >= content.pages.length) continue;
        final cached = images.peek(content.pages[i]);
        if (cached != null) {
          seededPages[i] = ComicPageImageState(data: cached);
        }
      }
      emit(
        ComicReaderState(
          loading: false,
          content: content,
          pageIndex: safePage,
          pages: seededPages,
        ),
      );
      _updateReadingWindow(content);
      if (content.pages.isNotEmpty) {
        unawaited(_saveCurrentProgress(content, safePage));
        if (!seededPages.containsKey(safePage)) {
          unawaited(loadImagePage(safePage));
        }
        _schedulePrefetch(safePage);
        _scheduleNextChapterPrefetch();
      }
    } on ReadCancelled {
      // Cancelled cleanly.
    } catch (error) {
      if (!_sessionValid || generation != _generation || request.isCancelled) {
        return;
      }
      emit(ComicReaderState(loading: false, error: error));
    }
  }

  Future<void> setPageIndex(int index, {bool singlePage = false}) async {
    final content = state.content;
    if (content == null || content.pages.isEmpty || !_sessionValid) return;
    final clamped = index.clamp(0, content.pages.length - 1);
    if (clamped == state.pageIndex) return;
    // Keep both local and downloaded image bytes bounded. Dropping a
    // subscriber also lets queued transforms skip pages after a long seek.
    final nearby = {...state.pages}
      ..removeWhere((i, _) => (i - clamped).abs() > _windowRadius);
    // Paged views only mount direct neighbours and prefetch two pages.
    // A strip can have many partially visible tiles, so keep its wider window.
    final pendingRadius = singlePage ? 2 : _windowRadius;
    for (final i in _imageRequests.keys.toList()) {
      if ((i - clamped).abs() <= pendingRadius) continue;
      _imageRequests.remove(i)?.cancel();
      if (nearby[i]?.data == null) {
        nearby.remove(i);
      } else {
        nearby[i] = ComicPageImageState(data: nearby[i]!.data);
      }
    }
    emit(state.copyWith(pageIndex: clamped, pages: nearby));
    unawaited(loadImagePage(clamped));
    _schedulePrefetch(clamped);
    await _saveCurrentProgress(content, clamped);
  }

  Future<void> _saveCurrentProgress(
    ComicChapterContent content,
    int pageIndex,
  ) async {
    if (!_sessionValid) return;
    final progress = repository.progressFor(
      detail: detail,
      content: content,
      pageIndex: pageIndex,
    );
    await repository.saveProgress(progress);
    if (_sessionValid) onProgressSaved?.call();
  }

  Future<void> loadImagePage(int index, {bool forceRefresh = false}) async {
    final content = state.content;
    if (content == null ||
        index < 0 ||
        index >= content.pages.length ||
        !_sessionValid) {
      return;
    }
    final existing = state.pages[index];
    if (!forceRefresh &&
        existing != null &&
        (existing.data != null || existing.loading)) {
      return;
    }

    _imageRequests[index]?.cancel();
    final request = _imageRequests[index] = ReadRequest();
    final generation = _generation;

    final nextPages = Map<int, ComicPageImageState>.from(state.pages);
    nextPages[index] = ComicPageImageState(
      data: forceRefresh ? existing?.data : null,
      loading: true,
    );
    emit(
      state.copyWith(
        pages: nextPages,
        prefetchPausedIssue: forceRefresh ? () => null : null,
      ),
    );
    if (forceRefresh) _prefetchPaused = false;

    final page = content.pages[index];
    try {
      final bytes = await ReadRequest.run(
        request,
        () => repository.image(page, forceRefresh: forceRefresh),
      );
      if (!_sessionValid || generation != _generation || request.isCancelled) {
        return;
      }
      final updated = Map<int, ComicPageImageState>.from(state.pages);
      updated[index] = ComicPageImageState(data: bytes);
      emit(state.copyWith(pages: updated));
      if (forceRefresh) {
        _schedulePrefetch(state.pageIndex);
        _scheduleNextChapterPrefetch();
      }
    } on ReadCancelled {
      // Cancelled cleanly.
    } catch (error) {
      if (!_sessionValid || generation != _generation || request.isCancelled) {
        return;
      }
      final issue =
          error is ComicImageException
              ? error.issue
              : (error is SourceAccessException ? error.issue : null);
      if (issue != null &&
          (issue.kind == SourceAccessKind.verificationRequired ||
              issue.kind == SourceAccessKind.loginRequired ||
              issue.kind == SourceAccessKind.rateLimited)) {
        _prefetchPaused = true;
      }
      final updated = Map<int, ComicPageImageState>.from(state.pages);
      updated[index] = ComicPageImageState(error: error, issue: issue);
      emit(
        state.copyWith(
          pages: updated,
          prefetchPausedIssue: issue != null ? () => issue : null,
        ),
      );
    } finally {
      if (identical(_imageRequests[index], request)) {
        _imageRequests.remove(index);
      }
    }
  }

  void _schedulePrefetch(int centerIndex) {
    if (_prefetchPaused || !_sessionValid) return;
    final count = state.pageCount;
    for (final offset in const [1, 2]) {
      final idx = centerIndex + offset;
      if (idx < 0 || idx >= count) continue;
      final existing = state.pages[idx];
      if (existing == null ||
          (existing.data == null &&
              !existing.loading &&
              existing.error == null)) {
        unawaited(loadImagePage(idx));
      }
    }
  }

  String resolvePrevChapterId() {
    final direct = state.prevChapterId;
    if (direct.isNotEmpty) return direct;
    final idx = chaptersFallback.indexWhere((c) => c.id == _chapterId);
    if (idx > 0) return chaptersFallback[idx - 1].id;
    return '';
  }

  String resolveNextChapterId() {
    final direct = state.nextChapterId;
    if (direct.isNotEmpty) return direct;
    final idx = chaptersFallback.indexWhere((c) => c.id == _chapterId);
    if (idx >= 0 && idx + 1 < chaptersFallback.length) {
      return chaptersFallback[idx + 1].id;
    }
    return '';
  }

  void _updateReadingWindow(ComicChapterContent content) {
    final ids = <String>[];
    void addId(String id) {
      if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
    }

    addId(content.prevId.isNotEmpty ? content.prevId : content.chapter.prevId);
    addId(content.chapter.id);
    addId(content.nextId.isNotEmpty ? content.nextId : content.chapter.nextId);
    final idx = chaptersFallback.indexWhere((c) => c.id == content.chapter.id);
    if (idx >= 0) {
      if (idx > 0) addId(chaptersFallback[idx - 1].id);
      for (var offset = 1; offset <= 2; offset++) {
        if (idx + offset < chaptersFallback.length) {
          addId(chaptersFallback[idx + offset].id);
        }
      }
    }
    if (ids.isNotEmpty) {
      _online?.updateReadingWindow(comicId, ids);
    }
  }

  void _scheduleNextChapterPrefetch() {
    if (_prefetchPaused || !_sessionValid || nextChapterPrefetchPages < 0) {
      return;
    }
    final nextId = resolveNextChapterId();
    if (nextId.isEmpty) return;
    _nextChapterPrefetchTimer?.cancel();
    _nextChapterPrefetchTimer = null;
    _nextChapterPrefetchRequest?.cancel();
    _nextChapterPrefetchRequest = null;
    final generation = _generation;
    _nextChapterPrefetchTimer = Timer(nextChapterPrefetchDelay, () {
      _nextChapterPrefetchTimer = null;
      unawaited(_runNextChapterPrefetch(nextId, generation));
    });
  }

  Future<void> _runNextChapterPrefetch(String nextId, int generation) async {
    if (!_sessionValid || _prefetchPaused || generation != _generation) {
      return;
    }
    final req = _nextChapterPrefetchRequest = ReadRequest();
    bool stillCurrent() =>
        _sessionValid &&
        !_prefetchPaused &&
        generation == _generation &&
        !req.isCancelled;
    try {
      final nextContent = await ReadRequest.run(
        req,
        () => repository.chapter(comicId, nextId, isPrefetch: true),
      );
      if (!stillCurrent()) return;
      final pagesToPrefetch =
          nextContent.pages.take(nextChapterPrefetchPages).toList();
      for (var i = 0; i < pagesToPrefetch.length; i++) {
        if (!stillCurrent()) return;
        final page = pagesToPrefetch[i];
        if (_online?.images.hasCached(page) == true) continue;
        await ReadRequest.run(req, () => repository.image(page));
        if (!stillCurrent()) return;
        if (i + 1 < pagesToPrefetch.length &&
            nextChapterPrefetchStepDelay > Duration.zero) {
          await req.wait(Future<void>.delayed(nextChapterPrefetchStepDelay));
        }
      }
    } on ReadCancelled {
      // Cancelled cleanly.
    } on ComicImageException catch (error) {
      final kind = error.issue?.kind;
      if (kind == SourceAccessKind.verificationRequired ||
          kind == SourceAccessKind.loginRequired ||
          kind == SourceAccessKind.rateLimited) {
        _prefetchPaused = true;
      }
    } on SourceAccessException catch (error) {
      final kind = error.issue.kind;
      if (kind == SourceAccessKind.verificationRequired ||
          kind == SourceAccessKind.loginRequired ||
          kind == SourceAccessKind.rateLimited) {
        _prefetchPaused = true;
      }
    } catch (_) {
      // Silent stop on background prefetch failures.
    } finally {
      if (identical(_nextChapterPrefetchRequest, req)) {
        _nextChapterPrefetchRequest = null;
      }
    }
  }

  void _cancelAllRequests() {
    _nextChapterPrefetchTimer?.cancel();
    _nextChapterPrefetchTimer = null;
    _nextChapterPrefetchRequest?.cancel();
    _nextChapterPrefetchRequest = null;
    _activeChapterRequest?.cancel();
    for (final req in _imageRequests.values.toList()) {
      req.cancel();
    }
    _imageRequests.clear();
  }

  @override
  Future<void> close() {
    _generation++;
    _cancelAllRequests();
    return super.close();
  }
}
