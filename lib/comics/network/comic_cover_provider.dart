import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:wild/comics/data/comic_image_repository.dart';
import 'package:wild/services/source_cache_store.dart';

typedef ComicCoverLoader = Future<Uint8List> Function(String url);

class ComicCoverSources {
  static final _loaders =
      <
        String,
        ({
          ComicCoverLoader load,
          int Function() revision,
          String Function()? diskScope,
        })
      >{};
  static void register(
    String sourceId,
    ComicCoverLoader load, {
    required int Function() revision,
    String Function()? diskScope,
  }) => _loaders[sourceId] = (
    load: load,
    revision: revision,
    diskScope: diskScope,
  );
  static void unregister(String sourceId, ComicCoverLoader loader) {
    if (identical(_loaders[sourceId]?.load, loader)) _loaders.remove(sourceId);
  }

  static ImageProvider? provider(String sourceId, String url) {
    final entry = _loaders[sourceId];
    return entry == null
        ? null
        : SourceComicCoverProvider(
          sourceId,
          url,
          entry.revision(),
          entry.load,
          diskScope: entry.diskScope?.call(),
        );
  }
}

class SourceComicCoverProvider extends ImageProvider<SourceComicCoverProvider> {
  const SourceComicCoverProvider(
    this.sourceId,
    this.url,
    this.revision,
    this.loader, {
    this.diskScope,
  });
  final String sourceId, url;
  final int revision;
  final ComicCoverLoader loader;
  final String? diskScope;
  @override
  Future<SourceComicCoverProvider> obtainKey(
    ImageConfiguration configuration,
  ) => SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(
    SourceComicCoverProvider key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);
  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final store = SourceCacheStore.instance;
    final scope = diskScope ?? 'cover:$revision';
    if (store.isInitialized) {
      final cached = await store.readComicImage(
        siteId: sourceId,
        scope: scope,
        imageKey: url,
      );
      if (cached != null &&
          cached.length <= 20 * 1024 * 1024 &&
          ComicImageRepository.imageMime(cached) != null) {
        try {
          return await decode(await ui.ImmutableBuffer.fromUint8List(cached));
        } on Object {
          await store.removeComicImage(
            siteId: sourceId,
            scope: scope,
            imageKey: url,
          );
        }
      }
    }
    final bytes = await loader(url);
    if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
      throw const FormatException('漫画封面数据无效');
    }
    final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    if (store.isInitialized && ComicImageRepository.imageMime(bytes) != null) {
      await store.writeComicImage(
        siteId: sourceId,
        scope: scope,
        imageKey: url,
        bytes: bytes,
      );
    }
    return codec;
  }

  @override
  bool operator ==(Object other) =>
      other is SourceComicCoverProvider &&
      other.sourceId == sourceId &&
      other.url == url &&
      other.revision == revision &&
      other.diskScope == diskScope;
  @override
  int get hashCode => Object.hash(sourceId, url, revision, diskScope);
}
