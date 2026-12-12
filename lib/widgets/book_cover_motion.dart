import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';

/// Holds the decoded frame for one mounted card until its identity changes.
class BookCoverFlightSource {
  Object _tag = Object();
  ui.Image? _image;
  int? _revision;
  double? _aspectRatio;
  BorderRadius _borderRadius = BorderRadius.zero;

  Object get tag => _tag;

  void updateViewport(Size size, BorderRadius borderRadius) {
    if (size.width > 0 && size.height > 0) {
      _aspectRatio = size.width / size.height;
    }
    _borderRadius = borderRadius;
  }

  void updateImage(ui.Image? image) {
    _image?.dispose();
    _image = image;
    _revision = sourceRevision.value;
  }

  BookCoverFlight? capture() {
    final image = _image;
    if (image == null || _revision != sourceRevision.value) return null;
    return BookCoverFlight(
      tag,
      image.clone(),
      aspectRatio: _aspectRatio,
      sourceRadius: _borderRadius,
    );
  }

  void reset() {
    _tag = Object();
    _aspectRatio = null;
    _borderRadius = BorderRadius.zero;
    updateImage(null);
  }

  void dispose() => _image?.dispose();
}

// The same tag exists on both routes. Use separate key types so the two
// mounted covers can never steal one another's state.
class _TileCoverKey extends GlobalObjectKey {
  const _TileCoverKey(super.value);
}

class _DetailCoverKey extends GlobalObjectKey {
  const _DetailCoverKey(super.value);
}

/// The activated tile supplies its already-decoded cover and a unique tag.
class BookCoverFlight {
  BookCoverFlight(
    this.tag,
    this.image, {
    double? aspectRatio,
    this.sourceRadius = BorderRadius.zero,
  }) : _revision = sourceRevision.value,
       aspectRatio =
           aspectRatio != null && aspectRatio.isFinite && aspectRatio > 0
               ? aspectRatio
               : null;

  final Object tag;
  final ui.Image image;
  final int _revision;
  final double? aspectRatio;
  final BorderRadius sourceRadius;

  static RectTween rectTween(Rect? begin, Rect? end) =>
      RectTween(begin: begin, end: end);

  bool get isCurrent => _revision == sourceRevision.value;
  ui.Image? get landingImage => isCurrent ? image : null;

  // On pop Flutter normally replaces the receiving Hero with an empty box.
  // Keep its live image stream and completed dissolve offstage through the
  // flight, even if the image cache was evicted while reading.
  static Widget _keepCover(BuildContext context, Size size, Widget child) =>
      SizedBox.fromSize(
        size: size,
        child: Offstage(child: TickerMode(enabled: false, child: child)),
      );

  static Hero sourceHero({required Object tag, required Widget child}) {
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      createRectTween: rectTween,
      placeholderBuilder: ios ? _keepCover : null,
      child:
          ios
              ? Builder(
                builder: (context) {
                  // A tag-only flight can copy Hero.child into the overlay before
                  // decoding finishes. Only the actual tile owns the global key.
                  if (context.findAncestorWidgetOfExactType<Hero>() == null) {
                    return child;
                  }
                  return KeyedSubtree(key: _TileCoverKey(tag), child: child);
                },
              )
              : child,
    );
  }

  Widget wrap(Widget child, {BorderRadius? borderRadius}) {
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final destinationRadius = borderRadius ?? sourceRadius;
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      createRectTween: rectTween,
      flightShuttleBuilder:
          (_, animation, _, _, _) => _FlyingCover(
            image: image,
            animation: animation,
            sourceRadius: sourceRadius,
            destinationRadius: destinationRadius,
          ),
      placeholderBuilder: ios ? _keepCover : null,
      child:
          ios ? KeyedSubtree(key: _DetailCoverKey(tag), child: child) : child,
    );
  }
}

class BookCoverRoute<T> extends HorizontalCoverPageRoute<T> {
  BookCoverRoute({
    required super.builder,
    required super.settings,
    required this.flight,
  });

  final BookCoverFlight flight;

  @override
  void dispose() {
    flight.image.dispose();
    super.dispose();
  }
}

/// On iOS, restrict hidden Hero measurement to routes that actually use it.
class BookCoverHeroController extends HeroController {
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    if ((topRoute is BookCoverRoute &&
            topRoute.animation?.status == AnimationStatus.forward) ||
        (previousTopRoute is BookCoverRoute &&
            previousTopRoute.animation?.status == AnimationStatus.reverse)) {
      super.didChangeTop(topRoute, previousTopRoute);
    }
  }

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
    if (route is BookCoverRoute) {
      super.didStartUserGesture(route, previousRoute);
    }
  }
}

class _FlyingCover extends StatefulWidget {
  const _FlyingCover({
    required this.image,
    required this.animation,
    required this.sourceRadius,
    required this.destinationRadius,
  });

  final ui.Image image;
  final Animation<double> animation;
  final BorderRadius sourceRadius;
  final BorderRadius destinationRadius;

  @override
  State<_FlyingCover> createState() => _FlyingCoverState();
}

class _FlyingCoverState extends State<_FlyingCover> {
  late final ui.Image _image;

  @override
  void initState() {
    super.initState();
    _image = widget.image.clone();
  }

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = RawImage(
      image: _image,
      fit: BoxFit.cover,
      filterQuality:
          defaultTargetPlatform == TargetPlatform.iOS
              ? FilterQuality.medium
              : FilterQuality.low,
    );
    if (widget.sourceRadius == widget.destinationRadius) {
      return ClipRRect(borderRadius: widget.destinationRadius, child: content);
    }
    return AnimatedBuilder(
      animation: widget.animation,
      builder:
          (_, child) => ClipRRect(
            borderRadius:
                BorderRadius.lerp(
                  widget.sourceRadius,
                  widget.destinationRadius,
                  widget.animation.value,
                ) ??
                widget.destinationRadius,
            child: child,
          ),
      child: content,
    );
  }
}
