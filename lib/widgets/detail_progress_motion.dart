import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'ios_solid_surface.dart';

/// Shared timing and curves for detail catalog accordion and resume progress transitions.
abstract final class DetailProgressMotion {
  static const Duration accordionDuration = Duration(milliseconds: 260);
  // Symmetric S-curve guarantees zero discontinuity on mid-flight reversal.
  static const Curve accordionCurve = Curves.easeInOutCubic;

  static const Duration progressDuration = Duration(milliseconds: 260);
  static const Curve progressCurve = Curves.easeOutCubic;

  /// Caps the number of leading chapter rows materialized during an active
  /// accordion animation so 1000+ chapter volumes stay lazy and smooth.
  static const int maxAnimatedChaptersPerVolume = 18;
}

/// Animates a capped window of leading chapters during volume expand/collapse
/// inside a flat `SliverList`, preserving offscreen laziness and layout anchor.
class DetailCatalogAccordionBody extends StatelessWidget {
  const DetailCatalogAccordionBody({
    super.key,
    required this.animation,
    required this.volumeIndex,
    required this.chapters,
    required this.resumeChapterId,
    required this.interactive,
    this.onTapChapter,
  });

  final Animation<double> animation;
  final int volumeIndex;
  final List<Chapter> chapters;
  final String? resumeChapterId;
  final bool interactive;
  final ValueChanged<Chapter>? onTapChapter;

  @override
  Widget build(BuildContext context) {
    final visibleCount = math.min(
      chapters.length,
      DetailProgressMotion.maxAnimatedChaptersPerVolume,
    );
    if (visibleCount == 0) {
      return const SizedBox.shrink();
    }
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < visibleCount; i++)
          DetailCatalogChapterRow(
            volumeIndex: volumeIndex,
            chapter: chapters[i],
            current: chapters[i].cid == resumeChapterId,
            interactive: interactive,
            onTap:
                onTapChapter == null ? null : () => onTapChapter!(chapters[i]),
          ),
      ],
    );
    return AnimatedBuilder(
      animation: animation,
      child: column,
      builder: (context, child) {
        final t = animation.value.clamp(0.0, 1.0);
        if (t <= 0.0) {
          return const SizedBox.shrink();
        }
        final opacity = (t * 1.15).clamp(0.0, 1.0);
        Widget body = ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: t,
            child: opacity >= 1.0 ? child : Opacity(opacity: opacity, child: child),
          ),
        );
        if (!interactive) {
          body = IgnorePointer(
            child: ExcludeFocus(child: ExcludeSemantics(child: body)),
          );
        }
        return body;
      },
    );
  }
}

/// Cross-fades the Continue/Start reading CTA label only when its text changes.
class DetailCtaLabelTransition extends StatefulWidget {
  const DetailCtaLabelTransition({
    super.key,
    required this.label,
    required this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String label;
  final int maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  State<DetailCtaLabelTransition> createState() =>
      _DetailCtaLabelTransitionState();
}

class _DetailCtaLabelTransitionState extends State<DetailCtaLabelTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: DetailProgressMotion.progressDuration,
    value: 1.0,
  )..addStatusListener((status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() {
        _previousLabel = null;
      });
    }
  });
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _controller,
    curve: DetailProgressMotion.progressCurve,
  );
  String? _previousLabel;

  @override
  void didUpdateWidget(covariant DetailCtaLabelTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label == widget.label) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _previousLabel = null;
      _controller.value = 1.0;
      return;
    }
    _previousLabel = oldWidget.label;
    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildText(String text) => Text(
    text,
    maxLines: widget.maxLines,
    overflow: widget.overflow,
    textAlign: widget.textAlign,
  );

  @override
  Widget build(BuildContext context) {
    final current = _buildText(widget.label);
    if (_controller.isCompleted ||
        _previousLabel == null ||
        MediaQuery.disableAnimationsOf(context)) {
      return current;
    }
    final outgoing = _previousLabel!;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, child) {
          final t = _curved.value;
          final inOpacity = const Interval(0.18, 1.0).transform(t);
          final outOpacity = 1.0 - const Interval(0.0, 0.65).transform(t);
          return Stack(
            alignment: Alignment.center,
            children: [
              if (outOpacity > 0)
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: outOpacity,
                      child: _buildText(outgoing),
                    ),
                  ),
                ),
              Opacity(opacity: inOpacity, child: child),
            ],
          );
        },
        child: current,
      ),
    );
  }
}

/// Cross-fades and softly shifts only when the resume chapter label actually changes.
class DetailResumeChapterLabel extends StatefulWidget {
  const DetailResumeChapterLabel({
    super.key,
    required this.chapterId,
    required this.title,
    required this.style,
    required this.maxLines,
    this.strutStyle,
  });

  final String? chapterId;
  final String? title;
  final TextStyle style;
  final int maxLines;
  final StrutStyle? strutStyle;

  @override
  State<DetailResumeChapterLabel> createState() =>
      _DetailResumeChapterLabelState();
}

