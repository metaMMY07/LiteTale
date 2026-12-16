import 'comic_models.dart';
import 'comic_library.dart';

/// Both online chapters and a local EPUB supply pages to the same reader.
/// Account sessions, verification, comments and HTTP caches are online-only.
mixin ComicReaderSource {
  Future<ComicChapterContent> chapter(
    String comicId,
    String chapterId, {
    bool refresh = false,
    bool isPrefetch = false,
  });
  Future<ComicImageBytes> image(ComicImage page, {bool forceRefresh = false});
  Future<void> saveProgress(ComicProgress progress);
  bool isPageBookmarked(String comicId, String chapterId, int pageIndex);
  List<ComicPageBookmark> pageBookmarks(String comicId);
  Future<bool> togglePageBookmark(ComicProgress location);

  /// Builds the exact local progress record from a loaded detail/chapter. UI
  /// should call this only after a real page change so source/account switches
  /// cannot write a stale page.
  ComicProgress progressFor({
    required ComicDetail detail,
    required ComicChapterContent content,
    required int pageIndex,
  }) {
    final count = content.pages.length;
    final safeIndex = count <= 0 ? pageIndex : pageIndex.clamp(0, count - 1);
    return ComicProgress(
      site: detail.comic.site,
      comicId: detail.comic.pathWord,
      comicTitle: detail.comic.title,
      coverUrl: detail.comic.coverUrl,
      chapterId: content.chapter.id,
      chapterName: content.chapter.name,
      groupId: content.chapter.groupId,
      pageIndex: safeIndex,
      pageCount: count,
      updatedAt: DateTime.now(),
      isLong: content.isLong,
    );
  }
}
