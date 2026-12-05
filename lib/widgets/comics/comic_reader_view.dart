import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/source_access_recovery.dart';

/// Multi-mode comic viewport supporting vertical webtoon strip, horizontal LTR,
/// and horizontal RTL single-page modes, pinch/double-tap/hold zoom, and inline
/// per-page recovery when image fetches fail or hit challenges.
class ComicReaderView extends StatefulWidget {
  const ComicReaderView({
    super.key,
    required this.content,
    required this.pageStates,
    required this.currentPage,
    required this.mode,
    required this.broker,
    required this.onPageChanged,
    required this.onRetryPage,
    required this.onToggleMenu,
    required this.onPreviousChapter,
    required this.onNextChapter,
    this.hasPreviousChapter = false,
    this.hasNextChapter = false,
    this.onLoadPage,
  });

  final ComicChapterContent content;
  final Map<int, ComicPageImageState> pageStates;
  final int currentPage;
  final ComicReaderMode mode;
  final SourceVerificationBroker broker;
  final ValueChanged<int> onPageChanged;
  final Future<void> Function(int index) onRetryPage;
  final VoidCallback onToggleMenu;
  final VoidCallback onPreviousChapter;
  final VoidCallback onNextChapter;
  final bool hasPreviousChapter;
  final bool hasNextChapter;
  final Future<void> Function(int index)? onLoadPage;

  @override
  State<ComicReaderView> createState() => ComicReaderViewState();
}

class ComicReaderViewState extends State<ComicReaderView> {
  final ItemScrollController _stripScrollController = ItemScrollController();
  final ItemPositionsListener _stripPositionsListener =
      ItemPositionsListener.create();
  final TransformationController _stripZoomController =
      TransformationController();

  PageController? _pageController;
  bool _pageZoomed = false;
  bool _stripZoomed = false;
  Offset? _doubleTapPosition;
  bool _syncingPageProgrammatically = false;
  int? _lastReportedPage;

  @override
  void initState() {
    super.initState();
    _initPageController();
    _stripPositionsListener.itemPositions.addListener(_onStripPositionsChanged);
    _stripZoomController.addListener(_onStripZoomChanged);
  }

  void _initPageController() {
    _pageController?.dispose();
    _pageController = PageController(initialPage: widget.currentPage);
  }

