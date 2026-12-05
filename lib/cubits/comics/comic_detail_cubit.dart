import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/services/read_request.dart';

class ComicGroupChaptersState {
  const ComicGroupChaptersState({
    this.items = const [],
    this.total = 0,
    this.page = -1,
    this.hasMore = false,
    this.loading = false,
    this.error,
  });

  final List<ComicChapter> items;
  final int total;
  final int page;
  final bool hasMore;
  final bool loading;
  final Object? error;

  ComicGroupChaptersState copyWith({
    List<ComicChapter>? items,
    int? total,
    int? page,
    bool? hasMore,
    bool? loading,
    Object? Function()? error,
  }) => ComicGroupChaptersState(
    items: items ?? this.items,
    total: total ?? this.total,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    loading: loading ?? this.loading,
    error: error != null ? error() : this.error,
  );
}

class ComicDownloadStatus {
  const ComicDownloadStatus({
    this.active = false,
    this.paused = false,
    this.completedChapters = 0,
    this.totalChapters = 0,
    this.pauseMessage,
    this.issue,
  });

  final bool active;
  final bool paused;
  final int completedChapters;
  final int totalChapters;
  final String? pauseMessage;
  final SourceAccessIssue? issue;
}

class ComicDetailState {
  const ComicDetailState({
    this.loading = false,
    this.detail,
    this.groups = const {},
    this.activeGroupId = 'default',
    this.sortReversed = false,
    this.isBookmarked = false,
    this.resumeProgress,
    this.selectedChapterIds = const {},
    this.selectionMode = false,
    this.downloadStatus = const ComicDownloadStatus(),
    this.error,
  });

  final bool loading;
  final ComicDetail? detail;
  final Map<String, ComicGroupChaptersState> groups;
  final String activeGroupId;
  final bool sortReversed;
  final bool isBookmarked;
  final ComicProgress? resumeProgress;
  final Set<String> selectedChapterIds;
  final bool selectionMode;
  final ComicDownloadStatus downloadStatus;
  final Object? error;

  ComicGroupChaptersState get activeGroup =>
      groups[activeGroupId] ?? const ComicGroupChaptersState();

  List<ComicChapter> get orderedChapters {
    final list = activeGroup.items;
    return sortReversed ? list.reversed.toList(growable: false) : list;
  }

  ComicDetailState copyWith({
    bool? loading,
    ComicDetail? detail,
    Map<String, ComicGroupChaptersState>? groups,
    String? activeGroupId,
    bool? sortReversed,
    bool? isBookmarked,
    ComicProgress? Function()? resumeProgress,
    Set<String>? selectedChapterIds,
    bool? selectionMode,
    ComicDownloadStatus? downloadStatus,
    Object? Function()? error,
  }) => ComicDetailState(
    loading: loading ?? this.loading,
    detail: detail ?? this.detail,
    groups: groups ?? this.groups,
    activeGroupId: activeGroupId ?? this.activeGroupId,
    sortReversed: sortReversed ?? this.sortReversed,
    isBookmarked: isBookmarked ?? this.isBookmarked,
    resumeProgress:
        resumeProgress != null ? resumeProgress() : this.resumeProgress,
    selectedChapterIds: selectedChapterIds ?? this.selectedChapterIds,
    selectionMode: selectionMode ?? this.selectionMode,
    downloadStatus: downloadStatus ?? this.downloadStatus,
    error: error != null ? error() : this.error,
  );
}

class ComicDetailCubit extends Cubit<ComicDetailState> {
  ComicDetailCubit({
    required this.repository,
    required this.comicId,
    this.onLibraryChanged,
  }) : super(_initialState(repository, comicId));

  final ComicRepository repository;
  final String comicId;
  final VoidCallback? onLibraryChanged;

  ReadRequest? _active;
  ReadRequest? _downloadRequest;
  int _generation = 0;

  static ComicDetailState _initialState(
    ComicRepository repository,
    String comicId,
  ) {
    final cached = repository.peekDetail(comicId);
    if (cached == null) return const ComicDetailState(loading: true);
    ComicProgress? progress;
    for (final entry in repository.history) {
      if (entry.comicId == comicId) {
        progress = entry;
        break;
      }
    }
    final isBookmarked = repository.bookmarks.any(
      (entry) => entry.comic.pathWord == comicId,
    );
    final groupKeys = cached.groups.keys.toList();
    final preferredGroup =
        progress != null && cached.groups.containsKey(progress.groupId)
            ? progress.groupId
            : (groupKeys.isNotEmpty ? groupKeys.first : 'default');
    return ComicDetailState(
      loading: false,
      detail: cached,
      groups: {
        for (final key in groupKeys) key: const ComicGroupChaptersState(),
      },
      activeGroupId: preferredGroup,
      isBookmarked: isBookmarked,
      resumeProgress: progress,
    );
  }

