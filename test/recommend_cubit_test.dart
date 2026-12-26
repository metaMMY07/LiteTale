import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/recommend_cubit.dart';
import 'package:wild/services/light_novel_shelf_service.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' show PageStatsNovelCover;
import 'package:wild/src/rust/wenku8/models.dart';

const shelfBook = LightNovelShelfBook(
  id: 123,
  title: '示例',
  coverUrl: 'https://example.com/cover.webp',
  uploaderName: '',
  category: '',
);

void main() {
  test(
    'slow supplemental feed does not delay existing recommendations',
    () async {
      final shelfResult = Completer<List<LightNovelShelfBook>>();
      final cubit = RecommendCubit(
        loadWenku8: () async => [],
        loadShelf: (_) => shelfResult.future,
      );
      final loading = cubit.load();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state, isA<RecommendLoaded>());
      expect((cubit.state as RecommendLoaded).lightNovelShelfBooks, isEmpty);
      shelfResult.complete([shelfBook]);
      await loading;
      expect((cubit.state as RecommendLoaded).lightNovelShelfBooks, [
        shelfBook,
      ]);
      await cubit.close();
    },
  );

  test('optional source failure leaves Wenku8 available', () async {
    final cubit = RecommendCubit(
      loadWenku8: () async => [],
      loadShelf: (_) async => throw StateError('offline'),
    );
    await cubit.load();
    expect(cubit.state, isA<RecommendLoaded>());
    expect((cubit.state as RecommendLoaded).lightNovelShelfBooks, isEmpty);
    await cubit.close();
  });

  test('supplemental books remain available if Wenku8 is offline', () async {
    final cubit = RecommendCubit(
      loadWenku8: () async => throw StateError('offline'),
      loadShelf: (_) async => [shelfBook],
    );
    await cubit.load();
    expect(cubit.state, isA<RecommendLoaded>());
    expect((cubit.state as RecommendLoaded).lightNovelShelfBooks, [shelfBook]);
    await cubit.close();
  });

  test('a stale request cannot overwrite refreshed results', () async {
    final first = Completer<List<HomeBlock>>();
    var calls = 0;
    final cubit = RecommendCubit(
      loadWenku8: () => calls++ == 0 ? first.future : Future.value([]),
      loadShelf: (refresh) async => refresh ? [shelfBook] : [],
    );
    final staleRequest = cubit.load();
    await cubit.load(forceRefresh: true);
    first.complete([]);
    await staleRequest;
    expect((cubit.state as RecommendLoaded).lightNovelShelfBooks, [shelfBook]);
    await cubit.close();
  });

  test('completion after closing the page is ignored', () async {
    final first = Completer<List<HomeBlock>>();
    final cubit = RecommendCubit(
      loadWenku8: () => first.future,
      loadShelf: (_) async => [],
    );
    final loading = cubit.load();
    await cubit.close();
    first.complete([]);
    await loading;
  });

  test('late shelf arrival preserves loadingMore and moreError state', () async {
    final previousSource = activeSource.value;
    addTearDown(() => activeSource.value = previousSource);
    activeSource.value = SourceId.lnovel;

    final shelfGate = Completer<List<LightNovelShelfBook>>();
    final pageGate = Completer<PageStatsNovelCover>();
    final cubit = RecommendCubit(
      loadWenku8: () async => [
        const HomeBlock(
          title: '推荐',
          list: [NovelCover(aid: 'lns:1', title: '一', img: '', detailUrl: '')],
        ),
      ],
      loadShelf: (_) => shelfGate.future,
      loadMore: (_, page) => pageGate.future,
    );
    addTearDown(cubit.close);

    final initialLoad = cubit.load();
    await Future<void>.delayed(Duration.zero);
    expect((cubit.state as RecommendLoaded).hasMore, isTrue);

    final moreLoad = cubit.loadMore();
    expect((cubit.state as RecommendLoaded).loadingMore, isTrue);

    shelfGate.complete([shelfBook]);
    await initialLoad;
    final whileLoading = cubit.state as RecommendLoaded;
    expect(whileLoading.lightNovelShelfBooks, [shelfBook]);
    expect(whileLoading.loadingMore, isTrue);

    final failure = StateError('page error');
    pageGate.completeError(failure);
    await moreLoad;
    expect((cubit.state as RecommendLoaded).moreCause, failure);
  });

  test('late shelf arrival after loadMore failure keeps moreError/moreCause', () async {
    final previousSource = activeSource.value;
    addTearDown(() => activeSource.value = previousSource);
    activeSource.value = SourceId.lnovel;

    final shelfGate = Completer<List<LightNovelShelfBook>>();
    final failure = StateError('boom');
    final cubit = RecommendCubit(
      loadWenku8: () async => const [],
      loadShelf: (_) => shelfGate.future,
      loadMore: (_, page) async => throw failure,
    );
    addTearDown(cubit.close);

    final initialLoad = cubit.load();
    await Future<void>.delayed(Duration.zero);
    await cubit.loadMore();
    expect((cubit.state as RecommendLoaded).moreError, isNotNull);
    expect((cubit.state as RecommendLoaded).moreCause, failure);

    shelfGate.complete([shelfBook]);
    await initialLoad;
    final merged = cubit.state as RecommendLoaded;
    expect(merged.lightNovelShelfBooks, [shelfBook]);
    expect(merged.moreError, isNotNull);
    expect(merged.moreCause, failure);
  });

  test('showWenku8WebViewFallback resets paging lock so later loadMore works', () async {
    final previousSource = activeSource.value;
    addTearDown(() => activeSource.value = previousSource);
    activeSource.value = SourceId.lnovel;

    final stuckPage = Completer<PageStatsNovelCover>();
    var calls = 0;
    final cubit = RecommendCubit(
      loadWenku8: () async => const [],
      loadShelf: (_) async => const [],
      loadMore: (_, page) {
        calls++;
        if (calls == 1) return stuckPage.future;
        return Future.value(
          PageStatsNovelCover(
            currentPage: page,
            maxPage: 2,
            records: const [NovelCover(aid: 'lns:2', title: '二', img: '', detailUrl: '')],
          ),
        );
      },
    );
    addTearDown(cubit.close);

    await cubit.load();
    final firstMore = cubit.loadMore();
    activeSource.value = SourceId.wenku8;
    expect(
      cubit.showWenku8WebViewFallback(const [
        HomeBlock(
          title: '首页',
          list: [NovelCover(aid: '1', title: '一', img: '', detailUrl: '')],
        ),
      ]),
      isTrue,
    );
    stuckPage.complete(
      const PageStatsNovelCover(currentPage: 1, maxPage: 2, records: []),
    );
    await firstMore;

    activeSource.value = SourceId.lnovel;
    await cubit.load();
    await cubit.loadMore();
    expect((cubit.state as RecommendLoaded).moreBooks.map((b) => b.aid), [
      'lns:2',
    ]);
  });
}
