import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/network/comic_headers.dart';
import 'package:wild/comics/network/comic_cover_provider.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/services/source_cache_store.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_book_cover.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_card_ink.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/book_cover_motion.dart';

/// Displays a comic cover reusing [BookCoverImage]'s iOS glass blur-to-sharp
/// reveal and Android fade/gradient transitions, while routing fetches through
/// [ComicCoverSources] / authenticated [NetworkImage] headers and preserving
/// Hero capture and backdrop [onImage] callbacks.
class ComicCoverImage extends StatelessWidget {
  const ComicCoverImage({
    super.key,
    required this.url,
    this.config = ComicSourceConfig.copy,
    this.borderRadius = BorderRadius.zero,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.onImage,
    this.landingImage,
    this.preferPaintedSize = false,
  });

  final String url;
  final ComicSourceConfig config;
  final BorderRadius borderRadius;
  final BoxFit fit;
  final int? cacheWidth;
  final ValueChanged<ui.Image?>? onImage;
  final ui.Image? landingImage;
  final bool preferPaintedSize;

  static Future<Uint8List> _loadDefaultCover(
    String url,
    ComicSourceConfig config,
  ) async {
    final activeRepo = ComicWorkspaceController.instance
        .repositoryForSiteIfOpen(config.site.id);
    final shared = activeRepo?.transport;
    final transport = shared ?? ComicHttpTransport();
    final response = await transport.get(
      Uri.parse(url),
      headers: comicImageHeaders(config),
      requestMaxBytes: 20 * 1024 * 1024,
      copyImage: config.site == ComicSite.copy,
    );
    if (response.statusCode != 200) {
      throw FormatException('封面加载失败（HTTP ${response.statusCode}）');
    }
    return response.bytes;
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = url.trim();
    final siteId = config.site.id;
    ImageProvider? provider;
    var namespace = 'comic:$siteId';
    if (trimmed.isNotEmpty) {
      final sourceProvider = ComicCoverSources.provider(siteId, trimmed);
      if (sourceProvider is SourceComicCoverProvider) {
        namespace = 'comic:$siteId:${sourceProvider.revision}';
      }
      ImageProvider? fallbackProvider;
      if (sourceProvider == null) {
        final store = SourceCacheStore.instance;
        if (store.isInitialized) {
          final activeRepo = ComicWorkspaceController.instance
              .repositoryForSiteIfOpen(siteId);
          final scope =
              activeRepo != null && activeRepo.config.site.id == siteId
                  ? activeRepo.diskCacheScope
                  : '${config.sourceRevision}|${config.apiBase}|anon';
          fallbackProvider = SourceComicCoverProvider(
            siteId,
            trimmed,
            config.revision,
            (u) => _loadDefaultCover(u, config),
            diskScope: scope,
          );
          namespace = 'comic:$siteId:$scope';
        } else {
          fallbackProvider = NetworkImage(
            trimmed,
            headers: comicImageHeaders(config),
          );
        }
      }
      final base = sourceProvider ?? fallbackProvider!;
      final w = cacheWidth;
      provider = w != null && w > 0 ? ResizeImage(base, width: w) : base;
    }

    return BookCoverImage(
      url: trimmed,
      source: SourceId.bili,
      cacheNamespace: namespace,
      imageProvider: provider,
      width: double.infinity,
      height: double.infinity,
      fit: fit,
      borderRadius: borderRadius,
      cacheWidth: cacheWidth,
      onImage: onImage,
      landingImage: landingImage,
      preferPaintedSize: preferPaintedSize,
    );
  }
}

class ComicCoverCard extends StatefulWidget {
  const ComicCoverCard({
    super.key,
    required this.comic,
    this.config,
    required this.onTap,
    this.onTapFlight,
    this.onLongPress,
    this.subtitle,
    this.badge,
  });

  final ComicSummary comic;
  final ComicSourceConfig? config;
  final void Function(Object? heroTag) onTap;
  final void Function(BookCoverFlight? flight, Object? heroTag)? onTapFlight;
  final VoidCallback? onLongPress;
  final String? subtitle;
  final String? badge;

  @override
  State<ComicCoverCard> createState() => _ComicCoverCardState();
}

class _ComicCoverCardState extends State<ComicCoverCard> {
  final _flight = BookCoverFlightSource();

  @override
  void didUpdateWidget(covariant ComicCoverCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.comic.pathWord != widget.comic.pathWord ||
        oldWidget.comic.coverUrl != widget.comic.coverUrl) {
      _flight.reset();
    }
  }

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  void _handleTap(bool animateCover) {
    final flight = animateCover ? _flight.capture() : null;
    final tag = animateCover ? _flight.tag : null;
    if (widget.onTapFlight != null) {
      widget.onTapFlight!(flight, tag);
      return;
    }
    flight?.image.dispose();
    widget.onTap(tag);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apple = usesAppleGlass;
    final radius = BorderRadius.circular(
      apple ? AppleBookCover.coverRadius : (usesMaterialYou ? 20 : 8),
    );
    final animateCover =
        widget.comic.coverUrl.isNotEmpty &&
        !MediaQuery.disableAnimationsOf(context);
    final cacheW = (220 * MediaQuery.devicePixelRatioOf(context)).ceil();

    Widget cover = LayoutBuilder(
      builder: (context, box) {
        _flight.updateViewport(box.biggest, radius);
        return ComicCoverImage(
          url: widget.comic.coverUrl,
          config: widget.config ?? ComicSourceConfig.forSite(widget.comic.site),
          borderRadius: radius,
          cacheWidth: cacheW,
          onImage: _flight.updateImage,
        );
      },
    );
    if (animateCover) {
      cover = Hero(
        tag: _flight.tag,
        transitionOnUserGestures: true,
        createRectTween: BookCoverFlight.rectTween,
        child: cover,
      );
    }

    final sub =
        widget.subtitle ??
        (widget.comic.authorLabel.isNotEmpty
            ? widget.comic.authorLabel
            : widget.comic.lastChapterName);

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: apple || usesMaterialYou ? 0 : 0.5,
      color: apple ? Colors.transparent : null,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: radius),
      child: BookCardInk(
        borderRadius: radius,
        onTap: () => _handleTap(animateCover),
        onLongPress: widget.onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  cover,
                  if (widget.badge case final b? when b.isNotEmpty)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          child: Text(
                            b,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
              child: Text(
                widget.comic.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ),
            if (sub.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                child: Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
