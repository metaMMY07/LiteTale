import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/sources/source_api.dart' as w8;
import 'package:wild/services/reading_progress.dart';
import 'package:wild/src/rust/wenku8/models.dart';

abstract class NovelDownloadInfoState {}

class NovelDownloadInfoInitial extends NovelDownloadInfoState {}

class NovelDownloadInfoLoading extends NovelDownloadInfoState {}

class NovelDownloadInfoLoaded extends NovelDownloadInfoState {
  final w8.ExistsDownload download;
  final List<Volume> volumes;
  final w8.ReadingHistory? readingHistory;

  NovelDownloadInfoLoaded({
    required this.download,
    required this.volumes,
    this.readingHistory,
  });
}

class NovelDownloadInfoError extends NovelDownloadInfoState {
  final String message;

  NovelDownloadInfoError(this.message);
}

class NovelDownloadInfoCubit extends Cubit<NovelDownloadInfoState> {
  final String novelId;
  final List<Volume> _volumes = [];
  final Future<w8.ExistsDownload?> Function({required String novelId})
  _loadDownload;
  final Future<w8.ReadingHistory?> Function({required String novelId})
  _loadHistoryById;
  final Future<void> Function({required String novelId}) _removeDownload;
  int _loadGen = 0;
  int _historyGen = 0;

  NovelDownloadInfoCubit(
    this.novelId, {
    Future<w8.ExistsDownload?> Function({required String novelId})?
    loadDownload,
    Future<w8.ReadingHistory?> Function({required String novelId})?
    loadHistoryById,
    Future<void> Function({required String novelId})? removeDownload,
  }) : _loadDownload = loadDownload ?? w8.existsDownload,
       _loadHistoryById = loadHistoryById ?? w8.novelHistoryById,
       _removeDownload = removeDownload ?? w8.deleteDownload,
       super(NovelDownloadInfoInitial());

  List<Volume> get volumes => _volumes;

  Future<void> load() async {
    if (isClosed) return;
    final gen = ++_loadGen;
    try {
      final download = await _loadDownload(novelId: novelId);
      if (isClosed || gen != _loadGen) return;
      if (download == null) {
        emit(NovelDownloadInfoError('未找到下载信息'));
        return;
      }

      // 从下载数据构建卷和章节列表
      final sortedVolumes = [...download.novelDownloadVolume]
        ..sort((a, b) => a.volumeIdx.compareTo(b.volumeIdx));
      final volumes =
          sortedVolumes
              .map((volume) {
                final rawChapters =
                    download.novelDownloadChapter
                        .where((chapter) => chapter.volumeId == volume.id)
                        .toList()
                      ..sort((a, b) => a.chapterIdx.compareTo(b.chapterIdx));
                final chapters =
                    rawChapters
                        .map(
                          (chapter) => Chapter(
                            aid: chapter.aid,
                            cid: chapter.id,
                            title: chapter.title,
                            url: chapter.url,
                          ),
                        )
                        .toList();
                // 只返回有章节的卷
                if (chapters.isEmpty) return null;
                return Volume(
                  id: volume.id,
                  title: volume.title,
                  chapters: chapters,
                );
              })
              .where((volume) => volume != null) // 过滤掉 null
              .map((volume) => volume!) // 将非空的卷转换为非空类型
              .toList();

      final history = await _loadHistoryById(novelId: novelId);
      if (isClosed || gen != _loadGen) return;
      _volumes
        ..clear()
        ..addAll(volumes);
      emit(
        NovelDownloadInfoLoaded(
          download: download,
          volumes: volumes,
          readingHistory: history,
        ),
      );
    } catch (e) {
      if (isClosed || gen != _loadGen) return;
      emit(NovelDownloadInfoError(e.toString()));
    }
  }

  Future<void> loadHistory() async {
    if (isClosed) return;
    final loadGen = _loadGen;
    final histGen = ++_historyGen;
    final w8.ReadingHistory? readingHistory;
    try {
      readingHistory = await _loadHistoryById(novelId: novelId);
    } catch (_) {
      return;
    }
    if (isClosed || loadGen != _loadGen || histGen != _historyGen) return;
    if (state is NovelDownloadInfoLoaded) {
      final currentState = state as NovelDownloadInfoLoaded;
      emit(
        NovelDownloadInfoLoaded(
          download: currentState.download,
          volumes: currentState.volumes,
          readingHistory: readingHistory,
        ),
      );
    }
  }

  void acceptListeningPosition(ReadingProgress progress) {
    final current = state;
    if (isClosed ||
        current is! NovelDownloadInfoLoaded ||
        progress.bookId != novelId) {
      return;
    }
    _historyGen++;
    emit(
      NovelDownloadInfoLoaded(
        download: current.download,
        volumes: current.volumes,
        readingHistory: progress.toHistory(),
      ),
    );
  }

  Future<void> deleteDownload() async {
    try {
      await _removeDownload(novelId: novelId);
    } catch (e) {
      if (!isClosed && state is NovelDownloadInfoLoaded) {
        emit(NovelDownloadInfoError(e.toString()));
      }
    }
  }
}