class _DetailResumeChapterLabelState extends State<DetailResumeChapterLabel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: DetailProgressMotion.progressDuration,
    value: 1.0,
  )..addStatusListener((status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() {
        _previousTitle = null;
      });
    }
  });
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _controller,
    curve: DetailProgressMotion.progressCurve,
  );
  String? _previousTitle;

  bool _sameProgress(DetailResumeChapterLabel a, DetailResumeChapterLabel b) =>
      a.chapterId == b.chapterId && a.title == b.title;

  @override
  void didUpdateWidget(covariant DetailResumeChapterLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_sameProgress(oldWidget, widget)) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _previousTitle = null;
      _controller.value = 1.0;
      return;
    }
    _previousTitle = oldWidget.title;
    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildText(String? title) => Text(
    title ?? '\u00a0',
    semanticsLabel: title == null ? '' : null,
    maxLines: widget.maxLines,
    overflow: TextOverflow.ellipsis,
    style: widget.style,
    strutStyle: widget.strutStyle,
  );

  @override
  Widget build(BuildContext context) {
    final currentText = _buildText(widget.title);
    if (_controller.isCompleted || MediaQuery.disableAnimationsOf(context)) {
      return currentText;
    }
    final outgoingTitle = _previousTitle;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, child) {
          final t = _curved.value;
          final inOpacity = const Interval(0.18, 1.0).transform(t);
          final outOpacity = 1.0 - const Interval(0.0, 0.68).transform(t);
          final incoming = Transform.translate(
            offset: Offset(0, 6 * (1.0 - t)),
            child: Opacity(opacity: inOpacity, child: child),
          );
          if (outgoingTitle == null ||
              outgoingTitle.isEmpty ||
              outOpacity <= 0) {
            return incoming;
          }
          return Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              IgnorePointer(
                child: ExcludeSemantics(
                  child: Transform.translate(
                    offset: Offset(0, -5 * t),
                    child: Opacity(
                      opacity: outOpacity,
                      child: _buildText(outgoingTitle),
                    ),
                  ),
                ),
              ),
              incoming,
            ],
          );
        },
        child: currentText,
      ),
    );
  }
}

/// Catalog chapter row that smoothly transitions highlight background, text
/// color, and bookmark/chevron icon only when its own active state changes.
class DetailCatalogChapterRow extends StatefulWidget {
  const DetailCatalogChapterRow({
    super.key,
    required this.volumeIndex,
    required this.chapter,
    required this.current,
    required this.interactive,
    this.onTap,
  });

  final int volumeIndex;
  final Chapter chapter;
  final bool current;
  final bool interactive;
  final VoidCallback? onTap;

  @override
  State<DetailCatalogChapterRow> createState() =>
      _DetailCatalogChapterRowState();
}

class _DetailCatalogChapterRowState extends State<DetailCatalogChapterRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: DetailProgressMotion.progressDuration,
    value: widget.current ? 1.0 : 0.0,
  );
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _controller,
    curve: DetailProgressMotion.progressCurve,
  );

  @override
  void didUpdateWidget(covariant DetailCatalogChapterRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chapter.cid != widget.chapter.cid) {
      _controller.value = widget.current ? 1.0 : 0.0;
      return;
    }
    if (oldWidget.current == widget.current) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = widget.current ? 1.0 : 0.0;
      return;
    }
    if (widget.current) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textStyle = Theme.of(context).textTheme.bodyMedium;
    final rowTitle = Text(widget.chapter.title);
    final rowChild = AnimatedBuilder(
      animation: _curved,
      builder: (context, _) {
        final t = _curved.value;
        final bgColor =
            Color.lerp(Colors.transparent, colors.primaryContainer, t)!;
        final fgColor =
            Color.lerp(colors.onSurface, colors.onPrimaryContainer, t)!;
        Widget trailingIcon;
        if (t <= 0.0) {
          trailingIcon = Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: colors.primary,
          );
        } else if (t >= 1.0) {
          trailingIcon = Icon(
            Icons.bookmark_rounded,
            size: 18,
            color: colors.primary,
          );
        } else {
          trailingIcon = SizedBox(
            width: 18,
            height: 18,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: 1.0 - t,
                  child: Transform.scale(
                    scale: 1.0 - 0.16 * t,
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                  ),
                ),
                Opacity(
                  opacity: t,
                  child: Transform.scale(
                    scale: 0.84 + 0.16 * t,
                    child: Icon(
                      Icons.bookmark_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: IosPressFeedback(
            passive: true,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key:
                  widget.interactive
                      ? ValueKey(
                        'chapter-${widget.volumeIndex}-${widget.chapter.cid}',
                      )
                      : null,
              borderRadius: BorderRadius.circular(12),
              onTap: widget.interactive ? widget.onTap : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: DefaultTextStyle.merge(
                        style: (textStyle ?? const TextStyle()).copyWith(
                          color: fgColor,
                        ),
                        child: rowTitle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    trailingIcon,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child:
          widget.interactive
              ? rowChild
              : IgnorePointer(
                child: ExcludeFocus(
                  child: ExcludeSemantics(child: rowChild),
                ),
              ),
    );
  }
}
