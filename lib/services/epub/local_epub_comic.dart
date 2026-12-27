import 'package:wild/comics/comics.dart';
import 'package:wild/services/reading_progress.dart';

import 'epub_comic_index.dart';
import 'epub_models.dart';
import 'local_epub_library.dart';

/// One local volume is one strip, even when each page has its own XHTML file.
class LocalEpubComic with ComicReaderSource {
  LocalEpubComic(
    this.library,
    this.book,
    this.index, {
    ReadingProgressQueue? progress,
  }) : revision = library.revisionFor(book.id),
       _progress = progress ?? ReadingProgressQueue.instance {
    if (index.assets.isEmpty ||
        !identical(library.book(book.id), book) ||
        !identical(library.comicIndex(book.id), index)) {
      throw const EpubImportException('本地漫画已变更或没有可读图片');
    }
  }

  static const site = ComicSite('local-epub', label: '本地漫画');
  static const volume = 'epub-comic';
  final LocalEpubLibrary library;
  final LocalEpubBook book;
  final EpubComicIndex index;
  final int revision;
  final ReadingProgressQueue _progress;
  bool get _current =>
      library.revisionFor(book.id) == revision && library.contains(book.id);

  late final detail = ComicDetail(
    comic: ComicSummary(
      site: site,
      pathWord: book.id,
      title: book.title,
      coverUrl: book.coverUrl.isEmpty ? index.url(book, 0) : book.coverUrl,
    ),
    brief: book.description,
  );

  late final content = ComicChapterContent(
    chapter: ComicChapter(
      site: site,
      comicId: book.id,
      id: book.id,
      groupId: volume,
      index: 0,
      name: book.title,
      size: index.assets.length,
    ),
    pages: List.unmodifiable(
      List.generate(
        index.assets.length,
        (i) => ComicImage(
          site: site,
          comicId: book.id,
          chapterId: book.id,
          index: i,
          url: index.url(book, i),
        ),
      ),
    ),
  );

  @override
  Future<ComicChapterContent> chapter(
    String comicId,
    String chapterId, {
    bool refresh = false,
    bool isPrefetch = false,
  }) async {
    if (!_current || comicId != book.id || chapterId != book.id) {
      throw const EpubImportException('本地漫画已移除或变更');
    }
    return content;
  }

  @override
  Future<ComicImageBytes> image(
    ComicImage page, {
    bool forceRefresh = false,
  }) async {
    if (!_current ||
        page.site != site ||
        page.comicId != book.id ||
        page.chapterId != book.id ||
        page.index < 0 ||
        page.index >= content.pages.length ||
        content.pages[page.index].url != page.url) {
      throw const EpubImportException('本地漫画页已失效');
    }
    final bytes =
        book.format == 'pdf'
            ? await library.pdfPage(book.id, page.index)
            : await library.readAsset(page.url);
    final ext = page.url.split('.').last;
    return ComicImageBytes(
      page: page,
      bytes: bytes,
      mimeType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext',
    );
  }

  @override
  Future<void> saveProgress(ComicProgress progress) async {
    if (!_current) return;
    final page = progress.safePageIndex.clamp(0, content.pages.length - 1);
    _progress.enqueue(
      ReadingProgress(
        bookId: book.id,
        title: book.title,
        volumeId: volume,
        volumeTitle: '本地漫画',
        chapterId: book.chapterId(index.chapters[page]),
        chapterTitle: '第 ${page + 1} / ${content.pages.length} 页',
        characters: 0,
        page: page,
        cover: detail.comic.coverUrl,
        author: book.author,
      ),
      isValid: () => _current,
    );
  }

  @override
  bool isPageBookmarked(String comicId, String chapterId, int pageIndex) =>
      _current &&
      comicId == book.id &&
      chapterId == book.id &&
      library.organization.comicBookmarks(book.id).containsKey(pageIndex);

  @override
  Future<bool> togglePageBookmark(ComicProgress location) async {
    if (!_current ||
        location.comicId != book.id ||
        location.chapterId != book.id ||
        location.pageIndex < 0 ||
        location.pageIndex >= content.pages.length) {
      throw const EpubImportException('漫画书签位置已失效');
    }
    return library.organization.toggleComicBookmark(
      book.id,
      location.pageIndex,
    );
  }

  @override
  List<ComicPageBookmark> pageBookmarks(String comicId) {
    if (!_current || comicId != book.id) return const [];
    final marks = library.organization.comicBookmarks(book.id);
    return [
      for (final page in marks.keys.toList()..sort())
        if (page >= 0 && page < content.pages.length)
          ComicPageBookmark(
            location: progressFor(
              detail: detail,
              content: content,
              pageIndex: page,
            ),
            createdAt: DateTime.fromMillisecondsSinceEpoch(marks[page]!),
          ),
    ];
  }
}
