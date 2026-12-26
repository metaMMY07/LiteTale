import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/read_diagnostics.dart';
import 'package:wild/services/reading_progress.dart';
import 'package:wild/utils/wenku8_network_error.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as w8;
import 'package:wild/sources/shelf_session.dart';

import '../../src/rust/wenku8/models.dart';

abstract class NovelInfoState {}

class NovelInfoInitial extends NovelInfoState {}

class NovelInfoLoading extends NovelInfoState {}

class NovelInfoLoaded extends NovelInfoState {
  final NovelInfo novelInfo;
  final List<Volume> volumes;
  final w8.ReadingHistory? readingHistory;
  final bool refreshing;

  NovelInfoLoaded({
    required this.novelInfo,
    required this.volumes,
    this.readingHistory,
    this.refreshing = false,
  });

  NovelInfoLoaded copyWith({
    NovelInfo? novelInfo,
    List<Volume>? volumes,
    w8.ReadingHistory? readingHistory,
    bool? refreshing,
  }) => NovelInfoLoaded(
    novelInfo: novelInfo ?? this.novelInfo,
    volumes: volumes ?? this.volumes,
    readingHistory: readingHistory ?? this.readingHistory,
    refreshing: refreshing ?? this.refreshing,
  );
}

class NovelInfoError extends NovelInfoState {
  final String message;
  final bool loginRequired;
  final Object? cause;

  NovelInfoError(this.message, {this.loginRequired = false, this.cause});
}

class NovelInfoCubit extends Cubit<NovelInfoState> {
  final String novelId;
  List<Volume> _volumes = [];
  int _loadGeneration = 0;
  int _historyGeneration = 0;
  w8.ReadingHistory? _listeningHistory;
  ReadRequest? _readRequest;
  final Future<SourceBookDetail> Function({required String aid})? _customLoad;
  final Future<w8.ReadingHistory?> Function({required String novelId})
  _loadHistory;
  final Duration loadTimeout;
  final w8.ReadingHistory? _initialHistory;
  bool _seededFromCache;

  factory NovelInfoCubit(
    String novelId, {
    Future<NovelInfo> Function({required String aid})? loadInfo,
    Future<List<Volume>> Function({required String aid})? loadVolumes,
    Future<SourceBookDetail> Function({required String aid})? loadDetail,
    SourceBookDetail? Function({required String aid})? peekDetail,
    w8.ReadingHistory? initialHistory,
    Future<w8.ReadingHistory?> Function({required String novelId})? loadHistory,
    Duration loadTimeout = const Duration(seconds: 45),
  }) {
    final Future<SourceBookDetail> Function({required String aid})? customLoad =
        loadDetail ??
        (loadInfo == null && loadVolumes == null
            ? null
            : ({required String aid}) async {
              final revision = sourceRevision.value;
              final info = await (loadInfo ?? w8.novelInfo)(aid: aid);
              ReadRequest.current?.check();
              if (sourceOf(aid) == SourceId.bili &&
                  (activeSource.value != SourceId.bili ||
                      sourceRevision.value != revision)) {
                throw const ReadCancelled();
              }
              return SourceBookDetail(
                info,
                await (loadVolumes ?? w8.novelReader)(aid: aid),
              );
            });
    final SourceBookDetail? cached =
        peekDetail != null
            ? peekDetail(aid: novelId)
            : (customLoad == null ? w8.peekBookDetail(aid: novelId) : null);
    return NovelInfoCubit._internal(
      novelId,
      customLoad: customLoad,
      loadHistory: loadHistory ?? w8.novelHistoryById,
      loadTimeout: loadTimeout,
      initialHistory: initialHistory,
      cachedDetail: cached,
    );
  }

  NovelInfoCubit._internal(
    this.novelId, {
    required Future<SourceBookDetail> Function({required String aid})?
    customLoad,
    required Future<w8.ReadingHistory?> Function({required String novelId})
    loadHistory,
    required this.loadTimeout,
    w8.ReadingHistory? initialHistory,
    SourceBookDetail? cachedDetail,
  }) : _customLoad = customLoad,
       _loadHistory = loadHistory,
       _initialHistory = initialHistory,
       _seededFromCache = cachedDetail != null,
       super(
         cachedDetail == null
             ? NovelInfoInitial()
             : NovelInfoLoaded(
               novelInfo: cachedDetail.info,
               volumes: cachedDetail.volumes,
               readingHistory: initialHistory,
             ),
       ) {
    if (cachedDetail != null) {
      _volumes = cachedDetail.volumes;
    }
  }

  List<Volume> get volumes => _volumes;

  Future<SourceBookDetail> _fetchDetail(String aid, {required bool refresh}) =>
      _customLoad != null
          ? _customLoad(aid: aid)
          : w8.loadBookDetail(aid: aid, reuse: !refresh, refresh: refresh);

