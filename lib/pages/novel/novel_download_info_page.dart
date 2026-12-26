import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:flutter/material.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/pages/novel/novel_download_info_cubit.dart';
import 'package:wild/pages/novel/reader_route.dart';
import 'package:wild/services/reading_progress.dart';
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:wild/theme/app_fonts.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';

class NovelDownloadInfoPage extends StatelessWidget {
  final String novelId;

  const NovelDownloadInfoPage({super.key, required this.novelId});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => NovelDownloadInfoCubit(novelId)..load(),
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.ui('下载详情')),
          actions: [
            BlocBuilder<NovelDownloadInfoCubit, NovelDownloadInfoState>(
              builder: (context, state) {
                if (state is! NovelDownloadInfoLoaded) {
                  return const SizedBox.shrink();
                }
                return AppIconButton(
                  tooltip: context.ui('删除下载'),
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () async {
                    final confirmed = await showAdaptiveDialog<bool>(
                      context: context,
                      builder:
                          (context) => AlertDialog.adaptive(
                            title: Text(context.ui('确认删除')),
                            content: Text(context.ui('确定要删除这本小说的下载内容吗？')),
                            actions: [
                              AppButton.text(
                                onPressed: () => Navigator.pop(context, false),
                                child: Text(context.ui('取消')),
                              ),
                              AppButton.text(
                                onPressed: () => Navigator.pop(context, true),
                                child: Text(context.ui('删除')),
                              ),
                            ],
                          ),
                    );
                    if (confirmed == true && context.mounted) {
                      await context
                          .read<NovelDownloadInfoCubit>()
                          .deleteDownload();
                      if (context.mounted) {
                        Navigator.pop(context);
                      }
                    }
                  },
                );
              },
            ),
          ],
        ),
        body: BlocBuilder<NovelDownloadInfoCubit, NovelDownloadInfoState>(
          builder: (context, state) {
            if (state is NovelDownloadInfoLoading) {
              return const CenteredLoadingIndicator();
            }
            if (state is NovelDownloadInfoError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(state.message, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      usesMaterialYou
                          ? AppButton.tonal(
                            onPressed: () {
                              context.read<NovelDownloadInfoCubit>().load();
                            },
                            child: Text(context.ui('重试')),
                          )
                          : AppButton.elevated(
                            onPressed: () {
                              context.read<NovelDownloadInfoCubit>().load();
                            },
                            child: Text(context.ui('重试')),
                          ),
                    ],
                  ),
                ),
              );
            }
            if (state is NovelDownloadInfoLoaded) {
              return _NovelDownloadInfoContent(
                download: state.download.novelDownload,
                volumes: state.volumes,
                readingHistory: state.readingHistory,
              );
            }
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}

class _NovelDownloadInfoContent extends StatelessWidget {
  final NovelDownload download;
  final List<Volume> volumes;
  final ReadingHistory? readingHistory;

  const _NovelDownloadInfoContent({
    required this.download,
    required this.volumes,
    this.readingHistory,
  });

  Future<void> _navigateToReader(
    BuildContext context,
    String novelId,
    String chapterId,
    String title,
  ) async {
    final currentState = context.read<NovelDownloadInfoCubit>().state;
    if (currentState is! NovelDownloadInfoLoaded) return;

    // 获取阅读历史中的页码
    int? initialPage;
    if (currentState.readingHistory != null &&
        currentState.readingHistory!.chapterId == chapterId) {
      initialPage = currentState.readingHistory!.progressPage;
    }

    final cubit = context.read<NovelDownloadInfoCubit>();
    var listened = false;
    await pushNovelReader(
      context,
      RouteSettings(
        name: novelReaderRouteName,
        arguments: {
          'novelId': novelId,
          'chapterId': chapterId,
          'title': title,
          'volumes': volumes,
          'forcePaged': true,
          'novelInfo': NovelInfo(
            title: download.novelName,
            author: download.author,
            status: download.status,
            imgUrl: download.coverUrl,
            introduce: download.introduce,
            finUpdate: download.finUpdate,
            isAnimated: download.isAnimated,
            tags: download.tags.split(','),
            trending: download.trending,
            heat: '',
          ),
          'initialPage': initialPage,
          if (initialPage == scrollReaderProgressPage)
            'initialTextOffset': currentState.readingHistory!.progress,
        },
      ),
      onListeningPosition: (progress) {
        listened = true;
        cubit.acceptListeningPosition(progress);
      },
    );
    if (context.mounted && !listened) await cubit.loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    return LeftAlignedCustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _NovelHeader(download: download)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child:
                usesMaterialYou
                    ? Material(
                      color: materialRaisedSurface(
                        Theme.of(context).colorScheme,
                      ),
                      borderRadius: BorderRadius.circular(
                        materialControlRadius,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _StatItem(
                              icon: Icons.update_rounded,
                              label: context.ui('更新'),
                              value: download.finUpdate,
                            ),
                            _StatItem(
                              icon: Icons.local_fire_department_rounded,
                              label: context.ui('热度'),
                              value: download.trending,
                            ),
                            _StatItem(
                              icon: Icons.download_done_rounded,
                              label: context.ui('下载进度'),
                              value:
                                  '${download.downloadChapterCount}/${download.chooseChapterCount}',
                            ),
                          ],
                        ),
                      ),
                    )
                    : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _StatItem(
                          icon: Icons.update,
                          label: context.ui('更新'),
                          value: download.finUpdate,
                        ),
                        _StatItem(
                          icon: Icons.local_fire_department,
                          label: context.ui('热度'),
                          value: download.trending,
                        ),
                        _StatItem(
                          icon: Icons.download,
                          label: context.ui('下载进度'),
                          value:
                              '${download.downloadChapterCount}/${download.chooseChapterCount}',
                        ),
                      ],
                    ),
          ),
        ),
        SliverToBoxAdapter(child: _NovelTags(tags: download.tags.split(','))),
        // 添加继续阅读按钮
        if (readingHistory != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(
                top: 20,
                bottom: 12,
                left: 16,
                right: 16,
              ),
              child:
                  usesMaterialYou
                      ? AppButton.filledIcon(
                        onPressed:
                            () => _navigateToReader(
                              context,
                              readingHistory!.novelId,
                              readingHistory!.chapterId,
                              readingHistory!.novelName,
                            ),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          context.uiFormat('继续阅读 - {0}', [
                            readingHistory!.chapterTitle,
                          ]),
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(double.infinity, 52),
                        ),
                      )
                      : AppButton.elevatedIcon(
                        onPressed:
                            () => _navigateToReader(
                              context,
                              readingHistory!.novelId,
                              readingHistory!.chapterId,
                              readingHistory!.novelName,
                            ),
                        icon: const Icon(Icons.book),
                        label: Text(
                          context.uiFormat('继续阅读 - {0}', [
                            readingHistory!.chapterTitle,
                          ]),
                        ),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 48),
                        ),
                      ),
            ),
          ),
        SliverToBoxAdapter(
          child: _NovelDescription(description: download.introduce),
        ),
        SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            final volume = volumes[index];
            return _VolumeItem(
              volume: volume,
              onChapterTap:
                  (chapter) => _navigateToReader(
                    context,
                    chapter.aid,
                    chapter.cid,
                    chapter.title,
                  ),
            );
          }, childCount: volumes.length),
        ),
      ],
    );
  }
}

