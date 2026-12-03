import 'package:flutter/material.dart';

const homeTabFadeDuration = Duration(milliseconds: 240);
const homeTabFadeCurve = Curves.easeOut;

/// Keep the previous tab opaque while the destination fades over it.
class HomeTabTransition extends StatefulWidget {
  const HomeTabTransition({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  static bool isExitingOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_HomeTabVisibility>()
          ?.exiting ??
      false;

  @override
  State<HomeTabTransition> createState() => _HomeTabTransitionState();
}

class _HomeTabTransitionState extends State<HomeTabTransition>
    with SingleTickerProviderStateMixin {
  late final _opacity = AnimationController(vsync: this, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && _outgoing != null) {
        setState(() => _outgoing = null);
      }
    });
  int? _outgoing;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion && _outgoing != null) _opacity.value = 1;
  }

  @override
  void didUpdateWidget(covariant HomeTabTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == oldWidget.index || _reduceMotion) return;
    final start = widget.index == _outgoing ? 1 - _opacity.value : 0.0;
    _outgoing = oldWidget.index;
    _opacity.value = start;
    _opacity.animateTo(
      1,
      duration: homeTabFadeDuration * (1 - start),
      curve: homeTabFadeCurve,
    );
  }

  @override
  void dispose() {
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.index;
    final outgoing = _outgoing;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final index in [
          for (var i = 0; i < widget.children.length; i++)
            if (i != selected && i != outgoing) i,
          if (outgoing != null) outgoing,
          selected,
        ])
          Offstage(
            key: ValueKey(index),
            offstage: index != selected && index != outgoing,
            child: IgnorePointer(
              ignoring: index != selected,
              child: ExcludeSemantics(
                excluding: index != selected,
                child: _HomeTabVisibility(
                  exiting: index == outgoing,
                  child: TickerMode(
                    enabled: index == selected,
                    child: FadeTransition(
                      opacity:
                          index == selected
                              ? _opacity
                              : kAlwaysCompleteAnimation,
                      child: RepaintBoundary(child: widget.children[index]),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _HomeTabVisibility extends InheritedWidget {
  const _HomeTabVisibility({required this.exiting, required super.child});

  final bool exiting;

  @override
  bool updateShouldNotify(_HomeTabVisibility oldWidget) =>
      oldWidget.exiting != exiting;
}
