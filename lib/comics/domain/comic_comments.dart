/// A comment on one chapter, rather than a review of the whole comic.
class ComicChapterComment {
  const ComicChapterComment({
    required this.id,
    required this.text,
    this.userName = '',
    this.userId = '',
    this.createdAt = '',
  });

  final String id;
  final String text;
  final String userName;
  final String userId;
  final String createdAt;

  String get key => id.isNotEmpty ? id : '$userId|$createdAt|$text';

  factory ComicChapterComment.fromJson(Map<String, dynamic> json) =>
      ComicChapterComment(
        id: json['id']?.toString() ?? '',
        text: (json['comment'] ?? json['roast'] ?? '').toString().trim(),
        userName: json['user_name']?.toString() ?? '',
        userId: json['user_id']?.toString() ?? '',
        createdAt: json['create_at']?.toString() ?? '',
      );
}

class ComicChapterCommentsPage {
  const ComicChapterCommentsPage({
    required this.chapterId,
    required this.items,
    required this.total,
    required this.offset,
  });

  final String chapterId;
  final List<ComicChapterComment> items;
  final int total;
  final int offset;
  // COPY may cap pages at 10 even when a larger limit was requested.
  int get nextOffset => offset + items.length;
  bool get hasMore => items.isNotEmpty && nextOffset < total;
}
