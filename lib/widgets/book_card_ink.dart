import 'package:flutter/material.dart';

import 'press_feedback.dart';

/// Press feedback above an opaque cover while keeping the original InkWell
/// gesture arena (tap, long press, scroll cancellation and semantics).
///
/// The state layer grows from the actual touch point and never lifts or scales
/// the card. Long-press actions are still owned by the inner [InkWell].
class BookCardInk extends StatelessWidget {
  const BookCardInk({
    super.key,
    required this.borderRadius,
    required this.child,
    this.onTap,
    this.onLongPress,
  });

  final BorderRadius borderRadius;
  final Widget child;
  final VoidCallback? onTap, onLongPress;

  @override
  Widget build(BuildContext context) {
    if (onTap == null && onLongPress == null) return child;
    final platform = Theme.of(context).platform;
    if (platform != TargetPlatform.iOS && platform != TargetPlatform.android) {
      return InkWell(onTap: onTap, onLongPress: onLongPress, child: child);
    }
    return PressableSurface(
      borderRadius: borderRadius,
      onTap: onTap,
      onLongPress: onLongPress,
      child: child,
    );
  }
}
