import 'package:flutter/material.dart';
import 'apple_book_cover.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/models/book_detail_hint.dart';
import 'book_card_ink.dart';

class NovelCoverCard extends StatefulWidget {
  final NovelCover novel;

  const NovelCoverCard({super.key, required this.novel});

  @override
  State<NovelCoverCard> createState() => _NovelCoverCardState();
}

class _NovelCoverCardState extends State<NovelCoverCard> {
  final _coverFlight = BookCoverFlightSource();

  @override
  void didUpdateWidget(covariant NovelCoverCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.novel.aid != widget.novel.aid ||
        oldWidget.novel.img != widget.novel.img) {
      _coverFlight.reset();
    }
  }

  @override
  void dispose() {
    _coverFlight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.novel;
    final platform = Theme.of(context).platform;
    final animateCover =
        novel.img.isNotEmpty &&
        (platform == TargetPlatform.iOS ||
            platform == TargetPlatform.android) &&
        !MediaQuery.disableAnimationsOf(context);
    void open() {
      BookDetailHint.remember(novel.aid, novel.title, novel.img);
      final flight = animateCover ? _coverFlight.capture() : null;
      Navigator.pushNamed(
        context,
        '/novel/info',
        arguments:
            flight == null
                ? novel.aid
                : {'novelId': novel.aid, 'coverFlight': flight},
      );
    }

    if (platform == TargetPlatform.iOS) {
      return AppleBookCover(
        title: novel.title,
        url: novel.img,
        source: sourceOf(novel.aid),
        onTap: open,
        transitionTag: animateCover ? _coverFlight.tag : null,
        onImage: animateCover ? _coverFlight.updateImage : null,
        onCoverLayout:
            animateCover
                ? (size) => _coverFlight.updateViewport(
                  size,
                  const BorderRadius.all(
                    Radius.circular(AppleBookCover.coverRadius),
                  ),
                )
                : null,
      );
    }
    final cardRadius = BorderRadius.circular(usesMaterialYou ? 24 : 4);
    Widget cover = LayoutBuilder(
      builder: (context, box) {
        if (animateCover) {
          _coverFlight.updateViewport(box.biggest, cardRadius);
        }
        return BookCoverImage(
          url: novel.img,
          source: sourceOf(novel.aid),
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          borderRadius: cardRadius,
          onImage: animateCover ? _coverFlight.updateImage : null,
          cacheWidth: (220 * MediaQuery.devicePixelRatioOf(context)).ceil(),
        );
      },
    );
    if (animateCover) {
      cover = Hero(
        tag: _coverFlight.tag,
        transitionOnUserGestures: true,
        createRectTween: BookCoverFlight.rectTween,
        child: cover,
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: usesMaterialYou ? 0 : .5,
      shape: RoundedRectangleBorder(borderRadius: cardRadius),
      child: BookCardInk(
        borderRadius: cardRadius,
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: cover),
            Padding(
              padding: EdgeInsets.all(usesMaterialYou ? 10 : 4),
              child: SizedBox(
                height:
                    usesMaterialYou
                        ? MediaQuery.textScalerOf(context).scale(13) * 2.8
                        : null,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    novel.title,
                    maxLines: usesMaterialYou ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: usesMaterialYou ? 13 : 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
