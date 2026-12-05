import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

typedef ComicCoverLoader = Future<Uint8List> Function(String url);

class ComicCoverSources {
  static final _loaders =
      <String, ({ComicCoverLoader load, int Function() revision})>{};
  static void register(
    String sourceId,
    ComicCoverLoader load, {
    required int Function() revision,
  }) => _loaders[sourceId] = (load: load, revision: revision);
  static void unregister(String sourceId, ComicCoverLoader loader) {
    if (identical(_loaders[sourceId]?.load, loader)) _loaders.remove(sourceId);
  }

  static ImageProvider? provider(String sourceId, String url) {
    final entry = _loaders[sourceId];
    return entry == null
        ? null
        : SourceComicCoverProvider(sourceId, url, entry.revision(), entry.load);
  }
}

class SourceComicCoverProvider extends ImageProvider<SourceComicCoverProvider> {
  const SourceComicCoverProvider(
    this.sourceId,
    this.url,
    this.revision,
    this.loader,
  );
  final String sourceId, url;
  final int revision;
  final ComicCoverLoader loader;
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
    final bytes = await loader(url);
    if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
      throw const FormatException('漫画封面数据无效');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is SourceComicCoverProvider &&
      other.sourceId == sourceId &&
      other.url == url &&
      other.revision == revision;
  @override
  int get hashCode => Object.hash(sourceId, url, revision);
}