  Future<void> load({bool refresh = false}) async {
    if (isClosed) return;
    if (!refresh && _seededFromCache && state is NovelInfoLoaded) {
      _seededFromCache = false;
      await loadHistory();
      return;
    }
    _seededFromCache = false;
    final generation = ++_loadGeneration;
    _readRequest?.cancel();
    final readRequest = _readRequest = ReadRequest();
    final clock = ReadDiagnostics.enabled ? (Stopwatch()..start()) : null;
    final revision = sourceRevision.value;
    bool current() =>
        !isClosed &&
        generation == _loadGeneration &&
        (sourceOf(novelId) != SourceId.bili ||
            (activeSource.value == SourceId.bili &&
                sourceRevision.value == revision));
    emit(NovelInfoLoading());
    try {
      // Local progress is optional. A busy database must not keep a complete
      // network book behind the loading screen, nor fail its detail page.
      Future<w8.ReadingHistory?> optionalHistory() async {
        try {
          return await ReadDiagnostics.measure(
            sourceOf(novelId).name,
            'progress_read',
            () => _loadHistory(
              novelId: novelId,
            ).timeout(const Duration(seconds: 2)),
          );
        } catch (_) {
          return null;
        }
      }

      final history =
          sourceOf(novelId) == SourceId.wenku8 ? optionalHistory() : null;
      final detail = await ReadRequest.run(
        readRequest,
        () => readRequest
            .wait(_fetchDetail(novelId, refresh: refresh))
            .timeout(
              loadTimeout,
              onTimeout: () {
                final error = TimeoutException('作品详情与目录请求超时', loadTimeout);
                readRequest.cancel(error);
                throw error;
              },
            ),
      );
      final novelInfo = detail.info, volumes = detail.volumes;
      if (!current()) return;
      final readingHistory = await (history ?? optionalHistory());
      if (!current()) return;
      _volumes = volumes;
      ReadDiagnostics.record(
        sourceOf(novelId).name,
        'detail_state_ready',
        clock?.elapsed ?? Duration.zero,
      );
      emit(
        NovelInfoLoaded(
          novelInfo: novelInfo,
          volumes: _volumes,
          readingHistory: _listeningHistory ?? readingHistory ?? _initialHistory,
        ),
      );
    } catch (e) {
      if (!current()) return;
      emit(
        NovelInfoError(
          sourceOf(novelId) == SourceId.wenku8
              ? wenku8ReadErrorMessage(e)
              : e.toString(),
          loginRequired: e is ShelfSignInRequired,
          cause: e,
        ),
      );
    }
  }

  /// Refreshes detail & catalog in place while keeping the cached book visible.
  /// Returns an error message if refreshing failed, or null on success.
  Future<String?> refreshDetail() async {
    if (isClosed) return null;
    final previous = state;
    if (previous is! NovelInfoLoaded) {
      await load(refresh: true);
      final after = state;
      return after is NovelInfoError ? after.message : null;
    }
    if (previous.refreshing) return null;
    final generation = ++_loadGeneration;
    _readRequest?.cancel();
    final readRequest = _readRequest = ReadRequest();
    final revision = sourceRevision.value;
    bool current() =>
        !isClosed &&
        generation == _loadGeneration &&
        (sourceOf(novelId) != SourceId.bili ||
            (activeSource.value == SourceId.bili &&
                sourceRevision.value == revision));
    emit(previous.copyWith(refreshing: true));
    try {
      final detail = await ReadRequest.run(
        readRequest,
        () => readRequest
            .wait(_fetchDetail(novelId, refresh: true))
            .timeout(
              loadTimeout,
              onTimeout: () {
                final error = TimeoutException('作品详情与目录请求超时', loadTimeout);
                readRequest.cancel(error);
                throw error;
              },
            ),
      );
      if (!current()) return null;
      _volumes = detail.volumes;
      final latest = state;
      final history =
          _listeningHistory ??
          (latest is NovelInfoLoaded
              ? latest.readingHistory
              : previous.readingHistory);
      emit(
        NovelInfoLoaded(
          novelInfo: detail.info,
          volumes: _volumes,
          readingHistory: history,
          refreshing: false,
        ),
      );
      return null;
    } catch (e) {
      if (!current()) return null;
      final latest = state;
      if (latest is NovelInfoLoaded) {
        emit(latest.copyWith(refreshing: false));
      }
      return sourceOf(novelId) == SourceId.wenku8
          ? wenku8ReadErrorMessage(e)
          : e.toString();
    }
  }

  @override
  Future<void> close() {
    _loadGeneration++;
    _readRequest?.cancel();
    return super.close();
  }

  void acceptListeningPosition(ReadingProgress progress) {
    if (isClosed || progress.bookId != novelId) return;
    _historyGeneration++;
    final history = _listeningHistory = progress.toHistory();
    final current = state;
    if (current is NovelInfoLoaded) {
      emit(
        NovelInfoLoaded(
          novelInfo: current.novelInfo,
          volumes: current.volumes,
          readingHistory: history,
          refreshing: current.refreshing,
        ),
      );
    }
  }

  Future<void> loadHistory() async {
    if (isClosed || state is! NovelInfoLoaded) return;
    final generation = _loadGeneration;
    final historyGeneration = ++_historyGeneration;
    final source = activeSource.value;
    final revision = sourceRevision.value;
    final session = w8.readerSessionGeneration(novelId);
    final w8.ReadingHistory? readingHistory;
    try {
      readingHistory = await _loadHistory(
        novelId: novelId,
      ).timeout(const Duration(seconds: 2));
    } catch (_) {
      // Optional progress refresh must leave a usable detail page intact.
      return;
    }
    if (isClosed ||
        generation != _loadGeneration ||
        historyGeneration != _historyGeneration ||
        source != activeSource.value ||
        revision != sourceRevision.value ||
        session != w8.readerSessionGeneration(novelId)) {
      return;
    }
    final currentState = state;
    if (currentState is NovelInfoLoaded) {
      _listeningHistory = null;
      final previous = currentState.readingHistory;
      if (previous?.chapterId == readingHistory?.chapterId &&
          previous?.progressPage == readingHistory?.progressPage &&
          previous?.progress == readingHistory?.progress) {
        return;
      }
      emit(
        NovelInfoLoaded(
          novelInfo: currentState.novelInfo,
          volumes: currentState.volumes,
          readingHistory: readingHistory,
          refreshing: currentState.refreshing,
        ),
      );
    }
  }
}