  ComicProgress? _findResumeProgress() {
    for (final entry in repository.history) {
      if (entry.comicId == comicId) return entry;
    }
    return null;
  }

  Future<void> load({bool refresh = false}) async {
    _active?.cancel();
    final request = _active = ReadRequest();
    final generation = ++_generation;
    emit(
      state.copyWith(
        loading: state.detail == null || refresh,
        error: () => null,
      ),
    );
    try {
      final detail = await ReadRequest.run(
        request,
        () => repository.detail(comicId, refresh: refresh),
      );
      final bookmarked = await repository.isBookmarked(comicId);
      final progress = _findResumeProgress();
      if (isClosed || generation != _generation || request.isCancelled) return;

      final groupKeys = detail.groups.keys.toList();
      final preferredGroup =
          progress != null && detail.groups.containsKey(progress.groupId)
              ? progress.groupId
              : (detail.groups.containsKey(state.activeGroupId)
                  ? state.activeGroupId
                  : (groupKeys.isNotEmpty ? groupKeys.first : 'default'));

      final nextGroups = <String, ComicGroupChaptersState>{
        for (final key in groupKeys)
          key: state.groups[key] ?? const ComicGroupChaptersState(),
      };
      emit(
        state.copyWith(
          loading: false,
          detail: detail,
          groups: nextGroups,
          activeGroupId: preferredGroup,
          isBookmarked: bookmarked,
          resumeProgress: () => progress,
          error: () => null,
        ),
      );
      await loadChaptersForGroup(preferredGroup, reset: refresh);
    } on ReadCancelled {
      // Cancelled cleanly.
    } catch (error) {
      if (isClosed || generation != _generation || request.isCancelled) return;
      emit(state.copyWith(loading: false, error: () => error));
    }
  }

  Future<void> selectGroup(String groupId) async {
    if (state.activeGroupId == groupId && state.activeGroup.page >= 0) return;
    emit(
      state.copyWith(
        activeGroupId: groupId,
        selectionMode: false,
        selectedChapterIds: const {},
      ),
    );
    if ((state.groups[groupId]?.page ?? -1) < 0) {
      await loadChaptersForGroup(groupId, reset: true);
    }
  }

  Future<void> loadChaptersForGroup(
    String groupId, {
    bool reset = false,
  }) async {
    final current = state.groups[groupId] ?? const ComicGroupChaptersState();
    if (!reset && (current.loading || (current.page >= 0 && !current.hasMore))) {
      return;
    }
    final request = _active ??= ReadRequest();
    final generation = _generation;
    final nextPage = reset ? 0 : (current.page + 1);
    final updated = Map<String, ComicGroupChaptersState>.from(state.groups);
    updated[groupId] = current.copyWith(loading: true, error: () => null);
    emit(state.copyWith(groups: updated));

    try {
      final result = await ReadRequest.run(
        request,
        () => repository.chapters(comicId, group: groupId, page: nextPage),
      );
      if (isClosed || generation != _generation || request.isCancelled) return;
      final existing =
          reset
              ? const <ComicChapter>[]
              : (state.groups[groupId]?.items ?? const <ComicChapter>[]);
      final seen = <String>{for (final ch in existing) ch.id};
      final merged = [
        ...existing,
        for (final ch in result.items)
          if (seen.add(ch.id)) ch,
      ];
      final after = Map<String, ComicGroupChaptersState>.from(state.groups);
      after[groupId] = ComicGroupChaptersState(
        items: merged,
        total: result.total,
        page: nextPage,
        hasMore: result.hasMore,
      );
      emit(state.copyWith(groups: after));
    } on ReadCancelled {
      // Cancelled cleanly.
    } catch (error) {
      if (isClosed || generation != _generation || request.isCancelled) return;
      final after = Map<String, ComicGroupChaptersState>.from(state.groups);
      after[groupId] = (after[groupId] ?? const ComicGroupChaptersState())
          .copyWith(loading: false, error: () => error);
      emit(state.copyWith(groups: after));
    }
  }

  Future<void> loadChaptersThrough(int chapterCount) async {
    final groupId = state.activeGroupId;
    final generation = _generation;
    while (!isClosed &&
        generation == _generation &&
        groupId == state.activeGroupId &&
        state.activeGroup.hasMore &&
        !state.activeGroup.loading &&
        state.activeGroup.items.length < chapterCount) {
      await loadChaptersForGroup(groupId);
      if (state.groups[groupId]?.error != null) return;
    }
  }

  void toggleSortOrder() {
    emit(state.copyWith(sortReversed: !state.sortReversed));
  }

