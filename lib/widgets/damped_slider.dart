import 'package:flutter/material.dart';
import 'package:wild/widgets/app_motion.dart';

/// Keeps the stock Material thumb, track, value mapping and semantics. Only
/// its vertical engagement feedback springs back; seeking is never animated.
class DampedSlider extends StatefulWidget {
  const DampedSlider({
    super.key,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    this.divisions,
    this.label,
    this.onChangeStart,
    this.onChangeEnd,
    this.onChangeCancel,
    this.interactionRevision,
    this.activeColor,
    this.inactiveColor,
  });
  final double value, min, max;
  final int? divisions;
  final String? label;
  final ValueChanged<double>? onChanged, onChangeStart, onChangeEnd;
  final VoidCallback? onChangeCancel;
  final Object? interactionRevision;
  final Color? activeColor, inactiveColor;

  @override
  State<DampedSlider> createState() => _DampedSliderState();
}

class _DampedSliderState extends State<DampedSlider> {
  bool _dragging = false;
  int _generation = 0;

  @override
  void didUpdateWidget(DampedSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.interactionRevision != oldWidget.interactionRevision ||
        widget.onChanged == null ||
        widget.min != oldWidget.min ||
        widget.max != oldWidget.max) {
      _generation++;
      _dragging = false;
    }
  }

  void _cancel() {
    if (!_dragging) return;
    _generation++;
    setState(() => _dragging = false);
    widget.onChangeCancel?.call();
  }

  @override
  Widget build(BuildContext context) {
    final generation = _generation;
    final active =
        widget.onChanged != null && ModalRoute.isCurrentOf(context) != false;
    return Listener(
      onPointerCancel: (_) => _cancel(),
      child: AppSpringBuilder(
        value: _dragging && active ? 1 : 0,
        immediate: !active,
        builder:
            (context, progress, child) => Transform.scale(
              scaleX: 1,
              scaleY: 1 + .06 * progress,
              child: child,
            ),
        child: Slider.adaptive(
          value: widget.value,
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          label: widget.label,
          activeColor: widget.activeColor,
          inactiveColor: widget.inactiveColor,
          onChanged: widget.onChanged,
          onChangeStart: (value) {
            if (!active || generation != _generation) return;
            setState(() => _dragging = true);
            widget.onChangeStart?.call(value);
          },
          onChangeEnd: (value) {
            if (!active || !_dragging || generation != _generation) return;
            setState(() => _dragging = false);
            widget.onChangeEnd?.call(value);
          },
        ),
      ),
    );
  }
}
