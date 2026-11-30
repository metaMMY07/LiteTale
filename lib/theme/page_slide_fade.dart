import 'package:flutter/material.dart';

/// Animeko 6.4.1's navigation rhythm: 200 ms out, then 400 ms in.
/// See docs/research/ANIMEKO_NAVIGATION_2026-11-30.md for source and APK evidence.
const pageSlideFadeDuration = Duration(milliseconds: 600);
const _exitFraction = 1 / 3;
const _enterCurve = Cubic(0.05, 0.7, 0.1, 1);
const _exitCurve = Cubic(0.3, 0, 0.8, 0.15);

/// A short directional slide with a fade-through, shared by both mobile apps.
///
/// The predecessor participates through its secondary animation. Both curves
/// retain their direction until an endpoint, so reversing a partial push or
/// pushing again during a pop continues from the currently displayed frame.
class PageSlideFadeTransition extends StatefulWidget {
  const PageSlideFadeTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
    this.interactiveBack = false,
    this.paintBackground = true,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;
  final bool interactiveBack;
  final bool paintBackground;

  @override
  State<PageSlideFadeTransition> createState() =>
      _PageSlideFadeTransitionState();
}

class _PageSlideFadeTransitionState extends State<PageSlideFadeTransition> {
  late CurvedAnimation _primary, _secondary;
  late Animation<Offset> _entrancePosition, _underlayPosition;
  late Animation<Offset> _gesturePosition, _gestureUnderlayPosition;
  late Animation<double> _underlayOpacity;

  void _bind() {
    _primary = CurvedAnimation(
      parent: widget.animation,
      curve: const Interval(_exitFraction, 1, curve: _enterCurve),
      reverseCurve: Interval(1 - _exitFraction, 1, curve: _exitCurve.flipped),
    );
    _secondary = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: const Interval(0, _exitFraction, curve: _exitCurve),
      reverseCurve: Interval(0, 1 - _exitFraction, curve: _enterCurve.flipped),
    );
    _underlayOpacity = ReverseAnimation(_secondary);
    _entrancePosition = Tween(
      begin: const Offset(1 / 16, 0),
      end: Offset.zero,
    ).animate(_primary);
    _underlayPosition = Tween(
      begin: Offset.zero,
      end: const Offset(-1 / 16, 0),
    ).animate(_secondary);
    _gesturePosition = Tween(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(widget.animation);
    _gestureUnderlayPosition = Tween(
      begin: Offset.zero,
      end: const Offset(-1 / 3, 0),
    ).animate(widget.secondaryAnimation);
  }

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(covariant PageSlideFadeTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _primary.dispose();
      _secondary.dispose();
      _bind();
    }
  }

  @override
  void dispose() {
    _primary.dispose();
    _secondary.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final underlay = SlideTransition(
      position:
          widget.interactiveBack ? _gestureUnderlayPosition : _underlayPosition,
      textDirection: Directionality.of(context),
      child: FadeTransition(
        opacity:
            widget.interactiveBack
                ? kAlwaysCompleteAnimation
                : _underlayOpacity,
        child: RepaintBoundary(child: widget.child),
      ),
    );
    // Keep the predecessor's background painted while its contents fade out.
    // Otherwise a translucent/native page could expose the window's black
    // background between the two phases, even in the light theme.
    return SlideTransition(
      position: widget.interactiveBack ? _gesturePosition : _entrancePosition,
      textDirection: Directionality.of(context),
      child: FadeTransition(
        opacity: widget.interactiveBack ? kAlwaysCompleteAnimation : _primary,
        child:
            widget.paintBackground
                ? ColoredBox(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: underlay,
                )
                : underlay,
      ),
    );
  }
}
