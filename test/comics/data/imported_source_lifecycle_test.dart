import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/network/comic_cover_provider.dart';
import 'package:wild/services/source_cache_store.dart';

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

  test('SourceComicCoverProvider self-heals when cached bytes fail decode', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final tempDir = Directory.systemTemp.createTempSync('litetale_cover_heal_');
    final store = SourceCacheStore.instance;
    store.debugReset();
    await store.initialize(tempDir.path);
    addTearDown(() async {
      await store.flush();
      store.debugReset();
      tempDir.deleteSync(recursive: true);
    });

    final badPng = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 4,
    ]);
    // 1x1 transparent PNG
    final goodPng = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
      0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
      0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
      0x42, 0x60, 0x82,
    ]);

    const siteId = 'copy_heal';
    const scope = 'cover:1';
    const url = 'https://cdn.example/cover.png';
    await store.writeComicImage(
      siteId: siteId,
      scope: scope,
      imageKey: url,
      bytes: badPng,
    );

    var loads = 0;
    final provider = SourceComicCoverProvider(
      siteId,
      url,
      1,
      (_) async {
        loads++;
        return goodPng;
      },
      diskScope: scope,
    );

    final completer = Completer<ImageInfo>();
    final stream = provider.loadImage(
      provider,
      (buffer, {getTargetSize}) => ui.instantiateImageCodecFromBuffer(buffer),
    );
    final listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info);
      },
      onError: (error, stack) {
        if (!completer.isCompleted) completer.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    final info = await completer.future.timeout(const Duration(seconds: 2));
    stream.removeListener(listener);
    info.dispose();

    expect(loads, 1);
    expect(
      await store.readComicImage(siteId: siteId, scope: scope, imageKey: url),
      goodPng,
    );
  });
}
