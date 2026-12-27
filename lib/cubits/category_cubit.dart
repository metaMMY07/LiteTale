import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import '../src/rust/api/wenku8.dart';
import '../src/rust/wenku8/models.dart';

// State
abstract class CategoryState extends Equatable {
  const CategoryState();

  @override
  List<Object?> get props => [];
}

class CategoryInitial extends CategoryState {}

class CategoryLoading extends CategoryState {}

class CategoryLoaded extends CategoryState {
  final List<Novel> novels;
  final List<TagGroup> tagGroups;
  final String? selectedTag;
  final String viewMode;
  final bool hasMore;
  final int currentPage;

  const CategoryLoaded({
    required this.novels,
    required this.tagGroups,
    this.selectedTag,
    this.viewMode = "0",
    this.hasMore = true,
    this.currentPage = 1,
  });

  @override
  List<Object?> get props => [novels, tagGroups, selectedTag, viewMode, hasMore, currentPage];

  CategoryLoaded copyWith({
    List<Novel>? novels,
    List<TagGroup>? tagGroups,
    String? selectedTag,
    String? viewMode,
    bool? hasMore,
    int? currentPage,
  }) {
    return CategoryLoaded(
      novels: novels ?? this.novels,
      tagGroups: tagGroups ?? this.tagGroups,
      selectedTag: selectedTag ?? this.selectedTag,
      viewMode: viewMode ?? this.viewMode,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
    );
  }
}

class CategoryError extends CategoryState {
  final String message;

  const CategoryError(this.message);

  @override
  List<Object?> get props => [message];
}

// Cubit
class CategoryCubit extends Cubit<CategoryState> {
  CategoryCubit({
    Future<List<TagGroup>> Function()? loadTagGroups,
    Future<PageStatsNovelCover> Function({
      required String tag,
      required String v,
      required int pageNumber,
    })?
    loadTagPage,
  }) : _loadTagGroups = loadTagGroups ?? tags,
       _loadTagPage = loadTagPage ?? tagPage,
       super(CategoryInitial());

  final Future<List<TagGroup>> Function() _loadTagGroups;
  final Future<PageStatsNovelCover> Function({
    required String tag,
    required String v,
    required int pageNumber,
  })
  _loadTagPage;
  int _tagsRequestId = 0;
  int _novelsRequestId = 0;
  bool _loadingNovels = false;

  Future<void> loadTags() async {
    if (isClosed) return;
    final requestId = ++_tagsRequestId;
    try {
      final tagGroups = await _loadTagGroups();
      if (isClosed || requestId != _tagsRequestId) return;
      if (state is CategoryLoaded) {
        emit((state as CategoryLoaded).copyWith(tagGroups: tagGroups));
      } else {
        emit(CategoryLoaded(novels: [], tagGroups: tagGroups));
      }
    } catch (e) {
      if (isClosed || requestId != _tagsRequestId) return;
      emit(CategoryError(e.toString()));
    }
  }

  void setViewMode(String viewMode) {
    if (isClosed) return;
    if (state is CategoryLoaded) {
      final currentState = state as CategoryLoaded;
      if (currentState.viewMode != viewMode) {
        emit(currentState.copyWith(
          viewMode: viewMode,
          novels: [],
          currentPage: 1,
          hasMore: true,
        ));
        loadNovels(refresh: true);
      }
    }
  }

  Future<void> loadNovels({bool refresh = false}) async {
    if (isClosed || state is! CategoryLoaded || (!refresh && _loadingNovels)) {
      return;
    }
    final currentState = state as CategoryLoaded;

    if (refresh) {
      emit(currentState.copyWith(novels: [], currentPage: 1, hasMore: true));
    }

    if (!currentState.hasMore && !refresh) return;

    final requestId = ++_novelsRequestId;
    _loadingNovels = true;
    try {
      final page = refresh ? 1 : currentState.currentPage;
      final selectedTag = currentState.selectedTag;
      
      if (selectedTag == null) {
        emit(CategoryError('请先选择一个标签'));
        return;
      }

      final result = await _loadTagPage(
        tag: selectedTag,
        v: currentState.viewMode,
        pageNumber: page,
      );
      if (isClosed || requestId != _novelsRequestId) return;

      final novels = result.records.map((cover) => Novel(
        id: cover.aid,
        title: cover.title,
        author: '',
        coverUrl: cover.img,
        lastChapter: '',
        tags: [],
      )).toList();
      final hasMore =
          novels.isNotEmpty &&
          (result.maxPage <= 0 || result.currentPage < result.maxPage);

      if (state is CategoryLoaded) {
        final currentState = state as CategoryLoaded;
        final updatedNovels = refresh ? novels : [...currentState.novels, ...novels];
        emit(currentState.copyWith(
          novels: updatedNovels,
          currentPage: page + 1,
          hasMore: hasMore,
        ));
      } else {
        emit(CategoryLoaded(
          novels: novels,
          tagGroups: currentState.tagGroups,
          selectedTag: selectedTag,
          viewMode: currentState.viewMode,
          currentPage: page + 1,
          hasMore: hasMore,
        ));
      }
    } catch (e) {
      if (isClosed || requestId != _novelsRequestId) return;
      emit(CategoryError(e.toString()));
    } finally {
      if (requestId == _novelsRequestId) _loadingNovels = false;
    }
  }

  void selectTag(String tag) {
    if (isClosed) return;
    if (state is CategoryLoaded) {
      final currentState = state as CategoryLoaded;
      if (currentState.selectedTag != tag) {
        emit(currentState.copyWith(
          selectedTag: tag,
          novels: [],
          currentPage: 1,
          hasMore: true,
        ));
        loadNovels(refresh: true);
      }
    }
  }
} 