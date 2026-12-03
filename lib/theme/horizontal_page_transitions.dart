import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wild/theme/ios_page_arrival.dart';
import 'package:wild/theme/page_slide_fade.dart';

/// Wait until the pushed page's overlay is removed. A normal push Future
/// resolves as soon as pop starts, while the previous page is still being drawn.
Future<T?> pushAndWaitForPageExit<T>(
  BuildContext context,
  PageRoute<T> page,
) async {
  final result = await Navigator.of(context).push(page);
  await page.completed;
  return result;
}

/// Wait for a route to finish covering its predecessor before a window change.
Future<bool> waitForPageArrival(BuildContext context) async {
  final route = ModalRoute.of(context);
  // Hero measurement can temporarily report a completed animation on the
  // hidden destination. Check the real route after that measurement frame.
  if (route?.offstage == true) await WidgetsBinding.instance.endOfFrame;
  final animation = route?.animation;
  if (route != null && animation != null && !animation.isCompleted) {
    final arrived = Completer<bool>();
    void status(AnimationStatus status) {
      if (status == AnimationStatus.completed && !arrived.isCompleted) {
        arrived.complete(true);
      }
    }

    animation.addStatusListener(status);
    try {
      if (!await Future.any([
        arrived.future,
        route.completed.then((_) => false),
      ])) {
        return false;
      }
    } finally {
      animation.removeStatusListener(status);
    }
  }
  await WidgetsBinding.instance.endOfFrame;
  return context.mounted &&
      route?.isCurrent != false &&
      route?.offstage != true &&
      animation?.isCompleted != false;
}

const horizontalPageTransitionsTheme = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: HorizontalCoverPageTransitionsBuilder(mobile: true),
    TargetPlatform.iOS: LiteTaleCupertinoTransitionsBuilder(),
    TargetPlatform.fuchsia: HorizontalCoverPageTransitionsBuilder(),
    TargetPlatform.linux: HorizontalCoverPageTransitionsBuilder(),
    TargetPlatform.macOS: HorizontalCoverPageTransitionsBuilder(),
    TargetPlatform.windows: HorizontalCoverPageTransitionsBuilder(),
  },
);

/// Mobile navigation uses Animeko's short slide/fade-through. Desktop keeps
/// the existing full-width cover transition.
class HorizontalCoverPageTransitionsBuilder extends PageTransitionsBuilder {
  const HorizontalCoverPageTransitionsBuilder({this.mobile = false});

  final bool mobile;

  @override
  Duration get transitionDuration =>
      mobile ? pageSlideFadeDuration : const Duration(milliseconds: 300);

  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final isAndroid = Theme.of(context).platform == TargetPlatform.android;
    if (isAndroid) {
      if (MediaQuery.maybeDisableAnimationsOf(context) == true) return child;
      return PageSlideFadeTransition(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      );
    }
    if (route.isFirst) return child;
    return _HorizontalCoverTransition(
      animation: animation,
      curve: Curves.easeOutQuad,
      reverseCurve: Curves.easeInQuad,
      child: child,
    );
  }
}

/// Forces the app's full-screen motion even if a host theme replaces the
/// platform page transition defaults after the route has been created.
class HorizontalCoverPageRoute<T> extends MaterialPageRoute<T> {
  HorizontalCoverPageRoute({
    required super.builder,
    super.settings,
    super.fullscreenDialog,
    this.animateEntrance = true,
    this.cachePageDuringTransition = false,
    IosPageChromeWarmup? chromeWarmup,
  }) : chromeWarmup = chromeWarmup ?? IosPageChromeWarmup();

  final bool animateEntrance;
  final bool cachePageDuringTransition;

  /// Shared with the destination page so its UIKit glass can attach before
  /// the first visible entrance frame.
  final IosPageChromeWarmup chromeWarmup;

  bool get _usesIosMotion {
    final context = navigator?.context;
    return context != null && Theme.of(context).platform == TargetPlatform.iOS;
  }

  bool get _usesAndroidMotion {
    final context = navigator?.context;
    return context != null &&
        Theme.of(context).platform == TargetPlatform.android;
  }

  bool get _reduceMotion {
    final context = navigator?.context;
    return context != null &&
        MediaQuery.maybeDisableAnimationsOf(context) == true;
  }

  @override
  Duration get transitionDuration =>
      !animateEntrance ||
              ((_usesIosMotion || _usesAndroidMotion) && _reduceMotion)
          ? Duration.zero
          : _usesIosMotion || _usesAndroidMotion
          ? pageSlideFadeDuration
          : const Duration(milliseconds: 300);

