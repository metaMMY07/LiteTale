import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Shared feedback parameters, adapted from Wenku8_Flutter's NovelMotion.
/// See docs/research/WENKU_MOTION_2026-12-01.md for the pinned source.
abstract final class AppMotion {
  static const contact = Duration(milliseconds: 120);
  static const enter = Duration(milliseconds: 420);
  static const exit = Duration(milliseconds: 320);
  static const settle = Cubic(.2, 1.08, .34, 1);
  static const spring = SpringDescription(
    mass: .64,
    stiffness: 270,
    damping: 19,
  );
  // Reader chrome travels a full bar height. A slower, near-critically damped
  // response keeps that large movement calm without changing press feedback.
  static const readerMenuSpring = SpringDescription(
    mass: 1,
    stiffness: 144,
    damping: 21.6,
  );
}

/// A small, interruptible presentation value. Retargeting carries velocity;
/// it never delays the control's real value or its action callback.
class AppSpringBuilder extends StatefulWidget {
  const AppSpringBuilder({
    super.key,
    required this.value,
    required this.builder,
    this.child,
    this.immediate = false,
    this.spring = AppMotion.spring,
  });

  final double value;
  final bool immediate;
  final SpringDescription spring;
  final Widget? child;
  final ValueWidgetBuilder<double> builder;

  @override
  State<AppSpringBuilder> createState() => _AppSpringBuilderState();
}

class _AppSpringBuilderState extends State<AppSpringBuilder>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController.unbounded(
    vsync: this,
    value: widget.value,
  );
  bool _animate = false;
  int _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate =
        !widget.immediate &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.of(context);
    if (_animate != animate) {
      _animate = animate;
      _retarget();
    }
  }

  @override
  void didUpdateWidget(AppSpringBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasAnimating = _animate;
    _animate =
        !widget.immediate &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.of(context);
    if (oldWidget.value != widget.value ||
        oldWidget.immediate != widget.immediate ||
        oldWidget.spring != widget.spring ||
        wasAnimating != _animate) {
      _retarget();
    }
  }

  void _retarget() {
    final generation = ++_generation;
    if (!_animate) {
      _motion.value = widget.value;
      return;
    }
    if (_motion.value == widget.value && !_motion.isAnimating) return;
    unawaited(_settle(generation, widget.value));
  }

  Future<void> _settle(int generation, double target) async {
    final simulation = SpringSimulation(
      widget.spring,
      _motion.value,
      target,
      _motion.velocity,
      tolerance: const Tolerance(distance: .001, velocity: .01),
    );
    try {
      await _motion.animateWith(simulation).orCancel;
      if (mounted && generation == _generation) _motion.value = target;
    } on TickerCanceled {
      // A newer touch or disposal owns the value now.
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    child: widget.child,
    builder: (context, child) => widget.builder(context, _motion.value, child),
  );
}
