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
  }) : _chapterId = initialChapterId,
       _pendingInitialPage = initialPageIndex,
       _accountGeneration = repository.account.generation,
       super(const ComicReaderState(loading: true));

  final ComicRepository repository;
  final ComicDetail detail;
  final List<ComicChapter> chaptersFallback;
  final void Function()? onProgressSaved;

  String _chapterId;
  int _pendingInitialPage;
  final int _accountGeneration;
  int _generation = 0;
  ReadRequest? _activeChapterRequest;
  final Map<int, ReadRequest> _imageRequests = {};
  bool _prefetchPaused = false;

  String get comicId => detail.comic.pathWord;
  String get currentChapterId => _chapterId;

  bool get _sessionValid =>
      !isClosed && repository.account.generation == _accountGeneration;

  Future<void> loadChapter({
    String? chapterId,
    int? initialPageIndex,
    bool refresh = false,
  }) async {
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

    emit(ComicReaderState(loading: true, pageIndex: _pendingInitialPage));
    try {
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
      emit(
        ComicReaderState(loading: false, content: content, pageIndex: safePage),
      );
      if (content.pages.isNotEmpty) {
        unawaited(_saveCurrentProgress(content, safePage));
        unawaited(loadImagePage(safePage));
        _schedulePrefetch(safePage);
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

  Future<void> setPageIndex(int index) async {
    final content = state.content;
    if (content == null || content.pages.isEmpty || !_sessionValid) return;
    final clamped = index.clamp(0, content.pages.length - 1);
    if (clamped == state.pageIndex) return;
    emit(state.copyWith(pageIndex: clamped));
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

  void _cancelAllRequests() {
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
