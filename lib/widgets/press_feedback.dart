import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Local press-motion values for card and row feedback.
///
/// These are intentionally not [AppMotion] constants: changing the shared
/// spring would also retime the accepted reader menu and sliders.
abstract final class PressFeedbackMotion {
  static const expand = Duration(milliseconds: 620);
  static const fade = Duration(milliseconds: 180);
  static const dragSlop = 18.0;
  static const curve = Curves.easeOutCubic;
}

/// Paints a circular pressed-state layer that grows from the real touch point.
///
/// The layer is clipped to the control's rounded shape, sits above opaque
/// covers by default, and can be placed below row content with [underlay].
/// Releasing fades the layer without shrinking it, matching the reference
/// recording; reduced-motion users get the settled layer immediately.
class PressFeedbackLayer extends StatefulWidget {
  const PressFeedbackLayer({
    super.key,
    required this.child,
    required this.active,
    required this.origin,
    required this.color,
    this.epoch = 0,
    this.borderRadius,
    this.shape,
    this.underlay = false,
    this.expandDuration = PressFeedbackMotion.expand,
    this.fadeDuration = PressFeedbackMotion.fade,
  });

  final Widget child;
  final bool active;
  final Offset? origin;
  final Color color;

  /// Increment on every new pointer-down so a rapid second press restarts the
  /// radial expansion even when it lands on the same spot.
  final int epoch;
  final BorderRadius? borderRadius;
  final ShapeBorder? shape;
  final bool underlay;
  final Duration expandDuration;
  final Duration fadeDuration;

  @override
  State<PressFeedbackLayer> createState() => _PressFeedbackLayerState();
}

class _PressFeedbackLayerState extends State<PressFeedbackLayer>
    with TickerProviderStateMixin {
  late final AnimationController _expand = AnimationController(
    vsync: this,
    duration: widget.expandDuration,
  );
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: widget.fadeDuration,
    value: 0,
  );

  Offset? _origin;
  int? _epoch;
  bool _wasActive = false;
  bool _animates = true;

  @override
  void initState() {
    super.initState();
    _origin = widget.origin;
    _epoch = widget.epoch;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animates =
        !MediaQuery.disableAnimationsOf(context) && TickerMode.of(context);
    _sync();
  }

  @override
  void didUpdateWidget(covariant PressFeedbackLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _expand.duration = widget.expandDuration;
    _fade.duration = widget.fadeDuration;
    _sync();
  }

  void _sync() {
    final restart =
        !_wasActive ||
        _epoch != widget.epoch ||
        _origin != widget.origin ||
        widget.active != _wasActive;
    if (widget.active) {
      _origin = widget.origin;
      _epoch = widget.epoch;
      _fade
        ..stop()
        ..value = 1;
      if (restart) {
        _expand
          ..stop()
          ..value = 0;
      }
      if (_animates) {
        if (_expand.value < 1 && !_expand.isAnimating) _expand.forward();
      } else {
        _expand.value = 1;
      }
    } else {
      if (_animates && _fade.value > 0) {
        if (!_fade.isAnimating) _fade.reverse();
      } else {
        _fade.value = 0;
        _expand.value = 0;
      }
    }
    _wasActive = widget.active;
  }

  @override
  void dispose() {
    _expand.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? BorderRadius.zero;
    final overlay = Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: Listenable.merge([_expand, _fade]),
          builder: (context, _) {
            if (_fade.value <= 0) return const SizedBox.shrink();
            Widget painted = CustomPaint(
              painter: _RadialPressPainter(
                origin: _origin ?? Offset.zero,
                progress: _expand.value,
                color: widget.color,
              ),
            );
            final shape = widget.shape;
            painted =
                shape == null
                    ? ClipRRect(borderRadius: radius, child: painted)
                    : ClipPath(
                      clipper: ShapeBorderClipper(shape: shape),
                      child: painted,
                    );
            return Opacity(
              opacity: _fade.value.clamp(0.0, 1.0),
              child: painted,
            );
          },
        ),
      ),
    );
    return Stack(
      fit: StackFit.passthrough,
      children:
          widget.underlay ? [overlay, widget.child] : [widget.child, overlay],
    );
  }
}

class _RadialPressPainter extends CustomPainter {
  const _RadialPressPainter({
    required this.origin,
    required this.progress,
    required this.color,
  });

  final Offset origin;
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final visibleProgress = progress.clamp(0.0, 1.0);
    if (visibleProgress <= 0 || color.a <= 0) return;
    final radius =
        _maxRadius(size) * PressFeedbackMotion.curve.transform(visibleProgress);
    if (radius <= 0) return;
    canvas.drawCircle(
      origin,
      radius,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );
  }

  double _maxRadius(Size size) {
    var result = 0.0;
    for (final corner in <Offset>[
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ]) {
      result = math.max(result, (corner - origin).distance);
    }
    return result;
  }

  @override
  bool shouldRepaint(_RadialPressPainter oldDelegate) =>
      origin != oldDelegate.origin ||
      progress != oldDelegate.progress ||
      color != oldDelegate.color;
}

