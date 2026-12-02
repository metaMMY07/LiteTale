import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_detail_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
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

class _ComicDetailPageState extends State<ComicDetailPage> {
  late final ComicDetailCubit _cubit;
  bool _briefExpanded = false;
  bool _remoteSyncing = false;

  @override
  void initState() {
    super.initState();
    _cubit = ComicDetailCubit(
      repository: widget.repository,
      comicId: widget.comicId,
      onLibraryChanged: ComicWorkspaceController.instance.notifyLibraryChanged,
    )..load();
  }

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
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

  Future<void> _syncRemote(bool saved) async {
    if (_remoteSyncing) return;
    setState(() => _remoteSyncing = true);
    try {
      await _cubit.syncRemoteBookmark(saved);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(saved ? '已同步收藏到拷贝账号' : '已从拷贝远端书架移除'),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      final issue = sourceAccessIssueOf(error);
      if (issue != null && issue.isRecoverable) {
        final verified = await widget.repository.verification.verify(issue);
        if (verified && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('验证完成后请再次点击同步')),
          );
          return;
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('远端同步失败：$error')),
        );
      }
    } finally {
      if (mounted) setState(() => _remoteSyncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return BlocProvider.value(
      value: _cubit,
      child: BlocBuilder<ComicDetailCubit, ComicDetailState>(
        builder: (context, state) {
          final summary = state.detail?.comic ?? widget.initialComic;
          final detail = state.detail;
          final resume = state.resumeProgress;
          final ordered = state.orderedChapters;
          final firstChapter =
              state.activeGroup.items.isNotEmpty
                  ? state.activeGroup.items.first
                  : null;
          final ctaChapterId = resume?.chapterId ?? firstChapter?.id ?? '';
          final ctaPageIndex = resume?.safePageIndex ?? 0;

          return IosTopBarScaffold(
            extendBodyBehindAppBar: true,
            appBar: AppBar(
              title: apple ? null : Text(summary?.title ?? '漫画详情', maxLines: 1),
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              scrolledUnderElevation: 0,
              automaticallyImplyLeading: !apple,
              leadingWidth: apple ? 60 : null,
              leading:
                  apple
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
                if (detail != null)
                  if (apple)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 16),
                      child: Center(
                        child: AppleGlassActions(
                          keepGlassInSheets: true,
                          actions: [
                            AppleGlassAction(
                              id: 'sort',
                              label: state.sortReversed ? '切换正序' : '切换倒序',
                              symbol: 'arrow.up.arrow.down',
                              fallbackIcon: CupertinoIcons.arrow_up_arrow_down,
                              onPressed: _cubit.toggleSortOrder,
                            ),
                            AppleGlassAction(
                              id: 'select',
                              label: state.selectionMode ? '退出多选' : '多选预加载',
                              symbol:
                                  state.selectionMode
                                      ? 'xmark'
                                      : 'arrow.down.to.line',
                              fallbackIcon:
                                  state.selectionMode
                                      ? CupertinoIcons.xmark
                                      : CupertinoIcons.arrow_down_to_line,
                              onPressed: () => _cubit.toggleSelectionMode(),
                            ),
                            AppleGlassAction(
                              id: 'remote',
                              label: '同步到拷贝书架',
                              symbol: 'icloud.and.arrow.up',
                              fallbackIcon: CupertinoIcons.cloud_upload,
                              onPressed:
                                  _remoteSyncing
                                      ? null
                                      : () => unawaited(_syncRemote(true)),
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    IconButton(
                      tooltip: state.sortReversed ? '切换正序' : '切换倒序',
                      onPressed: _cubit.toggleSortOrder,
                      icon: const Icon(Icons.swap_vert_rounded),
                    ),
                    IconButton(
                      tooltip: state.selectionMode ? '退出多选' : '多选章节',
                      onPressed: () => _cubit.toggleSelectionMode(),
                      icon: Icon(
                        state.selectionMode
                            ? Icons.close_rounded
                            : Icons.checklist_rounded,
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: '更多操作',
                      onSelected: (value) {
                        if (value == 'sync-add') unawaited(_syncRemote(true));
                        if (value == 'sync-remove') {
                          unawaited(_syncRemote(false));
                        }
                      },
                      itemBuilder:
                          (_) => const [
                            PopupMenuItem(
                              value: 'sync-add',
                              child: Text('同步加入远端书架'),
                            ),
                            PopupMenuItem(
                              value: 'sync-remove',
                              child: Text('从远端书架移除'),
                            ),
                          ],
                    ),
                  ],
              ],
            ),
            body: Stack(
              fit: StackFit.expand,
              children: [
                if (summary != null && summary.coverUrl.isNotEmpty)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 320,
                    child: ClipRect(
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                        child: Opacity(
                          opacity: theme.brightness == Brightness.dark ? 0.35 : 0.28,
                          child: ComicCoverImage(url: summary.coverUrl),
                        ),
                      ),
                    ),
                  ),
                CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        MediaQuery.paddingOf(context).top +
                            kToolbarHeight +
                            12,
                        16,
                        24 + IosDockInsets.bottomOf(context),
                      ),
                      sliver: SliverMainAxisGroup(
                        slivers: [
                    if (summary != null)
                      SliverToBoxAdapter(
                        child: _ComicHeaderSection(
                          summary: summary,
                          heroTag: widget.heroTag,
                          detail: detail,
                        ),
                      ),
                    if (state.loading && detail == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child:
                              apple
                                  ? const CupertinoActivityIndicator()
                                  : const CircularProgressIndicator(),
                        ),
                      )
                    else if (state.error != null && detail == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: SourceAccessRecoveryCard(
                            error: state.error,
                            broker: widget.repository.verification,
                            fallbackWebsiteUrl:
                                '${widget.repository.config.webBase}/h5/details/comic/${Uri.encodeComponent(widget.comicId)}',
                            onRetry: () => _cubit.load(refresh: true),
                          ),
                        ),
                      )
                    else if (detail != null) ...[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Row(
                            children: [
                              if (apple)
                                ReaderRoundAction(
                                  label:
                                      state.isBookmarked ? '移出书架' : '加入书架',
                                  symbol:
                                      state.isBookmarked
                                          ? 'bookmark.fill'
                                          : 'bookmark',
                                  icon:
                                      state.isBookmarked
                                          ? CupertinoIcons.bookmark_fill
                                          : CupertinoIcons.bookmark,
                                  selected: state.isBookmarked,
                                  tint:
                                      state.isBookmarked
                                          ? colors.primary
                                          : null,
                                  preserveTint: state.isBookmarked,
                                  color:
                                      state.isBookmarked
                                          ? Colors.white
                                          : colors.onSurface,
                                  size: 48,
                                  onPressed: () => unawaited(_toggleBookmark()),
                                )
                              else
                                IconButton.filledTonal(
                                  tooltip:
                                      state.isBookmarked ? '移出书架' : '加入书架',
                                  onPressed: () => unawaited(_toggleBookmark()),
                                  icon: Icon(
                                    state.isBookmarked
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_border_rounded,
                                  ),
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: SizedBox(
                                  height: 48,
                                  child: FilledButton.icon(
                                    style:
                                        apple
                                            ? FilledButton.styleFrom(
                                              backgroundColor:
                                                  IosSystemColors.color(
                                                    'label',
                                                    theme.brightness,
                                                  ),
                                              foregroundColor:
                                                  IosSystemColors.color(
                                                    'background',
                                                    theme.brightness,
                                                  ),
                                              shape: const StadiumBorder(),
                                            )
                                            : null,
                                    onPressed:
                                        ctaChapterId.isEmpty
                                            ? null
                                            : () => unawaited(
                                              _openChapter(
                                                state,
                                                chapterId: ctaChapterId,
                                                initialPageIndex: ctaPageIndex,
                                              ),
                                            ),
                                    icon: Icon(
                                      apple
                                          ? CupertinoIcons.play_fill
                                          : Icons.play_arrow_rounded,
                                    ),
                                    label: Text(
                                      resume != null
                                          ? '继续阅读 · ${resume.chapterName}'
                                          : '开始阅读',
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
                      if (resume != null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: AnimatedSwitcher(
                              duration:
                                  MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 260),
                              child: Text(
                                '上次看到：${resume.chapterName} · 第 ${resume.safePageIndex + 1} / ${resume.pageCount > 0 ? resume.pageCount : 1} 页',
                                key: ValueKey(
                                  '${resume.chapterId}|${resume.safePageIndex}',
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (detail.brief.trim().isNotEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap:
                                  () => setState(
                                    () => _briefExpanded = !_briefExpanded,
                                  ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          '简介',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          _briefExpanded ? '收起' : '展开',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(color: colors.primary),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      detail.brief.trim(),
                                      maxLines: _briefExpanded ? null : 3,
                                      overflow:
                                          _briefExpanded
                                              ? TextOverflow.visible
                                              : TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (detail.comic.themes.isNotEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final t in detail.comic.themes)
                                  ActionChip(
                                    label: Text(t.name),
                                    onPressed: () {
                                      if (t.pathWord.isNotEmpty) {
                                        unawaited(
                                          openComicCategory(
                                            context,
                                            repository: widget.repository,
                                            title: t.name,
                                            initialTheme: t.pathWord,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (state.downloadStatus.active ||
                          state.downloadStatus.paused)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        state.downloadStatus.paused
                                            ? (state.downloadStatus.pauseMessage ??
                                                '内存预加载已暂停')
                                            : '正在预加载到内存缓存：${state.downloadStatus.completedChapters}/${state.downloadStatus.totalChapters} 话',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                    if (state.downloadStatus.issue
                                        case final issue?
                                        when issue.isRecoverable)
                                      TextButton(
                                        onPressed: () async {
                                          final ok = await widget
                                              .repository
                                              .verification
                                              .verify(issue);
                                          if (ok && mounted) {
                                            unawaited(
                                              _cubit.cacheSelectedChapters(),
                                            );
                                          }
                                        },
                                        child: const Text('验证并继续'),
                                      ),
                                    TextButton(
                                      onPressed: _cubit.cancelDownload,
                                      child: const Text('关闭'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 18, bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '目录',
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '共 ${state.activeGroup.total > 0 ? state.activeGroup.total : ordered.length} 话',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (state.selectionMode) ...[
                                    TextButton(
                                      onPressed: _cubit.selectAllVisible,
                                      child: const Text('全选'),
                                    ),
                                    FilledButton.tonal(
                                      onPressed:
                                          state.selectedChapterIds.isEmpty
                                              ? null
                                              : () => unawaited(
                                                _cubit.cacheSelectedChapters(),
                                              ),
                                      child: Text(
                                        '预加载(${state.selectedChapterIds.length})',
                                      ),
                                    ),
                                  ] else
                                    TextButton.icon(
                                      onPressed: _cubit.toggleSortOrder,
                                      icon: const Icon(
                                        Icons.swap_vert_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        state.sortReversed ? '倒序' : '正序',
                                      ),
                                    ),
                                ],
                              ),
                              if (detail.groups.length > 1) ...[
                                const SizedBox(height: 8),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final group in detail.groups.values)
                                        Padding(
                                          padding: const EdgeInsetsDirectional.only(
                                            end: 8,
                                          ),
                                          child: ChoiceChip(
                                            label: Text(
                                              group.count > 0
                                                  ? '${group.name} (${group.count})'
                                                  : group.name,
                                            ),
                                            selected:
                                                group.pathWord ==
                                                state.activeGroupId,
                                            onSelected:
                                                (_) => unawaited(
                                                  _cubit.selectGroup(
                                                    group.pathWord,
                                                  ),
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (state.activeGroup.loading && ordered.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child:
                                  apple
                                      ? const CupertinoActivityIndicator()
                                      : const CircularProgressIndicator(),
                            ),
                          ),
                        )
                      else if (state.activeGroup.error != null &&
                          ordered.isEmpty)
                        SliverToBoxAdapter(
                          child: SourceAccessRecoveryCard(
                            error: state.activeGroup.error,
                            broker: widget.repository.verification,
                            onRetry:
                                () => _cubit.loadChaptersForGroup(
                                  state.activeGroupId,
                                  reset: true,
                                ),
                          ),
                        )
                      else
                        SliverList.builder(
                          itemCount:
                              ordered.length +
                              (state.activeGroup.hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == ordered.length) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Center(
                                  child: OutlinedButton(
                                    onPressed:
                                        state.activeGroup.loading
                                            ? null
                                            : () => unawaited(
                                              _cubit.loadChaptersForGroup(
                                                state.activeGroupId,
                                              ),
                                            ),
                                    child: Text(
                                      state.activeGroup.loading
                                          ? '加载中...'
                                          : '加载更多章节',
                                    ),
                                  ),
                                ),
                              );
                            }
                            final chapter = ordered[index];
                            final isCurrent = resume?.chapterId == chapter.id;
                            final isSelected = state.selectedChapterIds
                                .contains(chapter.id);
                            return ListTile(
                              selected: isCurrent || isSelected,
                              leading:
                                  state.selectionMode
                                      ? Checkbox(
                                        value: isSelected,
                                        onChanged:
                                            (_) => _cubit.toggleChapterSelected(
                                              chapter.id,
                                            ),
                                      )
                                      : null,
                              title: Text(
                                chapter.name,
                                style:
                                    isCurrent
                                        ? TextStyle(
                                          color: colors.primary,
                                          fontWeight: FontWeight.w600,
                                        )
                                        : null,
                              ),
                              trailing:
                                  isCurrent
                                      ? Icon(
                                        apple
                                            ? CupertinoIcons.bookmark_fill
                                            : Icons.menu_book_rounded,
                                        color: colors.primary,
                                        size: 18,
                                      )
                                      : const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                      ),
                              onLongPress:
                                  () =>
                                      _cubit.toggleChapterSelected(chapter.id),
                              onTap: () {
                                if (state.selectionMode) {
                                  _cubit.toggleChapterSelected(chapter.id);
                                  return;
                                }
                                unawaited(
                                  _openChapter(
                                    state,
                                    chapterId: chapter.id,
                                    initialPageIndex:
                                        isCurrent ? resume!.safePageIndex : 0,
                                  ),
                                );
                              },
                            );
                          },
                        ),
                    ],
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ComicHeaderSection extends StatelessWidget {
  const _ComicHeaderSection({
    required this.summary,
    this.heroTag,
    this.detail,
  });

  final ComicSummary summary;
  final Object? heroTag;
  final ComicDetail? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(12);
    Widget cover = SizedBox(
      width: 112,
      height: 156,
      child: ComicCoverImage(url: summary.coverUrl, borderRadius: radius),
    );
    if (heroTag != null && !MediaQuery.disableAnimationsOf(context)) {
      cover = Hero(
        tag: heroTag!,
        transitionOnUserGestures: true,
        createRectTween: BookCoverFlight.rectTween,
        child: cover,
      );
    }

    final metaParts = <String>[
      ComicSite.copy.displayName,
      if (summary.status.isNotEmpty) summary.status,
      if (summary.freeType.isNotEmpty) summary.freeType,
      if (detail?.isLocked == true) '已锁定',
      if (detail?.isVip == true) 'VIP',
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cover,
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                summary.title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (summary.authorLabel.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  summary.authorLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                metaParts.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (summary.updatedAt.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '更新 ${summary.updatedAt}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              if (summary.lastChapterName.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '最新 ${summary.lastChapterName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
