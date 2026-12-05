import 'package:flutter/material.dart';

/// Timing and curve grounded in reference Wenku8_Flutter (`NovelMotion.reveal`
/// = 420 ms, `NovelMotion.ease` = `Curves.easeOutCubic`) for detail text arrival.
abstract final class DetailTextMotion {
  static const Duration revealDuration = Duration(milliseconds: 420);
  static const Curve revealCurve = Curves.easeOutCubic;
  static const Offset horizontalTravel = Offset(-10, 0);
  static const Offset verticalTravel = Offset(-8, -6);
  static const int maxStaggeredRows = 8;
}

class _DirectionalRevealClipper extends CustomClipper<Rect> {
  const _DirectionalRevealClipper(this.axis, this.progress);

  final Axis axis;
  final double progress;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    0,
    axis == Axis.horizontal ? size.width * progress : size.width,
    axis == Axis.vertical ? size.height * progress : size.height,
  );

  @override
  bool shouldReclip(covariant _DirectionalRevealClipper oldClipper) =>
      axis != oldClipper.axis || progress != oldClipper.progress;
}

/// Staggered one-shot directional reveal driven by a shared page [animation].
/// Settled or reduced-motion trees return [child] directly without wrappers.
class DetailTextReveal extends StatelessWidget {
  const DetailTextReveal({
    super.key,
    required this.animation,
    required this.child,
    this.start = 0.0,
    this.end = 1.0,
    this.axis = Axis.vertical,
    Offset? travel,
    this.fade = true,
  }) : assert(start >= 0.0 && start < end && end <= 1.0),
       travel =
           travel ??
           (axis == Axis.horizontal
               ? DetailTextMotion.horizontalTravel
               : DetailTextMotion.verticalTravel);

  final Animation<double> animation;
  final Widget child;
  final double start;
  final double end;
  final Axis axis;
  final Offset travel;
  final bool fade;

  @override
  Widget build(BuildContext context) {
    if (animation.value >= 1.0 || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return AnimatedBuilder(
      animation: animation,
      child: RepaintBoundary(child: child),
      builder: (context, child) {
        final raw = animation.value.clamp(0.0, 1.0);
        final t = Interval(
          start,
          end,
          curve: DetailTextMotion.revealCurve,
        ).transform(raw);
        if (t >= 1.0) return child!;
        Widget current = ClipRect(
          clipper: _DirectionalRevealClipper(axis, t),
          child: Transform.translate(
            offset: travel * (1.0 - t),
            child: child,
          ),
        );
        if (fade) {
          current = Opacity(opacity: t, child: current);
        }
        return current;
      },
    );
  }
}
