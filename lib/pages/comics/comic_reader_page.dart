import 'dart:async';

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_reader_cubit.dart';
import 'package:wild/cubits/comics/comic_comments_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/cubits/screen_keep_on.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/comics/comic_reader_view.dart';
import 'package:wild/widgets/comics/comic_chapter_comments.dart';
import 'package:wild/widgets/comics/comic_reading_directory.dart';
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

  final ComicReaderSource repository;
  final ComicDetail detail;
  final String initialChapterId;
  final int initialPageIndex;
  final List<ComicChapter> chapters;

  @override
  State<ComicReaderPage> createState() => _ComicReaderPageState();
}

class _ComicReaderPageState extends State<ComicReaderPage> {
  late final ComicReaderCubit _cubit;
  ComicRepository? get _online =>
      widget.repository is ComicRepository
          ? widget.repository as ComicRepository
          : null;
  final _readerViewKey = GlobalKey<ComicReaderViewState>();
  bool _menuVisible = true;
  bool _bookmarkBusy = false;
  ComicCommentsCubit? _comments;
  StreamSubscription<ComicCommentsState>? _commentsSubscription;

  @override
  void initState() {
    super.initState();
    _online?.retain();
    ComicWorkspaceController.instance.readerSettings.addListener(
      _syncScreenPreference,
    );
    _syncScreenPreference();
    _cubit = ComicReaderCubit(
      repository: widget.repository,
      detail: widget.detail,
      initialChapterId: widget.initialChapterId,
      initialPageIndex: widget.initialPageIndex,
      chaptersFallback: widget.chapters,
      onProgressSaved:
          _online == null
              ? null
              : ComicWorkspaceController.instance.notifyLibraryChanged,
    )..loadChapter();
  }

  @override
  void dispose() {
    ComicWorkspaceController.instance.readerSettings.removeListener(
      _syncScreenPreference,
    );
    unawaited(setKeepScreenUpOnComics(false));
    unawaited(_commentsSubscription?.cancel());
    unawaited(_comments?.close());
    final online = _online;
    unawaited(_cubit.close().whenComplete(() => online?.release()));
    super.dispose();
  }

  void _syncScreenPreference() {
    unawaited(
      setKeepScreenUpOnComics(
        ComicWorkspaceController.instance.readerSettings.value.keepScreenOn,
      ),
    );
  }

  void _toggleMenu() {
    setState(() => _menuVisible = !_menuVisible);
  }

