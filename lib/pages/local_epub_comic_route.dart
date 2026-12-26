import 'package:flutter/material.dart';
import 'package:wild/l10n/app_strings.dart';
import 'package:wild/services/epub/local_epub_comic.dart';
import 'package:wild/services/epub/local_epub_library.dart';
import 'package:wild/services/reading_progress.dart';
import 'package:wild/sources/source_api.dart' as api;

import 'comics/comic_routes.dart';

/// Returns false for prose so the caller can continue with its novel route.
Future<bool> tryOpenLocalComic(
  BuildContext context,
  LocalEpubLibrary library,
  String id, {
  ReadingProgressQueue? progress,
}) async {
  final platform = Theme.of(context).platform;
  if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
    return false;
  }
  final book = library.book(id);
  if (book == null) return false;
  final route = ModalRoute.of(context);
  try {
    final index = await library.ensureComicIndex(id);
    if (!library.isComic(id)) return false;
    final source = LocalEpubComic(library, book, index, progress: progress);
    var page = 0;
    if (identical(library, LocalEpubLibrary.instance)) {
      try {
        final saved = await api.novelHistoryById(novelId: id);
        if (saved != null) {
          page = index.resumePage(
            book,
            saved.chapterId,
            saved.progressPage,
            fromComic: saved.volumeId == LocalEpubComic.volume,
          );
        }
      } catch (_) {
        // A missing history database must not prevent offline reading.
      }
    }
    if (!context.mounted ||
        route?.isCurrent == false ||
        !identical(library.book(id), book)) {
      return true;
    }
    await openComicReader(
      context,
      repository: source,
      detail: source.detail,
      chapterId: book.id,
      initialPageIndex: page,
      chapters: [source.content.chapter],
    );
    await (progress ?? ReadingProgressQueue.instance).flushBounded();
    return true;
  } catch (error) {
    if (platform != TargetPlatform.iOS && library.comicIndex(id) == null) {
      return false;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.uiField('无法打开本地漫画', error))));
    }
    return true;
  }
}
