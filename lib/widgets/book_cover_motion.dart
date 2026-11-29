import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';

/// Holds the decoded frame for one mounted card until its identity changes.
class BookCoverFlightSource {
  Object _tag = Object();
  ui.Image? _image;
  int? _revision;

  Object get tag => _tag;

  void updateImage(ui.Image? image) {
    _image?.dispose();
    _image = image;
    _revision = sourceRevision.value;
  }

  BookCoverFlight? capture() {
    final image = _image;
    if (image == null || _revision != sourceRevision.value) return null;
    return BookCoverFlight(tag, image.clone());
  }

  void reset() {
    _tag = Object();
    updateImage(null);
  }

  void dispose() => _image?.dispose();
}

/// The activated tile supplies its already-decoded cover and a unique tag.
class BookCoverFlight {
  BookCoverFlight(this.tag, this.image) : _revision = sourceRevision.value;

  final Object tag;
  final ui.Image image;
  final int _revision;

  bool get isCurrent => _revision == sourceRevision.value;
  ui.Image? get landingImage => isCurrent ? image : null;

  Widget wrap(Widget child) => Hero(
    tag: tag,
    transitionOnUserGestures: true,
    createRectTween: (begin, end) => RectTween(begin: begin, end: end),
    flightShuttleBuilder: (_, _, _, _, _) => _FlyingCover(image: image),
    child: child,
  );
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
  const _FlyingCover({required this.image});

  final ui.Image image;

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
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: RawImage(
      image: _image,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.low,
    ),
  );
}
