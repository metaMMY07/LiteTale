import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../sources/book_source.dart';
import 'book_cover_image.dart';
import 'book_cover_motion.dart';
import 'book_card_ink.dart';

/// Every item reserves the same two title lines, even for a one-line title.
class AppleBookCover extends StatelessWidget {
  static const double coverRadius = 16;

  const AppleBookCover({
    super.key,
    required this.title,
    required this.url,
    required this.source,
    this.onTap,
    this.author,
    this.showAuthor = false,
    this.coverBadge,
    this.transitionTag,
    this.onImage,
    this.onCoverLayout,
  });
  final String title, url;
  final SourceId source;
  final VoidCallback? onTap;
  final String? author;
  final bool showAuthor;
  final Widget? coverBadge;
  final Object? transitionTag;
  final ValueChanged<ui.Image?>? onImage;
  final ValueChanged<Size>? onCoverLayout;
  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final captionHeight =
        scaler.scale(14) * 1.3 * 2 +
        10 +
        (!showAuthor ? 0 : (scaler.scale(12) * 1.3).ceilToDouble() + 4);
    const radius = BorderRadius.all(Radius.circular(coverRadius));
    return BookCardInk(
      borderRadius: radius,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _transitionCover(
              ClipRRect(
                key: const ValueKey('book-cover-frame'),
                borderRadius: radius,
                child: LayoutBuilder(
                  builder: (context, box) {
                    onCoverLayout?.call(box.biggest);
                    final cover = BookCoverImage(
                      url: url,
                      source: source,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                      onImage: onImage,
                      cacheWidth:
                          (box.maxWidth *
                                  MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                    );
                    final badge = coverBadge;
                    if (badge == null) return cover;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        cover,
                        Positioned(top: 0, left: 0, child: badge),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          SizedBox(
            height: captionHeight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 7, 2, 3),
              child: Column(
                children: [
                  SizedBox(
                    height: scaler.scale(14) * 1.3 * 2,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  if (showAuthor) ...[
                    const SizedBox(height: 4),
                    Text(
                      author ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _transitionCover(Widget cover) {
    final tag = transitionTag;
    if (tag == null) return cover;
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      createRectTween: BookCoverFlight.rectTween,
      child: cover,
    );
  }
}
