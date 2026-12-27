import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/services/read_request.dart';

sealed class ComicHomeState {
  const ComicHomeState();
}

class ComicHomeInitial extends ComicHomeState {
  const ComicHomeInitial();
}

class ComicHomeLoading extends ComicHomeState {
  const ComicHomeLoading();
}

class ComicHomeLoaded extends ComicHomeState {
  const ComicHomeLoaded(this.feed);
  final ComicHomeFeed feed;
}

class ComicHomeError extends ComicHomeState {
  const ComicHomeError(this.error);
  final Object error;
}

class ComicHomeCubit extends Cubit<ComicHomeState> {
  ComicHomeCubit(this.repository) : super(const ComicHomeInitial());

  final ComicRepository repository;
  ReadRequest? _active;
  int _generation = 0;

  Future<void> load({bool refresh = false}) async {
    if (isClosed) return;
    _active?.cancel();
    final request = _active = ReadRequest();
    final generation = ++_generation;
    if (refresh || state is! ComicHomeLoaded) {
      emit(const ComicHomeLoading());
    }
    try {
      final feed = await ReadRequest.run(
        request,
        () => repository.home(refresh: refresh),
      );
      if (isClosed || generation != _generation || request.isCancelled) return;
      emit(ComicHomeLoaded(feed));
    } on ReadCancelled {
      // Superseded by a newer refresh or disposal.
    } catch (error) {
      if (isClosed || generation != _generation || request.isCancelled) return;
      emit(ComicHomeError(error));
    }
  }

  @override
  Future<void> close() {
    _generation++;
    _active?.cancel();
    return super.close();
  }
}
