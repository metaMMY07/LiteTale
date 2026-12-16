import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_comments_cubit.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_draggable_sheet.dart';
import 'package:wild/widgets/source_access_recovery.dart';

Map<String, Object?> _nativeCommentsConfiguration(
  BuildContext context, {
  required ComicCommentsCubit cubit,
  required ComicCommentsState state,
  required String chapterName,
}) {
  final theme = Theme.of(context);
  final dark = comicReaderBarBrightness(context) == Brightness.dark;
  final accent = theme.colorScheme.primary.toARGB32();
  final title = '$chapterName · 评论${state.total == null ? '' : ' ${state.total}'}';

  final commentRows = <Map<String, Object?>>[
    for (final comment in state.items)
      {
        'id': 'comment:${comment.key}',
        'kind': 'comment',
        'title': comment.userName.isEmpty ? '读者' : comment.userName,
        'description': comment.createdAt,
        'value': comment.text,
      },
  ];

  final footerRows = <Map<String, Object?>>[];
  if (state.error != null) {
    final issue = sourceAccessIssueOf(state.error);
    final message =
        issue != null && issue.message.isNotEmpty
            ? issue.message
            : '评论加载失败：${state.error}';
    footerRows.add({
      'id': 'comments-error',
      'kind': 'message',
      'title': message,
      'value': false,
    });
    if (issue != null && issue.kind != SourceAccessKind.rateLimited) {
      footerRows.add({
        'id': 'verify',
        'kind': 'action',
        'icon': 'checkmark.shield',
        'title': '原站验证',
      });
    }
    footerRows.add({
      'id': 'retry',
      'kind': 'action',
      'stayOpen': true,
      'title': '重试',
    });
  } else if (state.loading) {
    footerRows.add({
      'id': 'comments-loading',
      'kind': 'message',
      'title': '加载中…',
      'value': true,
    });
  } else if (state.items.isEmpty) {
    footerRows.add({
      'id': 'comments-empty',
      'kind': 'message',
      'title': '这一话还没有评论',
      'value': false,
    });
  } else if (state.hasMore) {
    footerRows.add({
      'id': 'more',
      'kind': 'action',
      'stayOpen': true,
      'title': '加载更多评论',
    });
  }

  return {
    'title': title,
    'dark': dark,
    'accent': accent,
    'sections': [
      if (commentRows.isNotEmpty) {'title': '', 'rows': commentRows},
      if (footerRows.isNotEmpty) {'title': '', 'rows': footerRows},
    ],
  };
}

