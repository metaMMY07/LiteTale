import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/network/comic_cover_provider.dart';

void main() {
  test('retiring waits for active readers and closes only once', () async {
    const config = ComicSourceConfig.copy;
    final http = ComicHttpTransport();
    final repo = ComicRepository(
      config: config,
      transport: http,
      library: ComicLibraryService(MemoryComicLibraryStore()),
      account: ComicAccountService(
        config: config,
        transport: http,
        store: MemoryComicAccountStore(),
      ),
    );
    repo.retain();
    repo.retain();
    var closed = 0;
    final retired = repo.retire(
      afterClose: () async {
        closed++;
      },
    );
    var completed = false;
    unawaited(
      retired.then((_) {
        completed = true;
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(completed, false);
    expect(() => repo.retain(), throwsA(isA<ComicException>()));
    repo.release();
    await Future<void>.delayed(Duration.zero);
    expect(closed, 0);
    repo.release();
    repo.release();
    await retired;
    expect(closed, 1);
  });
  test('retiring old source cannot remove the new source cover loader', () {
    Future<Uint8List> old(String _) async => Uint8List(0);
    Future<Uint8List> replacement(String _) async => Uint8List(0);
    ComicCoverSources.register('venera_test', old, revision: () => 1);
    ComicCoverSources.register('venera_test', replacement, revision: () => 2);
    ComicCoverSources.unregister('venera_test', old);
    expect(
      (ComicCoverSources.provider('venera_test', 'https://example.test')
              as SourceComicCoverProvider)
          .revision,
      2,
    );
    ComicCoverSources.unregister('venera_test', replacement);
    expect(
      ComicCoverSources.provider('venera_test', 'https://example.test'),
      null,
    );
  });
}