  @override
  void didUpdateWidget(covariant ComicReaderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.content.chapter.id != widget.content.chapter.id ||
        oldWidget.mode != widget.mode) {
      _lastReportedPage = null;
      _pageZoomed = false;
      _stripZoomed = false;
      _stripZoomController.value = Matrix4.identity();
      _initPageController();
      if (widget.mode == ComicReaderMode.verticalStrip &&
          _stripScrollController.isAttached &&
          widget.content.pages.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _stripScrollController.isAttached) {
            _stripScrollController.jumpTo(
              index: widget.currentPage.clamp(
                0,
                widget.content.pages.length - 1,
              ),
            );
          }
        });
      }
      return;
    }

    if (oldWidget.currentPage != widget.currentPage) {
      // Visible-position reports come back through the cubit as currentPage.
      // They acknowledge a scroll; seeking back to that item's leading edge
      // here cancels the drag and makes a strip snap one page at a time.
      if (widget.currentPage != _lastReportedPage) {
        jumpToPage(widget.currentPage, animated: false);
      }
      _lastReportedPage = null;
    }
  }

  void jumpToPage(int index, {bool animated = false}) {
    final count = widget.content.pages.length;
    if (count == 0) return;
    final target = index.clamp(0, count - 1);
    if (widget.mode == ComicReaderMode.verticalStrip) {
      if (_stripScrollController.isAttached) {
        if (animated && !MediaQuery.disableAnimationsOf(context)) {
          unawaited(
            _stripScrollController.scrollTo(
              index: target,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
            ),
          );
        } else {
          _stripScrollController.jumpTo(index: target);
        }
      }
      return;
    }
    final controller = _pageController;
    if (controller != null && controller.hasClients) {
      final current = controller.page?.round();
      if (current != target) {
        _syncingPageProgrammatically = true;
        if (animated && !MediaQuery.disableAnimationsOf(context)) {
          unawaited(
            controller
                .animateToPage(
                  target,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                )
                .whenComplete(() => _syncingPageProgrammatically = false),
          );
        } else {
          controller.jumpToPage(target);
          _syncingPageProgrammatically = false;
        }
      }
    }
  }

  void _onStripPositionsChanged() {
    if (widget.mode != ComicReaderMode.verticalStrip) return;
    final positions = _stripPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    final visible =
        positions
            .where(
              (p) =>
                  p.itemTrailingEdge > 0 &&
                  p.index < widget.content.pages.length,
            )
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    if (visible.isEmpty) return;
    // Choose the page occupying the upper-third focal band of the viewport.
    final chosen = visible.firstWhere(
      (p) => p.itemTrailingEdge > 0.3,
      orElse: () => visible.first,
    );
    if (chosen.index != widget.currentPage) {
      _reportPage(chosen.index);
    }
  }

  void _reportPage(int index) {
    _lastReportedPage = index;
    widget.onPageChanged(index);
  }

  void _onStripZoomChanged() {
    final scale = _stripZoomController.value.getMaxScaleOnAxis();
    final zoomed = scale > 1.03;
    if (zoomed != _stripZoomed && mounted) {
      setState(() => _stripZoomed = zoomed);
    }
  }

  void _toggleStripDoubleTapZoom() {
    final zoomed = _stripZoomController.value.getMaxScaleOnAxis() > 1.03;
    if (zoomed) {
      _stripZoomController.value = Matrix4.identity();
      return;
    }
    final tap = _doubleTapPosition ?? Offset.zero;
    const scale = 2.0;
    _stripZoomController.value =
        Matrix4.identity()
          ..translate(-tap.dx * (scale - 1), -tap.dy * (scale - 1))
          ..scale(scale);
  }

  void _handlePagedTap(Offset localPosition, double width) {
    if (_pageZoomed) {
      widget.onToggleMenu();
      return;
    }
    final fraction = width <= 0 ? 0.5 : localPosition.dx / width;
    if (fraction < 0.32) {
      if (widget.mode == ComicReaderMode.singlePageRtl) {
        _stepNext();
      } else {
        _stepPrevious();
      }
      return;
    }
    if (fraction > 0.68) {
      if (widget.mode == ComicReaderMode.singlePageRtl) {
        _stepPrevious();
      } else {
        _stepNext();
      }
      return;
    }
    widget.onToggleMenu();
  }

  void _stepPrevious() {
    if (widget.currentPage > 0) {
      final prev = widget.currentPage - 1;
      jumpToPage(prev, animated: true);
      _reportPage(prev);
    } else if (widget.hasPreviousChapter) {
      widget.onPreviousChapter();
    }
  }

  void _stepNext() {
    final last = widget.content.pages.length - 1;
    if (widget.currentPage < last) {
      final next = widget.currentPage + 1;
      jumpToPage(next, animated: true);
      _reportPage(next);
    } else if (widget.hasNextChapter) {
      widget.onNextChapter();
    }
  }

  @override
  void dispose() {
    _stripPositionsListener.itemPositions.removeListener(
      _onStripPositionsChanged,
    );
    _stripZoomController.removeListener(_onStripZoomChanged);
    _stripZoomController.dispose();
    _pageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.content.pages;
    if (pages.isEmpty) {
      return Center(
        child: Text(
          '本章暂无可显示图页',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    if (widget.mode == ComicReaderMode.verticalStrip) {
      final count = pages.length + 1; // +1 chapter footer bar
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onToggleMenu,
        onDoubleTapDown:
            (details) => _doubleTapPosition = details.localPosition,
        onDoubleTap: _toggleStripDoubleTapZoom,
        child: _ComicHoldZoom(
          enabled:
              !_stripZoomed &&
              widget.pageStates.values.any((state) => state.data != null),
          location: (widget.content.chapter.id, widget.currentPage),
          child: InteractiveViewer(
            transformationController: _stripZoomController,
            minScale: 1.0,
            maxScale: 3.0,
            panEnabled: _stripZoomed,
            child: ScrollablePositionedList.builder(
              itemScrollController: _stripScrollController,
              itemPositionsListener: _stripPositionsListener,
              initialScrollIndex: widget.currentPage.clamp(0, pages.length - 1),
              physics:
                  _stripZoomed
                      ? const NeverScrollableScrollPhysics()
                      : const AlwaysScrollableScrollPhysics(),
              itemCount: count,
              itemBuilder: (context, index) {
                if (index == pages.length) {
                  return _ChapterBoundaryFooter(
                    hasPrevious: widget.hasPreviousChapter,
                    hasNext: widget.hasNextChapter,
                    onPrevious: widget.onPreviousChapter,
                    onNext: widget.onNextChapter,
                  );
                }
                return _ComicPageTile(
                  key: ValueKey('strip-${widget.content.chapter.id}-$index'),
                  index: index,
                  total: pages.length,
                  state: widget.pageStates[index],
                  broker: widget.broker,
                  verticalStrip: true,
                  onRetry: () => widget.onRetryPage(index),
                  onLoad: () => widget.onLoadPage?.call(index),
                  onZoomChanged: (_) {},
                );
              },
            ),
          ),
        ),
      );
    }

    final reverse = widget.mode == ComicReaderMode.singlePageRtl;
    return LayoutBuilder(
      builder: (context, constraints) {
        return PageView.builder(
          controller: _pageController,
          reverse: reverse,
          physics:
              _pageZoomed
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
          itemCount: pages.length,
          onPageChanged: (index) {
            if (_syncingPageProgrammatically) return;
            if (_pageZoomed) setState(() => _pageZoomed = false);
            _reportPage(index);
          },
          itemBuilder: (context, index) {
            return _ZoomableSinglePage(
              key: ValueKey('paged-${widget.content.chapter.id}-$index'),
              index: index,
              total: pages.length,
              state: widget.pageStates[index],
              broker: widget.broker,
              onRetry: () => widget.onRetryPage(index),
              onLoad: () => widget.onLoadPage?.call(index),
              onSingleTap:
                  (localPos) => _handlePagedTap(localPos, constraints.maxWidth),
              onZoomChanged: (zoomed) {
                if (zoomed != _pageZoomed && mounted) {
                  setState(() => _pageZoomed = zoomed);
                }
              },
            );
          },
        );
      },
    );
  }
}

class _ZoomableSinglePage extends StatefulWidget {
  const _ZoomableSinglePage({
    super.key,
    required this.index,
    required this.total,
    required this.state,
    required this.broker,
    required this.onRetry,
    required this.onSingleTap,
    required this.onZoomChanged,
    this.onLoad,
  });

  final int index;
  final int total;
  final ComicPageImageState? state;
  final SourceVerificationBroker broker;
  final Future<void> Function() onRetry;
  final ValueChanged<Offset> onSingleTap;
  final ValueChanged<bool> onZoomChanged;
  final Future<void>? Function()? onLoad;

  @override
  State<_ZoomableSinglePage> createState() => _ZoomableSinglePageState();
}

class _ZoomableSinglePageState extends State<_ZoomableSinglePage> {
  final TransformationController _controller = TransformationController();
  Offset? _doubleTapPos;
  Timer? _singleTapTimer;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleTransform);
  }

  void _handleTransform() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > 1.03;
    if (zoomed != _zoomed) {
      _zoomed = zoomed;
      widget.onZoomChanged(zoomed);
      if (mounted) setState(() {});
    }
  }

  void _toggleZoom() {
    if (_controller.value.getMaxScaleOnAxis() > 1.03) {
      _controller.value = Matrix4.identity();
      return;
    }
    final tap = _doubleTapPos ?? Offset.zero;
    const scale = 2.2;
    _controller.value =
        Matrix4.identity()
          ..translate(-tap.dx * (scale - 1), -tap.dy * (scale - 1))
          ..scale(scale);
  }

  @override
  void dispose() {
    _singleTapTimer?.cancel();
    _controller.removeListener(_handleTransform);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = widget.state?.data != null;
    final tile = Center(
      child: _ComicPageTile(
        index: widget.index,
        total: widget.total,
        state: widget.state,
        broker: widget.broker,
        verticalStrip: false,
        onRetry: widget.onRetry,
        onLoad: widget.onLoad,
        onZoomChanged: widget.onZoomChanged,
      ),
    );
    if (!hasImage) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: (details) => widget.onSingleTap(details.localPosition),
        child: tile,
      );
    }
    return _ComicHoldZoom(enabled: !_zoomed, child: _buildImageViewer(tile));
  }

  Widget _buildImageViewer(Widget tile) {
    return InteractiveViewer(
      transformationController: _controller,
      minScale: 1.0,
      maxScale: 3.5,
      panEnabled: _zoomed,
      child: SizedBox.expand(
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            SerialTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<
              SerialTapGestureRecognizer
            >(() => SerialTapGestureRecognizer(debugOwner: this), (recognizer) {
              recognizer.onSerialTapDown = (details) {
                _doubleTapPos = details.localPosition;
                if (details.count >= 2) {
                  _singleTapTimer?.cancel();
                }
              };
              recognizer.onSerialTapCancel = (_) {
                _singleTapTimer?.cancel();
              };
              recognizer.onSerialTapUp = (details) {
                if (details.count == 2) {
                  _singleTapTimer?.cancel();
                  _toggleZoom();
                  return;
                }
                if (details.count == 1) {
                  final tapPos = _doubleTapPos ?? Offset.zero;
                  _singleTapTimer?.cancel();
                  _singleTapTimer = Timer(
                    const Duration(milliseconds: 220),
                    () {
                      if (mounted) widget.onSingleTap(tapPos);
                    },
                  );
                }
              };
            }),
          },
          child: tile,
        ),
      ),
    );
  }
}

