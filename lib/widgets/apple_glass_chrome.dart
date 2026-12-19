import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:wild/widgets/app_motion.dart';
import 'package:wild/widgets/home_tab_transition.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:wild/theme/ios_glass_theme.dart' show iosHomeTitleStyle;
import 'package:wild/theme/ios_page_arrival.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/widgets/app_launch_screen.dart';
import 'package:wild/widgets/ios_app_dock.dart' show IosAppDockHost;

bool get usesAppleGlass => defaultTargetPlatform == TargetPlatform.iOS;

/// Whether this process can create UIKit glass views. Tests flip this to
/// exercise the attachment handshake without an iOS host.
@visibleForTesting
bool appleGlassPlatformViews = !kIsWeb && Platform.isIOS;

/// Detail data can add actions after the route's initial UIKit warmup.
/// Reserve their geometry, but only draw the actual native controls.
class AppleDetailGlass extends InheritedWidget {
  const AppleDetailGlass({super.key, required super.child});

  @override
  bool updateShouldNotify(AppleDetailGlass oldWidget) => false;
}

class AppleGlassCard extends StatelessWidget {
  const AppleGlassCard({
    super.key,
    this.child,
    this.color,
    this.margin,
    this.clipBehavior = Clip.none,
    this.shape,
    this.elevation,
  }) : filled = false;
  const AppleGlassCard.filled({
    super.key,
    this.child,
    this.color,
    this.margin,
    this.clipBehavior = Clip.none,
    this.shape,
    this.elevation,
  }) : filled = true;
  final Widget? child;
  final Color? color;
  final EdgeInsetsGeometry? margin;
  final Clip clipBehavior;
  final ShapeBorder? shape;
  final double? elevation;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    if (!usesAppleGlass) {
      return filled
          ? Card.filled(
            color: color,
            margin: margin,
            shape: shape,
            elevation: elevation,
            clipBehavior: clipBehavior,
            child: child,
          )
          : Card(
            color: color,
            margin: margin,
            shape: shape,
            elevation: elevation,
            clipBehavior: clipBehavior,
            child: child,
          );
    }
    return Padding(
      padding: margin ?? const EdgeInsets.all(4),
      child: AppleGlassSurface(
        tint: color,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

class AppleGlassSurface extends StatelessWidget {
  const AppleGlassSurface({
    super.key,
    required this.child,
    this.tint,
    this.capsule = false,
    this.preserveTint = false,
    this.brightness,
    this.keepGlassInSheets = false,
  });
  final Widget child;
  final Color? tint;
  final bool capsule;
  final bool preserveTint;
  final Brightness? brightness;
  final bool keepGlassInSheets;
  @override
  Widget build(BuildContext context) {
    if (!usesAppleGlass) return child;
    final theme = Theme.of(context);
    final resolvedBrightness = brightness ?? theme.brightness;
    final surface =
        brightness != null && brightness != theme.brightness
            ? IosSystemColors.color('surface', resolvedBrightness)
            : theme.colorScheme.surface;
    final materialTint =
        tint == null
            ? null
            : preserveTint
            ? tint!
            : HSLColor.fromColor(tint!).withSaturation(0).toColor();
    final content = Stack(
      children: [
        Positioned.fill(
          child: _AppleChrome(
            parameters: {
              'kind': 'surface',
              if (keepGlassInSheets) 'keepGlassInSheets': true,
              if (capsule) 'capsule': true,
              if (materialTint != null) 'tint': materialTint.toARGB32(),
              'dark': resolvedBrightness == Brightness.dark,
            },
            onAction: (_, _) {},
            attachmentFallback: ColoredBox(
              color:
                  preserveTint && materialTint != null
                      ? materialTint.withValues(alpha: .86)
                      : Color.alphaBlend(
                        materialTint ?? Colors.transparent,
                        surface,
                      ).withValues(alpha: .86),
            ),
            fallback: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: ColoredBox(
                color:
                    preserveTint && materialTint != null
                        ? materialTint.withValues(alpha: .82)
                        : surface.withValues(alpha: .64),
              ),
            ),
          ),
        ),
        child,
      ],
    );
    return capsule
        ? ClipPath(
          clipper: const ShapeBorderClipper(shape: StadiumBorder()),
          child: content,
        )
        : ClipRRect(borderRadius: BorderRadius.circular(20), child: content);
  }
}

/// Shares UIKit's button configuration with the Discover toolbar.
class AppleGlassButton extends StatelessWidget {
  const AppleGlassButton({
    super.key,
    this.symbol,
    this.glyph,
    this.glyphSize = AppleGlassActions.defaultIconSize,
    required this.label,
    required this.onPressed,
    required this.fallback,
    this.tint,
    this.foreground,
    this.brightness,
    this.selected = false,
    this.keepGlassInSheets = false,
  });

  final String? symbol;
  final IconData? glyph;
  final double glyphSize;
  final String label;
  final VoidCallback? onPressed;
  final Widget fallback;
  final Color? tint;
  final Color? foreground;
  final Brightness? brightness;
  final bool selected;
  final bool keepGlassInSheets;

  @override
  Widget build(BuildContext context) {
    if (!usesAppleGlass) return fallback;
    final appearance = brightness ?? Theme.of(context).brightness;
    final preview = DecoratedBox(
      decoration: _glassCapsulePreviewDecoration(appearance, tint: tint),
      child: fallback,
    );
    if (!appleGlassPlatformViews) {
      return Semantics(
        container: true,
        label: label,
        button: true,
        enabled: onPressed != null,
        selected: selected,
        onTap: onPressed,
        excludeSemantics: true,
        child: preview,
      );
    }
    return _AppleChrome(
      parameters: {
        'kind': 'button',
        if (keepGlassInSheets) 'keepGlassInSheets': true,
        'dark': appearance == Brightness.dark,
        'label': label,
        'enabled': onPressed != null,
        'selected': selected,
        'iconSize': glyphSize,
        if (symbol != null) 'symbol': symbol!,
        if (glyph != null) ...{
          'iconCodePoint': glyph!.codePoint,
          'iconFontFamily': appleGlassFontManifestFamily(glyph!),
        },
        if (tint != null) 'tint': tint!.toARGB32(),
        if (foreground != null) 'foreground': foreground!.toARGB32(),
      },
      onAction: (action, _) {
        if (action == 'press') onPressed?.call();
      },
      sizeToFallback: true,
      fallback: preview,
      // Keep the glyph in the attachment placeholder. Empty glass here makes
      // the control visibly pop when UIKit finishes attaching.
      attachmentFallback: DecoratedBox(
        decoration: _glassCapsulePreviewDecoration(appearance, tint: tint),
        child: fallback,
      ),
    );
  }
}

class AppleGlassChoiceBar extends StatelessWidget {
  const AppleGlassChoiceBar({
    super.key,
    required this.labels,
    required this.index,
    required this.onSelect,
    this.enabled,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onSelect;
  final List<bool>? enabled;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: _AppleChrome(
      parameters: {
        'kind': 'segments',
        'labels': labels.map(context.ui).toList(),
        'accent': Theme.of(context).colorScheme.primary.toARGB32(),
        'index': index,
        if (enabled != null) 'enabled': enabled!,
        'dark': Theme.of(context).brightness == Brightness.dark,
      },
      onAction: (a, v) {
        if (a == 'select') onSelect(v as int);
      },
      attachmentFallback: _GlassSegmentsPreview(
        labels: labels.map(context.ui).toList(),
        index: index,
      ),
      fallback:
          labels.length < 2
              ? Center(child: Text(labels.isEmpty ? '' : labels.first))
              : CupertinoSegmentedControl<int>(
                groupValue: index,
                children: {
                  for (var i = 0; i < labels.length; i++)
                    i: Text(context.ui(labels[i])),
                },
                onValueChanged: (v) {
                  onSelect(v);
                },
              ),
    ),
  );
}

/// Native selectors that remain readable when there are many bookcase/sort tabs.
class AppleGlassFilterBar extends StatelessWidget {
  const AppleGlassFilterBar({
    super.key,
    required this.labels,
    required this.index,
    required this.onSelect,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onSelect;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          var widestLabel = 0.0;
          for (final label in labels) {
            final painter = TextPainter(
              text: TextSpan(text: label, style: const TextStyle(fontSize: 17)),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout();
            if (painter.width > widestLabel) widestLabel = painter.width;
            painter.dispose();
          }
          final desiredWidth = (widestLabel + 32) * labels.length + 24;
          final width =
              desiredWidth < constraints.maxWidth
                  ? constraints.maxWidth
                  : desiredWidth;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: AppleGlassChoiceBar(
                labels: labels,
                index: index.clamp(0, labels.length - 1),
                onSelect: onSelect,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Shared by Discover's UIKit toolbar and the bookshelf's source menu.
abstract final class AppleGlassSourceGeometry {
  static const height = 44.0;
  static const leadingInset = 8.0;

  static double widthFor(double viewportWidth) =>
      (viewportWidth * .34).clamp(0.0, 136.0).toDouble();
}

class AppleGlassMenu extends StatelessWidget {
  const AppleGlassMenu({
    super.key,
    required this.label,
    required this.items,
    required this.onSelect,
    this.selected,
    this.width = 98,
    this.symbol = 'line.3.horizontal.decrease',
    this.textOnly = false,
    this.filled = false,
    this.sourceStyle = false,
    this.semanticsLabel,
    this.buttonBuilder,
  });
  final String label;
  final List<Map<String, String>> items;
  final String? selected;
  final double width;
  final String symbol;
  final bool textOnly;
  final bool filled;
  final bool sourceStyle;
  final String? semanticsLabel;
  final Widget Function(VoidCallback? onPressed)? buttonBuilder;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final enabled = items.isNotEmpty && (!filled || items.length > 1);
    List<PopupMenuEntry<String>> menuItems() => [
      for (final item in items)
        CheckedPopupMenuItem(
          value: item['value'],
          checked: item['value'] == selected,
          child: Text(item['label']!),
        ),
    ];
    Future<void> showFallback(BuildContext anchorContext) async {
      final anchor = anchorContext.findRenderObject()! as RenderBox;
      final overlay =
          Navigator.of(anchorContext).overlay!.context.findRenderObject()!
              as RenderBox;
      final selectedValue = await showMenu<String>(
        context: anchorContext,
        position: RelativeRect.fromRect(
          anchor.localToGlobal(Offset.zero, ancestor: overlay) & anchor.size,
          Offset.zero & overlay.size,
        ),
        initialValue: selected,
        items: menuItems(),
      );
      if (anchorContext.mounted && selectedValue != null) {
        onSelect(selectedValue);
      }
    }

    final value = Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
    Widget sourceButton(VoidCallback? onPressed) => Semantics(
      label: semanticsLabel ?? label,
      button: true,
      enabled: onPressed != null,
      excludeSemantics: true,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: _SourceButtonPreview(label: label),
      ),
    );
    final buildButton = buttonBuilder ?? (sourceStyle ? sourceButton : null);
    return SizedBox(
      width: width,
      height: AppleGlassSourceGeometry.height,
      child: _AppleChrome(
        parameters: {
          'kind': 'menu',
          'accent': Theme.of(context).colorScheme.primary.toARGB32(),
          'label': label,
          'symbol': symbol,
          'items': items,
          'selected': selected ?? '',
          'dark': Theme.of(context).brightness == Brightness.dark,
          if (textOnly) 'textOnly': true,
          if (filled) 'filled': true,
          if (sourceStyle) 'sourceStyle': true,
          if (semanticsLabel != null) 'semanticsLabel': semanticsLabel!,
          'enabled': enabled,
        },
        onAction: (a, v) {
          if (a == 'select' && enabled) onSelect(v as String);
        },
        attachmentFallback:
            buildButton?.call(enabled ? () {} : null) ??
            (textOnly ? value : _GlassButtonPreview(label: label)),
        fallback:
            buildButton != null
                ? Builder(
                  builder:
                      (context) => buildButton(
                        enabled ? () => showFallback(context) : null,
                      ),
                )
                : PopupMenuButton<String>(
                  tooltip: label,
                  onSelected: onSelect,
                  itemBuilder: (_) => menuItems(),
                  child: textOnly ? value : Center(child: Text(label)),
                ),
      ),
    );
  }
}

/// UIKit owns the material, selection animation, SF Symbols and accessibility.
class AppleGlassBottomBar extends StatelessWidget {
  const AppleGlassBottomBar({
    super.key,
    required this.index,
    required this.onSelect,
  });
  final int index;
  final ValueChanged<int> onSelect;
  static const _labels = ['发现', '书架', '历史', '我的'];
  static const _icons = [
    CupertinoIcons.compass,
    CupertinoIcons.book,
    CupertinoIcons.clock,
    CupertinoIcons.person_crop_circle,
  ];
  static double heightFor(MediaQueryData media) =>
      76 + media.viewPadding.bottom;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: heightFor(MediaQuery.of(context)),
    child: _AppleChrome(
      parameters: {
        'kind': 'tabs',
        'labels': _labels.map(context.ui).toList(),
        'index': index,
        'dark': Theme.of(context).brightness == Brightness.dark,
        'accent': Theme.of(context).colorScheme.primary.toARGB32(),
      },
      onAction: (action, value) {
        if (action == 'select') onSelect(value as int);
      },
      attachmentFallback: _DockPreview(index: index),
      fallback: CupertinoTabBar(
        currentIndex: index,
        onTap: onSelect,
        items: [
          for (var i = 0; i < _labels.length; i++)
            BottomNavigationBarItem(
              icon: Icon(_icons[i]),
              label: context.ui(_labels[i]),
            ),
        ],
      ),
    ),
  );
}

class AppleGlassAction {
  const AppleGlassAction({
    required this.id,
    required this.label,
    required this.symbol,
    required this.fallbackIcon,
    this.onPressed,
  });

  final String id, label, symbol;
  final IconData fallbackIcon;
  final VoidCallback? onPressed;

  IconData get resolvedIcon =>
      resolveAppleGlassActionIcon(symbol, fallbackIcon);
}

/// A single neutral glass capsule with unified icon glyphs and native hit targets.
class AppleGlassActions extends StatefulWidget {
  const AppleGlassActions({
    super.key,
    required this.actions,
    this.brightness,
    this.tint,
    this.buttonSize = 44,
    this.iconSize = defaultIconSize,
    this.fallback,
    this.keepGlassInSheets = false,
    this.animateChanges = false,
  });

  static const double defaultIconSize = 22;

  final List<AppleGlassAction> actions;
  final Brightness? brightness;
  final Color? tint;
  final double buttonSize;
  final double iconSize;
  final Widget? fallback;
  final bool keepGlassInSheets;
  final bool animateChanges;

  @override
  State<AppleGlassActions> createState() => _AppleGlassActionsState();
}

class _AppleGlassActionsState extends State<AppleGlassActions>
    with TickerProviderStateMixin {
  static const SpringDescription _widthSpring = SpringDescription(
    mass: 1,
    stiffness: 200,
    damping: 26,
  );

  late final AnimationController _widthController =
      AnimationController.unbounded(vsync: this, value: _targetWidth);
  late final AnimationController _progressController = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
    reverseDuration: AppMotion.exit,
    value: 1.0,
  )..addStatusListener((status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() => _outgoingActions = null);
    }
  });

  List<AppleGlassAction>? _outgoingActions;
  int _widthGeneration = 0;
  double? _widthCeiling;

  double get _targetWidth => widget.actions.length * widget.buttonSize;

  static bool _sameActionIds(
    List<AppleGlassAction> a,
    List<AppleGlassAction> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.animateChanges || MediaQuery.disableAnimationsOf(context)) {
      _snapToTarget();
    }
  }

  @override
  void didUpdateWidget(covariant AppleGlassActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    final disableMotion =
        !widget.animateChanges || MediaQuery.disableAnimationsOf(context);
    if (disableMotion) {
      _snapToTarget();
      return;
    }
    final idsChanged = !_sameActionIds(oldWidget.actions, widget.actions);
    if (idsChanged) {
      _outgoingActions = [
        for (final action in oldWidget.actions)
          AppleGlassAction(
            id: action.id,
            label: action.label,
            symbol: action.symbol,
            fallbackIcon: action.fallbackIcon,
            onPressed: null,
          ),
      ];
      _progressController.duration =
          widget.actions.length >= oldWidget.actions.length
              ? AppMotion.enter
              : AppMotion.exit;
      _progressController.forward(from: 0.0);
      _animateWidthTo(_targetWidth);
    } else if ((_targetWidth - _widthController.value).abs() > 0.01 &&
        !_widthController.isAnimating) {
      _widthController.value = _targetWidth;
      _widthCeiling = _targetWidth;
    }
  }

  void _snapToTarget() {
    _widthGeneration++;
    _widthController.stop();
    _widthController.value = _targetWidth;
    _widthCeiling = _targetWidth;
    _progressController.stop();
    _progressController.value = 1.0;
    _outgoingActions = null;
  }

  void _animateWidthTo(double target) {
    final generation = ++_widthGeneration;
    _widthCeiling = math.max(_widthController.value, target);
    if ((_widthController.value - target).abs() < 0.05 &&
        !_widthController.isAnimating) {
      _widthController.value = target;
      _widthCeiling = target;
      return;
    }
    final simulation = SpringSimulation(
      _widthSpring,
      _widthController.value,
      target,
      _widthController.velocity,
      tolerance: const Tolerance(distance: 0.1, velocity: 0.2),
    );
    unawaited(_runWidthSpring(generation, target, simulation));
  }

  Future<void> _runWidthSpring(
    int generation,
    double target,
    SpringSimulation simulation,
  ) async {
    try {
      await _widthController.animateWith(simulation).orCancel;
      if (mounted && generation == _widthGeneration) {
        _widthController.value = target;
        _widthCeiling = target;
      }
    } on TickerCanceled {
      // A rapid reverse tap now owns the width spring.
    }
  }

  @override
  void dispose() {
    _widthController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  Widget _buildActionRow(
    List<AppleGlassAction> items,
    Color foregroundColor, {
    required bool interactive,
  }) => Row(
    children: [
      for (final action in items)
        Expanded(
          child: IconButton(
            tooltip: interactive ? action.label : null,
            padding: EdgeInsets.zero,
            constraints: BoxConstraints.tightFor(
              width: widget.buttonSize,
              height: widget.buttonSize,
            ),
            style: IconButton.styleFrom(
              fixedSize: Size.square(widget.buttonSize),
              minimumSize: Size.square(widget.buttonSize),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
            ),
            color: foregroundColor,
            iconSize: widget.iconSize,
            onPressed: interactive ? action.onPressed : null,
            icon: Icon(action.resolvedIcon, size: widget.iconSize),
          ),
        ),
    ],
  );

  Widget _buildActionPreview(
    List<AppleGlassAction> items,
    Color foregroundColor,
  ) => Stack(
    fit: StackFit.expand,
    children: [
      PositionedDirectional(
        end: 0,
        top: 0,
        bottom: 0,
        width: items.length * widget.buttonSize,
        child: Row(
          children: [
            for (final action in items)
              SizedBox.square(
                dimension: widget.buttonSize,
                child: Center(
                  child: Icon(
                    action.resolvedIcon,
                    size: widget.iconSize,
                    color:
                        action.onPressed == null
                            ? foregroundColor.withValues(alpha: 0.38)
                            : foregroundColor,
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _buildTransitionSlot({
    required List<AppleGlassAction> items,
    required Color foregroundColor,
    required bool interactive,
    required double opacity,
    required double scale,
    required double blurSigma,
  }) {
    if (opacity <= 0.0) return const SizedBox.shrink();
    Widget child = _buildActionRow(
      items,
      foregroundColor,
      interactive: interactive,
    );
    if (blurSigma > 0.05) {
      child = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: child,
      );
    }
    if ((scale - 1.0).abs() > 0.002) {
      child = Transform.scale(scale: scale, child: child);
    }
    if (opacity < 1.0) {
      child = Opacity(opacity: opacity.clamp(0.0, 1.0), child: child);
    }
    if (!interactive) {
      child = IgnorePointer(
        child: ExcludeFocus(child: ExcludeSemantics(child: child)),
      );
    }
    return PositionedDirectional(
      end: 0,
      top: 0,
      bottom: 0,
      width: items.length * widget.buttonSize,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final appearance = widget.brightness ?? Theme.of(context).brightness;
    final decoration = _glassCapsulePreviewDecoration(
      appearance,
      tint: widget.tint,
    );
    final foregroundColor =
        widget.brightness == null
            ? colors.onSurface
            : IosSystemColors.color('label', appearance);
    final disableMotion =
        !widget.animateChanges || MediaQuery.disableAnimationsOf(context);
    final animateIcons =
        !disableMotion &&
        _outgoingActions != null &&
        !_progressController.isCompleted;

    final Widget testFallback;
    if (widget.fallback != null) {
      testFallback = DecoratedBox(
        decoration: decoration,
        child: widget.fallback,
      );
    } else if (!animateIcons) {
      testFallback = DecoratedBox(
        decoration: decoration,
        child: _buildActionRow(
          widget.actions,
          foregroundColor,
          interactive: true,
        ),
      );
    } else {
      final outgoing = _outgoingActions!;
      testFallback = ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: DecoratedBox(
          decoration: decoration,
          child: AnimatedBuilder(
            animation: _progressController,
            builder: (context, _) {
              final t = _progressController.value.clamp(0.0, 1.0);
              final outT = const Interval(0.0, 0.38).transform(t);
              final inT = const Interval(
                0.18,
                0.86,
                curve: Curves.easeOutCubic,
              ).transform(t);
              return Stack(
                fit: StackFit.expand,
                children: [
                  _buildTransitionSlot(
                    items: outgoing,
                    foregroundColor: foregroundColor,
                    interactive: false,
                    opacity: 1.0 - outT,
                    scale: 1.0 - 0.14 * outT,
                    blurSigma: 2.6 * outT,
                  ),
                  _buildTransitionSlot(
                    items: widget.actions,
                    foregroundColor: foregroundColor,
                    interactive: true,
                    opacity: inT,
                    scale: 0.88 + 0.12 * inT,
                    blurSigma: 2.2 * (1.0 - inT),
                  ),
                ],
              );
            },
          ),
        ),
      );
    }

    // The placeholder mirrors the native 44pt slots and 22pt glyphs from the
    // first frame, so attachment cannot reveal an empty glass capsule first.
    final visualPreview = DecoratedBox(
      decoration: decoration,
      child: _buildActionPreview(widget.actions, foregroundColor),
    );
    final maxWidth = math.max(_targetWidth, _widthCeiling ?? _targetWidth);
    final chrome = _AppleChrome(
      parameters: {
        'kind': 'actions',
        if (keepGlassInSheetsParam) 'keepGlassInSheets': true,
        if (widget.animateChanges && !disableMotion) 'animateActions': true,
        'capsule': true,
        'dark': appearance == Brightness.dark,
        'foreground': foregroundColor.toARGB32(),
        if (widget.tint != null) 'tint': widget.tint!.toARGB32(),
        'buttonSize': widget.buttonSize,
        'actions': [
          for (final action in widget.actions)
            {
              'id': action.id,
              'label': action.label,
              'symbol': action.symbol,
              'iconCodePoint': action.resolvedIcon.codePoint,
              'iconFontFamily': appleGlassFontManifestFamily(
                action.resolvedIcon,
              ),
              'iconSize': widget.iconSize,
              'enabled': action.onPressed != null,
            },
        ],
      },
      onAction: (id, _) {
        for (final action in widget.actions) {
          if (id == action.id) {
            action.onPressed?.call();
            return;
          }
        }
      },
      fallback: testFallback,
      attachmentFallback: visualPreview,
    );

    if (!widget.animateChanges || disableMotion) {
      return SizedBox(
        width: _targetWidth,
        height: widget.buttonSize,
        child: chrome,
      );
    }

    return AnimatedBuilder(
      animation: _widthController,
      child: chrome,
      builder:
          (context, child) => SizedBox(
            width: _widthController.value.clamp(widget.buttonSize, maxWidth),
            height: widget.buttonSize,
            child: child,
          ),
    );
  }

  bool get keepGlassInSheetsParam => widget.keepGlassInSheets;
}

String appleGlassFontManifestFamily(IconData icon) {
  final family = icon.fontFamily ?? 'CupertinoIcons';
  final pkg = icon.fontPackage;
  return pkg == null ? family : 'packages/$pkg/$family';
}

ShapeDecoration _glassCapsulePreviewDecoration(
  Brightness appearance, {
  Color? tint,
}) {
  final previewSurface =
      tint ??
      Color.alphaBlend(
        IosSystemColors.color(
          'surface',
          appearance,
        ).withValues(alpha: appearance == Brightness.dark ? .36 : .58),
        IosSystemColors.color('background', appearance),
      );
  return ShapeDecoration(
    shape: StadiumBorder(
      side:
          tint == null
              ? BorderSide(
                color: IosSystemColors.color(
                  'separator',
                  appearance,
                ).withValues(alpha: .18),
              )
              : BorderSide.none,
    ),
    color: previewSurface.withValues(alpha: tint?.a ?? .88),
  );
}

IconData resolveAppleGlassActionIcon(String symbol, IconData fallbackIcon) =>
    switch (symbol) {
      'tag' => CupertinoIcons.tag,
      'bubble.left' => CupertinoIcons.chat_bubble,
      'arrow.down.to.line' => CupertinoIcons.arrow_down_to_line,
      'list.bullet' => CupertinoIcons.list_bullet,
      'play.fill' => CupertinoIcons.play_fill,
      'gearshape' => CupertinoIcons.gear,
      'headphones' => CupertinoIcons.headphones,
      'chevron.left' => CupertinoIcons.chevron_left,
      'square.and.arrow.up' => CupertinoIcons.share,
      'xmark' => CupertinoIcons.xmark,
      'folder' => CupertinoIcons.folder,
      'folder.badge.plus' => CupertinoIcons.folder_badge_plus,
      'pencil' => CupertinoIcons.pencil,
      'square.and.pencil' => CupertinoIcons.square_pencil,
      'arrow.up.arrow.down' => CupertinoIcons.arrow_up_arrow_down,
      'checkmark.circle' => CupertinoIcons.check_mark_circled,
      'trash' => CupertinoIcons.trash,
      'arrow.clockwise' => CupertinoIcons.refresh,
      'ellipsis' => CupertinoIcons.ellipsis,
      _ => fallbackIcon,
    };

class AppleGlassToolbar extends StatelessWidget {
  const AppleGlassToolbar({
    super.key,
    required this.source,
    this.onSource,
    required this.onSearch,
    required this.onTheme,
    this.sourceItems,
    this.sourceSelected,
    this.onSelectSource,
  });
  final String source;
  final VoidCallback? onSource;
  final VoidCallback onSearch, onTheme;
  final List<Map<String, String>>? sourceItems;
  final String? sourceSelected;
  final ValueChanged<String>? onSelectSource;

  @override
  Widget build(BuildContext context) {
    final items = sourceItems;
    final selectSource = onSelectSource;
    final hasSourceMenu =
        items != null && items.isNotEmpty && selectSource != null;
    return SizedBox(
      height: 56,
      child: _AppleChrome(
        parameters: {
          'kind': 'toolbar',
          'discoverTitle': context.ui('发现'),
          'themeLabel': context.ui('切换深浅色模式'),
          'searchLabel': context.ui('搜索'),
          'source': source,
          'sourceButtonWidth': AppleGlassSourceGeometry.widthFor(
            MediaQuery.sizeOf(context).width,
          ),
          if (hasSourceMenu) 'sourceItems': items,
          if (hasSourceMenu && sourceSelected != null)
            'sourceSelected': sourceSelected!,
          'dark': Theme.of(context).brightness == Brightness.dark,
          'accent': Theme.of(context).colorScheme.primary.toARGB32(),
        },
        onAction: (action, value) {
          switch (action) {
            case 'source':
              onSource?.call();
            case 'selectSource':
              if (value is String) selectSource?.call(value);
            case 'search':
              onSearch();
            case 'theme':
              onTheme();
          }
        },
        attachmentFallback: _ToolbarPreview(source: source),
        fallback: Row(
          children: [
            if (hasSourceMenu)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppleGlassSourceGeometry.leadingInset,
                ),
                child: SizedBox(
                  width: AppleGlassSourceGeometry.widthFor(
                    MediaQuery.sizeOf(context).width,
                  ),
                  height: AppleGlassSourceGeometry.height,
                  child: PopupMenuButton<String>(
                    key: const ValueKey('ios-source-switch'),
                    tooltip: context.ui('切换书源'),
                    initialValue: sourceSelected,
                    onSelected: selectSource,
                    itemBuilder:
                        (_) => [
                          for (final item in items)
                            CheckedPopupMenuItem<String>(
                              value: item['value'],
                              checked: item['value'] == sourceSelected,
                              child: Text(item['label'] ?? ''),
                            ),
                        ],
                    child: _SourceButtonPreview(label: source),
                  ),
                ),
              )
            else
              TextButton.icon(
                key: const ValueKey('ios-source-switch'),
                onPressed: onSource,
                icon: const Icon(CupertinoIcons.book),
                label: Text(source),
              ),
            const Spacer(),
            Text(context.ui('发现'), style: iosHomeTitleStyle),
            const Spacer(),
            IconButton(
              onPressed: onTheme,
              tooltip: context.ui('切换深浅色模式'),
              icon: const Icon(CupertinoIcons.moon),
            ),
            IconButton(
              onPressed: onSearch,
              tooltip: context.ui('搜索'),
              icon: const Icon(CupertinoIcons.search),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceButtonPreview extends StatelessWidget {
  const _SourceButtonPreview({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: _glassCapsulePreviewDecoration(Theme.of(context).brightness),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const Icon(CupertinoIcons.book, size: 16),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

// Simple paint while UIKit attaches, with matching bounds and readable labels.
class _GlassButtonPreview extends StatelessWidget {
  const _GlassButtonPreview({this.label = ''});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: _previewDecoration(colors),
      child:
          label.isEmpty
              ? null
              : Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.onSurface, fontSize: 15),
                  ),
                ),
              ),
    );
  }
}

class _GlassSegmentsPreview extends StatelessWidget {
  const _GlassSegmentsPreview({required this.labels, required this.index});

  final List<String> labels;
  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.onSurface.withValues(alpha: .09),
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: i == index ? colors.surface : null,
                      shape: const StadiumBorder(),
                    ),
                    child: Center(
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

ShapeDecoration _previewDecoration(ColorScheme colors) => ShapeDecoration(
  color: colors.surface.withValues(alpha: .9),
  shape: StadiumBorder(
    side: BorderSide(color: colors.outlineVariant.withValues(alpha: .16)),
  ),
);

class _DockPreview extends StatelessWidget {
  const _DockPreview({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 4,
        ),
        child: SizedBox(
          height: 60,
          child: DecoratedBox(
            decoration: _previewDecoration(colors),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  for (var i = 0; i < AppleGlassBottomBar._labels.length; i++)
                    Expanded(
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: i == index ? colors.primaryContainer : null,
                          shape: const StadiumBorder(),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(height: 25),
                            Text(
                              context.ui(AppleGlassBottomBar._labels[i]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: MediaQuery.textScalerOf(
                                context,
                              ).clamp(maxScaleFactor: 1.4),
                              style: TextStyle(
                                fontSize: 10,
                                color:
                                    i == index
                                        ? colors.primary
                                        : colors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolbarPreview extends StatelessWidget {
  const _ToolbarPreview({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final leadingWidth = AppleGlassSourceGeometry.widthFor(width);
      final titleInset = (leadingWidth + 16).clamp(112.0, double.infinity);
      return Stack(
        children: [
          Positioned(
            left: 8,
            top: 6,
            height: 44,
            width: leadingWidth,
            child: _SourceButtonPreview(label: source),
          ),
          if (width > titleInset * 2)
            Positioned(
              left: titleInset,
              right: titleInset,
              top: 6,
              height: 44,
              child: Center(
                child: Text(
                  context.ui('发现'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: iosHomeTitleStyle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          const Positioned(
            right: 60,
            top: 6,
            height: 44,
            width: 44,
            child: _GlassButtonPreview(),
          ),
          const Positioned(
            right: 8,
            top: 6,
            height: 44,
            width: 44,
            child: _GlassButtonPreview(),
          ),
        ],
      );
    },
  );
}

class AppleGlassSegments extends StatelessWidget {
  const AppleGlassSegments({
    super.key,
    required this.index,
    required this.lastLabel,
    this.thirdLabel = '排行',
    required this.onSelect,
  });
  final int index;
  final String lastLabel;
  final String thirdLabel;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: _AppleChrome(
      parameters: {
        'kind': 'segments',
        'index': index,
        'lastLabel': lastLabel,
        'labels': ['推荐', '分类', thirdLabel, lastLabel].map(context.ui).toList(),
        'dark': Theme.of(context).brightness == Brightness.dark,
        'accent': Theme.of(context).colorScheme.primary.toARGB32(),
      },
      onAction: (action, value) {
        if (action == 'select') onSelect(value as int);
      },
      attachmentFallback: _GlassSegmentsPreview(
        labels: ['推荐', '分类', thirdLabel, lastLabel].map(context.ui).toList(),
        index: index,
      ),
      fallback: CupertinoSlidingSegmentedControl<int>(
        groupValue: index,
        children: {
          0: Text(context.ui('推荐')),
          1: Text(context.ui('分类')),
          2: Text(context.ui(thirdLabel)),
          3: Text(context.ui(lastLabel)),
        },
        onValueChanged: (value) {
          if (value != null) onSelect(value);
        },
      ),
    ),
  );
}

/// Uses the system control, including iOS 26's glass thumb and its physics.
/// Do not supply a custom thumb image/tint: that replaces the native material.
class AppleGlassSlider extends StatelessWidget {
  const AppleGlassSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.onChangeStart,
    this.onChangeEnd,
    this.onChangeCancel,
    this.activeColor,
    this.interactionRevision,
    this.syncOnEnd = true,
    this.animateUpdates = true,
  });
  final double value, min, max;
  final int? divisions;
  final ValueChanged<double>? onChanged, onChangeStart, onChangeEnd;
  final VoidCallback? onChangeCancel;
  final Color? activeColor;
  final Object? interactionRevision;
  final bool syncOnEnd;
  final bool animateUpdates;

  double _value(Object? raw) {
    var v = (raw as num).toDouble().clamp(min, max);
    if (divisions != null && divisions! > 0) {
      final step = (max - min) / divisions!;
      v = min + ((v - min) / step).round() * step;
    }
    return v.clamp(min, max);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: _AppleChrome(
      parameters: {
        'kind': 'slider',
        'min': min,
        'max': max,
        'value': value.clamp(min, max),
        'enabled': onChanged != null,
        'syncOnEnd': syncOnEnd,
        'animateUpdates': animateUpdates,
        'revision': Object.hash(min, max, interactionRevision),
        'accent':
            (activeColor ?? Theme.of(context).colorScheme.primary).toARGB32(),
        'dark': Theme.of(context).brightness == Brightness.dark,
      },
      onAction: (action, raw) {
        if (action == 'cancel') {
          onChangeCancel?.call();
          return;
        }
        if (onChanged == null || raw is! num || !raw.toDouble().isFinite) {
          return;
        }
        final v = _value(raw);
        switch (action) {
          case 'start':
            onChangeStart?.call(v);
          case 'change':
            onChanged?.call(v);
          case 'end':
            onChangeEnd?.call(v);
        }
      },
      attachmentFallback: _GlassSliderPreview(
        fraction:
            max > min ? ((value - min) / (max - min)).clamp(0.0, 1.0) : 0.0,
        activeColor: activeColor,
      ),
      fallback: CupertinoSlider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: divisions,
        onChanged: onChanged,
        onChangeStart: onChangeStart,
        onChangeEnd: onChangeEnd,
        activeColor: activeColor ?? Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

class _GlassSliderPreview extends StatelessWidget {
  const _GlassSliderPreview({required this.fraction, this.activeColor});

  final double fraction;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: SizedBox(
              width: double.infinity,
              height: 5,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.onSurface.withValues(alpha: .15),
                  shape: const StadiumBorder(),
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: fraction,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: activeColor ?? colors.primary,
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional(2 * fraction - 1, 0),
            child: const SizedBox(
              width: 32,
              height: 20,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: Colors.white,
                  shape: StadiumBorder(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppleChrome extends StatefulWidget {
  const _AppleChrome({
    required this.parameters,
    required this.onAction,
    required this.fallback,
    required this.attachmentFallback,
    this.sizeToFallback = false,
  });
  final Map<String, Object> parameters;
  final void Function(String action, Object? value) onAction;
  final Widget fallback;
  final Widget attachmentFallback;
  final bool sizeToFallback;
  @override
  State<_AppleChrome> createState() => _AppleChromeState();
}

class _AppleChromeState extends State<_AppleChrome> {
  MethodChannel? _channel;
  ModalRoute<Object?>? _route;
  Animation<double>? _primaryAnimation;
  Animation<double>? _secondaryAnimation;
  UiKitView? _nativeView;
  bool _nativeReady = false;
  bool _deferPreviewHandoff = false;
  bool _nativeDetailControl = false;
  bool _acceptActions = false;
  bool _sliderActive = false;
  bool _sliderCancelQueued = false;
  bool _pendingSliderSync = false;
  bool _sliderSyncScheduled = false;
  IosPageChromeWarmup? _chromeWarmup;
  bool _warmupPending = false;
  VoidCallback? _finishStartupAttachment;

  bool get _isDecorative => widget.parameters['kind'] == 'surface';

  void _onRouteAnimationStatus(AnimationStatus _) {
    if (mounted) setState(() {});
  }

  void _bindRouteAnimations(ModalRoute<Object?>? route) {
    final nextPrimary = route?.animation;
    if (_primaryAnimation != nextPrimary) {
      _primaryAnimation?.removeStatusListener(_onRouteAnimationStatus);
      _primaryAnimation = nextPrimary;
      _primaryAnimation?.addStatusListener(_onRouteAnimationStatus);
    }
    final nextSecondary = route?.secondaryAnimation;
    if (_secondaryAnimation != nextSecondary) {
      _secondaryAnimation?.removeStatusListener(_onRouteAnimationStatus);
      _secondaryAnimation = nextSecondary;
      _secondaryAnimation?.addStatusListener(_onRouteAnimationStatus);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    _route = route;
    _bindRouteAnimations(route);
    _chromeWarmup = IosPageArrival.chromeWarmupOf(context);
    _nativeDetailControl =
        context.dependOnInheritedWidgetOfExactType<AppleDetailGlass>() !=
            null &&
        const {
          'button',
          'actions',
          'menu',
          'toolbar',
          'segments',
          'slider',
        }.contains(widget.parameters['kind']);
  }

  void _registerChromeWarmup() {
    final warmup = _chromeWarmup;
    if (_warmupPending || warmup == null) return;
    if (!appleGlassPlatformViews) return;
    _warmupPending = true;
    warmup.register();
  }

  void _finishChromeWarmup() {
    if (!_warmupPending) return;
    _warmupPending = false;
    _chromeWarmup?.attached();
  }

  void _created(int id) {
    if (!mounted) return;
    _channel?.setMethodCallHandler(null);
    final channel = MethodChannel('litetale/apple_glass/$id');
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted || call.method != 'action') return;
      final args = Map<Object?, Object?>.from(call.arguments as Map);
      if (widget.parameters['kind'] == 'slider') {
        if (args['revision'] != widget.parameters['revision']) return;
        final action = args['action'];
        if (action is! String) return;
        final allowed = _acceptActions && _route?.isCurrent != false;
        if (action == 'start') {
          if (!allowed) return;
          _sliderActive = true;
        } else if (action == 'change') {
          if (!allowed || !_sliderActive) return;
        } else if (action == 'end') {
          if (!allowed || !_sliderActive) return;
          _sliderActive = false;
          if (widget.parameters['syncOnEnd'] != false) {
            _pendingSliderSync = true;
            _scheduleSliderSync();
          }
        } else if (action == 'cancel') {
          // Cancellation must still reach the widget after a modal or route
          // has blocked interaction, otherwise its draft would survive.
          if (!_sliderActive) return;
          _sliderActive = false;
        } else {
          return;
        }
        widget.onAction(action, args['value']);
        return;
      }
      if (!_acceptActions || _route?.isCurrent == false) return;
      widget.onAction(args['action'] as String, args['value']);
    });
    // UIKit creation is asynchronous. Sync only when the Flutter values
    // changed since creation (including a selection made during attachment).
    if (!_sameParameter(_nativeView?.creationParams, widget.parameters)) {
      _update();
    }
    final atRestNow =
        context.getInheritedWidgetOfExactType<IosPageArrival>()?.chromeAtRest ??
        true;
    final lateDuringSlide =
        _chromeWarmup != null && _chromeWarmup!.entranceStarted && !atRestNow;
    setState(() {
      _nativeReady = true;
      if (lateDuringSlide && !_nativeDetailControl) _deferPreviewHandoff = true;
    });
    _finishChromeWarmup();
    _finishStartupAttachment?.call();
    _finishStartupAttachment = null;
  }

  @override
  void didUpdateWidget(covariant _AppleChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_channel != null &&
        (_pendingSliderSync ||
            !_sameParameter(widget.parameters, oldWidget.parameters))) {
      _pendingSliderSync = false;
      _update();
    }
  }

  void _scheduleSliderSync() {
    if (_sliderSyncScheduled) return;
    _sliderSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sliderSyncScheduled = false;
      if (!mounted || !_pendingSliderSync) return;
      _pendingSliderSync = false;
      if (_channel != null) _update();
    });
  }

  // Choice labels and menu items are lists rebuilt by their parents. Comparing
  // only the outer map sends redundant UIKit configuration/layout work.
  static bool _sameParameter(Object? a, Object? b) {
    if (identical(a, b) || a == b) return true;
    if (a is List && b is List && a.length == b.length) {
      for (var i = 0; i < a.length; i++) {
        if (!_sameParameter(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map && a.length == b.length) {
      return a.entries.every(
        (e) => b.containsKey(e.key) && _sameParameter(e.value, b[e.key]),
      );
    }
    return false;
  }

  Future<void> _update() async {
    try {
      await _channel?.invokeMethod<void>('update', widget.parameters);
    } on MissingPluginException {
      // A pushed route may have already disposed its platform view.
    } on PlatformException {
      // The next onPlatformViewCreated receives the current full configuration.
    }
  }

  void _queueSliderCancel() {
    if (_sliderCancelQueued || !_sliderActive) return;
    _sliderCancelQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sliderCancelQueued = false;
      if (!mounted || !_sliderActive) return;
      if (_acceptActions && _route?.isCurrent != false) return;
      // Let the widget restore its preview first; a native revision update
      // then clears any remaining UISlider tracking.
      _sliderActive = false;
      widget.onAction('cancel', null);
    });
  }

  @override
  void dispose() {
    _primaryAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _secondaryAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _finishStartupAttachment?.call();
    if (_warmupPending) {
      _warmupPending = false;
      _chromeWarmup?.abandon();
    }
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _route?.isCurrent != false;
    final tickerEnabled = TickerMode.of(context);
    final exitingTab = HomeTabTransition.isExitingOf(context);
    final onstage = (tickerEnabled || exitingTab) && _route?.offstage != true;
    final secondary = _route?.secondaryAnimation;
    final coveredByPage = secondary != null && !secondary.isDismissed;
    final routePopping = _route?.animation?.status == AnimationStatus.reverse;
    final coveredByActiveRoute =
        _route != null && !_route!.isCurrent && !routePopping;
    final coveredAbove =
        _route == null
            ? false
            : IosAppDockHost.coveredAboveOf(context, _route!);
    // Visibility drives painting. A modal route leaves the page underneath
    // onstage, so its own live chrome keeps drawing as the barrier dims it; a
    // fully opaque page or an inactive tab turns TickerMode off and hides it.
    // Coverage only gates input and semantics, never the native surface.
    final covered = coveredByPage || coveredByActiveRoute || coveredAbove;
    // A freshly pushed route is offstage for one frame while Hero targets are
    // measured. Its current route still has to start attaching there, so the
    // native glass exists before the first visible entrance frame.
    final canAttach =
        tickerEnabled && !covered && (onstage || _route?.isCurrent != false);
    final atRest = IosPageArrival.chromeAtRestOf(context);
    final interactive = current && onstage && !exitingTab && atRest && !covered;
    if (!appleGlassPlatformViews) {
      return Offstage(
        offstage: !onstage,
        child: IgnorePointer(
          ignoring: !interactive,
          child: ExcludeFocus(excluding: !interactive, child: widget.fallback),
        ),
      );
    }
    // Start attachment in the destination's first layout. Once attached, the
    // same live glass view follows its page for the page's visible lifetime.
    if (_nativeView == null && canAttach) {
      _registerChromeWarmup();
      _finishStartupAttachment = IosStartupTransition.waitForGlass(context);
      _nativeView = _createView();
    }
    if (_deferPreviewHandoff && atRest) _deferPreviewHandoff = false;
    // The Flutter preview is only an attachment placeholder; it never
    // substitutes for a live view just because another route covers it.
    final showNative = _nativeReady && !_deferPreviewHandoff;
    final showingPreview = !showNative && !_nativeDetailControl;
    final acceptActions = interactive && showNative;
    if (_sliderActive && !acceptActions) _queueSliderCancel();
    _acceptActions = acceptActions;
    final preview = IgnorePointer(
      child: ExcludeFocus(
        child: ExcludeSemantics(child: widget.attachmentFallback),
      ),
    );
    return Offstage(
      offstage: !onstage,
      child: Stack(
        fit: widget.sizeToFallback ? StackFit.loose : StackFit.expand,
        children: [
          if (_nativeView case final view?)
            Positioned.fill(
              key: const ValueKey('glass-native'),
              child: _NativeSurfaceGate(
                visible: showNative,
                child: IgnorePointer(
                  ignoring: !_acceptActions,
                  child: ExcludeSemantics(
                    excluding: !_acceptActions,
                    child: ExcludeFocus(
                      excluding: !_acceptActions,
                      child: view,
                    ),
                  ),
                ),
              ),
            ),
          if (widget.sizeToFallback)
            Visibility(
              visible: showingPreview,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: preview,
            )
          else if (showingPreview)
            Positioned.fill(
              key: const ValueKey('glass-preview'),
              child: preview,
            ),
        ],
      ),
    );
  }

  UiKitView _createView() => UiKitView(
    viewType: 'litetale/apple_glass',
    creationParams: widget.parameters,
    creationParamsCodec: const StandardMessageCodec(),
    onPlatformViewCreated: _created,
    // A slider owns horizontal drags and taps, but the surrounding settings
    // sheet must retain vertical scrolling and its expand/collapse gesture.
    gestureRecognizers:
        widget.parameters['kind'] == 'slider'
            ? <Factory<OneSequenceGestureRecognizer>>{
              Factory<HorizontalDragGestureRecognizer>(
                () => HorizontalDragGestureRecognizer(),
              ),
              Factory<TapGestureRecognizer>(() => TapGestureRecognizer()),
            }
            : const <Factory<OneSequenceGestureRecognizer>>{},
    // Decorative glass never intercepts its Flutter button or card content.
    hitTestBehavior:
        _isDecorative
            ? PlatformViewHitTestBehavior.transparent
            : PlatformViewHitTestBehavior.opaque,
  );
}

/// Keeps the underlying `UiKitView` mounted and sized while withholding its
/// `PlatformViewLayer` paint until the attachment preview actually hands off.
class _NativeSurfaceGate extends SingleChildRenderObjectWidget {
  const _NativeSurfaceGate({required this.visible, required super.child});

  final bool visible;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNativeSurfaceGate(visible);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderNativeSurfaceGate renderObject,
  ) {
    renderObject.visible = visible;
  }
}

class _RenderNativeSurfaceGate extends RenderProxyBox {
  _RenderNativeSurfaceGate(this._visible);

  bool get visible => _visible;
  bool _visible;
  set visible(bool value) {
    if (_visible == value) return;
    _visible = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_visible) super.visitChildrenForSemantics(visitor);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_visible) return;
    super.paint(context, offset);
  }
}
