import 'dart:async';

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';

import 'comic_routes.dart';

/// Displays the unified local CopyManga bookshelf for the active comic source.
/// Remote cloud shelf remains accessible from [ComicAccountPage] rather than a
/// split bookshelf toggle.
class ComicBookshelfView extends StatelessWidget {
  const ComicBookshelfView({
    super.key,
    required this.repository,
    this.showSource = false,
  });

  final ComicRepository repository;
  final bool showSource;

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return ValueListenableBuilder<int>(
      valueListenable: ComicWorkspaceController.instance.libraryRevision,
      builder: (context, _, _) {
        final local = repository.bookmarks;
        if (local.isEmpty) {
          return AppEmptyState(
            icon: Icons.collections_bookmark_outlined,
            message: context.ui('暂无收藏的漫画'),
          );
        }
        return CustomScrollView(
          key: const PageStorageKey('bookshelf/comics'),
          slivers: [
            SliverPadding(
              padding:
                  apple
                      ? IosDockInsets.scrollPadding(
                        context,
                        const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      )
                      : EdgeInsets.fromLTRB(
                        12,
                        8,
                        12,
                        24 + IosDockInsets.bottomOf(context),
                      ),
              sliver: SliverGrid(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final item = local[index].comic;
                  final sourceLabel =
                      repository.config.site.displayName.isNotEmpty
                          ? repository.config.site.displayName
                          : item.site.displayName;
                  return ComicCoverCard(
                    comic: item,
                    subtitle: showSource ? sourceLabel : '',
                    onTap:
                        (heroTag) => openComicDetail(
                          context,
                          repository: repository,
                          comic: item,
                          heroTag: heroTag,
                        ),
                    onTapFlight:
                        (flight, heroTag) => openComicDetail(
                          context,
                          repository: repository,
                          comic: item,
                          heroTag: heroTag,
                          coverFlight: flight,
                        ),
                    onLongPress: () async {
                      final confirm = await showAdaptiveDialog<bool>(
                        context: context,
                        builder:
                            (c) => AlertDialog.adaptive(
                              title: Text(context.ui('移除收藏')),
                              content: Text(
                                context.uiFormat('确定从书架移除《{0}》吗？', [
                                  item.title,
                                ]),
                              ),
                              actions: [
                                AppButton.text(
                                  onPressed: () => Navigator.pop(c, false),
                                  child: Text(context.ui('取消')),
                                ),
                                AppButton.text(
                                  onPressed: () => Navigator.pop(c, true),
                                  child: Text(context.ui('移除')),
                                ),
                              ],
                            ),
                      );
                      if (confirm == true) {
                        await repository.removeBookmark(item.pathWord);
                        ComicWorkspaceController.instance
                            .notifyLibraryChanged();
                      }
                    },
                  );
                }, childCount: local.length),
                gridDelegate: const BookGridDelegate(
                  preferredCardWidth: 160,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 12,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Independent CopyManga reading history view matching Novel [_HistoryItem] card
/// layout (80x120 cover, title, source/meta, last read timestamp, chapter
/// capsule, and long-press delete confirmation).
class ComicHistoryView extends StatelessWidget {
  const ComicHistoryView({super.key, required this.repository});

  final ComicRepository repository;

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return ValueListenableBuilder<int>(
      valueListenable: ComicWorkspaceController.instance.libraryRevision,
      builder: (context, _, _) {
        final history = repository.history;
        if (history.isEmpty) {
          return AppEmptyState(
            icon: Icons.history_rounded,
            message: context.ui('暂无阅读历史'),
          );
        }
        return ListView.builder(
          key: const PageStorageKey('history/comics'),
          cacheExtent: apple ? 160 : null,
          padding:
              apple
                  ? IosDockInsets.scrollPadding(
                    context,
                    const EdgeInsets.only(top: 4, bottom: 12),
                  )
                  : EdgeInsets.fromLTRB(
                    0,
                    4,
                    0,
                    24 + IosDockInsets.bottomOf(context),
                  ),
          itemCount: history.length,
          itemBuilder: (context, index) {
            return ComicHistoryEntryCard(
              key: ValueKey('comic-history-${history[index].comicId}'),
              entry: history[index],
              sourceLabel:
                  repository.config.site.displayName.isNotEmpty
                      ? repository.config.site.displayName
                      : history[index].site.displayName,
              resolveRepository: () async => repository,
              onDelete: () async {
                await repository.removeHistory(history[index].comicId);
                ComicWorkspaceController.instance.notifyLibraryChanged();
              },
            );
          },
        );
      },
    );
  }
}

class ComicHistoryEntryCard extends StatelessWidget {
  const ComicHistoryEntryCard({
    super.key,
    required this.entry,
    required this.resolveRepository,
    required this.onDelete,
    this.sourceLabel,
  });

  final ComicProgress entry;
  final String? sourceLabel;
  final Future<ComicRepository?> Function() resolveRepository;
  final Future<void> Function() onDelete;

  String _capsuleLabel(BuildContext context) {
    final chapter = entry.chapterName.trim();
    final pageCount = entry.pageCount > 0 ? entry.pageCount : 1;
    final pagePart = context.uiFormat('第 {0} / {1} 页', [
      entry.safePageIndex + 1,
      pageCount,
    ]);
    return chapter.isEmpty ? pagePart : '$chapter · $pagePart';
  }

  Future<void> _openDetail(BuildContext context, ComicSummary summary) async {
    try {
      final repository = await resolveRepository();
      if (!context.mounted) return;
      if (repository == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.ui('该漫画源已移除，请重新导入后查看'))));
        return;
      }
      await openComicDetail(context, repository: repository, comic: summary);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.uiField('加载失败', e)),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 16),
        ),
      );
    }
  }

  Future<void> _resumeChapter(BuildContext context) async {
    try {
      final repository = await resolveRepository();
      if (!context.mounted) return;
      if (repository == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.ui('该漫画源已移除，请重新导入后查看'))));
        return;
      }
      final detail = await repository.detail(entry.comicId);
      final groupId =
          detail.groups.containsKey(entry.groupId)
              ? entry.groupId
              : (detail.groups.isNotEmpty
                  ? detail.groups.keys.first
                  : 'default');
      final chapters = await repository.catalogForResume(
        entry.comicId,
        chapterId: entry.chapterId,
        group: groupId,
        isStillCurrent:
            () => context.mounted && ModalRoute.of(context)?.isCurrent != false,
      );
      if (!context.mounted) return;
      await openComicReader(
        context,
        repository: repository,
        detail: detail,
        chapterId: entry.chapterId,
        initialPageIndex: entry.safePageIndex,
        chapters: chapters,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.uiField('加载失败', e)),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(bottom: 16),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat('yyyy-MM-dd HH:mm');
    final capsuleLabel = _capsuleLabel(context);
    final resolvedSourceLabel =
        (sourceLabel != null && sourceLabel!.isNotEmpty)
            ? sourceLabel!
            : entry.site.displayName;
    final summary = ComicSummary(
      site: entry.site,
      pathWord: entry.comicId,
      title: entry.comicTitle,
      coverUrl: entry.coverUrl,
    );

    return IosSolidCard(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      clipBehavior: usesMaterialYou ? Clip.antiAlias : Clip.none,
      pressFeedback: true,
      child: InkWell(
        onTap: () => unawaited(_openDetail(context, summary)),
        onLongPress: () {
          showAdaptiveDialog<void>(
            context: context,
            builder:
                (dialogContext) => AlertDialog.adaptive(
                  title: Text(context.ui('删除历史记录')),
                  content: Text(
                    context.uiFormat('确定要删除《{0}》的阅读历史吗？', [
                      entry.comicTitle,
                    ]),
                  ),
                  actions: [
                    AppButton.text(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: Text(context.ui('取消')),
                    ),
                    AppButton.text(
                      onPressed: () async {
                        Navigator.pop(dialogContext);
                        await onDelete();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.ui('已删除阅读历史')),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        }
                      },
                      child: Text(context.ui('确定')),
                    ),
                  ],
                ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 80,
                height: 120,
                child: ComicCoverImage(
                  url: entry.coverUrl,
                  config: ComicSourceConfig.forSite(entry.site),
                  borderRadius: BorderRadius.circular(
                    usesMaterialYou ? materialInnerRadius : 4,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.comicTitle,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.uiField(context.ui('来源'), resolvedSourceLabel),
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.uiField(
                        context.ui('最后阅读'),
                        dateFormat.format(entry.updatedAt.toLocal()),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (usesAppleGlass)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: IosAccentPillButton(
                          key: ValueKey(
                            'comic-history-chapter-capsule-${entry.comicId}',
                          ),
                          label: capsuleLabel,
                          minHeight: 36,
                          fontSize: 14,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          semanticsLabel: '继续阅读：$capsuleLabel',
                          onPressed: () => unawaited(_resumeChapter(context)),
                        ),
                      )
                    else if (usesMaterialYou)
                      Material(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => unawaited(_resumeChapter(context)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.play_arrow_rounded,
                                  size: 18,
                                  color: colorScheme.onSecondaryContainer,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${context.ui('继续阅读')} - $capsuleLabel',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: colorScheme.onSecondaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      InkWell(
                        onTap: () => unawaited(_resumeChapter(context)),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer.withValues(
                              alpha: 0.3,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: RichText(
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            text: TextSpan(
                              children: [
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Icon(
                                    Icons.book,
                                    size: 16,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                const TextSpan(text: ' '),
                                TextSpan(
                                  text: '${context.ui('继续阅读')} - $capsuleLabel',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dedicated standalone CopyManga bookshelf route when pushed directly.
class ComicBookshelfPage extends StatelessWidget {
  const ComicBookshelfPage({super.key, required this.repository});
  final ComicRepository repository;

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return IosTopBarScaffold(
      appBar: AppBar(
        title: Text(context.ui('漫画书架')),
        automaticallyImplyLeading: !apple,
        leadingWidth: apple ? 60 : null,
        leading:
            apple
                ? Padding(
                  padding: const EdgeInsetsDirectional.only(start: 16),
                  child: Center(
                    child: IosReaderBackButton(
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ),
                )
                : null,
      ),
      body: ComicBookshelfView(repository: repository),
    );
  }
}
