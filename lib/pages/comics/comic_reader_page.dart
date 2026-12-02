import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/comics/comic_reader_view.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';

class ComicReaderPage extends StatefulWidget {
  const ComicReaderPage({
    super.key,
    required this.repository,
    required this.detail,
    required this.initialChapterId,
    this.initialPageIndex = 0,
    this.chapters = const [],
  });

  final ComicRepository repository;
  final ComicDetail detail;
  final String initialChapterId;
  final int initialPageIndex;
  final List<ComicChapter> chapters;

  @override
  State<ComicReaderPage> createState() => _ComicReaderPageState();
}

class _ComicReaderPageState extends State<ComicReaderPage> {
  late final ComicReaderCubit _cubit;
  final _readerViewKey = GlobalKey<ComicReaderViewState>();
  bool _menuVisible = true;

  @override
  void initState() {
    super.initState();
    _cubit = ComicReaderCubit(
      repository: widget.repository,
      detail: widget.detail,
      initialChapterId: widget.initialChapterId,
      initialPageIndex: widget.initialPageIndex,
      chaptersFallback: widget.chapters,
      onProgressSaved: ComicWorkspaceController.instance.notifyLibraryChanged,
    )..loadChapter();
  }

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
  }

  void _toggleMenu() {
    setState(() => _menuVisible = !_menuVisible);
  }

  Future<void> _openCatalog(ComicReaderState state) async {
    final chapters = widget.chapters;
    if (chapters.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前分组目录尚未加载')),
      );
      return;
    }
    final settings = ComicWorkspaceController.instance.readerSettings.value;
    final picked = await showComicChapterPickerSheet(
      context,
      chapters: chapters,
      currentChapterId: _cubit.currentChapterId,
      reverseOrder: settings.reverseCatalog,
    );
    if (!mounted || picked == null || picked.id == _cubit.currentChapterId) {
      return;
    }
    await _cubit.loadChapter(chapterId: picked.id, initialPageIndex: 0);
  }

  Future<void> _openSettings() async {
    await showComicReaderSettingsSheet(
      context,
      current: ComicWorkspaceController.instance.readerSettings.value,
      onChanged: ComicWorkspaceController.instance.updateReaderSettings,
    );
  }

  Future<void> _switchTo(String chapterId) async {
    if (chapterId.isEmpty) return;
    await _cubit.loadChapter(chapterId: chapterId, initialPageIndex: 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocProvider.value(
      value: _cubit,
      child: ValueListenableBuilder<ComicReaderSettings>(
        valueListenable: ComicWorkspaceController.instance.readerSettings,
        builder: (context, readerSettings, _) {
          return BlocBuilder<ComicReaderCubit, ComicReaderState>(
            builder: (context, state) {
              final content = state.content;
              final title =
                  content?.chapter.name.isNotEmpty == true
                      ? content!.chapter.name
                      : widget.detail.comic.title;
              final pageLabel =
                  content == null || content.pages.isEmpty
                      ? '准备中'
                      : '第 ${state.pageIndex + 1} / ${content.pages.length} 页';
              final prevId = _cubit.resolvePrevChapterId();
              final nextId = _cubit.resolveNextChapterId();

              return Scaffold(
                backgroundColor:
                    theme.brightness == Brightness.dark
                        ? Colors.black
                        : theme.colorScheme.surface,
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (state.loading)
                      Center(
                        child:
                            usesAppleGlass
                                ? const CupertinoActivityIndicator()
                                : const CircularProgressIndicator(),
                      )
                    else if (state.error != null)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: SourceAccessRecoveryCard(
                            error: state.error,
                            broker: widget.repository.verification,
                            fallbackWebsiteUrl:
                                '${widget.repository.config.webBase}/h5/details/comic/${Uri.encodeComponent(widget.detail.comic.pathWord)}',
                            onRetry: () => _cubit.loadChapter(refresh: true),
                          ),
                        ),
                      )
                    else if (content != null)
                      ComicReaderView(
                        key: _readerViewKey,
                        content: content,
                        pageStates: state.pages,
                        currentPage: state.pageIndex,
                        mode: readerSettings.mode,
                        broker: widget.repository.verification,
                        hasPreviousChapter: prevId.isNotEmpty,
                        hasNextChapter: nextId.isNotEmpty,
                        onPageChanged: (index) => unawaited(_cubit.setPageIndex(index)),
                        onRetryPage:
                            (index) =>
                                _cubit.loadImagePage(index, forceRefresh: true),
                        onToggleMenu: _toggleMenu,
                        onPreviousChapter: () => unawaited(_switchTo(prevId)),
                        onNextChapter: () => unawaited(_switchTo(nextId)),
                      ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ReaderMenuMotion(
                        visible: _menuVisible,
                        fromBottom: false,
                        child: ComicReaderTopBar(
                          title: title,
                          pageLabel: pageLabel,
                          onBack: () => Navigator.maybePop(context),
                          onCatalog: () => unawaited(_openCatalog(state)),
                          onSettings: () => unawaited(_openSettings()),
                          onRetryChapter:
                              () => unawaited(
                                _cubit.loadChapter(
                                  initialPageIndex: state.pageIndex,
                                  refresh: true,
                                ),
                              ),
                        ),
                      ),
                    ),
                    if (content != null)
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: ReaderMenuMotion(
                          visible: _menuVisible,
                          fromBottom: true,
                          child: ComicReaderBottomBar(
                            pageIndex: state.pageIndex,
                            pageCount: content.pages.length,
                            revision: content.chapter.id,
                            mode: readerSettings.mode,
                            hasPreviousChapter: prevId.isNotEmpty,
                            hasNextChapter: nextId.isNotEmpty,
                            onSeekPage: (target) {
                              _readerViewKey.currentState?.jumpToPage(target);
                              unawaited(_cubit.setPageIndex(target));
                            },
                            onPreviousChapter:
                                () => unawaited(_switchTo(prevId)),
                            onNextChapter: () => unawaited(_switchTo(nextId)),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
