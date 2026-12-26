import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:flutter/material.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/pages/novel/novel_download_cubit.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/pages/novel/novel_download_info_page.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as w8;
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';

class NovelDownloadPage extends StatelessWidget {
  const NovelDownloadPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => NovelDownloadCubit()..loadDownloads(),
      child: const _NovelDownloadContent(),
    );
  }
}

class _NovelDownloadContent extends StatelessWidget {
  const _NovelDownloadContent();

  @override
  Widget build(BuildContext context) {
    return IosTopBarScaffold(
      appBar:
          usesAppleGlass
              ? settingsAppBar(
                context,
                context.ui('离线下载'),
                actions: [
                  AppIconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: context.ui('重置失败下载'),
                    onPressed: () async {
                      try {
                        await w8.resetFailDownloads();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.ui('已重置所有失败的下载')),
                              duration: Duration(seconds: 2),
                            ),
                          );
                          context.read<NovelDownloadCubit>().loadDownloads();
                        }
                      } catch (e, s) {
                        debugPrint('reset fail downloads error: $e, $s');
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.uiField('重置失败', e)),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
              )
              : AppBar(
                title: Text(
                  usesMaterialYou ? context.ui('离线下载') : context.ui('下载'),
                ),
                actions: [
                  AppIconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: context.ui('重置失败下载'),
                    onPressed: () async {
                      try {
                        await w8.resetFailDownloads();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.ui('已重置所有失败的下载')),
                              duration: Duration(seconds: 2),
                            ),
                          );
                          // 刷新下载列表
                          context.read<NovelDownloadCubit>().loadDownloads();
                        }
                      } catch (e, s) {
                        debugPrint('reset fail downloads error: $e, $s');
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.uiField('重置失败', e)),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
      body: BlocBuilder<NovelDownloadCubit, NovelDownloadState>(
        builder: (pageContext, state) {
          if (state.isLoading) {
            return const CenteredLoadingIndicator();
          }

          if (state.error != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(state.error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    usesMaterialYou
                        ? AppButton.tonal(
                          onPressed: () {
                            pageContext
                                .read<NovelDownloadCubit>()
                                .loadDownloads();
                          },
                          child: Text(context.ui('重试')),
                        )
                        : AppButton.elevated(
                          onPressed: () {
                            pageContext
                                .read<NovelDownloadCubit>()
                                .loadDownloads();
                          },
                          child: Text(context.ui('重试')),
                        ),
                  ],
                ),
              ),
            );
          }

          if (state.downloads.isEmpty) {
            return AppEmptyState(
              icon: Icons.download_for_offline_outlined,
              message: context.ui('暂无下载内容'),
            );
          }

          return LeftAlignedListView.builder(
            topInset: 8,
            bottomInset: 16,
            itemCount: state.downloads.length,
            itemBuilder: (context, index) {
              final download = state.downloads[index];
              final theme = Theme.of(context);
              final colors = theme.colorScheme;
              final coverRadius = BorderRadius.circular(
                usesMaterialYou ? materialInnerRadius : 8,
              );
              final statusPalette = _statusPalette(
                colors,
                download.downloadStatus,
              );
              final row = InkWell(
                onTap: () async {
                  await pushAndWaitForPageExit(
                    pageContext,
                    HorizontalCoverPageRoute<void>(
                      builder:
                          (context) =>
                              NovelDownloadInfoPage(novelId: download.novelId),
                    ),
                  );
                  if (pageContext.mounted) {
                    await pageContext.read<NovelDownloadCubit>().loadDownloads(
                      keepVisible: true,
                    );
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: coverRadius,
                        child: BookCoverImage(
                          url: download.coverUrl,
                          source: sourceOf(download.novelId),
                          width: 80,
                          height: 120,
                          fit: BoxFit.cover,
                          borderRadius: coverRadius,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              download.novelName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              download.author,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  Icons.book_outlined,
                                  size: 16,
                                  color: colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  context.uiFormat('{0}/{1} 章节', [
                                    download.downloadChapterCount,
                                    download.chooseChapterCount,
                                  ]),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: ShapeDecoration(
                                color: statusPalette.bg,
                                shape: const StadiumBorder(),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    statusPalette.icon,
                                    size: 14,
                                    color: statusPalette.fg,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _getStatusText(download.downloadStatus),
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(color: statusPalette.fg),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              );
              const margin = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
              return IosSolidCard(
                margin: margin,
                clipBehavior: Clip.antiAlias,
                pressFeedback: true,
                child: row,
              );
            },
          );
        },
      ),
    );
  }

  ({Color bg, Color fg, IconData icon}) _statusPalette(
    ColorScheme colors,
    int status,
  ) {
    return switch (status) {
      0 => (
        bg: colors.secondaryContainer,
        fg: colors.onSecondaryContainer,
        icon: Icons.schedule_rounded,
      ),
      1 => (
        bg: colors.primaryContainer,
        fg: colors.onPrimaryContainer,
        icon: Icons.check_circle_outline_rounded,
      ),
      2 => (
        bg: colors.errorContainer,
        fg: colors.onErrorContainer,
        icon: Icons.error_outline_rounded,
      ),
      3 => (
        bg: colors.tertiaryContainer,
        fg: colors.onTertiaryContainer,
        icon: Icons.delete_outline_rounded,
      ),
      _ => (
        bg: colors.surfaceContainerHighest,
        fg: colors.onSurfaceVariant,
        icon: Icons.help_outline_rounded,
      ),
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