/// InkWell-based press surface for cards and grouped rows.
///
/// Short taps keep normal [InkWell] feedback without triggering the radial
/// [PressFeedbackLayer]. Only after long press recognition (even when
/// [onLongPress] is null for visual-only cards) does [PressFeedbackLayer]
/// expand radially from the touch point, hold while pressed, and fade on release.
class PressableSurface extends StatefulWidget {
  const PressableSurface({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.shape,
    this.underlay = false,
    this.enabled = true,
    this.passive = false,
    this.pressColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final ShapeBorder? shape;
  final bool underlay;
  final bool enabled;
  final bool passive;
  final Color? pressColor;

  @override
  State<PressableSurface> createState() => _PressableSurfaceState();
}

class _PressableSurfaceState extends State<PressableSurface> {
  final _states = WidgetStatesController();
  Offset? _origin;
  Offset? _downPosition;
  int? _pointer;
  int _epoch = 0;
  bool _longPressActive = false;
  bool _pointerActive = false;
  bool _routeCovered = false;
  ModalRoute<dynamic>? _route;

  bool get _interactive =>
      widget.enabled &&
      (widget.passive || widget.onTap != null || widget.onLongPress != null);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachRoute(ModalRoute.of(context));
    if (_longPressActive && (!TickerMode.of(context) || _computeRouteCovered())) {
      _pointerActive = false;
      _longPressActive = false;
    }
  }

  @override
  void didUpdateWidget(covariant PressableSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_interactive) {
      _resetPointer();
    }
  }

  @override
  void dispose() {
    _attachRoute(null);
    _states.dispose();
    super.dispose();
  }

  void _attachRoute(ModalRoute<dynamic>? next) {
    if (identical(_route, next)) return;
    _route?.animation?.removeListener(_onRouteChanged);
    _route?.secondaryAnimation?.removeListener(_onRouteChanged);
    _route = next;
    _route?.animation?.addListener(_onRouteChanged);
    _route?.secondaryAnimation?.addListener(_onRouteChanged);
    _routeCovered = _computeRouteCovered();
  }

  bool _computeRouteCovered() {
    final route = _route;
    return route != null &&
        (!route.isCurrent ||
            route.offstage ||
            (route.secondaryAnimation?.value ?? 0) > 0);
  }

  void _onRouteChanged() {
    if (!mounted) return;
    final covered = _computeRouteCovered();
    if (covered == _routeCovered) return;
    _routeCovered = covered;
    if (covered) {
      _pointerActive = false;
      _longPressActive = false;
    }
    setState(() {});
  }

  void _activateLongPressVisual([Offset? localOrigin]) {
    if (!mounted || !_interactive || !_pointerActive || _routeCovered) return;
    setState(() {
      if (localOrigin != null && _origin == null) {
        _origin = localOrigin;
      }
      _longPressActive = true;
    });
    _states.update(WidgetState.pressed, false);
  }

  void _handleInkLongPress() {
    if (!mounted || !widget.enabled || widget.onLongPress == null) return;
    _activateLongPressVisual();
    widget.onLongPress!();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!mounted || !_interactive) return;
    setState(() {
      _pointer = event.pointer;
      _downPosition = event.position;
      _origin = event.localPosition;
      _epoch++;
      _pointerActive = true;
      _longPressActive = false;
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!mounted || _pointer != event.pointer || _downPosition == null) return;
    final box = context.findRenderObject() as RenderBox?;
    final outside =
        box != null && !(Offset.zero & box.size).contains(event.localPosition);
    if ((event.position - _downPosition!).distance >
            PressFeedbackMotion.dragSlop ||
        outside) {
      if (_pointerActive || _longPressActive) {
        setState(() {
          _pointerActive = false;
          _longPressActive = false;
        });
      }
    }
  }

  void _onPointerEnd(PointerEvent event) {
    if (!mounted || _pointer != event.pointer) return;
    final wasActive = _longPressActive;
    _resetPointer();
    if (wasActive) setState(() {});
  }

  void _resetPointer() {
    _pointer = null;
    _downPosition = null;
    _pointerActive = false;
    _longPressActive = false;
  }

  @override
  Widget build(BuildContext context) {
    if (!_interactive) return widget.child;

    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final color =
        widget.pressColor ??
        theme.colorScheme.onSurface.withValues(alpha: dark ? 0.14 : 0.11);
    final active =
        _longPressActive &&
        _pointerActive &&
        !_routeCovered &&
        TickerMode.of(context);

    final visual = PressFeedbackLayer(
      active: active,
      origin: _origin,
      epoch: _epoch,
      color: color,
      borderRadius: widget.borderRadius,
      shape: widget.shape,
      underlay: widget.underlay,
      child: widget.child,
    );

    Widget tracked = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerEnd,
      onPointerCancel: _onPointerEnd,
      child: visual,
    );

    if (widget.passive) {
      return RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: <Type, GestureRecognizerFactory>{
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(debugOwner: this),
                (instance) {
                  instance.onLongPressStart =
                      (details) => _activateLongPressVisual(details.localPosition);
                  instance.onLongPressEnd = (_) {
                    if (mounted && _longPressActive) {
                      setState(() => _longPressActive = false);
                    }
                  };
                  instance.onLongPressCancel = () {
                    if (mounted && _longPressActive) {
                      setState(() => _longPressActive = false);
                    }
                  };
                },
              ),
        },
        child: tracked,
      );
    }

    final hasBusinessLongPress = widget.enabled && widget.onLongPress != null;
    final ink = Material(
      type: MaterialType.transparency,
      child: InkWell(
        statesController: _states,
        onTap: widget.enabled ? widget.onTap : null,
        onLongPress: hasBusinessLongPress ? _handleInkLongPress : null,
        borderRadius: widget.borderRadius,
        customBorder: widget.shape,
        child: tracked,
      ),
    );

    if (hasBusinessLongPress) return ink;

    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(debugOwner: this),
              (instance) {
                instance.onLongPressStart =
                    (details) => _activateLongPressVisual(details.localPosition);
                instance.onLongPressEnd = (_) {
                  if (mounted && _longPressActive) {
                    setState(() => _longPressActive = false);
                  }
                };
                instance.onLongPressCancel = () {
                  if (mounted && _longPressActive) {
                    setState(() => _longPressActive = false);
                  }
                };
              },
            ),
      },
      child: ink,
    );
  }
}
