import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/services/bookshelf_organization.dart';
import 'package:wild/sources/book_source.dart';

void main() {
  test('BookshelfFolder.accepts rejects folders, cross-source comics, and malformed ids', () {
    final universal = BookshelfFolder(
      id: 'folder:1',
      title: '全部',
      sourceName: null,
    );
    final novelFolder = BookshelfFolder(
      id: 'folder:2',
      title: '文库8',
      sourceName: SourceId.wenku8.name,
    );
    final comicFolder = BookshelfFolder(
      id: 'folder:3',
      title: '漫画',
      sourceName: 'comics:copy',
    );

    expect(universal.accepts('42'), isTrue);
    expect(universal.accepts('comic:copy:abc'), isTrue);
    expect(universal.accepts('folder:99'), isFalse);

    expect(novelFolder.accepts('42'), isTrue);
    expect(novelFolder.accepts('lns:1'), isFalse);
    expect(novelFolder.accepts('comic:copy:abc'), isFalse);
    expect(novelFolder.accepts('folder:99'), isFalse);
    expect(novelFolder.accepts('unknown:123'), isFalse);

    expect(comicFolder.accepts('comic:copy:abc'), isTrue);
    expect(comicFolder.accepts('comic:other:abc'), isFalse);
    expect(comicFolder.accepts('42'), isFalse);
    expect(comicFolder.accepts('folder:99'), isFalse);
  });

  test('moveBooks refuses to place a folder id inside a universal folder', () async {
    var stored = '';
    final org = BookshelfOrganization(
      read: () async => stored,
      write: (value) async => stored = value,
    );
    addTearDown(org.dispose);

    await org.createFolder('通用');
    final folderId = org.folders.single.id;

    await expectLater(
      org.moveBooks({'folder:other'}, folderId: folderId),
      throwsStateError,
    );
  });

  test('BookshelfState.getBookBid and isBookInBookshelf ignore non-novel and malformed ids', () {
    final state = BookshelfState(
      tip: '',
      status: BookshelfStatus.success,
      bookcases: const [],
      bookcaseContents: const {},
    );
    for (final id in ['comic:copy:abc', 'folder:1', 'unknown:1']) {
      expect(state.getBookBid(id), isNull);
      expect(state.isBookInBookshelf(id), isFalse);
    }
  });

  test('BookshelfOrganization validates names, skips empty moveBooks, and keeps folders at root', () async {
    var stored = '';
    var writes = 0;
    final org = BookshelfOrganization(
      read: () async => stored,
      write: (value) async {
        writes++;
        stored = value;
      },
    );
    addTearDown(org.dispose);

    await expectLater(org.createFolder('bad\nname'), throwsFormatException);
    await expectLater(org.createFolder('长' * 81), throwsFormatException);

    await org.createFolder('分组');
    final folderId = org.folders.single.id;
    final writesAfterCreate = writes;

    await org.moveBooks(const {}, folderId: null);
    expect(writes, writesAfterCreate);

    await org.moveBooks({folderId}, folderId: null);
    expect(writes, writesAfterCreate);
    expect(org.rootKeys(const []), contains(folderId));
  });
}