class _ComicHoldZoom extends StatefulWidget {
  const _ComicHoldZoom({
    required this.enabled,
    required this.child,
    this.location,
  });

  final bool enabled;
  final Widget child;
  final (String, int)? location;

  @override
  State<_ComicHoldZoom> createState() => _ComicHoldZoomState();
}

class _ComicHoldZoomState extends State<_ComicHoldZoom>
    with SingleTickerProviderStateMixin {
  static const _scale = 2.0;
  static const _zoomCurve = Curves.easeOutCubic;
  late final _zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  final _pointers = <int>{};
  Offset? _lastPosition;
  Offset _translation = Offset.zero;

  @override
  void didUpdateWidget(covariant _ComicHoldZoom oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.enabled && !widget.enabled) ||
        oldWidget.location != widget.location) {
      _lastPosition = null;
      _zoom.reset();
    }
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  Offset _clampToViewport(Offset translation) {
    final size = context.size!;
    return Offset(
      translation.dx.clamp(size.width * (1 - _scale), 0.0),
      translation.dy.clamp(size.height * (1 - _scale), 0.0),
    );
  }

  void _startZoom(LongPressStartDetails details) {
    if (!widget.enabled || _pointers.length != 1) return;
    final position = details.localPosition;
    setState(() {
      _lastPosition = position;
      _translation = _clampToViewport(position * (1 - _scale));
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _zoom.value = 1;
    } else {
      _zoom.animateTo(1, curve: _zoomCurve);
    }
  }

  void _moveZoom(LongPressMoveUpdateDetails details) {
    final previous = _lastPosition;
    if (previous == null) return;
    final position = details.localPosition;
    setState(() {
      _lastPosition = position;
      _translation = _clampToViewport(_translation + (position - previous));
    });
  }

  void _endZoom() {
    if (_lastPosition == null) return;
    _lastPosition = null;
    if (MediaQuery.disableAnimationsOf(context)) {
      _zoom.reset();
    } else {
      _zoom.animateBack(0, curve: _zoomCurve);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        _pointers.add(event.pointer);
        if (_pointers.length > 1) _endZoom();
      },
      onPointerUp: (event) => _pointers.remove(event.pointer),
      onPointerCancel: (event) {
        _pointers.remove(event.pointer);
        _endZoom();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: widget.enabled ? _startZoom : null,
        onLongPressMoveUpdate: widget.enabled ? _moveZoom : null,
        onLongPressEnd: widget.enabled ? (_) => _endZoom() : null,
        child: ClipRect(
          // The temporary transform leaves the list position and pinch zoom intact.
          child: AnimatedBuilder(
            animation: _zoom,
            child: widget.child,
            builder: (context, child) {
              final progress = _zoom.value;
              final scale = 1 + (_scale - 1) * progress;
              // Scaling the translation keeps the point under the finger
              // fixed as the zoom animates in.
              final translation = _translation * progress;
              return Transform(
                transform: Matrix4.diagonal3Values(scale, scale, 1)
                  ..setTranslationRaw(translation.dx, translation.dy, 0),
                transformHitTests: false,
                child: child,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ComicPageTile extends StatefulWidget {
  const _ComicPageTile({
    super.key,
    required this.index,
    required this.total,
    required this.state,
    required this.broker,
    required this.verticalStrip,
    required this.onRetry,
    required this.onZoomChanged,
    this.onLoad,
  });

  final int index;
  final int total;
  final ComicPageImageState? state;
  final SourceVerificationBroker broker;
  final bool verticalStrip;
  final Future<void> Function() onRetry;
  final ValueChanged<bool> onZoomChanged;
  final Future<void>? Function()? onLoad;

  @override
  State<_ComicPageTile> createState() => _ComicPageTileState();
}

class _ComicPageTileState extends State<_ComicPageTile> {
  @override
  void initState() {
    super.initState();
    _requestVisibleImage();
  }

  @override
  void didUpdateWidget(_ComicPageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) _requestVisibleImage();
  }

  void _requestVisibleImage() {
    final s = widget.state;
    if (s?.data != null || s?.loading == true || s?.error != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onLoad?.call();
    });
  }

  ComicPageImageState? get state => widget.state;
  bool get verticalStrip => widget.verticalStrip;
  SourceVerificationBroker get broker => widget.broker;
  Future<void> Function() get onRetry => widget.onRetry;
  int get index => widget.index;
  int get total => widget.total;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final bytes = s?.data?.bytes;
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: verticalStrip ? BoxFit.fitWidth : BoxFit.contain,
        width: verticalStrip ? double.infinity : null,
        gaplessPlayback: true,
        frameBuilder:
            (context, child, frame, synchronous) =>
                frame == null && !synchronous
                    ? SizedBox(height: verticalStrip ? 420 : 340)
                    : child,
        errorBuilder:
            (_, error, _) => SourceAccessRecoveryCard(
              compact: true,
              error: error,
              broker: broker,
              onRetry: onRetry,
            ),
      );
    }

    final slotHeight = verticalStrip ? math.max(320.0, 420.0) : 340.0;
    if (s?.error case final error?) {
      return SizedBox(
        height: slotHeight,
        width: double.infinity,
        child: Center(
          child: SourceAccessRecoveryCard(
            compact: true,
            error: error,
            broker: broker,
            onRetry: onRetry,
          ),
        ),
      );
    }

    return SizedBox(
      height: slotHeight,
      width: double.infinity,
      child: const Center(child: AppLoadingIndicator()),
    );
  }
}

class _ChapterBoundaryFooter extends StatelessWidget {
  const _ChapterBoundaryFooter({
    required this.hasPrevious,
    required this.hasNext,
    required this.onPrevious,
    required this.onNext,
  });

  final bool hasPrevious;
  final bool hasNext;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: hasPrevious ? onPrevious : null,
              icon: const Icon(Icons.chevron_left),
              label: const Text('上一话'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: hasNext ? onNext : null,
              icon: const Icon(Icons.chevron_right),
              label: const Text('下一话'),
            ),
          ),
        ],
      ),
    );
  }
}
