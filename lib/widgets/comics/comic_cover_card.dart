import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/network/comic_headers.dart';
import 'package:wild/comics/network/comic_cover_provider.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_book_cover.dart';
import 'package:wild/widgets/book_card_ink.dart';
import 'package:wild/widgets/book_cover_motion.dart';

/// Displays a CopyManga cover with smooth initial reveal, Hero capture support,
/// decoded [ui.Image] notification for backdrop generation, and strict
/// short-vs-long press separation via [BookCardInk].
class ComicCoverImage extends StatefulWidget {
  const ComicCoverImage({
    super.key,
    required this.url,
    this.config = ComicSourceConfig.copy,
    this.borderRadius = BorderRadius.zero,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.onImage,
    this.landingImage,
  });

  final String url;
  final ComicSourceConfig config;
  final BorderRadius borderRadius;
  final BoxFit fit;
  final int? cacheWidth;
  final ValueChanged<ui.Image?>? onImage;
  final ui.Image? landingImage;

  @override
  State<ComicCoverImage> createState() => _ComicCoverImageState();
}

class _ComicCoverImageState extends State<ComicCoverImage> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  String? _resolvedUrl;
  int? _resolvedWidth;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncImageListener();
  }

  @override
  void didUpdateWidget(covariant ComicCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.cacheWidth != widget.cacheWidth ||
        oldWidget.onImage != widget.onImage) {
      _syncImageListener();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  void _detach() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _syncImageListener() {
    if (widget.onImage == null || widget.url.trim().isEmpty) {
      _detach();
      _resolvedUrl = null;
      _resolvedWidth = null;
      return;
    }
    if (_resolvedUrl == widget.url && _resolvedWidth == widget.cacheWidth) {
      return;
    }
    _detach();
    _resolvedUrl = widget.url;
    _resolvedWidth = widget.cacheWidth;

    final provider = _buildProvider();
    final stream = provider.resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!mounted || _stream != stream) return;
        widget.onImage?.call(info.image.clone());
      },
      onError: (_, _) {
        if (!mounted || _stream != stream) return;
        widget.onImage?.call(null);
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  ImageProvider _buildProvider() {
    final base = ComicCoverSources.provider(widget.config.site.id,widget.url) ?? NetworkImage(
      widget.url,
      headers: comicImageHeaders(widget.config),
    );
    final w = widget.cacheWidth;
    return w != null && w > 0 ? ResizeImage(base, width: w) : base;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apple = theme.platform == TargetPlatform.iOS;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
      ),
      child: Center(
        child: Icon(
          Icons.collections_bookmark_outlined,
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
          size: 28,
        ),
      ),
    );
    if (widget.url.trim().isEmpty) {
      return ClipRRect(borderRadius: widget.borderRadius, child: placeholder);
    }

    final landing = widget.landingImage;
    Widget image = Image(
      image: _buildProvider(),
      fit: widget.fit,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) =>
          landing != null
              ? RawImage(image: landing, fit: widget.fit)
              : placeholder,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (frame == null && landing != null) {
          return RawImage(
            image: landing,
            fit: widget.fit,
            width: double.infinity,
            height: double.infinity,
          );
        }
        if (wasSynchronouslyLoaded || disableAnimations) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0.0 : 1.0,
          duration: Duration(milliseconds: apple ? 200 : 500),
          curve: Curves.easeInOut,
          child: child,
        );
      },
    );

    if (widget.borderRadius != BorderRadius.zero) {
      image = ClipRRect(borderRadius: widget.borderRadius, child: image);
    }
    return image;
  }
}

class ComicCoverCard extends StatefulWidget {
  const ComicCoverCard({
    super.key,
    required this.comic,
    required this.onTap,
    this.onTapFlight,
    this.onLongPress,
    this.subtitle,
    this.badge,
  });

  final ComicSummary comic;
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
    final apple = theme.platform == TargetPlatform.iOS;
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
          config: ComicSourceConfig.forSite(widget.comic.site),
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
