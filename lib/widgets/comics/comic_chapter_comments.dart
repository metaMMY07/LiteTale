import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/cubits/comics/comic_comments_cubit.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_draggable_sheet.dart';
import 'package:wild/widgets/source_access_recovery.dart';

Future<void> showComicChapterComments(
  BuildContext context, {
  required ComicCommentsCubit cubit,
  required String chapterName,
}) async {
  Widget sheet(BuildContext context) => Material(
    color: Colors.transparent,
    child: ReaderDraggableSheet(
      handleKey: const ValueKey('comic-comments-handle'),
      initialChildSize: .55,
      snapToPages: Theme.of(context).platform == TargetPlatform.android,
      builder:
          (context, scroll, handle) => ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Column(
                children: [
                  handle,
                  ComicChapterCommentsPanel(
                    cubit: cubit,
                    chapterName: chapterName,
                    scrollController: scroll,
                  ),
                ],
              ),
            ),
          ),
    ),
  );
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

  @override
  Widget build(BuildContext context) => Expanded(
    child: BlocBuilder<ComicCommentsCubit, ComicCommentsState>(
      bloc: cubit,
      builder: (context, state) {
        final colors = Theme.of(context).colorScheme;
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
                  if (usesAppleGlass)
                    AppleGlassActions(
                      keepGlassInSheets: true,
                      actions: [
                        AppleGlassAction(
                          id: 'close-comments',
                          label: '关闭评论',
                          symbol: 'xmark',
                          fallbackIcon: CupertinoIcons.xmark,
                          onPressed: () => Navigator.maybePop(context),
                        ),
                      ],
                    )
                  else
                    AppIconButton(
                      tooltip: '关闭评论',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator.adaptive(
                onRefresh: () => cubit.load(refresh: true),
                child: ListView.builder(
                  controller: scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    16 + MediaQuery.paddingOf(context).bottom,
                  ),
                  itemCount: state.items.length + 1,
                  itemBuilder: (context, index) {
                    if (index == state.items.length) {
                      if (state.error != null) {
                        return SourceAccessRecoveryCard(
                          error: state.error,
                          broker: cubit.repository.verification,
                          fallbackWebsiteUrl:
                              '${cubit.repository.config.webBase}/h5/details/comic/${Uri.encodeComponent(cubit.comicId)}',
                          onRetry:
                              () => cubit.load(refresh: state.items.isEmpty),
                        );
                      }
                      if (state.loading) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child:
                                usesAppleGlass
                                    ? const CupertinoActivityIndicator()
                                    : const CircularProgressIndicator(),
                          ),
                        );
                      }
                      if (state.items.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: Text('这一话还没有评论')),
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
                    final comment = state.items[index];
                    return IosSolidCard(
                      key: ValueKey('chapter-comment:${comment.key}'),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              comment.userName.isEmpty
                                  ? '读者'
                                  : comment.userName,
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            if (comment.createdAt.isNotEmpty)
                              Text(
                                comment.createdAt,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.onSurfaceVariant),
                              ),
                            const SizedBox(height: 6),
                            SelectableText(comment.text),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
