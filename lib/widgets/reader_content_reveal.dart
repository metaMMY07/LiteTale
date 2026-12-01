import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wild/theme/ios_page_arrival.dart';
import 'package:wild/widgets/app_motion.dart';

/// One entrance per open reader, surviving pagination, menus and chapter loads.
class ReaderContentRevealScope extends StatefulWidget {
  const ReaderContentRevealScope({super.key, required this.child});
  final Widget child;

  static void ready(BuildContext context) =>
      context
          .findAncestorStateOfType<_ReaderContentRevealScopeState>()
          ?.ready();

  @override
  State<ReaderContentRevealScope> createState() =>
      _ReaderContentRevealScopeState();
}

class _ReaderContentRevealScopeState extends State<ReaderContentRevealScope>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
  );
  // Keep the paper painting while native raster capture/readiness runs. Its
  // ancestor alpha must never be baked into a cached page bitmap.
  late final _opacity = _entrance
      .drive(CurveTween(curve: Curves.easeOutCubic))
      .drive(Tween<double>(begin: .001, end: 1));
  bool _started = false;

  void ready() {
    if (_started || !mounted) return;
    _started = true;
    unawaited(_reveal());
  }

  Future<void> _reveal() async {
    final arrival = IosPageArrival.pendingOf(context);
    if (arrival != null && !await arrival) return;
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _entrance.value = 1;
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ReaderRevealAnimation(opacity: _opacity, child: widget.child);
}

class _ReaderRevealAnimation extends InheritedWidget {
  const _ReaderRevealAnimation({required this.opacity, required super.child});
  final Animation<double> opacity;

  @override
  bool updateShouldNotify(_ReaderRevealAnimation oldWidget) =>
      opacity != oldWidget.opacity;
}

/// Paints only the paper with an entrance fade, leaving live glass untouched.
class ReaderContentFade extends StatefulWidget {
  const ReaderContentFade({
    super.key,
    required this.child,
    this.readyAfterLayout = false,
  });
  final Widget child;
  final bool readyAfterLayout;

  @override
  State<ReaderContentFade> createState() => _ReaderContentFadeState();
}

class _ReaderContentFadeState extends State<ReaderContentFade> {
  @override
  void initState() {
    super.initState();
    if (widget.readyAfterLayout) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ReaderContentRevealScope.ready(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final animation =
        context.dependOnInheritedWidgetOfExactType<_ReaderRevealAnimation>();
    return animation == null
        ? widget.child
        : FadeTransition(opacity: animation.opacity, child: widget.child);
  }
}
