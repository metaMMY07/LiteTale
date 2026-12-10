import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoModalPopupRoute;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/widgets/apple_reader_panel.dart';

/// Matches any route that raises a bottom card/sheet over the app chrome while
/// leaving popovers ([PopupMenuButton]/[showMenu]) and centered dialogs untouched.
bool isAppSheetRoute(Route<dynamic> route) =>
    route is ModalBottomSheetRoute ||
    route is CupertinoModalPopupRoute ||
    AppleReaderPanel.isPresentationRoute(route) ||
    route.settings.name == bookshelfFolderSheetRouteName;

/// Observes a [Navigator] and publishes whether an app sheet is currently
/// active or mid-dismissal.
class AppSheetDockObserver extends NavigatorObserver {
  final _routes = <Route<dynamic>>[];
  final _dismissing = <Route<dynamic>>{};
  final _obscured = ValueNotifier<bool>(false);
  bool _publishQueued = false;
  bool _disposed = false;

  ValueListenable<bool> get obscured => _obscured;

  bool get _sheetActive =>
      _routes.any(isAppSheetRoute) || _dismissing.any(isAppSheetRoute);

  void _publish() {
    if (_publishQueued || _disposed) return;
    _publishQueued = true;
    scheduleMicrotask(() {
      _publishQueued = false;
      if (!_disposed) {
        _obscured.value = _sheetActive;
      }
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _publish();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    if (route is TransitionRoute<dynamic> && isAppSheetRoute(route)) {
      _dismissing.add(route);
      unawaited(
        route.completed.whenComplete(() {
          _dismissing.remove(route);
          _publish();
        }),
      );
    }
    _publish();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _dismissing.remove(route);
    _publish();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (oldRoute != null) {
      _dismissing.remove(oldRoute);
    }
    if (index >= 0 && newRoute != null) {
      _routes[index] = newRoute;
    } else if (index >= 0) {
      _routes.removeAt(index);
    } else if (newRoute != null) {
      _routes.add(newRoute);
    }
    _publish();
  }

  void dispose() {
    _disposed = true;
    _obscured.dispose();
  }
}

/// Exposes sheet-driven dock obscurity to descendant [AppSheetDockReveal]s
/// without forcing page bodies to rebuild.
class AppSheetDockScope extends InheritedNotifier<ValueListenable<bool>> {
  const AppSheetDockScope({
    super.key,
    required ValueListenable<bool> obscured,
    required super.child,
  }) : super(notifier: obscured);

  static bool obscuredOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppSheetDockScope>()
          ?.notifier
          ?.value ??
      false;
}

/// Animates Android's bottom navigation dock cleanly down and back up when an
/// obscuring bottom sheet opens/closes while keeping layout height intact so
/// Classic `Scaffold` bodies and Material You `MediaQuery` insets never jump.
class AppSheetDockReveal extends StatefulWidget {
  const AppSheetDockReveal({
    super.key,
    required this.child,
    this.hidden,
  });

  final Widget child;
  final bool? hidden;

  @override
  State<AppSheetDockReveal> createState() => _AppSheetDockRevealState();
}

class _AppSheetDockRevealState extends State<AppSheetDockReveal>
    with SingleTickerProviderStateMixin {
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1,
  );
  late final _slide = Tween<Offset>(
    begin: const Offset(0, .18),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _reveal, curve: Curves.easeOutCubic));

  bool _initialized = false;
  bool _sheetOwnedHide = false;
  bool _effectiveHidden = false;
  bool _reduceMotion = false;

  void _syncVisibility() {
    final sheetActive = widget.hidden ?? AppSheetDockScope.obscuredOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (sheetActive) {
      _sheetOwnedHide = true;
    } else if (!keyboard) {
      _sheetOwnedHide = false;
    }
    final nextHidden = sheetActive || (_sheetOwnedHide && keyboard);
    final nextReduce = MediaQuery.disableAnimationsOf(context);

    if (!_initialized) {
      _initialized = true;
      _effectiveHidden = nextHidden;
      _reduceMotion = nextReduce;
      _reveal.value = _effectiveHidden ? 0 : 1;
      return;
    }

    final reduceEnabledNow = nextReduce && !_reduceMotion;
    _reduceMotion = nextReduce;

    if (nextHidden == _effectiveHidden) {
      if (reduceEnabledNow) {
        _reveal.stop();
        _reveal.value = _effectiveHidden ? 0 : 1;
      }
      return;
    }

    _effectiveHidden = nextHidden;
    if (_reduceMotion) {
      _reveal.stop();
      _reveal.value = _effectiveHidden ? 0 : 1;
      return;
    }

    _reveal.stop();
    if (_effectiveHidden) {
      _reveal.reverse();
    } else {
      _reveal.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncVisibility();
  }

  @override
  void didUpdateWidget(covariant AppSheetDockReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hidden != widget.hidden) {
      _syncVisibility();
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _reveal,
    child: widget.child,
    builder: (context, child) {
      final inactive = _effectiveHidden || _reveal.value < 1;
      return IgnorePointer(
        ignoring: inactive,
        child: ExcludeSemantics(
          excluding: inactive,
          child: ExcludeFocus(
            excluding: inactive,
            child: ClipRect(
              key: const ValueKey('android-dock-reveal'),
              clipper:
                  _reveal.value >= 1 ? null : _BottomDockClipper(_reveal),
              child: SlideTransition(position: _slide, child: child),
            ),
          ),
        ),
      );
    },
  );
}

class _BottomDockClipper extends CustomClipper<Rect> {
  _BottomDockClipper(this.progress) : super(reclip: progress);

  final Animation<double> progress;

  @override
  Rect getClip(Size size) {
    final value = progress.value.clamp(0.0, 1.0);
    final height = size.height * value;
    return Rect.fromLTWH(0, size.height - height, size.width, height);
  }

  @override
  bool shouldReclip(_BottomDockClipper oldClipper) =>
      oldClipper.progress != progress;
}