  void toggleSelectionMode([bool? enabled]) {
    final next = enabled ?? !state.selectionMode;
    emit(
      state.copyWith(
        selectionMode: next,
        selectedChapterIds: next ? state.selectedChapterIds : const {},
      ),
    );
  }

  void toggleChapterSelected(String chapterId) {
    final next = Set<String>.from(state.selectedChapterIds);
    if (!next.add(chapterId)) next.remove(chapterId);
    emit(
      state.copyWith(
        selectionMode: true,
        selectedChapterIds: next,
      ),
    );
  }

  void selectAllVisible(Iterable<ComicChapter> chapters) {
    final ids = {for (final chapter in chapters) chapter.id};
    if (ids.isEmpty) return;
    final selected = {...state.selectedChapterIds};
    if (selected.containsAll(ids)) {
      selected.removeAll(ids);
    } else {
      selected.addAll(ids);
    }
    emit(
      state.copyWith(
        selectionMode: true,
        selectedChapterIds: selected,
      ),
    );
  }

  Future<bool> toggleBookmark() async {
    final detail = state.detail;
    if (detail == null) return state.isBookmarked;
    final saved = await repository.toggleBookmark(detail);
    if (!isClosed) {
      emit(state.copyWith(isBookmarked: saved));
      onLibraryChanged?.call();
    }
    return saved;
  }

  Future<void> syncRemoteBookmark(bool saved) async {
    final detail = state.detail;
    if (detail == null) return;
    await repository.setRemoteBookmark(detail.comic, saved: saved);
    onLibraryChanged?.call();
  }

  void refreshLocalProgress() {
    if (isClosed) return;
    final progress = _findResumeProgress();
    emit(state.copyWith(resumeProgress: () => progress));
  }

  Future<void> cacheSelectedChapters() async {
    final selectedIds = state.selectedChapterIds;
    if (selectedIds.isEmpty || state.downloadStatus.active) return;
    final chapters = [
      for (final ch in state.orderedChapters)
        if (selectedIds.contains(ch.id)) ch,
    ];
    if (chapters.isEmpty) return;

    _downloadRequest?.cancel();
    final request = _downloadRequest = ReadRequest();
    final total = chapters.length;
    var done = 0;
    emit(
      state.copyWith(
        downloadStatus: ComicDownloadStatus(
          active: true,
          totalChapters: total,
        ),
      ),
    );

    try {
      for (final chapter in chapters) {
        request.check();
        final content = await ReadRequest.run(
          request,
          () => repository.chapter(comicId, chapter.id),
        );
        for (final page in content.pages) {
          request.check();
          try {
            await ReadRequest.run(request, () => repository.image(page));
          } on ComicImageException catch (error) {
            if (error.issue != null) {
              if (!isClosed) {
                emit(
                  state.copyWith(
                    downloadStatus: ComicDownloadStatus(
                      paused: true,
                      completedChapters: done,
                      totalChapters: total,
                      pauseMessage: '内存预加载已暂停：${error.message}',
                      issue: error.issue,
                    ),
                  ),
                );
              }
              return;
            }
            rethrow;
          } on SourceAccessException catch (error) {
            if (!isClosed) {
              emit(
                state.copyWith(
                  downloadStatus: ComicDownloadStatus(
                    paused: true,
                    completedChapters: done,
                    totalChapters: total,
                    pauseMessage: '内存预加载已暂停：${error.issue.message}',
                    issue: error.issue,
                  ),
                ),
              );
            }
            return;
          }
        }
        done++;
        if (!isClosed) {
          emit(
            state.copyWith(
              downloadStatus: ComicDownloadStatus(
                active: done < total,
                completedChapters: done,
                totalChapters: total,
              ),
            ),
          );
        }
      }
      if (!isClosed) {
        emit(
          state.copyWith(
            selectionMode: false,
            selectedChapterIds: const {},
          ),
        );
      }
    } on ReadCancelled {
      if (!isClosed) {
        emit(state.copyWith(downloadStatus: const ComicDownloadStatus()));
      }
    } catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            downloadStatus: ComicDownloadStatus(
              paused: true,
              completedChapters: done,
              totalChapters: total,
              pauseMessage: '内存预加载中断：$error',
            ),
          ),
        );
      }
    }
  }

  void cancelDownload() {
    _downloadRequest?.cancel();
    if (!isClosed) {
      emit(state.copyWith(downloadStatus: const ComicDownloadStatus()));
    }
  }

  @override
  Future<void> close() {
    _generation++;
    _active?.cancel();
    _downloadRequest?.cancel();
    return super.close();
  }
}

typedef VoidCallback = void Function();