  Future<void> _openCatalog(ComicReaderState state) async {
    final chapters = widget.chapters;
    final bookmarks = widget.repository.pageBookmarks(
      widget.detail.comic.pathWord,
    );
    if (chapters.isEmpty && bookmarks.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.ui('当前分组目录尚未加载'))));
      return;
    }
    final settings = ComicWorkspaceController.instance.readerSettings.value;
    final picked = await showComicReadingDirectory(
      context,
      chapters: chapters,
      bookmarks: bookmarks,
      currentChapterId: _cubit.currentChapterId,
      currentPageIndex: state.pageIndex,
      reverseOrder: settings.reverseCatalog,
    );
    if (!mounted || picked == null) return;
    if (picked.chapterId == _cubit.currentChapterId) {
      if (picked.isPageBookmark) {
        _readerViewKey.currentState?.jumpToPage(picked.pageIndex);
        await _cubit.setPageIndex(
          picked.pageIndex,
          singlePage: settings.mode != ComicReaderMode.verticalStrip,
        );
      }
    } else {
      await _cubit.loadChapter(
        chapterId: picked.chapterId,
        initialPageIndex: picked.pageIndex,
      );
    }
  }

  void _syncComments(ComicReaderState state) {
    final online = _online;
    if (online == null || !online.api.supportsChapterComments) return;
    final chapterId = state.content?.chapter.id;
    if (_comments?.chapterId == chapterId) return;
    unawaited(_commentsSubscription?.cancel());
    unawaited(_comments?.close());
    _comments = null;
    _commentsSubscription = null;
    if (chapterId == null) return;
    final comments =
        _comments = ComicCommentsCubit(
          repository: online,
          comicId: widget.detail.comic.pathWord,
          chapterId: chapterId,
        );
    _commentsSubscription = comments.stream.listen((_) {
      if (mounted && identical(_comments, comments)) setState(() {});
    });
    unawaited(comments.load());
  }

  Future<void> _openComments(ComicReaderState state) async {
    final comments = _comments;
    if (comments == null || state.content?.chapter.id != comments.chapterId) {
      return;
    }
    await showComicChapterComments(
      context,
      cubit: comments,
      chapterName: state.content!.chapter.name,
    );
  }

  Future<void> _togglePageBookmark(ComicReaderState state) async {
    final content = state.content;
    if (_bookmarkBusy || content == null || content.pages.isEmpty) return;
    final location = widget.repository.progressFor(
      detail: widget.detail,
      content: content,
      pageIndex: state.pageIndex,
    );
    setState(() => _bookmarkBusy = true);
    try {
      final saved = await widget.repository.togglePageBookmark(location);
      if (_online != null) {
        ComicWorkspaceController.instance.notifyLibraryChanged();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              MediaQuery.paddingOf(context).bottom + (_menuVisible ? 108 : 16),
            ),
            content: Text(
              saved
                  ? context.uiFormat('已添加第 {0} 页书签', [location.pageIndex + 1])
                  : context.uiFormat('已移除第 {0} 页书签', [location.pageIndex + 1]),
            ),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.ui('书签保存失败，请重试'))));
      }
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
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
          void changePage(int index) => unawaited(
            _cubit.setPageIndex(
              index,
              singlePage: readerSettings.mode != ComicReaderMode.verticalStrip,
            ),
          );

          return BlocConsumer<ComicReaderCubit, ComicReaderState>(
            // Individual page completions only change the viewport. Leave
            // both animated toolbars and native sliders mounted at rest.
            buildWhen:
                (before, after) =>
                    before.content != after.content ||
                    before.loading != after.loading ||
                    before.error != after.error ||
                    before.pageIndex != after.pageIndex,
            listenWhen:
                (before, after) =>
                    before.content?.chapter.id != after.content?.chapter.id,
            listener: (_, state) => _syncComments(state),
            builder: (context, state) {
              final content = state.content;
              final title =
                  content?.chapter.name.isNotEmpty == true
                      ? content!.chapter.name
                      : widget.detail.comic.title;
              final pageLabel =
                  content == null || content.pages.isEmpty
                      ? context.ui('准备中')
                      : context.uiFormat('第 {0} / {1} 页', [
                        state.pageIndex + 1,
                        content.pages.length,
                      ]);
              final prevId = _cubit.resolvePrevChapterId();
              final nextId = _cubit.resolveNextChapterId();

              return AnnotatedRegion<SystemUiOverlayStyle>(
                value:
                    theme.brightness == Brightness.dark
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark,
                child: Scaffold(
                  backgroundColor:
                      theme.brightness == Brightness.dark
                          ? Colors.black
                          : theme.colorScheme.surface,
                  body: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (state.loading)
                        Center(child: const AppLoadingIndicator())
                      else if (state.error != null)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: SourceAccessRecoveryCard(
                              error: state.error,
                              broker: _online?.verification,
                              fallbackWebsiteUrl:
                                  _online == null
                                      ? null
                                      : '${_online!.config.webBase}/h5/details/comic/${Uri.encodeComponent(widget.detail.comic.pathWord)}',
                              onRetry: () => _cubit.loadChapter(refresh: true),
                            ),
                          ),
                        )
                      else if (content != null)
                        SafeArea(
                          bottom: false,
                          child: RepaintBoundary(
                            child: BlocSelector<
                              ComicReaderCubit,
                              ComicReaderState,
                              Map<int, ComicPageImageState>
                            >(
                              selector: (reader) => reader.pages,
                              builder:
                                  (context, pages) => ComicReaderView(
                                    key: _readerViewKey,
                                    content: content,
                                    pageStates: pages,
                                    currentPage: state.pageIndex,
                                    mode: readerSettings.mode,
                                    broker: _online?.verification,
                                    hasPreviousChapter: prevId.isNotEmpty,
                                    hasNextChapter: nextId.isNotEmpty,
                                    onPageChanged: changePage,
                                    onLoadPage: _cubit.loadImagePage,
                                    onRetryPage:
                                        (index) => _cubit.loadImagePage(
                                          index,
                                          forceRefresh: true,
                                        ),
                                    onToggleMenu: _toggleMenu,
                                    onPreviousChapter:
                                        () => unawaited(_switchTo(prevId)),
                                    onNextChapter:
                                        () => unawaited(_switchTo(nextId)),
                                  ),
                            ),
                          ),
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
                            onBookmark:
                                content == null || _bookmarkBusy
                                    ? null
                                    : () =>
                                        unawaited(_togglePageBookmark(state)),
                            bookmarked:
                                content != null &&
                                widget.repository.isPageBookmarked(
                                  widget.detail.comic.pathWord,
                                  content.chapter.id,
                                  state.pageIndex,
                                ),
                            bookmarkBusy: _bookmarkBusy,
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
                                changePage(target);
                              },
                              onPreviousChapter:
                                  () => unawaited(_switchTo(prevId)),
                              onNextChapter: () => unawaited(_switchTo(nextId)),
                              onCatalog: () => unawaited(_openCatalog(state)),
                              onComments:
                                  _online?.api.supportsChapterComments == true
                                      ? () => unawaited(_openComments(state))
                                      : null,
                              onSettings: () => unawaited(_openSettings()),
                              commentCount:
                                  _comments?.chapterId == content.chapter.id
                                      ? _comments?.state.total
                                      : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
