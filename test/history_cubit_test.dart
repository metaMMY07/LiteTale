import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/history_cubit.dart';
import 'package:wild/src/rust/frb_generated.dart';
import 'package:wild/src/rust/api/wenku8.dart';

class _HistoryRustApi extends Fake implements RustLibApi {
  final items = <ReadingHistory>[
    ReadingHistory(
      novelId: '101',
      novelName: '书一',
      author: '作者',
      cover: '',
      volumeId: 'v1',
      volumeName: '第一卷',
      chapterId: 'c1',
      chapterTitle: '第一章',
      progressPage: 0,
      progress: 0,
      lastReadAt: 1000,
    ),
    ReadingHistory(
      novelId: '102',
      novelName: '书二',
      author: '作者',
      cover: '',
      volumeId: 'v1',
      volumeName: '第一卷',
      chapterId: 'c2',
      chapterTitle: '第二章',
      progressPage: 0,
      progress: 0,
      lastReadAt: 900,
    ),
  ];
  Object? deleteError;

  @override
  Future<List<ReadingHistory>> crateApiWenku8ListReadingHistory({
    required int offset,
    required int limit,
  }) async => items.skip(offset).take(limit).toList();

  @override
  Future<void> crateApiWenku8DeleteHistoryByNovelId({
    required String novelId,
  }) async {
    if (deleteError != null) throw deleteError!;
    items.removeWhere((h) => h.novelId == novelId);
  }
}

void main() {
  test('HistoryCubit.deleteHistory preserves loaded items on failure and removes on success', () async {
    final api = _HistoryRustApi();
    RustLib.initMock(api: api);
    final cubit = HistoryCubit();
    addTearDown(cubit.close);

    await cubit.load();
    expect(cubit.state, isA<HistoryLoaded>());
    expect((cubit.state as HistoryLoaded).histories.map((h) => h.novelId), [
      '101',
      '102',
    ]);

    api.deleteError = StateError('disk full');
    await expectLater(cubit.deleteHistory('101'), throwsStateError);
    expect(cubit.state, isA<HistoryLoaded>());
    expect((cubit.state as HistoryLoaded).histories.map((h) => h.novelId), [
      '101',
      '102',
    ]);

    api.deleteError = null;
    await cubit.deleteHistory('101');
    expect(cubit.state, isA<HistoryLoaded>());
    expect((cubit.state as HistoryLoaded).histories.map((h) => h.novelId), [
      '102',
    ]);
  });
}
