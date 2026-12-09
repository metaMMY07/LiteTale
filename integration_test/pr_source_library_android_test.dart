import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wild/main.dart' as app;
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home_page.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as api;
import 'package:wild/src/rust/api/database.dart' as db;
import 'package:wild/src/rust/api/wenku8.dart' as w8;
import 'package:wild/widgets/fluid_navigation_bar.dart';
import 'multi_source_test.dart' show FixtureSource;

class _ReviewSource extends FixtureSource {
  _ReviewSource(this.id, this.bookId, this.title) : super('');
  @override
  final SourceId id;
  final String bookId, title;
  @override
  NovelCover get book =>
      NovelCover(aid: bookId, title: title, img: '', detailUrl: '');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android native startup, persisted tab sources and mixed library filters',
    (tester) async {
      Future<void> waitFor(bool Function() ready, String label) async {
        final watch = Stopwatch()..start();
        while (!ready() && watch.elapsed.inSeconds < 60) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(ready(), isTrue, reason: label);
      }

      Future<void> tab(String label) async {
        await tester.tap(
          find.descendant(
            of: find.byType(FluidNavigationBar),
            matching: find.text(label),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));
      }

      Future<void> option(String label) async {
        await waitFor(
          () =>
              find
                  .widgetWithText(AppRadioListTile<int>, label)
                  .evaluate()
                  .isNotEmpty,
          'source option $label',
        );
        await tester.tap(find.widgetWithText(AppRadioListTile<int>, label));
        await tester.pump(const Duration(milliseconds: 600));
      }

      api.bookSources[SourceId.bili] = _ReviewSource(
        SourceId.bili,
        'bili:987651',
        'PR Android Novel',
      );
      api.bookSources[SourceId.huanmeng] = _ReviewSource(
        SourceId.huanmeng,
        'hm:987652',
        'PR Android Other',
      );
      await app.main();
      await waitFor(
        () => find.byType(FluidNavigationBar).evaluate().isNotEmpty,
        'production homepage',
      );
      final controller = ComicWorkspaceController.instance;
      controller.setComicMode(false);
      await api.selectSource(SourceId.bili);

      final folder = await getTemporaryDirectory();
      final file = File('${folder.path}/pr_android_library.json');
      final transport = ComicHttpTransport();
      final repo = ComicRepository(
        config: ComicSourceConfig.copy,
        transport: transport,
        account: ComicAccountService(
          config: ComicSourceConfig.copy,
          transport: transport,
          store: MemoryComicAccountStore(),
        ),
        library: ComicLibraryService(FileComicLibraryStore(file)),
      );
      await repo.ensureReady();
      const comic = ComicSummary(
        site: ComicSite.copy,
        pathWord: 'pr-android',
        title: 'PR Android Comic',
        coverUrl: '',
      );
      if (!await repo.isBookmarked(comic.pathWord)) {
        await repo.toggleBookmark(
          const ComicDetail(comic: comic, brief: '', groups: {}),
        );
      }
      await repo.library.recordProgress(
        ComicProgress(
          site: ComicSite.copy,
          comicId: comic.pathWord,
          comicTitle: comic.title,
          coverUrl: '',
          chapterId: 'c17',
          chapterName: 'Chapter 17',
          groupId: 'default',
          pageIndex: 5,
          pageCount: 29,
          updatedAt: DateTime.now(),
        ),
      );
      controller.attachRepository(repo, attachDefaultPresenter: false);
      for (final id in ['bili:987651', 'hm:987652']) {
        await api.addBookshelf(aid: id);
        await w8.updateHistory(
          novelId: id,
          novelName:
              id.startsWith('bili') ? 'PR Android Novel' : 'PR Android Other',
          volumeId: 'v',
          volumeName: 'Volume',
          chapterId: 'c',
          chapterTitle: 'Chapter',
          progress: 0,
          progressPage: 3,
          cover: '',
          author: 'QA',
        );
      }
      await api.selectBookshelfSource(SourceId.bili.name);
      await api.selectHistorySource('comics:copy');
      expect(
        await db.loadProperty(key: 'litetale.active_source'),
        SourceId.bili.name,
      );
      expect(
        await db.loadProperty(key: 'litetale.bookshelf_source'),
        SourceId.bili.name,
      );
      expect(
        await db.loadProperty(key: 'litetale.history_source'),
        'comics:copy',
      );
      api.bookshelfSelectedSource.value = 'all';
      api.historySelectedSource.value = 'all';
      await api.loadSourceSelection();
      expect(api.bookshelfSelectedSource.value, SourceId.bili.name);
      expect(api.historySelectedSource.value, 'comics:copy');

      final home = tester.element(find.byType(HomePage));
      await home.read<BookshelfCubit>().loadLocalShelves(refresh: true);
      await tab('书架');
      await waitFor(
        () => find.text('PR Android Novel').evaluate().isNotEmpty,
        'novel shelf',
      );
      expect(find.text('PR Android Comic'), findsNothing);
      // Android's own bottom source picker, rather than an iOS channel mock.
      await tester.tap(find.text(SourceId.bili.label).first);
      await option('全部书源');
      await waitFor(
        () => find.text('PR Android Comic').evaluate().isNotEmpty,
        'mixed shelf comic',
      );
      expect(find.text('PR Android Novel'), findsWidgets);
      expect(activeSource.value, SourceId.bili);
      await tab('历史');
      await waitFor(
        () => find.text('PR Android Comic').evaluate().isNotEmpty,
        'comic history',
      );
      expect(find.textContaining('第 6 / 29 页', findRichText: true), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('history-source-switch')));
      await option('全部书源');
      await waitFor(
        () => find.text('PR Android Novel').evaluate().isNotEmpty,
        'mixed history novel',
      );
      expect(find.text('PR Android Comic'), findsWidgets);
      expect(activeSource.value, SourceId.bili);
      expect(api.bookshelfSelectedSource.value, 'all');
      expect(api.historySelectedSource.value, 'all');
      await binding.convertFlutterSurfaceToImage();
      await tester.pump();
      await binding.takeScreenshot('pr8-pr10-android-mixed-history');
    },
  );
}
