import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/services/read_request.dart';

class ComicCategoryState {
  const ComicCategoryState({
    this.options,
    this.items = const [],
    this.ordering = 'popular',
    this.selectedTheme,
    this.selectedTop,
    this.sourceOptions = const {},
    this.page = 0,
    this.hasMore = false,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final ComicFilterOptions? options;
  final List<ComicSummary> items;
  final String ordering;
  final String? selectedTheme;
  final String? selectedTop;
  final Map<String, String> sourceOptions;
  final int page;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final Object? error;

  ComicCategoryState copyWith({
    ComicFilterOptions? options,
    List<ComicSummary>? items,
    String? ordering,
    String? Function()? selectedTheme,
    String? Function()? selectedTop,
    Map<String, String>? sourceOptions,
    int? page,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    Object? Function()? error,
  }) => ComicCategoryState(
    options: options ?? this.options,
    items: items ?? this.items,
    ordering: ordering ?? this.ordering,
    selectedTheme: selectedTheme != null ? selectedTheme() : this.selectedTheme,
    selectedTop: selectedTop != null ? selectedTop() : this.selectedTop,
    sourceOptions: sourceOptions ?? this.sourceOptions,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: error != null ? error() : this.error,
  );
}

class ComicCategoryCubit extends Cubit<ComicCategoryState> {
  ComicCategoryCubit(
    this.repository, {
    String initialOrdering = 'popular',
    String? initialTheme,
    String? initialTop,
  }) : super(
         ComicCategoryState(
           ordering: initialOrdering,
           selectedTheme: initialTheme,
           selectedTop: initialTop,
         ),
       );

  final ComicRepository repository;
  ReadRequest? _active;
  int _generation = 0;

  Future<void> init() async {
    await load(reset: true);
  }

  Future<void> selectFilter({
    String? ordering,
    String? theme,
    bool clearTheme = false,
    String? top,
    bool clearTop = false,
    Map<String, String>? sourceOptions,
  }) async {
    if (isClosed) return;
    emit(
      state.copyWith(
        ordering: ordering,
        sourceOptions: sourceOptions,
        selectedTheme:
            clearTheme ? () => null : (theme != null ? () => theme : null),
        selectedTop: clearTop ? () => null : (top != null ? () => top : null),
      ),
    );
    await load(reset: true);
  }

  Future<void> load({bool reset = false}) async {
    if (isClosed) return;
    if (!reset && (state.loading || state.loadingMore || !state.hasMore)) {
      return;
    }
    _active?.cancel();
    final request = _active = ReadRequest();
    final generation = ++_generation;
    final nextPage = reset ? 0 : state.page + 1;
    emit(
      state.copyWith(loading: reset, loadingMore: !reset, error: () => null),
    );
    try {
      final options = await ReadRequest.run(
        request,
        () => repository.categoryFilters(state.selectedTheme),
      );
      final result = await ReadRequest.run(
        request,
        () => repository.discover(
          ComicDiscoverQuery(
            ordering: state.ordering,
            theme: state.selectedTheme,
            top: state.selectedTop,
            sourceOptions: state.sourceOptions,
            page: nextPage,
          ),
        ),
      );
      if (isClosed || generation != _generation || request.isCancelled) return;
      final merged =
          reset ? result.items : _dedupe([...state.items, ...result.items]);
      emit(
        state.copyWith(
          options: options,
          items: merged,
          page: nextPage,
          hasMore: result.hasMore && (reset || merged.length > state.items.length),
          loading: false,
          loadingMore: false,
          error: () => null,
        ),
      );
    } on ReadCancelled {
      // Cancelled cleanly.
    } catch (error) {
      if (isClosed || generation != _generation || request.isCancelled) return;
      emit(
        state.copyWith(loading: false, loadingMore: false, error: () => error),
      );
    }
  }

  static List<ComicSummary> _dedupe(List<ComicSummary> list) {
    final seen = <String>{};
    return [
      for (final item in list)
        if (seen.add(item.pathWord)) item,
    ];
  }

  @override
  Future<void> close() {
    _generation++;
    _active?.cancel();
    return super.close();
  }
}

class ComicRankState {
  const ComicRankState({
    this.items = const [],
    this.dateType = 'day',
    this.audienceType = 'male',
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });

  final List<ComicSummary> items;
  final String dateType;
  final String audienceType;
  final int page;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final Object? error;

  ComicRankState copyWith({
    List<ComicSummary>? items,
    String? dateType,
    String? audienceType,
    int? page,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    Object? Function()? error,
  }) => ComicRankState(
    items: items ?? this.items,
    dateType: dateType ?? this.dateType,
    audienceType: audienceType ?? this.audienceType,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: error != null ? error() : this.error,
  );
}

class ComicRankCubit extends Cubit<ComicRankState> {
  ComicRankCubit(this.repository) : super(const ComicRankState());

  final ComicRepository repository;
  ReadRequest? _active;
  int _generation = 0;

  Future<void> setFilter({String? dateType, String? audienceType}) async {
    if (isClosed) return;
    emit(state.copyWith(dateType: dateType, audienceType: audienceType));
    await load(reset: true);
  }

  Future<void> load({bool reset = true}) async {
    if (isClosed) return;
    if (!reset && (state.loading || state.loadingMore || !state.hasMore)) {
      return;
    }
    _active?.cancel();
    final request = _active = ReadRequest();
    final generation = ++_generation;
    final nextPage = reset ? 0 : state.page + 1;
    emit(
      state.copyWith(loading: reset, loadingMore: !reset, error: () => null),
    );
    try {
      const pageSize = 21;
      final list = await ReadRequest.run(
        request,
        () => repository.rank(
          ComicRankQuery(
            dateType: state.dateType,
            audienceType: state.audienceType,
            page: nextPage,
            pageSize: pageSize,
          ),
        ),
      );
      if (isClosed || generation != _generation || request.isCancelled) return;
      final merged =
          reset ? list : ComicCategoryCubit._dedupe([...state.items, ...list]);
      emit(
        state.copyWith(
          items: merged,
          page: nextPage,
          hasMore:
              list.length >= pageSize &&
              (reset || merged.length > state.items.length),
          loading: false,
          loadingMore: false,
          error: () => null,
        ),
      );
    } on ReadCancelled {
      // Cancelled cleanly.
    } catch (error) {
      if (isClosed || generation != _generation || request.isCancelled) return;
      emit(
        state.copyWith(loading: false, loadingMore: false, error: () => error),
      );
    }
  }

  @override
  Future<void> close() {
    _generation++;
    _active?.cancel();
    return super.close();
  }
}

class ComicSearchState {
  const ComicSearchState({
    this.query = '',
    this.items = const [],
    this.total = 0,
    this.page = 0,
    this.hasMore = false,
    this.loading = false,
    this.loadingMore = false,
    this.error,
    this.sourceOptions = const {},
  });

  final String query;
  final List<ComicSummary> items;
  final int total;
  final int page;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final Object? error;
  final Map<String, String> sourceOptions;

  ComicSearchState copyWith({
    String? query,
    List<ComicSummary>? items,
    int? total,
    int? page,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    Object? Function()? error,
    Map<String, String>? sourceOptions,
  }) => ComicSearchState(
    query: query ?? this.query,
    items: items ?? this.items,
    total: total ?? this.total,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: error != null ? error() : this.error,
    sourceOptions: sourceOptions ?? this.sourceOptions,
  );
}

class ComicSearchCubit extends Cubit<ComicSearchState> {
  ComicSearchCubit(this.repository) : super(const ComicSearchState());

  final ComicRepository repository;
  ReadRequest? _active;
  int _generation = 0;
  Future<void> selectSourceOption(String id, String value) async {
    if (isClosed) return;
    emit(state.copyWith(sourceOptions: {...state.sourceOptions, id: value}));
    await search(state.query);
  }

  Future<void> search(String query) async {
    if (isClosed) return;
    final trimmed = query.trim();
    final options = state.sourceOptions;
    _active?.cancel();
    final generation = ++_generation;
    if (trimmed.isEmpty) {
      emit(ComicSearchState(sourceOptions: options));
      return;
    }
    final request = _active = ReadRequest();
    emit(
      ComicSearchState(query: trimmed, sourceOptions: options, loading: true),
    );
    try {
      final result = await ReadRequest.run(
        request,
        () => repository.search(trimmed, page: 0, options: options),
      );
      if (isClosed || generation != _generation || request.isCancelled) return;
      emit(
        ComicSearchState(
          query: trimmed,
          sourceOptions: options,
          items: result.items,
          total: result.total,
          page: 0,
          hasMore: result.hasMore,
        ),
      );
    } on ReadCancelled {
      // Cancelled cleanly.
    } catch (error) {
      if (isClosed || generation != _generation || request.isCancelled) return;
      emit(
        ComicSearchState(query: trimmed, sourceOptions: options, error: error),
      );
    }
  }

  Future<void> loadMore() async {
    if (isClosed ||
        state.query.isEmpty ||
        state.loading ||
        state.loadingMore ||
        !state.hasMore) {
      return;
    }
    _active?.cancel();
    final request = _active = ReadRequest();
    final generation = ++_generation;
    final nextPage = state.page + 1;
    emit(state.copyWith(loadingMore: true, error: () => null));
    try {
      final result = await ReadRequest.run(
        request,
        () => repository.search(
          state.query,
          page: nextPage,
          options: state.sourceOptions,
        ),
      );
      if (isClosed || generation != _generation || request.isCancelled) return;
      final merged = ComicCategoryCubit._dedupe([
        ...state.items,
        ...result.items,
      ]);
      emit(
        state.copyWith(
          items: merged,
          total: result.total,
          page: nextPage,
          hasMore: result.hasMore && merged.length > state.items.length,
          loadingMore: false,
          error: () => null,
        ),
      );
    } on ReadCancelled {
      // Cancelled cleanly.
    } catch (error) {
      if (isClosed || generation != _generation || request.isCancelled) return;
      emit(state.copyWith(loadingMore: false, error: () => error));
    }
  }

  @override
  Future<void> close() {
    _generation++;
    _active?.cancel();
    return super.close();
  }
}