Future<void> showComicChapterComments(
  BuildContext context, {
  required ComicCommentsCubit cubit,
  required String chapterName,
}) async {
  if (usesAppleGlass && await AppleReaderPanel.available) {
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;
    Map<String, Object?> buildConfig(ComicCommentsState state) =>
        _nativeCommentsConfiguration(
          context,
          cubit: cubit,
          state: state,
          chapterName: chapterName,
        );
    final selection = await AppleReaderPanel.show(
      context,
      configuration: () => buildConfig(cubit.state),
      updates: cubit.stream
          .where((_) => context.mounted)
          .map(buildConfig),
      onChange: (event) async {
        final id = event['id'];
        if (id == 'more') {
          await cubit.load();
        } else if (id == 'retry') {
          await cubit.load(refresh: cubit.state.items.isEmpty);
        }
        if (!context.mounted) return const <String, Object?>{};
        return {'configuration': buildConfig(cubit.state)};
      },
    );
    if (selection?['id'] == 'verify' && context.mounted) {
      final issue = sourceAccessIssueOf(cubit.state.error);
      if (issue != null) {
        final verified = await cubit.repository.verification.verify(issue);
        if (verified && context.mounted) {
          await cubit.load(refresh: cubit.state.items.isEmpty);
        }
      }
    }
    return;
  }

  if (!context.mounted) return;
  Widget sheet(BuildContext context) {
    final apple = usesAppleGlass;
    final sheetSize = MediaQuery.sizeOf(context).height < 500 ? .85 : .55;
    final panelBrightness = comicReaderBarBrightness(context);
    final background =
        apple
            ? IosSystemColors.color('background', panelBrightness)
            : Theme.of(context).scaffoldBackgroundColor;
    return Material(
      type: MaterialType.transparency,
      child: ReaderDraggableSheet(
        handleKey: const ValueKey('comic-comments-handle'),
        initialChildSize: sheetSize,
        snapToPages: Theme.of(context).platform == TargetPlatform.android,
        builder:
            (context, scroll, handle) => ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              child: ColoredBox(
                color: background,
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      handle,
                      Expanded(
                        child: ComicChapterCommentsPanel(
                          cubit: cubit,
                          chapterName: chapterName,
                          scrollController: scroll,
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

  if (usesAppleGlass) {
    await showCupertinoModalPopup<void>(
      context: context,
      useRootNavigator: false,
      builder: sheet,
    );
  } else {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      enableDrag: false,
      useSafeArea: true,
      builder: sheet,
    );
  }
}

/// Embedded in a bounded sheet; the reader stays at its current page.
class ComicChapterCommentsPanel extends StatelessWidget {
  const ComicChapterCommentsPanel({
    super.key,
    required this.cubit,
    required this.chapterName,
    this.scrollController,
  });
  final ComicCommentsCubit cubit;
  final String chapterName;
  final ScrollController? scrollController;

  Widget _buildFooter(BuildContext context, ComicCommentsState state) {
    if (state.error != null) {
      return SourceAccessRecoveryCard(
        error: state.error,
        broker: cubit.repository.verification,
        fallbackWebsiteUrl:
            '${cubit.repository.config.webBase}/h5/details/comic/${Uri.encodeComponent(cubit.comicId)}',
        onRetry: () => cubit.load(refresh: state.items.isEmpty),
      );
    }
    if (state.loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: AppLoadingIndicator()),
      );
    }
    if (state.items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: AppEmptyState(
          icon: Icons.chat_bubble_outline_rounded,
          message: '这一话还没有评论',
        ),
      );
    }
    return state.hasMore
        ? Center(
          child: AppButton.text(
            onPressed: () => cubit.load(),
            child: const Text('加载更多评论'),
          ),
        )
        : const SizedBox(height: 8);
  }

  Widget _buildCommentContent(
    BuildContext context, {
    required ComicChapterComment comment,
    required ColorScheme colors,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                comment.userName.isEmpty ? '读者' : comment.userName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            if (comment.createdAt.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                comment.createdAt,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        SelectableText(comment.text),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ComicCommentsCubit, ComicCommentsState>(
        bloc: cubit,
        builder: (context, state) {
          final colors = Theme.of(context).colorScheme;
          final apple = usesAppleGlass;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$chapterName · 评论${state.total == null ? '' : ' ${state.total}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (apple)
                      IconButton(
                        key: const ValueKey('comic-comments-close'),
                        tooltip: '关闭评论',
                        onPressed: () => Navigator.maybePop(context),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 44,
                          height: 44,
                        ),
                        style: IconButton.styleFrom(
                          fixedSize: const Size.square(44),
                          minimumSize: const Size.square(44),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: EdgeInsets.zero,
                        ),
                        icon: Container(
                          width: 36,
                          height: 36,
                          decoration: ShapeDecoration(
                            color: colors.surface,
                            shape: CircleBorder(
                              side: iosHairlineBorderSide(context),
                            ),
                          ),
                          child: Icon(
                            CupertinoIcons.xmark,
                            size: 18,
                            color: colors.onSurface,
                          ),
                        ),
                      )
                    else
                      AppIconButton(
                        key: const ValueKey('comic-comments-close'),
                        tooltip: '关闭评论',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.maybePop(context),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: RefreshIndicator.adaptive(
                    onRefresh: () => cubit.load(refresh: true),
                    child:
                        apple
                            ? ListView(
                              controller: scrollController,
                              primary: false,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                16,
                                4,
                                16,
                                16 + MediaQuery.paddingOf(context).bottom,
                              ),
                              children: [
                                if (state.items.isNotEmpty)
                                  IosGroupedCardSurface(
                                    key: const ValueKey(
                                      'comic-comments-ios-group',
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        for (
                                          var i = 0;
                                          i < state.items.length;
                                          i++
                                        ) ...[
                                          if (i > 0)
                                            iosGroupedDivider(
                                              context,
                                              indent:
                                                  const EdgeInsetsDirectional.only(
                                                    start: 16,
                                                  ),
                                            ),
                                          KeyedSubtree(
                                            key: ValueKey(
                                              'chapter-comment:${state.items[i].key}',
                                            ),
                                            child: _buildCommentContent(
                                              context,
                                              comment: state.items[i],
                                              colors: colors,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 12),
                                _buildFooter(context, state),
                              ],
                            )
                            : ListView.builder(
                              controller: scrollController,
                              primary: false,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                16,
                                4,
                                16,
                                16 + MediaQuery.paddingOf(context).bottom,
                              ),
                              itemCount: state.items.length + 1,
                              itemBuilder: (context, index) {
                                if (index == state.items.length) {
                                  return _buildFooter(context, state);
                                }
                                final comment = state.items[index];
                                return IosSolidCard(
                                  key: ValueKey(
                                    'chapter-comment:${comment.key}',
                                  ),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: _buildCommentContent(
                                    context,
                                    comment: comment,
                                    colors: colors,
                                  ),
                                );
                              },
                            ),
                  ),
                ),
              ),
            ],
          );
        },
      );
}
