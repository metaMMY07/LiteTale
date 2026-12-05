import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/reader_draggable_sheet.dart';

class ComicReadingLocation {
  const ComicReadingLocation(
    this.chapterId,
    this.pageIndex, {
    this.isPageBookmark = false,
  });
  final String chapterId;
  final int pageIndex;
  final bool isPageBookmark;
}

Future<ComicReadingLocation?> showComicReadingDirectory(
  BuildContext context, {
  required List<ComicChapter> chapters,
  required List<ComicPageBookmark> bookmarks,
  required String currentChapterId,
  required int currentPageIndex,
  required bool reverseOrder,
}) async {
  if (bookmarks.isEmpty) {
    final picked = await showComicChapterPickerSheet(
      context,
      chapters: chapters,
      currentChapterId: currentChapterId,
      reverseOrder: reverseOrder,
    );
    return picked == null ? null : ComicReadingLocation(picked.id, 0);
  }
  final ordered = reverseOrder ? chapters.reversed.toList() : chapters;
  final byId = <String, ComicReadingLocation>{};
  final markRows = <Map<String, Object?>>[];
  for (var i = 0; i < bookmarks.length; i++) {
    final loc = bookmarks[i].location;
    final id = 'page-bookmark:$i';
    byId[id] = ComicReadingLocation(
      loc.chapterId,
      loc.pageIndex,
      isPageBookmark: true,
    );
    markRows.add({
      'id': id,
      'kind': 'chapter',
      'title': '${loc.chapterName} · 第 ${loc.pageIndex + 1} 页',
      'value':
          currentChapterId == loc.chapterId &&
          currentPageIndex == loc.pageIndex,
    });
  }
  final chapterRows = <Map<String, Object?>>[];
  for (final chapter in ordered) {
    final id = 'chapter:${chapter.id}';
    byId[id] = ComicReadingLocation(chapter.id, 0);
    chapterRows.add({
      'id': id,
      'kind': 'chapter',
      'title': chapter.name,
      'value': chapter.id == currentChapterId,
    });
  }
  if (usesAppleGlass && await AppleReaderPanel.available) {
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
      return null;
    }
    final selected = await AppleReaderPanel.show(
      context,
      configuration:
          () => {
            'title': '目录与书签',
            'dark': Theme.of(context).brightness == Brightness.dark,
            'accent': Theme.of(context).colorScheme.primary.toARGB32(),
            'sections': [
              {'title': '页书签', 'rows': markRows},
              {'title': '目录', 'rows': chapterRows},
            ],
          },
    );
    return byId[selected?['id']];
  }
  if (!context.mounted) return null;
  final animate = !MediaQuery.disableAnimationsOf(context);
  final route = PageRouteBuilder<ComicReadingLocation>(
    transitionDuration: animate ? readerPanelSlideDuration : Duration.zero,
    reverseTransitionDuration:
        animate ? readerPanelSlideDuration : Duration.zero,
    pageBuilder:
        (context, _, _) => IosTopBarScaffold(
          appBar: settingsAppBar(context, '目录与书签'),
          body: ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: markRows.length + chapterRows.length + 2,
            itemBuilder: (context, index) {
              if (index == 0 || index == markRows.length + 1) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    index == 0 ? '页书签' : '目录',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                );
              }
              final row =
                  index <= markRows.length
                      ? markRows[index - 1]
                      : chapterRows[index - markRows.length - 2];
              return ListTile(
                title: Text(row['title'] as String),
                selected: row['value'] == true,
                leading:
                    index <= markRows.length
                        ? const Icon(Icons.bookmark)
                        : null,
                onTap: () => Navigator.pop(context, byId[row['id']]),
              );
            },
          ),
        ),
    transitionsBuilder:
        (_, animation, _, child) =>
            animate
                ? SlideTransition(
                  position: animation.drive(
                    Tween<Offset>(
                      begin: const Offset(0, 1),
                      end: Offset.zero,
                    ).chain(CurveTween(curve: readerPanelSlideCurve)),
                  ),
                  child: child,
                )
                : child,
  );
  final picked = await Navigator.of(context).push(route);
  await route.completed;
  return picked;
}
