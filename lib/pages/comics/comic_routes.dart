import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/android_detail_insets.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_cover_motion.dart';

import 'comic_account_page.dart';
import 'comic_detail_page.dart';
import 'comic_home_page.dart';
import 'comic_reader_page.dart';
import 'comic_search_page.dart';
import 'comic_source_manager_page.dart';

const comicDetailRouteName = '/comics/detail';
const comicReaderRouteName = '/comics/reader';

Future<void> openComicDetail(
  BuildContext context, {
  required ComicRepository repository,
  required ComicSummary comic,
  Object? heroTag,
  BookCoverFlight? coverFlight,
}) {
  Widget buildPage(BuildContext _) {
    final page = ComicDetailPage(
      repository: repository,
      comicId: comic.pathWord,
      initialComic: comic,
      heroTag: heroTag ?? coverFlight?.tag,
    );
    if (usesAppleGlass) return AppleDetailGlass(child: page);
    return usesMaterialYou ? AndroidDetailInsets(child: page) : page;
  }

  final settings = const RouteSettings(name: comicDetailRouteName);
  return Navigator.of(context).push(
    coverFlight != null
        ? BookCoverRoute<void>(
          settings: settings,
          builder: buildPage,
          flight: coverFlight,
        )
        : HorizontalCoverPageRoute<void>(
          settings: settings,
          builder: buildPage,
        ),
  );
}

Future<void> openComicReader(
  BuildContext context, {
  required ComicReaderSource repository,
  required ComicDetail detail,
  required String chapterId,
  int initialPageIndex = 0,
  List<ComicChapter> chapters = const [],
}) {
  return Navigator.of(context).push(
    HorizontalCoverPageRoute<void>(
      settings: const RouteSettings(name: comicReaderRouteName),
      builder: (_) {
        final page = ComicReaderPage(
          repository: repository,
          detail: detail,
          initialChapterId: chapterId,
          initialPageIndex: initialPageIndex,
          chapters: chapters,
        );
        return usesAppleGlass ? AppleDetailGlass(child: page) : page;
      },
    ),
  );
}

Future<void> openComicSearch(
  BuildContext context, {
  required ComicRepository repository,
}) {
  return Navigator.of(context).push(
    HorizontalCoverPageRoute<void>(
      builder: (_) => ComicSearchPage(repository: repository),
    ),
  );
}

Future<void> openComicCategory(
  BuildContext context, {
  required ComicRepository repository,
  String title = '分类浏览',
  String initialOrdering = 'popular',
  String? initialTheme,
  String? initialTop,
}) {
  return Navigator.of(context).push(
    HorizontalCoverPageRoute<void>(
      builder:
          (_) => ComicCategoryPage(
            repository: repository,
            title: title,
            initialOrdering: initialOrdering,
            initialTheme: initialTheme,
            initialTop: initialTop,
          ),
    ),
  );
}

Future<void> openComicTopicDetail(
  BuildContext context, {
  required ComicRepository repository,
  required ComicTopic topic,
}) {
  return Navigator.of(context).push(
    HorizontalCoverPageRoute<void>(
      builder:
          (_) => ComicTopicDetailPage(repository: repository, topic: topic),
    ),
  );
}

Future<void> openComicAccountPage(
  BuildContext context, {
  ComicRepository? repository,
}) async {
  if (repository != null && repository.config.site != ComicSite.copy) {
    await openComicSourceSettingsForRepository(context, repository);
    return;
  }
  final repo =
      repository ??
      await ComicWorkspaceController.instance.ensureCopyRepository();
  if (!context.mounted) return;
  await Navigator.of(context).push(
    HorizontalCoverPageRoute<void>(
      builder: (_) => ComicAccountPage(repository: repo),
    ),
  );
}
