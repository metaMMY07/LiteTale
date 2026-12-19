import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/widgets/comics/comic_reader_view.dart';

final _content = ComicChapterContent(
  chapter: const ComicChapter(
    site: ComicSite.copy,
    comicId: 'book',
    id: 'chapter',
    groupId: 'default',
    index: 0,
    name: 'Chapter',
    size: 100,
  ),
  pages: List.generate(
    100,
    (i) => ComicImage(
      site: ComicSite.copy,
      comicId: 'book',
      chapterId: 'chapter',
      index: i,
      url: 'https://cdn/$i.png',
    ),
  ),
);

class _DelayedSource with ComicReaderSource {
  final requests = <int, ReadRequest>{};
  final gate = Completer<void>();

  @override
  Future<ComicChapterContent> chapter(
    String comicId,
    String chapterId, {
    bool refresh = false,
    bool isPrefetch = false,
  }) async => _content;

  @override
  Future<ComicImageBytes> image(
    ComicImage page, {
    bool forceRefresh = false,
  }) async {
    requests[page.index] = ReadRequest.current!;
    await gate.future;
    return ComicImageBytes(
      page: page,
      bytes: Uint8List(1),
      mimeType: 'image/png',
    );
  }

  @override
  Future<void> saveProgress(ComicProgress progress) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final mode in [
    ComicReaderMode.singlePageLtr,
    ComicReaderMode.singlePageRtl,
  ]) {
    testWidgets(
      'mounts only the current page and its neighbours before a drag in $mode',
      (tester) async {
        final loaded = <int>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ComicReaderView(
                content: _content,
                pageStates: const {},
                currentPage: 12,
                mode: mode,
                broker: SourceVerificationBroker(),
                onPageChanged: (_) => fail('unexpected scroll'),
                onRetryPage: (_) async {},
                onLoadPage: (index) async {
                  loaded.add(index);
                },
                onToggleMenu: () {},
                onPreviousChapter: () {},
                onNextChapter: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(loaded, unorderedEquals([11, 12, 13]));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test('fast paging drops stale work and ignores late completions', () async {
    final source = _DelayedSource();
    final cubit = ComicReaderCubit(
      repository: source,
      initialChapterId: 'chapter',
      detail: const ComicDetail(
        comic: ComicSummary(
          site: ComicSite.copy,
          pathWord: 'book',
          title: 'Book',
          coverUrl: '',
        ),
      ),
    );
    addTearDown(cubit.close);
    await cubit.loadChapter();
    for (var i = 1; i <= 6; i++) {
      await cubit.setPageIndex(i, singlePage: true);
    }
    expect(source.requests[0]!.isCancelled, isTrue);
    expect(source.requests[6]!.isCancelled, isFalse);
    expect(cubit.state.pages.keys, unorderedEquals([4, 5, 6, 7, 8]));
    await cubit.setPageIndex(52, singlePage: true);
    expect(source.requests[6]!.isCancelled, isTrue);
    source.gate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.pages.keys, unorderedEquals([52, 53, 54]));
    expect(cubit.state.pages[52]?.data, isNotNull);
    await cubit.setPageIndex(6, singlePage: true);
    expect(cubit.state.pages[6]?.data, isNotNull);
  });
}