  @override
  Duration get reverseTransitionDuration {
    if ((_usesIosMotion || _usesAndroidMotion) && _reduceMotion) {
      return Duration.zero;
    }
    return _usesIosMotion || _usesAndroidMotion
        ? pageSlideFadeDuration
        : const Duration(milliseconds: 300);
  }

  @override
  Simulation? createSimulation({required bool forward}) {
    if (!_usesIosMotion ||
        _reduceMotion ||
        fullscreenDialog ||
        popGestureInProgress ||
        (forward && (!animateEntrance || isFirst))) {
      return null;
    }
    if (!forward) return null;
    // Keep the native mount gate, but drive the page with one linear timeline.
    // The view-level intervals apply the easing once to both pages. Hero
    // continues receiving the whole timeline in its own Navigator overlay.
    return _ChromeWarmupSimulation(
      _PageTimelineSimulation(animation!.value, transitionDuration),
      chromeWarmup,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => (Theme.of(context).platform == TargetPlatform.iOS
          ? LiteTaleCupertinoTransitionsBuilder(
            cachePageDuringTransition: cachePageDuringTransition,
            chromeWarmup: chromeWarmup,
          )
          : const HorizontalCoverPageTransitionsBuilder())
      .buildTransitions(this, context, animation, secondaryAnimation, child);
}

/// Linear route time; the shared page transition owns the two eased phases.
class _PageTimelineSimulation extends Simulation {
  _PageTimelineSimulation(this.start, Duration duration)
    : seconds = duration.inMicroseconds / Duration.microsecondsPerSecond;

  final double start, seconds;

  @override
  double x(double time) => (start + time / seconds).clamp(0.0, 1.0);

  @override
  double dx(double time) => isDone(time) ? 0 : 1 / seconds;

  @override
  bool isDone(double time) => time >= seconds * (1 - start);
}

/// Waits until the destination has laid out and attached its UIKit glass.
///
/// Returning zero while waiting keeps the destination's entrance invisible,
/// so its attachment placeholder never appears in a moving page. A page
/// without glass runs on the original
/// timeline; a stuck callback releases after [IosPageChromeWarmup.maximumHold].
class _ChromeWarmupSimulation extends Simulation {
  _ChromeWarmupSimulation(this._timeline, this._warmup);

  final Simulation _timeline;
  final IosPageChromeWarmup _warmup;
  double? _origin;

  bool _start(double time) {
    if (_origin != null) return true;
    if (_warmup.empty) {
      // No native glass: preserve the ordinary first-frame timing.
      _origin = 0;
      _warmup.markEntranceStarted();
      return true;
    }
    if (!_warmup.waiting) {
      _origin = time;
      _warmup.markEntranceStarted();
      return true;
    }
    if (time >=
        _warmup.maximumHold.inMicroseconds / Duration.microsecondsPerSecond) {
      _warmup.release();
      _origin = time;
      _warmup.markEntranceStarted();
      return true;
    }
    return false;
  }

  @override
  double x(double time) => _start(time) ? _timeline.x(time - _origin!) : 0;

  @override
  double dx(double time) => _start(time) ? _timeline.dx(time - _origin!) : 0;

  @override
  bool isDone(double time) => _start(time) && _timeline.isDone(time - _origin!);
}

class _HorizontalCoverTransition extends StatefulWidget {
  const _HorizontalCoverTransition({
    required this.animation,
    required this.child,
    required this.curve,
    required this.reverseCurve,
  });

  final Animation<double> animation;
  final Widget child;
  final Curve curve;
  final Curve reverseCurve;

  @override
  State<_HorizontalCoverTransition> createState() =>
      _HorizontalCoverTransitionState();
}

class _HorizontalCoverTransitionState
    extends State<_HorizontalCoverTransition> {
  late CurvedAnimation _curve;
  late Animation<Offset> _position;

  void _bindAnimation() {
    _curve = CurvedAnimation(
      parent: widget.animation,
      curve: widget.curve,
      reverseCurve: widget.reverseCurve,
    );
    _position = Tween<Offset>(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(_curve);
  }

  @override
  void initState() {
    super.initState();
    _bindAnimation();
  }

  @override
  void didUpdateWidget(_HorizontalCoverTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _curve.dispose();
      _bindAnimation();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _position,
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(child: widget.child),
    );
  }
}
