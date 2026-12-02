import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';

import 'comic_routes.dart';

/// Displays the user's CopyManga local bookshelf bookmarks plus optional remote
/// cloud shelf sync triggered strictly by explicit user action.
class ComicBookshelfView extends StatefulWidget {
  const ComicBookshelfView({super.key, required this.repository});

  final ComicRepository repository;

  @override
  State<ComicBookshelfView> createState() => _ComicBookshelfViewState();
}

class _ComicBookshelfViewState extends State<ComicBookshelfView> {
  bool _showRemote = false;
  bool _loadingRemote = false;
  ComicRemoteShelfPage? _remotePage;
  Object? _remoteError;

  Future<void> _loadRemote() async {
    if (_loadingRemote) return;
    setState(() {
      _loadingRemote = true;
      _remoteError = null;
    });
    try {
      final page = await widget.repository.remoteShelf();
      if (mounted) setState(() => _remotePage = page);
    } catch (e) {
      if (mounted) setState(() => _remoteError = e);
    } finally {
      if (mounted) setState(() => _loadingRemote = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return ValueListenableBuilder<int>(
      valueListenable: ComicWorkspaceController.instance.libraryRevision,
      builder: (context, _, _) {
        final local = widget.repository.bookmarks;
        final loggedIn = widget.repository.account.isLoggedIn;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('本地漫画书架')),
                      ButtonSegment(value: true, label: Text('远端书架')),
                    ],
                    selected: {_showRemote},
                    onSelectionChanged: (s) {
                      final remote = s.first;
                      setState(() => _showRemote = remote);
                      if (remote && _remotePage == null) {
                        unawaited(_loadRemote());
                      }
                    },
                  ),
                  const Spacer(),
                  if (_showRemote)
                    IconButton(
                      tooltip: '刷新远端书架',
                      onPressed: _loadingRemote ? null : _loadRemote,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                ],
              ),
            ),
            Expanded(
              child:
                  _showRemote
                      ? _buildRemoteBody(context, loggedIn, apple)
                      : _buildLocalBody(context, local),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLocalBody(BuildContext context, List<ComicBookmark> local) {
    if (local.isEmpty) {
      return const Center(child: Text('暂无收藏的漫画'));
    }
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            12,
            4,
            12,
            24 + IosDockInsets.bottomOf(context),
          ),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final item = local[index].comic;
                return ComicCoverCard(
                  comic: item,
                  onTap:
                      (heroTag) => openComicDetail(
                        context,
                        repository: widget.repository,
                        comic: item,
                        heroTag: heroTag,
                      ),
                  onLongPress: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder:
                          (c) => AlertDialog(
                            title: const Text('移除收藏'),
                            content: Text('确定从本地漫画书架移除《${item.title}》吗？'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: const Text('取消'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('移除'),
                              ),
                            ],
                          ),
                    );
                    if (confirm == true) {
                      await widget.repository.removeBookmark(item.pathWord);
                      ComicWorkspaceController.instance.notifyLibraryChanged();
                    }
                  },
                );
              },
              childCount: local.length,
            ),
            gridDelegate: const BookGridDelegate(
              preferredCardWidth: 160,
              crossAxisSpacing: 10,
              mainAxisSpacing: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRemoteBody(BuildContext context, bool loggedIn, bool apple) {
    if (!loggedIn) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('远端拷贝书架需要先登录拷贝漫画账号'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed:
                    () => openComicAccountPage(
                      context,
                      repository: widget.repository,
                    ),
                child: const Text('前往登录'),
              ),
            ],
          ),
        ),
      );
    }
    if (_loadingRemote && _remotePage == null) {
      return Center(
        child:
            apple
                ? const CupertinoActivityIndicator()
                : const CircularProgressIndicator(),
      );
    }
    if (_remoteError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SourceAccessRecoveryCard(
            error: _remoteError,
            broker: widget.repository.verification,
            onRetry: _loadRemote,
          ),
        ),
      );
    }
    final items = _remotePage?.items ?? const <ComicSummary>[];
    if (items.isEmpty) {
      return const Center(child: Text('远端书架暂无收藏'));
    }
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            12,
            4,
            12,
            24 + IosDockInsets.bottomOf(context),
          ),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final item = items[index];
                return ComicCoverCard(
                  comic: item,
                  onTap:
                      (heroTag) => openComicDetail(
                        context,
                        repository: widget.repository,
                        comic: item,
                        heroTag: heroTag,
                      ),
                );
              },
              childCount: items.length,
            ),
            gridDelegate: const BookGridDelegate(
              preferredCardWidth: 160,
              crossAxisSpacing: 10,
              mainAxisSpacing: 12,
            ),
          ),
        ),
      ],
    );
  }
}

/// Independent CopyManga reading history view (separate from novel/EPUB history).
class ComicHistoryView extends StatelessWidget {
  const ComicHistoryView({super.key, required this.repository});

  final ComicRepository repository;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ComicWorkspaceController.instance.libraryRevision,
      builder: (context, _, _) {
        final history = repository.history;
        if (history.isEmpty) {
          return const Center(child: Text('暂无漫画阅读历史'));
        }
        return ListView.builder(
          padding: EdgeInsets.fromLTRB(
            12,
            8,
            12,
            24 + IosDockInsets.bottomOf(context),
          ),
          itemCount: history.length,
          itemBuilder: (context, index) {
            final entry = history[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: SizedBox(
                  width: 48,
                  height: 64,
                  child: ComicCoverImage(
                    url: entry.coverUrl,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                title: Text(entry.comicTitle),
                subtitle: Text(
                  '${entry.chapterName} · 第 ${entry.safePageIndex + 1} / ${entry.pageCount > 0 ? entry.pageCount : 1} 页',
                ),
                trailing: IconButton(
                  tooltip: '删除记录',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  onPressed: () async {
                    await repository.removeHistory(entry.comicId);
                    ComicWorkspaceController.instance.notifyLibraryChanged();
                  },
                ),
                onTap:
                    () => openComicDetail(
                      context,
                      repository: repository,
                      comic: ComicSummary(
                        site: entry.site,
                        pathWord: entry.comicId,
                        title: entry.comicTitle,
                        coverUrl: entry.coverUrl,
                      ),
                    ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Dedicated standalone CopyManga bookshelf/history routes when pushed directly.
class ComicBookshelfPage extends StatelessWidget {
  const ComicBookshelfPage({super.key, required this.repository});
  final ComicRepository repository;

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return IosTopBarScaffold(
      appBar: AppBar(
        title: const Text('漫画书架'),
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
