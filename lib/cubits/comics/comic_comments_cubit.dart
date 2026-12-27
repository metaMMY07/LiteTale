import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/services/read_request.dart';

class ComicCommentsState {
  const ComicCommentsState({
    this.items = const [],
    this.total,
    this.loading = false,
    this.hasMore = false,
    this.error,
  });
  final List<ComicChapterComment> items;
  final int? total;
  final bool loading;
  final bool hasMore;
  final Object? error;
}

/// One instance per chapter. Closing or refreshing detaches old responses.
class ComicCommentsCubit extends Cubit<ComicCommentsState> {
  ComicCommentsCubit({
    required this.repository,
    required this.comicId,
    required this.chapterId,
  }) : super(const ComicCommentsState());

  final ComicRepository repository;
  final String comicId;
  final String chapterId;
  ReadRequest? _request;
  int _generation = 0;
  int _nextOffset = 0;

  Future<void> load({bool refresh = false}) async {
    if (isClosed) return;
    if (state.loading && !refresh) return;
    if (!refresh && state.total != null && !state.hasMore) return;
    if (refresh) _request?.cancel();
    final request = _request = ReadRequest();
    final generation = ++_generation;
    final account = repository.account.generation;
    final previous = refresh ? const <ComicChapterComment>[] : state.items;
    final offset = refresh ? 0 : _nextOffset;
    emit(
      ComicCommentsState(
        items: previous,
        total: refresh ? null : state.total,
        loading: true,
        hasMore: state.hasMore,
      ),
    );
    try {
      final page = await ReadRequest.run(
        request,
        () => repository.chapterComments(
          comicId,
          chapterId,
          offset: offset,
          refresh: refresh,
        ),
      );
      if (isClosed ||
          request.isCancelled ||
          generation != _generation ||
          account != repository.account.generation) {
        return;
      }
      final seen = {for (final item in previous) item.key};
      final additions = page.items.where((item) => seen.add(item.key)).toList();
      final items = List<ComicChapterComment>.unmodifiable([
        ...previous,
        ...additions,
      ]);
      _nextOffset = page.nextOffset;
      emit(
        ComicCommentsState(
          items: items,
          total: page.total,
          hasMore:
              additions.isNotEmpty && page.hasMore && page.nextOffset > offset,
        ),
      );
    } on ReadCancelled {
      // The owner changed chapter or left the reader.
    } catch (error) {
      if (isClosed ||
          generation != _generation ||
          request.isCancelled ||
          account != repository.account.generation) {
        return;
      }
      emit(
        ComicCommentsState(
          items: previous,
          total: refresh ? null : state.total,
          hasMore: refresh ? false : state.hasMore,
          error: error,
        ),
      );
    }
  }

  @override
  Future<void> close() {
    _generation++;
    _request?.cancel();
    return super.close();
  }
}