class _NovelHeader extends StatelessWidget {
  final NovelDownload download;

  const _NovelHeader({required this.download});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(
              usesMaterialYou ? materialInnerRadius : 8,
            ),
            child: BookCoverImage(
              url: download.coverUrl,
              source: sourceOf(download.novelId),
              width: 120,
              height: 160,
              fit: BoxFit.cover,
              borderRadius: BorderRadius.circular(
                usesMaterialYou ? materialInnerRadius : 8,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  download.novelName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  context.uiField('作者', download.author),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  context.uiField('状态', download.status),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (download.isAnimated)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      context.ui('动画化'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                _buildDownloadStatus(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadStatus(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final palette = _getStatusPalette(colors, download.downloadStatus);
    final statusText = _getStatusText(download.downloadStatus);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: ShapeDecoration(
        color: palette.bg,
        shape: const StadiumBorder(),
      ),
      child: Text(
        statusText,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: palette.fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  ({Color bg, Color fg}) _getStatusPalette(ColorScheme colors, int status) {
    return switch (status) {
      0 => (bg: colors.secondaryContainer, fg: colors.onSecondaryContainer),
      1 => (bg: colors.primaryContainer, fg: colors.onPrimaryContainer),
      2 => (bg: colors.errorContainer, fg: colors.onErrorContainer),
      3 => (bg: colors.tertiaryContainer, fg: colors.onTertiaryContainer),
      _ => (bg: colors.surfaceContainerHighest, fg: colors.onSurfaceVariant),
    };
  }

  String _getStatusText(int status) {
    switch (status) {
      case 0: // DOWNLOAD_STATUS_NOT_DOWNLOAD
        return '等待下载';
      case 1: // DOWNLOAD_STATUS_SUCCESS
        return '下载完成';
      case 2: // DOWNLOAD_STATUS_FAILED
        return '下载失败';
      case 3: // DOWNLOAD_STATUS_DELETING
        return '正在删除';
      default:
        return '未知状态';
    }
  }
}

class _StatItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StatItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 4),
        Text('$label: $value', style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _NovelDescription extends StatelessWidget {
  final String description;

  const _NovelDescription({required this.description});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.ui('简介'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Html(
            data: description,
            style: {
              'body': Style(
                margin: Margins.zero,
                padding: HtmlPaddings.zero,
                fontFamily:
                    Theme.of(context).textTheme.bodyMedium?.fontFamily ??
                    appFontFamily,
                fontSize: FontSize(14),
                color: Theme.of(context).colorScheme.onSurface,
              ),
              'p': Style(margin: Margins.only(bottom: 8)),
              'br': Style(margin: Margins.only(bottom: 8)),
            },
          ),
        ],
      ),
    );
  }
}

class _NovelTags extends StatelessWidget {
  final List<String> tags;

  const _NovelTags({required this.tags});

  @override
  Widget build(BuildContext context) {
    final visible = [
      for (final tag in tags)
        if (tag.trim().isNotEmpty) tag.trim(),
    ];
    if (visible.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children:
            visible.map((tag) {
              return AppChip(
                capsule: usesMaterialYou,
                label: Text(tag),
                backgroundColor:
                    usesMaterialYou
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : Theme.of(context).colorScheme.primaryContainer,
                labelStyle: TextStyle(
                  color:
                      usesMaterialYou
                          ? Theme.of(context).colorScheme.onSecondaryContainer
                          : Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              );
            }).toList(),
      ),
    );
  }
}

class _VolumeItem extends StatelessWidget {
  final Volume volume;
  final Function(Chapter) onChapterTap;

  const _VolumeItem({required this.volume, required this.onChapterTap});

  @override
  Widget build(BuildContext context) {
    return IosSolidCard(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      clipBehavior: usesMaterialYou ? Clip.antiAlias : Clip.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              volume.title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          const Divider(height: 1),
          ...volume.chapters.map((chapter) {
            return InkWell(
              onTap: () => onChapterTap(chapter),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        chapter.title,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
