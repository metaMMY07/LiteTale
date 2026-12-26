import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/domain/comic_models.dart';

void main() {
  test('detail parses groups and public access flags', () {
    final detail = ComicDetail.fromJson({
      'is_lock': false,
      'is_login': true,
      'is_vip': false,
      'is_banned': false,
      'comic': {
        'name': '腦洞學生會',
        'path_word': 'naoodngxueshenghui',
        'cover': 'https://img.example/cover.jpg',
        'author': [
          {'name': 'むちまろ', 'path_word': 'muchimaro'},
        ],
        'theme': [
          {'name': '歡樂向', 'path_word': 'huanlexiang', 'count': 7},
        ],
        'status': {'value': 1, 'display': '連載中'},
        'free_type': {'value': 1, 'display': '免費'},
        'last_chapter': {'uuid': 'c-2', 'name': '第02話'},
        'brief': '簡介',
      },
      'groups': {
        'default': {'path_word': 'default', 'name': '默認', 'count': 225},
        'tankobon': {'path_word': 'tankobon', 'name': '單行本', 'count': 13},
      },
    }, site: ComicSite.copy);

    expect(detail.comic.title, '腦洞學生會');
    expect(detail.comic.freeType, '免費');
    expect(detail.comic.lastChapterId, 'c-2');
    expect(detail.groups.keys, containsAll(['default', 'tankobon']));
    expect(detail.isLoginRequired, isTrue);
    expect(detail.brief, '簡介');
  });

  test('empty groups expose a real default fallback', () {
    final detail = ComicDetail.fromJson({
      'comic': {'name': 'x', 'path_word': 'x'},
    }, site: ComicSite.copy);
    expect(detail.groups['default']?.pathWord, 'default');
  });

  test('chapter contents follow words and keep a stable display index', () {
    final content = ComicChapterContent.fromJson(
      {
        'chapter': {
          'uuid': 'chapter',
          'name': '第01話',
          'comic_path_word': 'book',
          'group_path_word': 'default',
          'contents': [
            {'url': 'a'},
            {'url': 'b'},
            {'url': 'c'},
          ],
          'words': [2, 0, 1],
        },
      },
      site: ComicSite.copy,
      comicId: 'book',
      chapterId: 'chapter',
    );

    expect(content.pages.map((page) => page.url), ['b', 'c', 'a']);
    expect(content.pages.map((page) => page.index), [0, 1, 2]);
  });

  test('missing words keep original order and do not drop pages', () {
    final content = ComicChapterContent.fromJson(
      {
        'chapter': {
          'uuid': 'chapter',
          'name': '第01話',
          'contents': [
            {'url': 'a'},
            {'url': 'b'},
          ],
          'words': [0],
        },
      },
      site: ComicSite.copy,
      comicId: 'book',
      chapterId: 'chapter',
    );

    expect(content.pages.map((page) => page.url), ['a', 'b']);
    expect(content.pages.map((page) => page.index), [0, 1]);
  });

  test('duplicate/invalid words fall back without duplicate pages', () {
    final content = ComicChapterContent.fromJson(
      {
        'chapter': {
          'uuid': 'chapter',
          'name': '第01話',
          'contents': [
            {'url': 'a'},
            {'url': 'b'},
          ],
          'words': [0, 0],
        },
      },
      site: ComicSite.copy,
      comicId: 'book',
      chapterId: 'chapter',
    );

    expect(content.pages.length, 2);
    expect(content.pages.map((page) => page.url), ['a', 'b']);
  });

  test('non-finite numeric fields safely default to zero', () {
    final summary = ComicSummary.fromJson({
      'path_word': 'book',
      'name': '测试',
      'popular': double.nan,
    }, site: ComicSite.copy);
    final chapter = ComicChapter.fromJson(
      {
        'uuid': 'c1',
        'name': '第1话',
        'index': double.infinity,
        'size': double.negativeInfinity,
        'count': double.nan,
        'ordered': double.infinity,
      },
      site: ComicSite.copy,
      comicId: 'book',
    );

    expect(summary.popular, 0);
    expect(chapter.index, 0);
    expect(chapter.size, 0);
    expect(chapter.count, 0);
    expect(chapter.ordered, 0);
  });
}
