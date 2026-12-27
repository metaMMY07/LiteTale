import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/articlelist_cubit.dart';
import 'package:wild/cubits/category_cubit.dart';
import 'package:wild/cubits/toplist_cubit.dart';
import 'package:wild/pages/home/account_cubit.dart';
import 'package:wild/src/rust/api/wenku8.dart';
import 'package:wild/src/rust/wenku8/models.dart';

PageStatsNovelCover _page(String aid, String title) => PageStatsNovelCover(
  currentPage: 1,
  maxPage: 2,
  records: [
    NovelCover(aid: aid, title: title, img: '', detailUrl: ''),
  ],
);

void main() {
  test('AccountCubit ignores late result after close', () async {
    final pending = Completer<UserDetail>();
    final cubit = AccountCubit(loadDetail: () => pending.future);
    final future = cubit.loadUserDetail();
    await cubit.close();
    pending.complete(
      const UserDetail(
        username: 'u',
        userId: '',
        nickname: 'n',
        level: '',
        title: '',
        sex: '',
        email: '',
        qq: '',
        msn: '',
        web: '',
        registerDate: '',
        contributePoint: '',
        experienceValue: '',
        holdingPoints: '',
        quantityOfFriends: '',
        quantityOfMail: '',
        quantityOfCollection: '',
        quantityOfRecommendDaily: '',
        personalizedSignature: '',
        personalizedDescription: '',
      ),
    );
    await future;
    expect(cubit.isClosed, isTrue);
  });

  test('ToplistCubit discards stale sort responses and guards close', () async {
    final first = Completer<PageStatsNovelCover>();
    final second = Completer<PageStatsNovelCover>();
    var calls = 0;
    final cubit = ToplistCubit(
      loadToplist: ({required sort, required page}) {
        calls++;
        return calls == 1 ? first.future : second.future;
      },
    );

    final f1 = cubit.loadNovels();
    cubit.setSort('allvisit');
    second.complete(_page('2', '新榜单'));
    await Future<void>.delayed(Duration.zero);
    first.complete(_page('1', '旧榜单'));
    await f1;

    final loaded = cubit.state as ToplistLoaded;
    expect(loaded.sort, 'allvisit');
    expect(loaded.novels.map((n) => n.id), ['2']);

    final third = Completer<PageStatsNovelCover>();
    final closeCubit = ToplistCubit(
      loadToplist: ({required sort, required page}) => third.future,
    );
    final f3 = closeCubit.loadNovels();
    await closeCubit.close();
    third.completeError(StateError('late error'));
    await f3;
    expect(closeCubit.isClosed, isTrue);
  });

  test('ArticlelistCubit discards stale load on refresh and guards close', () async {
    final first = Completer<PageStatsNovelCover>();
    final second = Completer<PageStatsNovelCover>();
    var calls = 0;
    final cubit = ArticlelistCubit(
      loadArticlelist: ({required fullflag, required page}) {
        calls++;
        return calls == 1 ? first.future : second.future;
      },
    );

    final f1 = cubit.loadNovels();
    final f2 = cubit.loadNovels(refresh: true);
    second.complete(_page('2', '刷新结果'));
    await f2;
    first.complete(_page('1', '过期结果'));
    await f1;

    final loaded = cubit.state as ArticlelistLoaded;
    expect(loaded.novels.map((n) => n.id), ['2']);

    final closeCubit = ArticlelistCubit(
      loadArticlelist: ({required fullflag, required page}) async => _page('3', 'x'),
    );
    final f3 = closeCubit.loadNovels();
    await closeCubit.close();
    await f3;
    expect(closeCubit.isClosed, isTrue);
  });

  test('CategoryCubit discards stale viewMode results and guards close', () async {
    final first = Completer<PageStatsNovelCover>();
    final second = Completer<PageStatsNovelCover>();
    var calls = 0;
    final cubit = CategoryCubit(
      loadTagGroups: () async => const [TagGroup(title: '题材', tags: ['校园'])],
      loadTagPage: ({required tag, required v, required pageNumber}) {
        calls++;
        return calls == 1 ? first.future : second.future;
      },
    );

    await cubit.loadTags();
    cubit.selectTag('校园');
    cubit.setViewMode('1');
    second.complete(_page('2', '新视图'));
    await Future<void>.delayed(Duration.zero);
    first.complete(_page('1', '旧视图'));
    await Future<void>.delayed(Duration.zero);

    final loaded = cubit.state as CategoryLoaded;
    expect(loaded.viewMode, '1');
    expect(loaded.novels.map((n) => n.id), ['2']);

    final lateTags = Completer<List<TagGroup>>();
    final closeCubit = CategoryCubit(
      loadTagGroups: () => lateTags.future,
      loadTagPage: ({required tag, required v, required pageNumber}) async => _page('1', 'x'),
    );
    final ft = closeCubit.loadTags();
    await closeCubit.close();
    lateTags.complete(const []);
    await ft;
    expect(closeCubit.isClosed, isTrue);
  });

  test('Articlelist, Toplist, and Category stop hasMore when currentPage >= maxPage', () async {
    PageStatsNovelCover finalPage(String aid) => PageStatsNovelCover(
      currentPage: 2,
      maxPage: 2,
      records: [NovelCover(aid: aid, title: '末页', img: '', detailUrl: '')],
    );

    final article = ArticlelistCubit(
      loadArticlelist: ({required fullflag, required page}) async => finalPage('1'),
    );
    await article.loadNovels();
    expect((article.state as ArticlelistLoaded).hasMore, isFalse);
    await article.close();

    final toplist = ToplistCubit(
      loadToplist: ({required sort, required page}) async => finalPage('2'),
    );
    await toplist.loadNovels();
    expect((toplist.state as ToplistLoaded).hasMore, isFalse);
    await toplist.close();

    final category = CategoryCubit(
      loadTagGroups: () async => const [TagGroup(title: '题材', tags: ['校园'])],
      loadTagPage: ({required tag, required v, required pageNumber}) async => finalPage('3'),
    );
    await category.loadTags();
    category.selectTag('校园');
    await Future<void>.delayed(Duration.zero);
    expect((category.state as CategoryLoaded).hasMore, isFalse);
    await category.close();
  });

  test('concurrent non-refresh loadNovels deduplicate while refresh supersedes', () async {
    final gate = Completer<PageStatsNovelCover>();
    var calls = 0;

    final article = ArticlelistCubit(
      loadArticlelist: ({required fullflag, required page}) {
        calls++;
        return calls == 1 ? gate.future : Future.value(_page('2', '刷新'));
      },
    );
    final a1 = article.loadNovels();
    final a2 = article.loadNovels();
    expect(calls, 1);
    final a3 = article.loadNovels(refresh: true);
    gate.complete(_page('1', '旧'));
    await Future.wait([a1, a2, a3]);
    expect(calls, 2);
    expect((article.state as ArticlelistLoaded).novels.map((n) => n.id), ['2']);
    await article.close();

    final tGate = Completer<PageStatsNovelCover>();
    var tCalls = 0;
    final toplist = ToplistCubit(
      loadToplist: ({required sort, required page}) {
        tCalls++;
        return tCalls == 1 ? tGate.future : Future.value(_page('2', '刷新'));
      },
    );
    final t1 = toplist.loadNovels();
    final t2 = toplist.loadNovels();
    expect(tCalls, 1);
    final t3 = toplist.loadNovels(refresh: true);
    tGate.complete(_page('1', '旧'));
    await Future.wait([t1, t2, t3]);
    expect(tCalls, 2);
    expect((toplist.state as ToplistLoaded).novels.map((n) => n.id), ['2']);
    await toplist.close();

    final cGate = Completer<PageStatsNovelCover>();
    var cCalls = 0;
    final category = CategoryCubit(
      loadTagGroups: () async => const [TagGroup(title: '题材', tags: ['校园'])],
      loadTagPage: ({required tag, required v, required pageNumber}) {
        cCalls++;
        return cCalls == 1 ? cGate.future : Future.value(_page('2', '刷新'));
      },
    );
    await category.loadTags();
    category.selectTag('校园');
    final c1 = category.loadNovels();
    expect(cCalls, 1);
    final c2 = category.loadNovels(refresh: true);
    cGate.complete(_page('1', '旧'));
    await Future.wait([c1, c2]);
    expect(cCalls, 2);
    expect((category.state as CategoryLoaded).novels.map((n) => n.id), ['2']);
    await category.close();
  });
}
