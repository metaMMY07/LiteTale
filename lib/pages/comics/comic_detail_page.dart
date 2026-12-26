import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_detail_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/apple_book_cover.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/widgets/book_details_view.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/detail_progress_motion.dart';
import 'package:wild/widgets/detail_text_motion.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/material_control_motion.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';

import 'comic_routes.dart';

class ComicDetailPage extends StatefulWidget {
  const ComicDetailPage({
    super.key,
    required this.repository,
    required this.comicId,
    this.initialComic,
    this.heroTag,
  });

  final ComicRepository repository;
  final String comicId;
  final ComicSummary? initialComic;
  final Object? heroTag;

  @override
  State<ComicDetailPage> createState() => _ComicDetailPageState();
}

class _ComicDetailPageState extends State<ComicDetailPage>
    with SingleTickerProviderStateMixin {
  static const int _kBackdropWidth = 160;
  static const int _kBackdropHeight = 240;
  static const double _kBackdropBlurSigma = 1.2;
  static const int _chaptersPerRange = 100;

  late final ComicDetailCubit _cubit;
  final ScrollController _scrollController = ScrollController();
  int? _selectedChapterRange;
  (String, int, int, int)? _scheduledRangeLoadKey;
  late final AnimationController _revealController;
  Animation<double>? _routeAnimation;
  bool _pendingReveal = false;
  bool _revealedOnce = false;
  ui.Image? _backdropImage;
  int _backdropGeneration = 0;
  String _backdropCoverUrl = '';

  @override
  void initState() {
    super.initState();
    widget.repository.retain();
    _backdropCoverUrl = widget.initialComic?.coverUrl.trim() ?? '';
    _cubit = ComicDetailCubit(
      repository: widget.repository,
      comicId: widget.comicId,
      initialComic: widget.initialComic,
      onLibraryChanged: ComicWorkspaceController.instance.notifyLibraryChanged,
    );
    final hasSyncDetail = _cubit.state.detail != null;
    _revealController = AnimationController(
      vsync: this,
      duration: DetailTextMotion.revealDuration,
      value: hasSyncDetail ? 1.0 : 0.0,
    );
    _revealedOnce = hasSyncDetail;
    if (hasSyncDetail) {
      final cachedUrl = _cubit.state.detail!.comic.coverUrl.trim();
      if (cachedUrl.isNotEmpty) _backdropCoverUrl = cachedUrl;
    }
    unawaited(_cubit.load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final routeAnimation = ModalRoute.of(context)?.animation;
    if (_routeAnimation != routeAnimation) {
      _routeAnimation?.removeStatusListener(_onRouteStatus);
      _routeAnimation = routeAnimation;
      _routeAnimation?.addStatusListener(_onRouteStatus);
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _pendingReveal = false;
      _revealController.value = 1.0;
    } else {
      _maybeStartReveal();
    }
  }

  void _onRouteStatus(AnimationStatus status) {
    if (mounted && status == AnimationStatus.completed) {
      _maybeStartReveal();
    }
  }

  void _maybeStartReveal() {
    if (!_pendingReveal || !mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pendingReveal = false;
      _revealController.value = 1.0;
      return;
    }
    final routeAnimation = _routeAnimation;
    if (routeAnimation != null &&
        routeAnimation.status != AnimationStatus.completed) {
      return;
    }
    _pendingReveal = false;
    _revealController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _revealController.dispose();
    _scrollController.dispose();
    ++_backdropGeneration;
    final previous = _backdropImage;
    _backdropImage = null;
    previous?.dispose();
    unawaited(_cubit.close().whenComplete(widget.repository.release));
    super.dispose();
  }

  void _replaceBackdrop(ui.Image? image) {
    final previous = _backdropImage;
    _backdropImage = image;
    if (previous != null && !identical(previous, image)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  Future<void> _handleCoverImage(ui.Image? sourceImage, String coverUrl) async {
    final normalized = coverUrl.trim();
    if (normalized != _backdropCoverUrl) {
      _backdropCoverUrl = normalized;
    }
    final generation = ++_backdropGeneration;
    if (sourceImage == null || normalized.isEmpty) {
      sourceImage?.dispose();
      if (!mounted || _backdropImage == null) return;
      setState(() => _replaceBackdrop(null));
      return;
    }
    ui.Image? baked;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const targetSize = Size(_kBackdropWidth * 1.0, _kBackdropHeight * 1.0);
      const bleedRect = Rect.fromLTWH(
        -14,
        -14,
        _kBackdropWidth + 28,
        _kBackdropHeight + 28,
      );
      final sourceSize = Size(
        sourceImage.width.toDouble(),
        sourceImage.height.toDouble(),
      );
      final fitted = applyBoxFit(BoxFit.cover, sourceSize, bleedRect.size);
      final srcRect = const Alignment(
        0,
        -0.2,
      ).inscribe(fitted.source, Offset.zero & sourceSize);
      canvas.clipRect(Offset.zero & targetSize);
      canvas.saveLayer(
        bleedRect,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: _kBackdropBlurSigma,
            sigmaY: _kBackdropBlurSigma,
            tileMode: TileMode.decal,
          ),
      );
      canvas.drawImageRect(
        sourceImage,
        srcRect,
        bleedRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
      final picture = recorder.endRecording();
      try {
        baked = await picture.toImage(_kBackdropWidth, _kBackdropHeight);
      } finally {
        picture.dispose();
      }
      if (!mounted || generation != _backdropGeneration) {
        baked.dispose();
        return;
      }
      setState(() => _replaceBackdrop(baked));
    } catch (_) {
      baked?.dispose();
    } finally {
      sourceImage.dispose();
    }
  }

  Future<void> _openChapter(
    ComicDetailState state, {
    required String chapterId,
    int initialPageIndex = 0,
  }) async {
    final detail = state.detail;
    if (detail == null) return;
    await openComicReader(
      context,
      repository: widget.repository,
      detail: detail,
      chapterId: chapterId,
      initialPageIndex: initialPageIndex,
      chapters: state.activeGroup.items,
    );
    if (mounted) {
      // Only update changed local progress row/CTA without replaying the page.
      _cubit.refreshLocalProgress();
    }
  }

  static String _groupLabel(ComicGroup group) =>
      group.count > 0 ? '${group.name} (${group.count})' : group.name;

  Future<void> _toggleBookmark() async {
    final saved = await _cubit.toggleBookmark();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? '已加入漫画书架' : '已从漫画书架移除'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _refreshDetail() async {
    _scheduledRangeLoadKey = null;
    final error = await _cubit.refreshDetail();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error == null ? context.ui('目录已刷新') : '刷新失败: $error'),
      ),
    );
  }

  void _scheduleEnsureActiveRange({
    required String groupId,
    required int activeRange,
    required int itemCount,
    required int targetCount,
  }) {
    final key = (groupId, activeRange, itemCount, targetCount);
    if (_scheduledRangeLoadKey == key) return;
    _scheduledRangeLoadKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = _cubit.state;
      final group = state.activeGroup;
      if (state.activeGroupId != groupId ||
          group.loading ||
          group.error != null ||
          !group.hasMore ||
          group.items.length >= targetCount) {
        return;
      }
      unawaited(_cubit.loadChaptersThrough(targetCount));
    });
  }

  void _showIntroduction(BuildContext context, String text) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder:
          (context) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            minChildSize: 0.4,
            maxChildSize: 0.9,
            builder:
                (context, scrollController) => ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  children: [
                    Text(
                      context.ui('简介'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SelectableText(
                      text,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyLarge?.copyWith(height: 1.7),
                    ),
                  ],
                ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final theme = Theme.of(context);
    final mobile = apple || theme.platform == TargetPlatform.android;
    final route = ModalRoute.of(context);
    final flight =
        route is BookCoverRoute && !MediaQuery.disableAnimationsOf(context)
            ? route.flight
            : null;

    return BlocProvider.value(
      value: _cubit,
      child: BlocConsumer<ComicDetailCubit, ComicDetailState>(
        listenWhen: (prev, curr) => prev.detail == null && curr.detail != null,
        listener: (context, state) {
          if (_revealedOnce) return;
          _revealedOnce = true;
          if (MediaQuery.disableAnimationsOf(context)) {
            _pendingReveal = false;
            _revealController.value = 1.0;
          } else {
            _pendingReveal = true;
            _revealController.value = 0.0;
            _maybeStartReveal();
          }
        },
        builder: (context, state) {
          final summary = state.detail?.comic ?? widget.initialComic;
          final detail = state.detail;
          final resume = state.resumeProgress;
          final firstChapter =
              state.activeGroup.items.isNotEmpty
                  ? state.activeGroup.items.first
                  : null;
          final ctaChapterId = resume?.chapterId ?? firstChapter?.id ?? '';
          final ctaPageIndex = resume?.safePageIndex ?? 0;

          final coverUrl = (summary?.coverUrl ?? '').trim();
          if (coverUrl.isNotEmpty && coverUrl != _backdropCoverUrl) {
            _backdropCoverUrl = coverUrl;
          }

          final scrollView = CustomScrollView(
            key: PageStorageKey('comic-detail-scroll-${widget.comicId}'),
            controller: mobile ? _scrollController : null,
            slivers: [
              if (summary != null)
                SliverToBoxAdapter(
                  child: _ComicDetailsHeader(
                    summary: summary,
                    config: widget.repository.config,
                    detail: detail,
                    heroTag: widget.heroTag,
                    flight: flight,
                    renderBackdrop: !mobile,
                    revealAnimation: detail == null ? null : _revealController,
                    onCoverImage:
                        mobile
                            ? (img) =>
                                unawaited(_handleCoverImage(img, coverUrl))
                            : null,
                  ),
                ),
              if (state.loading && detail == null)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: CenteredLoadingIndicator(),
                )
              else if (state.error != null && detail == null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: SourceAccessRecoveryCard(
                        error: state.error,
                        broker: widget.repository.verification,
                        errorIconColor: Theme.of(context).colorScheme.error,
                        fallbackWebsiteUrl:
                            defaultTargetPlatform == TargetPlatform.iOS &&
                                    widget.repository.config.site ==
                                        ComicSite.copy &&
                                    state.error is ComicException
                                ? null
                                : widget.repository.api
                                    .verificationPage(
                                      resource: SourceAccessResource.detail,
                                      comicId: widget.comicId,
                                    )
                                    .toString(),
                        onRetry: () => _cubit.load(refresh: true),
                      ),
                    ),
                  ),
                )
              else if (detail != null)
                ..._buildDetailSlivers(
                  context,
                  state: state,
                  detail: detail,
                  resume: resume,
                  ctaChapterId: ctaChapterId,
                  ctaPageIndex: ctaPageIndex,
                ),
            ],
          );

          final Widget body;
          if (!mobile) {
            body = scrollView;
          } else {
            final pageBg = theme.scaffoldBackgroundColor;
            final dark = theme.brightness == Brightness.dark;
            final showBackdrop = coverUrl.isNotEmpty && _backdropImage != null;
            body = Builder(
              builder: (context) {
                final topBoundary = MediaQuery.paddingOf(context).top;
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final headerWidth =
                        constraints.maxWidth >= 700
                            ? 166.0
                            : constraints.maxWidth < 350
                            ? 96.0
                            : 112.0;
                    final baseBackdropHeight =
                        topBoundary + headerWidth * 1.5 + 48;
                    return ColoredBox(
                      color: pageBg,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ClipRect(
                                child: AnimatedBuilder(
                                  animation: _scrollController,
                                  builder: (context, child) {
                                    final offset =
                                        _scrollController.hasClients
                                            ? _scrollController.offset
                                            : 0.0;
                                    final top = offset > 0 ? -offset : 0.0;
                                    final height =
                                        baseBackdropHeight +
                                        (offset < 0 ? -offset : 0.0);
                                    return Stack(
                                      children: [
                                        Positioned(
                                          top: top,
                                          left: 0,
                                          right: 0,
                                          height: height,
                                          child: child!,
                                        ),
                                      ],
                                    );
                                  },
                                  child: AnimatedOpacity(
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                            ? Duration.zero
                                            : const Duration(milliseconds: 200),
                                    curve: Curves.easeOutCubic,
                                    opacity: showBackdrop ? 1 : 0,
                                    child:
                                        !showBackdrop
                                            ? const SizedBox.expand()
                                            : _ComicDetailsCoverBackdrop(
                                              image: _backdropImage!,
                                              pageBg: pageBg,
                                              dark: dark,
                                            ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            top: topBoundary,
                            child: ClipRect(
                              child: MediaQuery.removePadding(
                                context: context,
                                removeTop: true,
                                child: scrollView,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            );
          }

          final themes =
              detail?.comic.themes ?? summary?.themes ?? const <ComicTheme>[];
          final validThemes = [
            for (final themeItem in themes)
              if (themeItem.name.trim().isNotEmpty) themeItem,
          ];
          final hasTags = validThemes.isNotEmpty;
          final actionColor = apple ? theme.colorScheme.onSurface : null;
          final tagsButton = BookDetailTagsButton(
            key: const ValueKey('comic-detail-tags'),
            tags: [for (final t in validThemes) t.name.trim()],
            color: actionColor,
            iconSize: apple ? AppleGlassActions.defaultIconSize : null,
            onTag:
                validThemes.any((t) => t.pathWord.isNotEmpty)
                    ? (tagLabel) {
                      ComicTheme? matched;
                      for (final t in validThemes) {
                        if (t.name.trim() == tagLabel) {
                          matched = t;
                          break;
                        }
                      }
                      if (matched != null && matched.pathWord.isNotEmpty) {
                        unawaited(
                          openComicCategory(
                            context,
                            repository: widget.repository,
                            title: matched.name,
                            initialTheme: matched.pathWord,
                          ),
                        );
                      }
                    }
                    : null,
          );

          final appBar = AppBar(
            title: apple ? null : Text(context.ui('漫画详情'), maxLines: 1),
            centerTitle: apple ? true : null,
            backgroundColor:
                apple || usesMaterialYou ? Colors.transparent : null,
            surfaceTintColor:
                apple || usesMaterialYou ? Colors.transparent : null,
            scrolledUnderElevation: apple || usesMaterialYou ? 0 : null,
            automaticallyImplyLeading: !apple,
            leadingWidth: apple ? 60 : null,
            leading:
                apple &&
                        (ModalRoute.of(context)?.impliesAppBarDismissal ??
                            false)
                    ? Padding(
                      padding: const EdgeInsetsDirectional.only(start: 16),
                      child: Center(
                        child: IosReaderBackButton(
                          onPressed: () => Navigator.maybePop(context),
                          keepGlassInSheets: true,
                        ),
                      ),
                    )
                    : null,
            actions: [
              if (apple)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 16),
                  child: Center(
                    child: AppleGlassActions(
                      keepGlassInSheets: true,
                      actions: [
                        if (hasTags)
                          AppleGlassAction(
                            id: 'tags',
                            label: context.ui('书籍标签'),
                            symbol: 'tag',
                            fallbackIcon: CupertinoIcons.tag,
                            onPressed: () => tagsButton.showTags(context),
                          ),
                        AppleGlassAction(
                          id: 'refresh',
                          label: context.ui('刷新目录'),
                          symbol: 'arrow.clockwise',
                          fallbackIcon: CupertinoIcons.refresh,
                          onPressed:
                              detail == null || state.refreshing
                                  ? null
                                  : () => unawaited(_refreshDetail()),
                        ),
                        AppleGlassAction(
                          id: 'select',
                          label:
                              state.selectionMode
                                  ? context.ui('退出多选')
                                  : context.ui('多选预加载'),
                          symbol:
                              state.selectionMode
                                  ? 'xmark'
                                  : 'arrow.down.to.line',
                          fallbackIcon:
                              state.selectionMode
                                  ? CupertinoIcons.xmark
                                  : CupertinoIcons.arrow_down_to_line,
                          onPressed:
                              detail == null
                                  ? null
                                  : () => _cubit.toggleSelectionMode(),
                        ),
                      ],
                      fallback: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasTags) tagsButton,
                          AppIconButton(
                            tooltip: context.ui('刷新目录'),
                            color: actionColor,
                            iconSize: AppleGlassActions.defaultIconSize,
                            icon: const Icon(CupertinoIcons.refresh),
                            onPressed:
                                detail == null || state.refreshing
                                    ? null
                                    : () => unawaited(_refreshDetail()),
                          ),
                          AppIconButton(
                            tooltip:
                                state.selectionMode
                                    ? context.ui('退出多选')
                                    : context.ui('多选预加载'),
                            color: actionColor,
                            iconSize: AppleGlassActions.defaultIconSize,
                            icon: Icon(
                              state.selectionMode
                                  ? CupertinoIcons.xmark
                                  : CupertinoIcons.arrow_down_to_line,
                            ),
                            onPressed:
                                detail == null
                                    ? null
                                    : () => _cubit.toggleSelectionMode(),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (detail != null || hasTags) ...[
                if (hasTags) tagsButton,
                if (detail != null)
                  IconButton(
                    key: const ValueKey('comic-detail-refresh'),
                    tooltip: context.ui('刷新目录'),
                    onPressed:
                        state.refreshing
                            ? null
                            : () => unawaited(_refreshDetail()),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                if (detail != null)
                  IconButton(
                    key: const ValueKey('comic-detail-select'),
                    tooltip:
                        state.selectionMode
                            ? context.ui('退出多选')
                            : context.ui('多选章节'),
                    onPressed: () => _cubit.toggleSelectionMode(),
                    icon: Icon(
                      state.selectionMode
                          ? Icons.close_rounded
                          : Icons.checklist_rounded,
                    ),
                  ),
              ],
            ],
          );

          return apple
              ? IosTopBarScaffold(
                extendBodyBehindAppBar: true,
                appBar: appBar,
                body: body,
              )
              : Scaffold(
                extendBodyBehindAppBar: usesMaterialYou,
                appBar: appBar,
                body: body,
              );
        },
      ),
    );
  }

  List<Widget> _buildDetailSlivers(
    BuildContext context, {
    required ComicDetailState state,
    required ComicDetail detail,
    required ComicProgress? resume,
    required String ctaChapterId,
    required int ctaPageIndex,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final apple = usesAppleGlass;
    final captionStyle = (theme.textTheme.bodySmall ?? const TextStyle())
        .copyWith(color: colors.onSurfaceVariant);
    final actionHeight =
        apple
            ? math.max(
              56.0,
              MediaQuery.textScalerOf(context).scale(17) * 1.25 + 24,
            )
            : 56.0;
    final readContent = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          apple ? CupertinoIcons.play_fill : Icons.menu_book_rounded,
          size: 22,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: DetailCtaLabelTransition(
            label:
                ctaChapterId.isEmpty
                    ? context.ui('暂无可读章节')
                    : resume == null
                    ? context.ui('开始阅读')
                    : context.ui('继续阅读'),
            maxLines: apple ? 1 : 2,
            overflow: apple ? TextOverflow.ellipsis : null,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
    final VoidCallback? onRead =
        ctaChapterId.isEmpty
            ? null
            : () => unawaited(
              _openChapter(
                state,
                chapterId: ctaChapterId,
                initialPageIndex: ctaPageIndex,
              ),
            );
    final readButton =
        apple
            ? IosSolidPillButton(
              key: const ValueKey('comic-detail-read'),
              minHeight: actionHeight,
              onPressed: onRead,
              child: readContent,
            )
            : AppButton.filled(
              key: const ValueKey('comic-detail-read'),
              onPressed: onRead,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
              child: readContent,
            );
    final bookmarkButton =
        apple
            ? ReaderRoundAction(
              key: const ValueKey('comic-detail-bookmark'),
              size: actionHeight,
              label:
                  state.isBookmarked ? context.ui('移出书架') : context.ui('加入书架'),
              selected: state.isBookmarked,
              symbol: state.isBookmarked ? 'bookmark.fill' : 'bookmark',
              tint: state.isBookmarked ? colors.primary : null,
              preserveTint: state.isBookmarked,
              color: state.isBookmarked ? Colors.white : colors.onSurface,
              keepGlassInSheets: true,
              icon:
                  state.isBookmarked
                      ? CupertinoIcons.bookmark_fill
                      : CupertinoIcons.bookmark,
              onPressed: () => unawaited(_toggleBookmark()),
            )
            : Builder(
              builder: (context) {
                final androidGlyph =
                    theme.platform == TargetPlatform.android
                        ? MaterialBookmarkGlyph(selected: state.isBookmarked)
                        : Icon(
                          state.isBookmarked
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                        );
                final child = Center(
                  child: Semantics(
                    label:
                        state.isBookmarked
                            ? context.ui('移出书架')
                            : context.ui('加入书架'),
                    button: true,
                    child:
                        state.isBookmarked
                            ? IconTheme.merge(
                              data: const IconThemeData(color: Colors.white),
                              child: androidGlyph,
                            )
                            : androidGlyph,
                  ),
                );
                return SizedBox(
                  key: const ValueKey('comic-detail-bookmark'),
                  width: 56,
                  height: 56,
                  child:
                      state.isBookmarked
                          ? AppButton.filled(
                            onPressed: () => unawaited(_toggleBookmark()),
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.primary,
                              foregroundColor: Colors.white,
                              iconColor: Colors.white,
                              minimumSize: const Size(56, 56),
                              padding: EdgeInsets.zero,
                            ),
                            child: child,
                          )
                          : AppButton.tonal(
                            onPressed: () => unawaited(_toggleBookmark()),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(56, 56),
                              padding: EdgeInsets.zero,
                            ),
                            child: child,
                          ),
                );
              },
            );

    final group = state.activeGroup;
    final chapters = group.items;
    final totalCount = group.total > 0 ? group.total : chapters.length;
    final catalogCount = group.hasMore ? totalCount : chapters.length;
    final rangeCount =
        (catalogCount + _chaptersPerRange - 1) ~/ _chaptersPerRange;
    final lastRange = math.max(0, rangeCount - 1);
    final activeRange = math.min(
      _selectedChapterRange ?? (state.sortReversed ? lastRange : 0),
      lastRange,
    );
    final rangeEnd = math.min(
      (activeRange + 1) * _chaptersPerRange,
      catalogCount,
    );
    final start = math.min(activeRange * _chaptersPerRange, chapters.length);
    final end = math.min(rangeEnd, chapters.length);
    final visibleCount = end - start;
    final rangeIncomplete = end < rangeEnd;
    if (group.page >= 0 &&
        group.hasMore &&
        !group.loading &&
        group.error == null &&
        rangeIncomplete) {
      _scheduleEnsureActiveRange(
        groupId: state.activeGroupId,
        activeRange: activeRange,
        itemCount: chapters.length,
        targetCount: rangeEnd,
      );
    }
    final brief = detail.brief.trim();

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  bookmarkButton,
                  const SizedBox(width: 12),
                  Expanded(
                    child: DetailTextReveal(
                      animation: _revealController,
                      start: 0.22,
                      end: 0.68,
                      axis: Axis.vertical,
                      child: readButton,
                    ),
                  ),
                ],
              ),
              if (apple || resume != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: DetailTextReveal(
                    animation: _revealController,
                    start: 0.22,
                    end: 0.68,
                    axis: Axis.vertical,
                    child: DetailResumeChapterLabel(
                      chapterId: resume?.chapterId,
                      title:
                          resume == null
                              ? null
                              : context.uiFormat('{0} · 第 {1} / {2} 页', [
                                resume.chapterName,
                                resume.safePageIndex + 1,
                                resume.pageCount > 0 ? resume.pageCount : 1,
                              ]),
                      maxLines: apple ? 1 : 2,
                      style: captionStyle,
                      strutStyle:
                          apple
                              ? StrutStyle.fromTextStyle(
                                captionStyle,
                                forceStrutHeight: true,
                              )
                              : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      if (brief.isNotEmpty)
        SliverToBoxAdapter(
          child: DetailTextReveal(
            animation: _revealController,
            start: 0.27,
            end: 0.76,
            axis: Axis.vertical,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: InkWell(
                key: const ValueKey('comic-detail-introduction'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => _showIntroduction(context, brief),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.ui('简介'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      brief,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      if (state.downloadStatus.active || state.downloadStatus.paused)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: IosSolidCard(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        state.downloadStatus.paused
                            ? (state.downloadStatus.pauseMessage ??
                                context.ui('缓存已暂停'))
                            : context.uiFormat('正在缓存：{0}/{1} 话', [
                              state.downloadStatus.completedChapters,
                              state.downloadStatus.totalChapters,
                            ]),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    if (state.downloadStatus.issue case final issue?
                        when issue.isRecoverable)
                      TextButton(
                        onPressed: () async {
                          final ok = await widget.repository.verification
                              .verify(issue);
                          if (ok && mounted) {
                            unawaited(_cubit.cacheSelectedChapters());
                          }
                        },
                        child: Text(context.ui('验证并继续')),
                      ),
                    TextButton(
                      onPressed: _cubit.cancelDownload,
                      child: Text(context.ui('关闭')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: DetailTextReveal(
          animation: _revealController,
          start: 0.43,
          end: 0.88,
          axis: Axis.vertical,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.ui('目录'),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    Text(
                      context.uiFormat('共 {0} 话', [totalCount]),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (state.selectionMode) ...[
                      TextButton(
                        onPressed:
                            () => _cubit.selectAllVisible(
                              chapters.getRange(start, end),
                            ),
                        child: Text(context.ui('全选')),
                      ),
                      FilledButton.tonal(
                        onPressed:
                            state.selectedChapterIds.isEmpty
                                ? null
                                : () =>
                                    unawaited(_cubit.cacheSelectedChapters()),
                        child: Text(
                          context.uiFormat('预加载({0})', [
                            state.selectedChapterIds.length,
                          ]),
                        ),
                      ),
                    ] else
                      AppButton.textIcon(
                        key: const ValueKey('comic-detail-sort'),
                        style:
                            apple
                                ? TextButton.styleFrom(
                                  foregroundColor: colors.onSurface,
                                )
                                : null,
                        onPressed:
                            group.loading
                                ? null
                                : () {
                                  _scheduledRangeLoadKey = null;
                                  setState(() => _selectedChapterRange = null);
                                  _cubit.toggleSortOrder();
                                  if (_cubit.state.sortReversed) {
                                    unawaited(
                                      _cubit.loadChaptersThrough(catalogCount),
                                    );
                                  }
                                },
                        icon: Icon(
                          apple
                              ? CupertinoIcons.arrow_up_arrow_down
                              : Icons.swap_vert_rounded,
                          size: 16,
                        ),
                        label: Text(
                          state.sortReversed
                              ? context.ui('倒序')
                              : context.ui('正序'),
                        ),
                      ),
                  ],
                ),
                if (detail.groups.length > 1) ...[
                  const SizedBox(height: 8),
                  if (apple)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppleGlassMenu(
                        key: const ValueKey('comic-detail-group-menu'),
                        label: _groupLabel(
                          detail.groups[state.activeGroupId] ??
                              detail.groups.values.first,
                        ),
                        selected: state.activeGroupId,
                        width: 148,
                        items: [
                          for (final group in detail.groups.values)
                            {
                              'label': _groupLabel(group),
                              'value': group.pathWord,
                            },
                        ],
                        onSelect: _selectChapterGroup,
                      ),
                    )
                  else
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final group in detail.groups.values)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: ChoiceChip(
                                label: Text(_groupLabel(group)),
                                selected: group.pathWord == state.activeGroupId,
                                onSelected:
                                    (_) => _selectChapterGroup(group.pathWord),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
                if (rangeCount > 1) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    key: ValueKey((state.activeGroupId, state.sortReversed)),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var index = 0; index < rangeCount; index++)
                          _chapterRangeChip(
                            range:
                                state.sortReversed ? lastRange - index : index,
                            activeRange: activeRange,
                            chapterCount: catalogCount,
                            loading: group.loading,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      if (group.loading && (visibleCount == 0 || rangeIncomplete))
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CenteredLoadingIndicator(),
          ),
        )
      else if (group.error != null && (visibleCount == 0 || rangeIncomplete))
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SourceAccessRecoveryCard(
              error: state.activeGroup.error,
              broker: widget.repository.verification,
              fallbackWebsiteUrl:
                  widget.repository.api
                      .verificationPage(
                        resource: SourceAccessResource.chapters,
                        comicId: widget.comicId,
                      )
                      .toString(),
              onRetry: () {
                _scheduledRangeLoadKey = null;
                return group.hasMore
                    ? _cubit.loadChaptersThrough(rangeEnd)
                    : _cubit.loadChaptersForGroup(
                      state.activeGroupId,
                      reset: true,
                    );
              },
            ),
          ),
        )
      else if (visibleCount == 0 && !group.hasMore)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Center(
              child: Text(
                context.ui('暂无可阅读章节'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        )
      else
        SliverList.builder(
          itemCount:
              visibleCount +
              (group.hasMore && (rangeCount <= 1 || rangeIncomplete) ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == visibleCount) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: OutlinedButton(
                    onPressed:
                        state.activeGroup.loading
                            ? null
                            : () => unawaited(
                              rangeIncomplete
                                  ? _cubit.loadChaptersThrough(rangeEnd)
                                  : _cubit.loadChaptersForGroup(
                                    state.activeGroupId,
                                  ),
                            ),
                    child: Text(
                      state.activeGroup.loading
                          ? context.ui('加载中...')
                          : context.ui('加载更多章节'),
                    ),
                  ),
                ),
              );
            }
            final chapterIndex =
                state.sortReversed ? end - index - 1 : start + index;
            final chapter = chapters[chapterIndex];
            final isCurrent = resume?.chapterId == chapter.id;
            final isSelected = state.selectedChapterIds.contains(chapter.id);
            final row = _ComicCatalogChapterRow(
              chapter: chapter,
              current: isCurrent,
              selectionMode: state.selectionMode,
              selected: isSelected,
              onLongPress: () => _cubit.toggleChapterSelected(chapter.id),
              onTap: () {
                if (state.selectionMode) {
                  _cubit.toggleChapterSelected(chapter.id);
                  return;
                }
                unawaited(
                  _openChapter(
                    state,
                    chapterId: chapter.id,
                    initialPageIndex: isCurrent ? resume!.safePageIndex : 0,
                  ),
                );
              },
            );
            if (index < DetailTextMotion.maxStaggeredRows &&
                _revealController.value < 1.0) {
              return DetailTextReveal(
                animation: _revealController,
                start: 0.48 + index * 0.025,
                end: 0.78 + index * 0.025,
                axis: Axis.vertical,
                child: row,
              );
            }
            return row;
          },
        ),
      const SliverToBoxAdapter(
        child: SafeArea(top: false, child: SizedBox(height: 32)),
      ),
    ];
  }

  void _selectChapterGroup(String groupId) {
    _scheduledRangeLoadKey = null;
    if (groupId != _cubit.state.activeGroupId) {
      setState(() => _selectedChapterRange = null);
    }
    unawaited(_cubit.selectGroup(groupId));
  }

  Widget _chapterRangeChip({
    required int range,
    required int activeRange,
    required int chapterCount,
    required bool loading,
  }) {
    final start = range * _chaptersPerRange + 1;
    final end = math.min((range + 1) * _chaptersPerRange, chapterCount);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        label: Text('$start-$end'),
        selected: range == activeRange,
        onSelected:
            loading
                ? null
                : (_) {
                  _scheduledRangeLoadKey = null;
                  setState(() => _selectedChapterRange = range);
                  unawaited(_cubit.loadChaptersThrough(end));
                },
      ),
    );
  }
}

class _ComicCatalogChapterRow extends StatelessWidget {
  const _ComicCatalogChapterRow({
    required this.chapter,
    required this.current,
    required this.selectionMode,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final ComicChapter chapter;
  final bool current;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final apple = usesAppleGlass;
    return IosSolidCard(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      clipBehavior: Clip.antiAlias,
      pressFeedback: true,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration:
              MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : DetailProgressMotion.progressDuration,
          curve: DetailProgressMotion.progressCurve,
          color:
              selectionMode && selected && usesMaterialYou
                  ? colors.secondaryContainer.withValues(alpha: 0.45)
                  : current && !selectionMode
                  ? colors.primaryContainer.withValues(
                    alpha: apple ? 0.36 : 0.45,
                  )
                  : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              if (selectionMode) ...[
                AppCheckbox(value: selected, onChanged: (_) => onTap()),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  chapter.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: current ? colors.primary : null,
                    fontWeight: current ? FontWeight.w600 : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (current)
                Icon(
                  apple
                      ? CupertinoIcons.bookmark_fill
                      : Icons.menu_book_rounded,
                  color: colors.primary,
                  size: 18,
                )
              else
                Icon(
                  apple
                      ? CupertinoIcons.chevron_right
                      : Icons.chevron_right_rounded,
                  size: 16,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComicDetailsHeader extends StatelessWidget {
  const _ComicDetailsHeader({
    required this.summary,
    this.config,
    this.detail,
    this.heroTag,
    this.flight,
    required this.renderBackdrop,
    this.revealAnimation,
    this.onCoverImage,
  });

  final ComicSummary summary;
  final ComicSourceConfig? config;
  final ComicDetail? detail;
  final Object? heroTag;
  final BookCoverFlight? flight;
  final bool renderBackdrop;
  final Animation<double>? revealAnimation;
  final ValueChanged<ui.Image?>? onCoverImage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final apple = usesAppleGlass;
    final topInset =
        apple && renderBackdrop ? MediaQuery.paddingOf(context).top : 0.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth >= 700
                ? 166.0
                : constraints.maxWidth < 350
                ? 96.0
                : 112.0;
        final coverRadius = BorderRadius.circular(
          apple ? AppleBookCover.coverRadius : (usesMaterialYou ? 24 : 4),
        );
        final coverAspectRatio = flight?.aspectRatio ?? (2 / 3);
        final cacheW = (width * MediaQuery.devicePixelRatioOf(context)).ceil();
        Widget poster = ComicCoverImage(
          key: ValueKey('comic-detail-cover:${summary.coverUrl}'),
          url: summary.coverUrl,
          config: config ?? ComicSourceConfig.forSite(summary.site),
          borderRadius: coverRadius,
          cacheWidth: cacheW,
          landingImage: flight?.landingImage,
          preferPaintedSize: true,
          onImage: onCoverImage,
        );
        Widget coverBox = SizedBox(
          width: width,
          height: width / coverAspectRatio,
          child:
              flight != null
                  ? flight!.wrap(poster, borderRadius: coverRadius)
                  : (heroTag != null &&
                      !MediaQuery.disableAnimationsOf(context))
                  ? Hero(
                    tag: heroTag!,
                    transitionOnUserGestures: true,
                    createRectTween: BookCoverFlight.rectTween,
                    child: poster,
                  )
                  : poster,
        );

        final metaParts = <String>[
          summary.site.displayName,
          if (summary.status.isNotEmpty) summary.status,
          if (summary.freeType.isNotEmpty) summary.freeType,
          if (detail?.isLocked == true) '已锁定',
          if (detail?.isVip == true) 'VIP',
        ];

        final content = Padding(
          padding: EdgeInsets.fromLTRB(18, 18 + topInset, 18, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              coverBox,
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: apple ? colors.onSurface : null,
                      ),
                    ),
                    if (summary.authorLabel.isNotEmpty)
                      _maybeReveal(
                        animation: revealAnimation,
                        start: 0.09,
                        end: 0.56,
                        child: Padding(
                          padding: EdgeInsets.only(top: apple ? 8 : 12),
                          child: Text(
                            summary.authorLabel,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ),
                    _maybeReveal(
                      animation: revealAnimation,
                      start: 0.18,
                      end: 0.64,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              metaParts.join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (summary.updatedAt.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  context.uiFormat('更新 {0}', [
                                    summary.updatedAt,
                                  ]),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (summary.lastChapterName.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  context.uiFormat('最新 {0}', [
                                    summary.lastChapterName,
                                  ]),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

        if (!renderBackdrop) return content;
        return Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          clipBehavior: Clip.antiAlias,
          child: content,
        );
      },
    );
  }

  Widget _maybeReveal({
    required Animation<double>? animation,
    required double start,
    required double end,
    required Widget child,
  }) {
    if (animation == null) return child;
    return DetailTextReveal(
      animation: animation,
      start: start,
      end: end,
      axis: Axis.horizontal,
      child: child,
    );
  }
}

class _ComicDetailsCoverBackdrop extends StatelessWidget {
  const _ComicDetailsCoverBackdrop({
    required this.image,
    required this.pageBg,
    required this.dark,
  });

  final ui.Image image;
  final Color pageBg;
  final bool dark;

  @override
  Widget build(BuildContext context) => Stack(
    key: ValueKey(
      usesAppleGlass
          ? 'ios-comic-detail-cover-backdrop'
          : 'android-comic-detail-cover-backdrop',
    ),
    fit: StackFit.expand,
    children: [
      RawImage(
        image: image,
        fit: BoxFit.cover,
        alignment: const Alignment(0, -0.2),
        filterQuality: FilterQuality.medium,
      ),
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.0, 0.46, 0.78, 1.0],
            colors: [
              pageBg.withValues(alpha: dark ? 0.26 : 0.18),
              pageBg.withValues(alpha: dark ? 0.34 : 0.26),
              pageBg.withValues(alpha: dark ? 0.68 : 0.64),
              pageBg,
            ],
          ),
        ),
      ),
    ],
  );
}
