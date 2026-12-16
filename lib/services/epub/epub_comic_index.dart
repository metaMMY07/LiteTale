import 'epub_models.dart';

/// Page order comes from the rendered spine, never ZIP order, file names or
/// the deduplicated asset map. One asset can occur on several different pages.
class EpubComicIndex {
  EpubComicIndex._(this.assets, this.chapters, this.isComic);
  factory EpubComicIndex.pdf(int count) {
    if (count < 1 || count > 10000) throw const FormatException('PDF 页数无效');
    return EpubComicIndex._(
      List.generate(count, (i) => i, growable: false),
      List.filled(count, 0),
      true,
    );
  }
  final List<int> assets;
  final List<int> chapters;
  final bool isComic;

  String url(LocalEpubBook book, int page) =>
      book.format == 'pdf'
          ? 'local-pdf:${book.digest}/$page.jpg'
          : epubAssetUrl(book.digest, book.assetNames[assets[page]]);

  int resumePage(
    LocalEpubBook book,
    String chapterId,
    int savedPage, {
    required bool fromComic,
  }) {
    if (assets.isEmpty) return 0;
    if (fromComic) return savedPage.clamp(0, assets.length - 1);
    // Old readers saved a separate EPUB chapter for each page.
    var chapter = 0;
    while (chapter < book.chapters.length &&
        book.chapterId(chapter) != chapterId) {
      chapter++;
    }
    if (chapter == book.chapters.length) return 0;
    final first = chapters.indexWhere((value) => value >= chapter);
    return first < 0 ? assets.length - 1 : first;
  }

  Map<String, Object> toJson() => {
    'assets': assets,
    'chapters': chapters,
    'comic': isComic,
  };

  static EpubComicIndex? decode(
    Object? json,
    int assetCount,
    int chapterCount,
  ) {
    if (json is! Map) return null;
    final images = json['assets'], positions = json['chapters'];
    if (images is! List ||
        positions is! List ||
        images.length != positions.length ||
        images.length > 100000 ||
        json['comic'] is! bool) {
      return null;
    }
    var previous = 0;
    for (var i = 0; i < images.length; i++) {
      final image = images[i], chapter = positions[i];
      if (image is! int ||
          image < 0 ||
          image >= assetCount ||
          chapter is! int ||
          chapter < previous ||
          chapter >= chapterCount) {
        return null;
      }
      previous = chapter;
    }
    return EpubComicIndex._(
      List<int>.unmodifiable(images),
      List<int>.unmodifiable(positions),
      images.isNotEmpty && json['comic'] == true,
    );
  }

  static EpubComicIndex build(
    String digest,
    Iterable<String> names,
    Iterable<String> contents, {
    bool imageArchive = false,
  }) {
    final byUrl = names.toList().asMap().map(
      (i, name) => MapEntry(epubAssetUrl(digest, name), i),
    );
    final images = <int>[], chapters = <int>[];
    var chapter = 0, chars = 0, longest = 0;
    final marker = RegExp(
      r'<!--image-->(epub-asset:[a-f0-9]{64}/[a-f0-9]{64}\.[a-z0-9]+)<!--image-->',
    );
    for (final content in contents) {
      final text =
          content.replaceAllMapped(marker, (match) {
            final image = byUrl[match[1]];
            if (image == null) return match[0]!;
            if (images.length >= 100000) {
              throw const EpubImportException('EPUB 图片页数量过多');
            }
            images.add(image);
            chapters.add(chapter);
            return '';
          }).trim();
      chars += text.length;
      if (text.length > longest) longest = text.length;
      chapter++;
    }
    // Permit page numbers and short credits, but keep illustrated prose in
    // the novel reader. The library can override the classification per book.
    final comic =
        imageArchive && images.isNotEmpty ||
        images.length >= 2 && longest <= 180 && chars <= 32 + images.length * 8;
    return EpubComicIndex._(
      List.unmodifiable(images),
      List.unmodifiable(chapters),
      comic,
    );
  }
}
