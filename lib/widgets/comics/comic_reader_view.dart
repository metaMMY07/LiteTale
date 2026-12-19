import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:wild/l10n/app_strings.dart';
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
  final SourceVerificationBroker? broker;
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
  bool _pagedRebounding = false;
  bool _stripZoomed = false;
  bool _stripRebounding = false;
  bool _syncingPageProgrammatically = false;
  int _stripResetGeneration = 0;
  int _pagedResetGeneration = 0;
  int _programmaticSyncId = 0;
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
      _pagedRebounding = false;
      _stripZoomed = false;
      _stripRebounding = false;
      _stripResetGeneration++;
      _pagedResetGeneration++;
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
        _jumpToPage(
          widget.currentPage,
          animated: false,
          fromDidUpdateWidget: true,
        );
      }
      _lastReportedPage = null;
    }
  }

  void jumpToPage(int index, {bool animated = false}) =>
      _jumpToPage(index, animated: animated, fromDidUpdateWidget: false);

  void _jumpToPage(
    int index, {
    required bool animated,
    required bool fromDidUpdateWidget,
  }) {
    final count = widget.content.pages.length;
    if (count == 0) return;
    final target = index.clamp(0, count - 1);
    if (widget.mode == ComicReaderMode.verticalStrip) {
      if (_stripScrollController.isAttached) {
        _stripResetGeneration++;
        if (fromDidUpdateWidget) {
          _stripZoomed = false;
          _stripRebounding = false;
          if (!_stripZoomController.value.isIdentity()) {
            _stripZoomController.value = Matrix4.identity();
          }
        } else {
          if (mounted) {
            setState(() {
              _stripZoomed = false;
              _stripRebounding = false;
            });
          } else {
            _stripZoomed = false;
            _stripRebounding = false;
          }
          if (!_stripZoomController.value.isIdentity()) {
            _stripZoomController.value = Matrix4.identity();
          }
        }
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
        if (fromDidUpdateWidget) {
          _pageZoomed = false;
          _pagedRebounding = false;
          _pagedResetGeneration++;
        } else if (mounted) {
          setState(() {
            _pageZoomed = false;
            _pagedRebounding = false;
            _pagedResetGeneration++;
          });
        } else {
          _pageZoomed = false;
          _pagedRebounding = false;
          _pagedResetGeneration++;
        }
        final syncId = ++_programmaticSyncId;
        _syncingPageProgrammatically = true;
        if (animated && !MediaQuery.disableAnimationsOf(context)) {
          unawaited(
            controller
                .animateToPage(
                  target,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                )
                .whenComplete(() {
                  if (_programmaticSyncId == syncId) {
                    _syncingPageProgrammatically = false;
                  }
                }),
          );
        } else {
          controller.jumpToPage(target);
          if (_programmaticSyncId == syncId) {
            _syncingPageProgrammatically = false;
          }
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
          context.ui('本章暂无可显示图页'),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    if (widget.mode == ComicReaderMode.verticalStrip) {
      final count = pages.length + 1; // +1 chapter footer bar
      final lockStripScroll = _stripZoomed && !_stripRebounding;
      return _ComicZoomViewport(
        controller: _stripZoomController,
        maxScale: 3.0,
        panEnabled: lockStripScroll,
        zoomEnabled: widget.pageStates.values.any(
          (state) => state.data != null,
        ),
        location: (widget.content.chapter.id, _stripResetGeneration),
        onReboundingChanged: (rebounding) {
          if (rebounding != _stripRebounding && mounted) {
            setState(() => _stripRebounding = rebounding);
          }
        },
        onTap: (_) => widget.onToggleMenu(),
        child: ScrollablePositionedList.builder(
          itemScrollController: _stripScrollController,
          itemPositionsListener: _stripPositionsListener,
          initialScrollIndex: widget.currentPage.clamp(0, pages.length - 1),
          physics:
              lockStripScroll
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
      );
    }

    final reverse = widget.mode == ComicReaderMode.singlePageRtl;
    final lockPagedScroll = _pageZoomed && !_pagedRebounding;
    return LayoutBuilder(
      builder: (context, constraints) {
        return PageView.builder(
          // Build the adjacent image widgets before the first drag. They use
          // the same MemoryImage keys as the visible page, including RTL.
          allowImplicitScrolling: true,
          controller: _pageController,
          reverse: reverse,
          physics:
              lockPagedScroll
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
          itemCount: pages.length,
          onPageChanged: (index) {
            if (_syncingPageProgrammatically) return;
            if (_pageZoomed || _pagedRebounding) {
              setState(() {
                _pageZoomed = false;
                _pagedRebounding = false;
              });
            }
            _reportPage(index);
          },
          itemBuilder: (context, index) {
            return _ZoomableSinglePage(
              key: ValueKey('paged-${widget.content.chapter.id}-$index'),
              index: index,
              total: pages.length,
              state: widget.pageStates[index],
              broker: widget.broker,
              resetGeneration: _pagedResetGeneration,
              onRetry: () => widget.onRetryPage(index),
              onLoad: () => widget.onLoadPage?.call(index),
              onSingleTap:
                  (localPos) => _handlePagedTap(localPos, constraints.maxWidth),
              onZoomChanged: (zoomed) {
                if (zoomed != _pageZoomed && mounted) {
                  setState(() => _pageZoomed = zoomed);
                }
              },
              onReboundingChanged: (rebounding) {
                if (rebounding != _pagedRebounding && mounted) {
                  setState(() => _pagedRebounding = rebounding);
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
    this.onReboundingChanged,
    this.resetGeneration = 0,
    this.onLoad,
  });

  final int index;
  final int total;
  final ComicPageImageState? state;
  final SourceVerificationBroker? broker;
  final Future<void> Function() onRetry;
  final ValueChanged<Offset> onSingleTap;
  final ValueChanged<bool> onZoomChanged;
  final ValueChanged<bool>? onReboundingChanged;
  final int resetGeneration;
  final Future<void>? Function()? onLoad;

  @override
  State<_ZoomableSinglePage> createState() => _ZoomableSinglePageState();
}

class _ZoomableSinglePageState extends State<_ZoomableSinglePage> {
  final TransformationController _controller = TransformationController();
  bool _zoomed = false;
  bool _rebounding = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleTransform);
  }

  @override
  void didUpdateWidget(covariant _ZoomableSinglePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetGeneration != widget.resetGeneration) {
      _zoomed = false;
      _rebounding = false;
      if (!_controller.value.isIdentity()) {
        _controller.value = Matrix4.identity();
      }
    }
  }

  void _handleTransform() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > 1.03;
    if (zoomed != _zoomed) {
      _zoomed = zoomed;
      widget.onZoomChanged(zoomed);
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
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
    return _ComicZoomViewport(
      controller: _controller,
      maxScale: 3.5,
      panEnabled: _zoomed && !_rebounding,
      location: (widget.index.toString(), widget.resetGeneration),
      onReboundingChanged: (rebounding) {
        if (rebounding != _rebounding && mounted) {
          setState(() => _rebounding = rebounding);
        }
        widget.onReboundingChanged?.call(rebounding);
      },
      onTap: widget.onSingleTap,
      child: SizedBox.expand(child: tile),
    );
  }
}

class _ComicZoomViewport extends StatefulWidget {
  const _ComicZoomViewport({
    required this.controller,
    required this.maxScale,
    required this.panEnabled,
    required this.onTap,
    required this.child,
    this.zoomEnabled = true,
    this.location,
    this.onReboundingChanged,
  });

  final TransformationController controller;
  final double maxScale;
  final bool panEnabled;
  final ValueChanged<Offset> onTap;
  final Widget child;
  final bool zoomEnabled;
  final (String, int)? location;
  final ValueChanged<bool>? onReboundingChanged;

  @override
  State<_ComicZoomViewport> createState() => _ComicZoomViewportState();
}

class _ComicZoomViewportState extends State<_ComicZoomViewport>
    with SingleTickerProviderStateMixin {
  static const _scale = 2.0;
  static const _zoomCurve = Curves.easeOutCubic;
  late final AnimationController _zoom;
  final _pointers = <int>{};
  Matrix4Tween? _transition;
  Offset? _holdPosition;
  Offset _doubleTapPosition = Offset.zero;
  bool _reboundingFromHold = false;

  void _setReboundingFromHold(bool value) {
    if (_reboundingFromHold == value) return;
    _reboundingFromHold = value;
    widget.onReboundingChanged?.call(value);
  }

  @override
  void initState() {
    super.initState();
    _zoom =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 200),
          )
          ..addListener(_applyZoomFrame)
          ..addStatusListener((status) {
            // forward(from: 0) reports dismissed before starting the rebound.
            // Only its completed frame releases matrix ownership.
            if (status == AnimationStatus.completed && _reboundingFromHold) {
              _setReboundingFromHold(false);
            }
          });
  }

  @override
  void didUpdateWidget(covariant _ComicZoomViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) {
      _holdPosition = null;
      _reboundingFromHold = false;
      _zoom.stop();
    } else if (oldWidget.zoomEnabled && !widget.zoomEnabled) {
      _endHold();
    }
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  Matrix4 _zoomMatrix(Offset translation) {
    final size = context.size!;
    return Matrix4.diagonal3Values(_scale, _scale, _scale)..setTranslationRaw(
      translation.dx.clamp(size.width * (1 - _scale), 0.0),
      translation.dy.clamp(size.height * (1 - _scale), 0.0),
      0,
    );
  }

  Matrix4 _zoomAt(Offset position) =>
      _zoomMatrix(position - widget.controller.toScene(position) * _scale);

  void _applyZoomFrame() {
    widget.controller.value = _transition!.transform(
      _zoomCurve.transform(_zoom.value),
    );
  }

  void _animateTo(Matrix4 transform, {bool fromHoldRelease = false}) {
    // Both gestures continue from the exact frame currently being displayed.
    _setReboundingFromHold(fromHoldRelease);
    _transition = Matrix4Tween(begin: widget.controller.value, end: transform);
    if (MediaQuery.disableAnimationsOf(context)) {
      _zoom.value = 1;
      _setReboundingFromHold(false);
    } else {
      _zoom.forward(from: 0);
    }
  }

  void _toggleZoom() {
    _setReboundingFromHold(false);
    final target =
        _zoom.isAnimating ? _transition!.end! : widget.controller.value;
    _animateTo(
      target.getMaxScaleOnAxis() > 1.03
          ? Matrix4.identity()
          : _zoomAt(_doubleTapPosition),
    );
  }

  void _startHold(LongPressStartDetails details) {
    if (_pointers.length != 1 || widget.panEnabled) return;
    _setReboundingFromHold(false);
    _holdPosition = details.localPosition;
    _animateTo(_zoomAt(details.localPosition));
  }

  void _moveHold(LongPressMoveUpdateDetails details) {
    final previous = _holdPosition;
    if (previous == null) return;
    _holdPosition = details.localPosition;
    final translation =
        (_zoom.isAnimating ? _transition!.end! : widget.controller.value)
            .getTranslation();
    final next = _zoomMatrix(
      Offset(translation.x, translation.y) + (details.localPosition - previous),
    );
    if (_zoom.isAnimating) {
      _transition!.end = next;
      _applyZoomFrame();
    } else {
      widget.controller.value = next;
    }
  }

  void _endHold() {
    if (_holdPosition == null) return;
    _holdPosition = null;
    _animateTo(Matrix4.identity(), fromHoldRelease: true);
  }

  @override
  Widget build(BuildContext context) {
    final canHold =
        widget.zoomEnabled && (!widget.panEnabled || _holdPosition != null);
    return Listener(
      onPointerDown: (event) {
        _pointers.add(event.pointer);
        if (_pointers.length > 1) _endHold();
      },
      onPointerUp: (event) => _pointers.remove(event.pointer),
      onPointerCancel: (event) {
        _pointers.remove(event.pointer);
        _endHold();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) => widget.onTap(details.localPosition),
        onDoubleTapDown:
            widget.zoomEnabled
                ? (details) => _doubleTapPosition = details.localPosition
                : null,
        onDoubleTap: widget.zoomEnabled ? _toggleZoom : null,
        onLongPressStart: canHold ? _startHold : null,
        onLongPressMoveUpdate: canHold ? _moveHold : null,
        onLongPressEnd: canHold ? (_) => _endHold() : null,
        child: InteractiveViewer(
          transformationController: widget.controller,
          maxScale: widget.maxScale,
          panEnabled: widget.panEnabled && !_reboundingFromHold,
          // InteractiveViewer also preserves its gesture's starting scale on
          // single-pointer updates. Let the release animation own that matrix;
          // a second pointer explicitly takes over in onInteractionStart.
          scaleEnabled: !_reboundingFromHold,
          onInteractionStart: (details) {
            if (_reboundingFromHold && details.pointerCount <= 1) return;
            _setReboundingFromHold(false);
            _zoom.stop();
          },
          child: widget.child,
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
  final SourceVerificationBroker? broker;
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

  // Reserve the actual PNG height while Flutter decodes a transformed page.
  // Using a fixed height here shifts the strip when a new frame arrives.
  Widget _pendingFrame(Uint8List bytes) {
    if (verticalStrip && bytes.length >= 24) {
      final header = ByteData.sublistView(bytes, 0, 24);
      if (header.getUint32(0) == 0x89504e47 &&
          header.getUint32(12) == 0x49484452) {
        final w = header.getUint32(16), h = header.getUint32(20);
        if (w > 0 && h > 0 && w <= 32000000 ~/ h) {
          return AspectRatio(aspectRatio: w / h);
        }
      }
    }
    return SizedBox(height: verticalStrip ? 420 : 340);
  }

  ComicPageImageState? get state => widget.state;
  bool get verticalStrip => widget.verticalStrip;
  SourceVerificationBroker? get broker => widget.broker;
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
                frame == null && !synchronous ? _pendingFrame(bytes) : child,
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
              label: Text(context.ui('上一话')),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: hasNext ? onNext : null,
              icon: const Icon(Icons.chevron_right),
              label: Text(context.ui('下一话')),
            ),
          ),
        ],
      ),
    );
  }
}
