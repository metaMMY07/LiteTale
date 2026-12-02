import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/network/comic_headers.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/book_card_ink.dart';
import 'package:wild/widgets/book_cover_motion.dart';

/// Displays a CopyManga cover with smooth initial reveal, Hero capture support,
/// and strict short-vs-long press separation via [BookCardInk].
class ComicCoverImage extends StatelessWidget {
  const ComicCoverImage({
    super.key,
    required this.url,
    this.config = ComicSourceConfig.copy,
    this.borderRadius = BorderRadius.zero,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final String url;
  final ComicSourceConfig config;
  final BorderRadius borderRadius;
  final BoxFit fit;
  final int? cacheWidth;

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
    if (url.trim().isEmpty) {
      return ClipRRect(borderRadius: borderRadius, child: placeholder);
    }

    Widget image = Image.network(
      url,
      headers: comicImageHeaders(config),
      fit: fit,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: cacheWidth,
      errorBuilder: (_, _, _) => placeholder,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || disableAnimations) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0.0 : 1.0,
          duration: Duration(milliseconds: apple ? 200 : 500),
          curve: Curves.easeInOut,
          child: child,
        );
      },
    );

    if (borderRadius != BorderRadius.zero) {
      image = ClipRRect(borderRadius: borderRadius, child: image);
    }
    return image;
  }
}

class ComicCoverCard extends StatefulWidget {
  const ComicCoverCard({
    super.key,
    required this.comic,
    required this.onTap,
    this.onLongPress,
    this.subtitle,
    this.badge,
  });

  final ComicSummary comic;
  final void Function(Object? heroTag) onTap;
  final VoidCallback? onLongPress;
  final String? subtitle;
  final String? badge;

  @override
  State<ComicCoverCard> createState() => _ComicCoverCardState();
}

class _ComicCoverCardState extends State<ComicCoverCard> {
  Object _heroTag = Object();

  @override
  void didUpdateWidget(covariant ComicCoverCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.comic.pathWord != widget.comic.pathWord ||
        oldWidget.comic.coverUrl != widget.comic.coverUrl) {
      _heroTag = Object();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apple = theme.platform == TargetPlatform.iOS;
    final radius = BorderRadius.circular(apple ? 10 : (usesMaterialYou ? 20 : 8));
    final animateCover =
        widget.comic.coverUrl.isNotEmpty &&
        !MediaQuery.disableAnimationsOf(context);
    final cacheW = (220 * MediaQuery.devicePixelRatioOf(context)).ceil();

    Widget cover = ComicCoverImage(
      url: widget.comic.coverUrl,
      borderRadius: radius,
      cacheWidth: cacheW,
    );
    if (animateCover) {
      cover = Hero(
        tag: _heroTag,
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
        onTap: () => widget.onTap(animateCover ? _heroTag : null),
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
