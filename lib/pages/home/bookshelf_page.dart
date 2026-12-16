import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/models/book_detail_hint.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/comic_routes.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/pages/local_epub_library_page.dart';
import 'package:wild/services/bookshelf_organization.dart';
import 'package:wild/settings/settings_widgets.dart' show chooseSetting;
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart'
    show
        LocalShelfEntry,
        availableSources,
        bookshelfSelectedSource,
        coverForBook,
        selectBookshelfSource,
        selectSource;
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_card_ink.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/bookshelf_grid.dart';
import 'package:wild/widgets/bookshelf_sheets.dart';
import 'package:wild/widgets/bookshelf_tile.dart';
import 'package:wild/widgets/cf_action_loader.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/theme/ios_glass_theme.dart' show iosHomeTitleStyle;
import 'package:wild/widgets/novel_card.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_settings.dart';
import 'package:wild/widgets/source_website.dart';

part 'bookshelf_classic_page.dart';

enum _ShelfMode { browse, select, reorder }

typedef _ShelfScope =
    ({
      SourceId? source,
      String? comicSource,
      String? folder,
      String? group,
      int revision,
      Object? account,
    });

class BookshelfPage extends StatelessWidget {
  const BookshelfPage({super.key});

  @override
  Widget build(BuildContext context) =>
      usesAppleGlass || usesMaterialYou
          ? const _OrganizedBookshelfPage()
          : const _ClassicBookshelfPage();
}

class _OrganizedBookshelfPage extends StatefulWidget {
  const _OrganizedBookshelfPage()
    : folderId = null,
      initialSource = null,
      initialComicSource = null;

  const _OrganizedBookshelfPage.folder({
    required this.folderId,
    required this.initialSource,
    required this.initialComicSource,
  });

  final String? folderId;
  final SourceId? initialSource;
  final String? initialComicSource;

  @override
  State<_OrganizedBookshelfPage> createState() =>
      _OrganizedBookshelfPageState();
}

class _OrganizedBookshelfPageState extends State<_OrganizedBookshelfPage> {
  List<AllComicShelfEntry> _allComicEntries = const [];
  bool _comicsLoaded = false;
  int _comicLoadRequest = 0;
  late final BookshelfCubit _cubit = context.read<BookshelfCubit>();
  BookshelfOrganization get _organization => _cubit.organization;
  _ShelfMode _mode = _ShelfMode.browse;
  _ShelfScope? _editingScope;
  final _selection = <String>{};
  final _search = TextEditingController();
  String _query = '';
  bool _busy = false, _openingBook = false;

  @override
  void initState() {
    super.initState();
    unawaited(_organization.load());
    if (widget.initialSource == null) {
      final comics = ComicWorkspaceController.instance;
      _allComicEntries = comics.peekOpenBookmarks();
      unawaited(_loadAllComics());
      bookshelfSelectedSource.addListener(_onBookshelfSourceChanged);
      sourceRevision.addListener(_onLibraryOrRepoChanged);
      comics.libraryRevision.addListener(_onLibraryOrRepoChanged);
      comics.repositoryRevision.addListener(_onLibraryOrRepoChanged);
    } else {
      _comicsLoaded = true;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    if (widget.initialSource == null) {
      final comics = ComicWorkspaceController.instance;
      bookshelfSelectedSource.removeListener(_onBookshelfSourceChanged);
      sourceRevision.removeListener(_onLibraryOrRepoChanged);
      comics.libraryRevision.removeListener(_onLibraryOrRepoChanged);
      comics.repositoryRevision.removeListener(_onLibraryOrRepoChanged);
    }
    super.dispose();
  }

  void _onBookshelfSourceChanged() {
    if (!mounted) return;
    setState(() {
      _editingScope = null;
      _mode = _ShelfMode.browse;
      _selection.clear();
    });
  }

  void _onLibraryOrRepoChanged() {
    if (!mounted) return;
    unawaited(_loadAllComics());
  }

  Future<void> _loadAllComics() async {
    final req = ++_comicLoadRequest;
    final loaded = await ComicWorkspaceController.instance.loadAllBookmarks();
    if (!mounted || req != _comicLoadRequest) return;
    setState(() {
      _allComicEntries = loaded;
      _comicsLoaded = true;
    });
  }

  void _onPickSource(String value) {
    setState(() {
      _editingScope = null;
      _mode = _ShelfMode.browse;
      _selection.clear();
    });
    unawaited(selectBookshelfSource(value));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _organization,
    builder:
        (context, _) =>
            BlocBuilder<BookshelfCubit, BookshelfState>(builder: _buildShelf),
  );

  Widget _buildShelf(BuildContext context, BookshelfState state) {
    final apple = usesAppleGlass;
    final folderId = widget.folderId;
    final folder = folderId == null ? null : _organization.folder(folderId);
    final sourceEntries = _shelfSourceEntries(
      state,
      _allComicEntries,
      includeComics: folderId == null,
    );
    final saved = bookshelfSelectedSource.value;
    final stillLoading =
        !_comicsLoaded ||
        state.isLoadingLocalBooks ||
        (state.wenku8Enabled && state.status == BookshelfStatus.initial);
    final effectiveValue =
        folderId != null
            ? (widget.initialComicSource ?? widget.initialSource?.name ?? 'all')
            : (saved == 'all' ||
                sourceEntries.any((e) => e.value == saved) ||
                stillLoading)
            ? saved
            : 'all';
    final isAllSources = effectiveValue == 'all';
    final showingComics = effectiveValue.startsWith('comics:');
    final SourceId? source =
        folderId != null
            ? widget.initialSource
            : (isAllSources || showingComics)
            ? null
            : _resolveShelfNovelSource(state, effectiveValue);
    final selectedValue = effectiveValue;
    final selectedLabel = _shelfSourceLabel(
      effectiveValue,
      isAllSources: isAllSources,
      showingComics: showingComics,
      source: source,
      sourceEntries: sourceEntries,
      comicEntries: _allComicEntries,
    );
    final wenku8Only =
        !showingComics && !isAllSources && source == SourceId.wenku8;
    final showWenku8 =
        !showingComics && state.wenku8Enabled && (source == null || wenku8Only);
    final scope = (
      source: source,
      comicSource: showingComics ? effectiveValue : null,
      folder: folderId,
      group: wenku8Only ? state.currentCaseId : null,
      revision: sourceRevision.value,
      account: showWenku8 ? _cubit.wenku8Scope : null,
    );
    final mode = _editingScope == scope ? _mode : _ShelfMode.browse;
    final editing = mode != _ShelfMode.browse;
    final allBooks = <String, LocalShelfEntry>{
      if (state.wenku8Enabled)
        for (final book in state.wenku8Books)
          book.aid: (book: book, coverUrl: ''),
      for (final entries in state.localBooks.values)
        for (final entry in entries) entry.book.aid: entry,
    };
    final books =
        showingComics
            ? const <String, LocalShelfEntry>{}
            : source == null
            ? allBooks
            : wenku8Only
            ? {
              if (showWenku8)
                for (final book
                    in state.getCurrentBooks() ?? const <BookcaseItem>[])
                  book.aid: (book: book, coverUrl: ''),
            }
            : {
              for (final entry
                  in state.localBooks[source] ?? const <LocalShelfEntry>[])
                entry.book.aid: entry,
            };
    final visibleComics =
        isAllSources
            ? _allComicEntries
            : showingComics
            ? _allComicEntries
                .where((entry) => entry.sourceValue == effectiveValue)
                .toList()
            : const <AllComicShelfEntry>[];
    final comicByKey = {for (final entry in visibleComics) entry.key: entry};
    final ids =
        folderId == null
            ? _organization.rootKeys(
              [...books.keys, ...comicByKey.keys],
              source: source,
              comicSource: scope.comicSource,
            )
            : [
              for (final id in folder?.books ?? const <String>[])
                if (books.containsKey(id) || comicByKey.containsKey(id)) id,
            ];
    final query = editing ? '' : _query.trim().toLowerCase();
    final searching = query.isNotEmpty;
    bool matches(String id) {
      final book = books[id]?.book;
      final comic = comicByKey[id]?.bookmark.comic;
      return book != null
          ? _matchesShelfBook(query, book.title, book.author)
          : comic != null &&
              _matchesShelfBook(query, comic.title, comic.authorLabel);
    }

    final gridIds =
        !searching
            ? ids
            : [
              for (final id in ids)
                for (final bookId in _organization.folder(id)?.books ?? [id])
                  if (matches(bookId)) bookId,
            ];
    final selected =
        mode == _ShelfMode.select
            ? gridIds.where(_selection.contains).toSet()
            : <String>{};
    final selectedBooks = selected.where(books.containsKey).toSet();
    final selectedComics = selected.where(comicByKey.containsKey).toSet();
    final selectedFolders = selected
        .difference(selectedBooks)
        .difference(selectedComics);
    final movable = {...selectedBooks, ...selectedComics};
    final destinations =
        movable.isEmpty || selectedFolders.isNotEmpty
            ? const <BookshelfDestination>[]
            : _destinations(state, scope, movable);
    final editAvailable = _organization.isReady && !_busy;
    final actions = <AppleGlassAction>[
      if (!editing) ...[
        if (apple && folderId == null)
          AppleGlassAction(
            id: 'local-comics',
            label: '本地漫画',
            symbol: 'folder',
            fallbackIcon: CupertinoIcons.folder,
            onPressed:
                () => Navigator.of(context).push(
                  HorizontalCoverPageRoute(
                    builder:
                        (_) => const LocalEpubLibraryPage(startInComics: true),
                  ),
                ),
          ),
        AppleGlassAction(
          id: folderId == null ? 'new-folder' : 'rename-folder',
          label: folderId == null ? '新建文件夹' : '重命名文件夹',
          symbol: folderId == null ? 'folder.badge.plus' : 'pencil',
          fallbackIcon:
              apple
                  ? (folderId == null
                      ? CupertinoIcons.folder_badge_plus
                      : CupertinoIcons.pencil)
                  : (folderId == null
                      ? Icons.create_new_folder_outlined
                      : Icons.edit_outlined),
          onPressed:
              editAvailable && (folderId == null || folder != null)
                  ? () => _nameFolder(scope, folder)
                  : null,
        ),
        AppleGlassAction(
          id: 'edit',
          label: '编辑书架',
          symbol: 'square.and.pencil',
          fallbackIcon:
              apple ? CupertinoIcons.square_pencil : Icons.edit_note_rounded,
          onPressed:
              editAvailable && gridIds.isNotEmpty
                  ? () => _setMode(scope, _ShelfMode.select)
                  : null,
        ),
      ] else ...[
        AppleGlassAction(
          id: 'interaction',
          label: mode == _ShelfMode.select ? '切换到拖动排序' : '切换到多选',
          symbol:
              mode == _ShelfMode.select
                  ? 'arrow.up.arrow.down'
                  : 'checkmark.circle',
          fallbackIcon:
              apple
                  ? (mode == _ShelfMode.select
                      ? CupertinoIcons.arrow_up_arrow_down
                      : CupertinoIcons.check_mark_circled)
                  : (mode == _ShelfMode.select
                      ? Icons.swap_vert_rounded
                      : Icons.check_circle_outline),
          onPressed:
              _busy
                  ? null
                  : () => _setMode(
                    scope,
                    mode == _ShelfMode.select
                        ? _ShelfMode.reorder
                        : _ShelfMode.select,
                  ),
        ),
        AppleGlassAction(
          id: 'move',
          label: '移动所选书籍',
          symbol: 'folder',
          fallbackIcon:
              apple ? CupertinoIcons.folder : Icons.drive_file_move_outline,
          onPressed:
              editAvailable && destinations.isNotEmpty
                  ? () => _move(scope, movable, destinations)
                  : null,
        ),
        AppleGlassAction(
          id: 'delete',
          label: '删除所选项目',
          symbol: 'trash',
          fallbackIcon: apple ? CupertinoIcons.trash : Icons.delete_outline,
          onPressed:
              editAvailable && selected.isNotEmpty
                  ? () => _delete(scope, selectedBooks, selectedFolders, {
                    for (final k in selectedComics) comicByKey[k]!,
                  })
                  : null,
        ),
        AppleGlassAction(
          id: 'close',
          label: '退出编辑',
          symbol: 'xmark',
          fallbackIcon: apple ? CupertinoIcons.xmark : Icons.close_rounded,
          onPressed: _busy ? null : () => _setMode(scope, _ShelfMode.browse),
        ),
      ],
    ];
    final showFilters =
        !editing &&
        folderId == null &&
        (sourceEntries.length > 1 || effectiveValue != 'all');
    final showGroups = showFilters && wenku8Only && state.bookcases.isNotEmpty;
    final sourceLeading =
        !editing && folderId == null && (!apple || showFilters);
    final sourceLeadingWidth =
        sourceLeading
            ? apple
                ? AppleGlassSourceGeometry.widthFor(
                      MediaQuery.sizeOf(context).width,
                    ) +
                    AppleGlassSourceGeometry.leadingInset
                : MediaQuery.sizeOf(context).width.clamp(0, 400) * .42
            : null;
    final refreshing = showWenku8 && state.isRefreshing;
    // The home Scaffold extends under the floating bar and supplies its
    // measured height in MediaQuery. The last row can scroll clear of it.
    final padding =
        apple
            ? IosDockInsets.scrollPadding(
              context,
              const EdgeInsets.fromLTRB(16, 4, 16, 12),
            )
            : EdgeInsets.fromLTRB(
              8,
              8,
              8,
              8 + MediaQuery.paddingOf(context).bottom,
            );
    final title =
        folder?.title ??
        (folderId == null
            ? (apple || MediaQuery.sizeOf(context).width < 600 ? '书架' : '我的书架')
            : '文件夹');
    final routeScope = '$selectedValue/${scope.group ?? ''}/${folderId ?? ''}';

    return IosTopBarScaffold(
      appBar: AppBar(
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: apple ? iosHomeTitleStyle : null,
        ),
        centerTitle: apple && !editing,
        titleSpacing:
            apple && MediaQuery.sizeOf(context).width < 360
                ? 4
                : !apple && MediaQuery.sizeOf(context).width < 600
                ? 12
                : null,
        automaticallyImplyLeading: folderId != null,
        leadingWidth: sourceLeading ? sourceLeadingWidth : null,
        leading:
            sourceLeading
                ? Padding(
                  padding:
                      apple
                          ? const EdgeInsetsDirectional.only(
                            start: AppleGlassSourceGeometry.leadingInset,
                          )
                          : const EdgeInsets.fromLTRB(12, 4, 0, 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _ShelfSourcePicker(
                      entries: sourceEntries,
                      selectedValue: selectedValue,
                      selectedLabel: selectedLabel,
                      compact: true,
                      onSelected: _onPickSource,
                    ),
                  ),
                )
                : apple && folderId != null
                ? Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Center(
                    child: AppleGlassActions(
                      actions: [
                        AppleGlassAction(
                          id: 'back',
                          label: '返回',
                          symbol: 'chevron.left',
                          fallbackIcon: CupertinoIcons.chevron_left,
                          onPressed: () => Navigator.maybePop(context),
                        ),
                      ],
                    ),
                  ),
                )
                : null,
        actions: [
          if (apple && actions.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: AppleGlassActions(animateChanges: true, actions: actions),
            )
          else if (!apple) ...[
            if (!editing &&
                folderId == null &&
                supportsLocalEpub &&
                (!showingComics ||
                    Theme.of(context).platform == TargetPlatform.android))
              _shelfLocalLibraryButton(context, comics: showingComics),
            for (final action in actions)
              IconButton(
                tooltip: action.label,
                icon: Icon(action.fallbackIcon),
                onPressed: action.onPressed,
              ),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(
            (showGroups ? (apple ? 60 : 48) : 0) +
                (refreshing || _busy ? 3 : 0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showGroups)
                Row(
                  children: [
                    Expanded(child: _groupPicker(state, scope.group)),
                    if (state.tip.isNotEmpty)
                      AppIconButton(
                        icon: const Icon(Icons.info_outline, size: 19),
                        tooltip: '原站书架容量',
                        onPressed: () => _showShelfCapacity(context, state.tip),
                      ),
                  ],
                ),
              if (refreshing || _busy)
                const LinearProgressIndicator(minHeight: 3),
            ],
          ),
        ),
      ),
      body: RefreshIndicator.adaptive(
        onRefresh:
            () => _refresh(
              showWenku8: showWenku8,
              wenku8Only: wenku8Only,
              includeComics: isAllSources || showingComics,
            ),
        child: CustomScrollView(
          key: PageStorageKey('bookshelf/$routeScope'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (!editing)
              SliverToBoxAdapter(
                child: _ShelfSearchField(
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            if (_organization.loadFailed)
              SliverToBoxAdapter(
                child: _notice('书架文件夹暂时无法读取', _organization.load),
              ),
            if (showWenku8 && state.errorMessage != null)
              SliverToBoxAdapter(
                child: _notice(
                  '文库8 · ${state.errorMessage!}',
                  refreshing ? null : _cubit.loadBookcases,
                  source: wenku8Only ? SourceId.wenku8 : null,
                ),
              ),
            if (!showingComics && !wenku8Only && state.localReadFailed)
              SliverToBoxAdapter(
                child: _notice(
                  '部分本机收藏暂时无法读取',
                  state.isLoadingLocalBooks
                      ? null
                      : () => _cubit.loadLocalShelves(refresh: true),
                ),
              ),
            if (showWenku8 &&
                folderId == null &&
                state.status == BookshelfStatus.initial)
              SliverToBoxAdapter(
                child: Center(
                  child: AppButton.text(
                    onPressed: _cubit.loadBookcases,
                    child: const Text('加载文库8书架'),
                  ),
                ),
              ),
            if (gridIds.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child:
                        searching && !stillLoading
                            ? const Text('未找到匹配的书籍')
                            : showingComics
                            ? (!_comicsLoaded
                                ? const AppLoadingIndicator()
                                : const Text('暂无收藏的漫画'))
                            : refreshing ||
                                (!wenku8Only && state.isLoadingLocalBooks)
                            ? const AppLoadingIndicator()
                            : Text(folderId == null ? '书架为空' : '文件夹为空'),
                  ),
                ),
              ),
            if (gridIds.isNotEmpty)
              SliverPadding(
                padding: padding,
                sliver: BookshelfGrid(
                  key: ValueKey(
                    showingComics ? 'comics:$effectiveValue' : scope,
                  ),
                  ids: gridIds,
                  showSource: isAllSources,
                  gridDelegate:
                      apple
                          ? null
                          : const BookGridDelegate(childAspectRatio: 0.7),
                  reordering: mode == _ShelfMode.reorder && !_busy,
                  onReorder:
                      (order) => _save(
                        () => _organization.reorder(
                          order,
                          folderId: folderId,
                          allRootKeys: _organization.rootKeys([
                            ...allBooks.keys,
                            for (final comic in _allComicEntries) comic.key,
                          ]),
                        ),
                      ),
                  tile: (context, id) {
                    final selecting = mode == _ShelfMode.select;
                    final comicEntry = comicByKey[id];
                    if (comicEntry != null) {
                      final onTap =
                          _busy || !selecting ? null : () => _toggle(id);
                      final onOpen =
                          _busy || selecting || editing
                              ? null
                              : (BookCoverFlight? flight, Object? heroTag) =>
                                  _openComic(comicEntry, flight, heroTag);
                      final onLongPress =
                          _busy || editing
                              ? null
                              : () => _confirmRemoveComic(comicEntry);
                      if (!apple) {
                        return _ShelfComicCard(
                          entry: comicEntry,
                          showSource: isAllSources,
                          selecting: selecting,
                          selected: selected.contains(id),
                          onTap: onTap,
                          onOpen: onOpen,
                          onLongPress: onLongPress,
                        );
                      }
                      return _IosShelfComicTile(
                        entry: comicEntry,
                        showSource: isAllSources,
                        selected: selected.contains(id),
                        selecting: selecting,
                        onTap: onTap,
                        onOpen: onOpen,
                        onLongPress: onLongPress,
                      );
                    }
                    final book = books[id];
                    if (book != null) {
                      final cover = _shelfCover(book);
                      final onTap =
                          _busy || !selecting ? null : () => _toggle(id);
                      final onOpen =
                          _busy || selecting || editing
                              ? null
                              : (flight) => _openBook(book, flight);
                      final onLongPress =
                          wenku8Only && !editing && editAvailable
                              ? () => _setMode(
                                scope,
                                _ShelfMode.select,
                                selectedId: id,
                              )
                              : null;
                      if (!apple) {
                        return _ShelfNovelCard(
                          title: book.book.title,
                          cover: cover,
                          showSource: source == null,
                          unreadCount: state.unreadCounts[id],
                          selecting: selecting,
                          selected: selected.contains(id),
                          onTap: onTap,
                          onOpen: onOpen,
                          onLongPress: onLongPress,
                        );
                      }
                      return _IosShelfBookTile(
                        title: book.book.title,
                        cover: cover,
                        showSource: source == null,
                        sourceLabel: sourceOf(id).label,
                        unreadCount: state.unreadCounts[id],
                        selected: selected.contains(id),
                        selecting: selecting,
                        onTap: onTap,
                        onOpen: onOpen,
                        onLongPress: onLongPress,
                      );
                    }
                    final tileFolder = _organization.folder(id)!;
                    final previews = <Widget>[
                      for (final bookId in tileFolder.books
                          .where(
                            (id) =>
                                books.containsKey(id) ||
                                comicByKey.containsKey(id),
                          )
                          .take(4))
                        if (comicByKey[bookId]?.bookmark.comic
                            case final comic?)
                          ComicCoverImage(
                            url: comic.coverUrl,
                            config: ComicSourceConfig.forSite(comic.site),
                            borderRadius: BorderRadius.zero,
                            preferPaintedSize: true,
                          )
                        else
                          BookshelfBookCover(_shelfCover(books[bookId]!)),
                    ];
                    return BookshelfTile(
                      title: tileFolder.title,
                      cover: BookshelfFolderCover(previews),
                      folder: true,
                      showSource: source == null,
                      selected: selected.contains(id),
                      onTap:
                          _busy
                              ? null
                              : selecting
                              ? () => _toggle(id)
                              : editing
                              ? null
                              : () => _openFolder(tileFolder, scope),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _groupPicker(BookshelfState state, String? groupId) {
    final labels = [for (final group in state.bookcases) group.title];
    final index = state.bookcases.indexWhere((group) => group.id == groupId);
    void onSelect(int index) =>
        _cubit.selectBookcase(state.bookcases[index].id);
    return usesAppleGlass
        ? AppleGlassFilterBar(labels: labels, index: index, onSelect: onSelect)
        : _shelfGroupChips(labels: labels, index: index, onSelect: onSelect);
  }

  Widget _notice(String message, VoidCallback? retry, {SourceId? source}) =>
      MaterialBanner(
        content: Text(message),
        actions: [
          if (source != null) SourceWebsiteLink(source: source),
          AppButton.text(onPressed: retry, child: const Text('重试')),
        ],
      );

  Future<void> _refresh({
    required bool showWenku8,
    required bool wenku8Only,
    bool includeComics = false,
  }) async {
    if (_busy) return;
    await Future.wait([
      if (showWenku8) _cubit.loadBookcases(),
      if (!wenku8Only) _cubit.loadLocalShelves(refresh: true),
      if (includeComics) _loadAllComics(),
    ]);
    await _cubit.refreshUnreadCounts();
  }

  void _setMode(_ShelfScope scope, _ShelfMode mode, {String? selectedId}) =>
      setState(() {
        if (mode != _ShelfMode.browse) {
          FocusScope.of(context).unfocus();
          _search.clear();
          _query = '';
        }
        _editingScope = scope;
        _mode = mode;
        _selection.clear();
        if (selectedId != null) _selection.add(selectedId);
      });

  void _toggle(String id) => setState(() {
    if (!_selection.remove(id)) _selection.add(id);
  });

  bool _stillCurrent(_ShelfScope scope) =>
      mounted &&
      scope.revision == sourceRevision.value &&
      (scope.folder != null ||
          scope.comicSource == null ||
          scope.comicSource == bookshelfSelectedSource.value) &&
      (scope.account == null ||
          (_cubit.state.wenku8Enabled &&
              scope.account == _cubit.wenku8Scope)) &&
      (scope.group == null || scope.group == _cubit.state.currentCaseId);

  Future<void> _save(Future<void> Function() edit) async {
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await edit();
    } catch (_) {
      _message('书架操作未能完成，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _nameFolder(_ShelfScope scope, BookshelfFolder? folder) async {
    final title = await showBookshelfFolderName(
      context,
      initialName: folder?.title,
    );
    if (title == null || !_stillCurrent(scope)) return;
    await _save(
      () =>
          folder == null
              ? _organization.createFolder(
                title,
                source: scope.source,
                comicSource: scope.comicSource,
              )
              : _organization.renameFolder(folder.id, title),
    );
  }

  List<BookshelfDestination> _destinations(
    BookshelfState state,
    _ShelfScope scope,
    Set<String> ids,
  ) => [
    if (scope.folder != null)
      (title: '书架根目录', folderId: null, siteGroupId: null),
    for (final folder in _organization.folders)
      if (folder.id != scope.folder &&
          folder.visibleFor(scope.source, comicSource: scope.comicSource) &&
          ids.every(folder.accepts))
        (title: folder.title, folderId: folder.id, siteGroupId: null),
    if (scope.source == SourceId.wenku8 && scope.group != null)
      for (final group in state.bookcases)
        if (group.id != scope.group)
          (title: group.title, folderId: null, siteGroupId: group.id),
  ];

  Future<void> _move(
    _ShelfScope scope,
    Set<String> ids,
    List<BookshelfDestination> destinations,
  ) async {
    final destination = await showBookshelfMoveSheet(
      context,
      bookCount: ids.length,
      destinations: destinations,
    );
    if (destination == null || !_stillCurrent(scope)) return;
    await _save(() async {
      if (destination.siteGroupId case final group?) {
        final moved = await _cubit.moveWenku8Books(
          ids,
          from: scope.group!,
          to: group,
          confirm:
              (action) async =>
                  mounted && await _confirmWenku8ShelfAction(context, action),
        );
        if (moved.isEmpty) {
          _message('未能移动到原站分组，请重试。');
          return;
        }
      } else {
        await _organization.moveBooks(ids, folderId: destination.folderId);
      }
      if (mounted) setState(_selection.clear);
    });
  }

  Future<void> _delete(
    _ShelfScope scope,
    Set<String> books,
    Set<String> folders, [
    Set<AllComicShelfEntry> comics = const {},
  ]) async {
    final totalBooks = books.length + comics.length;
    final confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder:
          (dialog) => AlertDialog.adaptive(
            title: const Text('删除所选项目？'),
            content: Text(
              [
                if (totalBooks > 0) '所选 $totalBooks 本书将从书架移除。',
                if (folders.isNotEmpty) '所选文件夹中的书籍会移回书架根目录。',
              ].join('\n'),
            ),
            actions: [
              AppButton.text(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('取消'),
              ),
              AppButton.text(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('删除'),
              ),
            ],
          ),
    );
    if (confirmed != true || !_stillCurrent(scope)) return;
    await _save(() async {
      final removed =
          books.isEmpty
              ? <String>{}
              : await _cubit.removeShelfBooks(
                books,
                confirm:
                    (action) async =>
                        mounted &&
                        await _confirmWenku8ShelfAction(context, action),
              );
      if (removed.isNotEmpty || folders.isNotEmpty) {
        await _organization.removeItems(books: removed, folderIds: folders);
      }
      final removedComics = <String>{};
      for (final comic in comics) {
        try {
          await ComicWorkspaceController.instance.removeBookmarkForSource(
            comic.sourceValue,
            comic.bookmark.comic.pathWord,
          );
          removedComics.add(comic.key);
        } catch (_) {
          // Keep failed comic items selected so the user can retry.
        }
      }
      if (removedComics.isNotEmpty) {
        await _organization.removeItems(books: removedComics);
      }
      if (comics.isNotEmpty) {
        await _loadAllComics();
      }
      if (!mounted) return;
      setState(
        () => _selection.removeAll({...removed, ...folders, ...removedComics}),
      );
      final remaining = totalBooks - removed.length - removedComics.length;
      if (remaining > 0) _message('有 $remaining 本书未能移除，可重试。');
    });
  }

  Future<void> _confirmRemoveComic(AllComicShelfEntry entry) async {
    final removed = await _confirmAndRemoveShelfComic(
      context,
      entry,
      onError: () => _message('未能移除漫画，请重试。'),
    );
    if (removed && mounted) {
      await _save(() => _organization.removeItems(books: {entry.key}));
      if (mounted) await _loadAllComics();
    }
  }

  Future<void> _openComic(
    AllComicShelfEntry entry, [
    BookCoverFlight? requestedFlight,
    Object? heroTag,
  ]) async {
    if (_openingBook) {
      requestedFlight?.image.dispose();
      return;
    }
    _openingBook = true;
    final route = ModalRoute.of(context);
    var pendingFlight = requestedFlight;
    try {
      final repo =
          entry.repository ??
          await openComicRepositoryForSource(context, entry.sourceValue);
      if (repo == null) {
        _message('该漫画源已移除，请重新导入后查看');
        return;
      }
      if (!mounted || route?.isCurrent == false) return;
      final flight = pendingFlight?.isCurrent == true ? pendingFlight : null;
      if (flight == null) {
        pendingFlight?.image.dispose();
      }
      pendingFlight = null;
      await openComicDetail(
        context,
        repository: repo,
        comic: entry.bookmark.comic,
        heroTag: heroTag,
        coverFlight: flight,
      );
      if (mounted) {
        unawaited(_loadAllComics());
      }
    } catch (_) {
      _message('暂时无法打开这本漫画，请重试。');
    } finally {
      pendingFlight?.image.dispose();
      _openingBook = false;
    }
  }

  void _openFolder(BookshelfFolder folder, _ShelfScope scope) =>
      Navigator.of(context).push(
        HorizontalCoverPageRoute(
          builder:
              (_) => _OrganizedBookshelfPage.folder(
                folderId: folder.id,
                initialSource: scope.source,
                initialComicSource: scope.comicSource,
              ),
        ),
      );

  Future<void> _openBook(
    LocalShelfEntry entry, [
    BookCoverFlight? requestedFlight,
  ]) async {
    if (_openingBook) {
      requestedFlight?.image.dispose();
      return;
    }
    _openingBook = true;
    final route = ModalRoute.of(context);
    var pendingFlight = requestedFlight;
    try {
      final item = entry.book;
      final cover = _shelfCover(entry);
      if (cover.source == SourceId.bili && activeSource.value != cover.source) {
        await selectSource(cover.source);
      }
      if (!mounted || route?.isCurrent == false) return;
      BookDetailHint.remember(item.aid, item.title, cover.url);
      final flight = pendingFlight?.isCurrent == true ? pendingFlight : null;
      if (flight == null) {
        pendingFlight?.image.dispose();
        pendingFlight = null;
        await Navigator.pushNamed(context, '/novel/info', arguments: item.aid);
      } else {
        final future = Navigator.pushNamed(
          context,
          '/novel/info',
          arguments: {'novelId': item.aid, 'coverFlight': flight},
        );
        pendingFlight = null;
        await future;
      }
      if (mounted) unawaited(_cubit.refreshUnreadCounts());
    } catch (_) {
      _message('暂时无法打开这本书，请重试。');
    } finally {
      pendingFlight?.image.dispose();
      _openingBook = false;
    }
  }
}

/// iOS keeps the existing shelf tile; this wrapper only supplies the decoded
/// cover and a stable Hero tag for the detail flight.
class _IosShelfBookTile extends StatefulWidget {
  const _IosShelfBookTile({
    required this.title,
    required this.cover,
    required this.showSource,
    required this.selected,
    required this.selecting,
    this.sourceLabel,
    this.unreadCount,
    this.onTap,
    this.onOpen,
    this.onLongPress,
  });

  final String title;
  final ShelfCover cover;
  final bool showSource, selected, selecting;
  final String? sourceLabel;
  final int? unreadCount;
  final VoidCallback? onTap;
  final ValueChanged<BookCoverFlight?>? onOpen;
  final VoidCallback? onLongPress;

  @override
  State<_IosShelfBookTile> createState() => _IosShelfBookTileState();
}

class _IosShelfBookTileState extends State<_IosShelfBookTile> {
  final _coverFlight = BookCoverFlightSource();

  bool get _animates {
    final platform = Theme.of(context).platform;
    return (platform == TargetPlatform.iOS ||
            platform == TargetPlatform.android) &&
        !MediaQuery.disableAnimationsOf(context);
  }

  void _open() {
    final onOpen = widget.onOpen;
    if (onOpen == null) {
      widget.onTap?.call();
      return;
    }
    onOpen(_animates ? _coverFlight.capture() : null);
  }

  @override
  void didUpdateWidget(_IosShelfBookTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cover != widget.cover) {
      _coverFlight.reset();
    }
  }

  @override
  void dispose() {
    _coverFlight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animate = _animates && !widget.selecting;
    const radius = BorderRadius.all(Radius.circular(BookshelfTile.coverRadius));
    Widget cover = LayoutBuilder(
      builder: (context, box) {
        if (animate) {
          _coverFlight.updateViewport(box.biggest, radius);
        }
        return BookCoverImage(
          url: widget.cover.url,
          source: widget.cover.source,
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          borderRadius: radius,
          preferPaintedSize: true,
          onImage: animate ? _coverFlight.updateImage : null,
        );
      },
    );
    if (animate) {
      cover = BookCoverFlight.sourceHero(tag: _coverFlight.tag, child: cover);
    }
    return BookshelfTile(
      title: widget.title,
      cover: cover,
      showSource: widget.showSource,
      sourceLabel: widget.sourceLabel,
      unreadCount: widget.unreadCount,
      selected: widget.selected,
      onTap:
          widget.selecting
              ? widget.onTap
              : widget.onOpen != null
              ? _open
              : widget.onTap,
      onLongPress: widget.onLongPress,
    );
  }
}

class _IosShelfComicTile extends StatefulWidget {
  const _IosShelfComicTile({
    required this.entry,
    required this.showSource,
    required this.selected,
    required this.selecting,
    this.onTap,
    this.onOpen,
    this.onLongPress,
  });

  final AllComicShelfEntry entry;
  final bool showSource, selected, selecting;
  final VoidCallback? onTap, onLongPress;
  final void Function(BookCoverFlight? flight, Object? heroTag)? onOpen;

  @override
  State<_IosShelfComicTile> createState() => _IosShelfComicTileState();
}

class _IosShelfComicTileState extends State<_IosShelfComicTile> {
  final _coverFlight = BookCoverFlightSource();

  bool get _animates {
    final platform = Theme.of(context).platform;
    return (platform == TargetPlatform.iOS ||
            platform == TargetPlatform.android) &&
        !MediaQuery.disableAnimationsOf(context);
  }

  void _open() {
    final onOpen = widget.onOpen;
    if (onOpen == null) {
      widget.onTap?.call();
      return;
    }
    final animate =
        _animates && widget.entry.bookmark.comic.coverUrl.isNotEmpty;
    onOpen(
      animate ? _coverFlight.capture() : null,
      animate ? _coverFlight.tag : null,
    );
  }

  @override
  void didUpdateWidget(_IosShelfComicTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.bookmark.comic.pathWord !=
            widget.entry.bookmark.comic.pathWord ||
        oldWidget.entry.bookmark.comic.coverUrl !=
            widget.entry.bookmark.comic.coverUrl) {
      _coverFlight.reset();
    }
  }

  @override
  void dispose() {
    _coverFlight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final comic = widget.entry.bookmark.comic;
    final animate = _animates && !widget.selecting && comic.coverUrl.isNotEmpty;
    const radius = BorderRadius.all(Radius.circular(BookshelfTile.coverRadius));
    Widget cover = LayoutBuilder(
      builder: (context, box) {
        if (animate) {
          _coverFlight.updateViewport(box.biggest, radius);
        }
        return ComicCoverImage(
          url: comic.coverUrl,
          config: ComicSourceConfig.forSite(comic.site),
          borderRadius: radius,
          preferPaintedSize: true,
          onImage: animate ? _coverFlight.updateImage : null,
        );
      },
    );
    if (animate) {
      cover = BookCoverFlight.sourceHero(tag: _coverFlight.tag, child: cover);
    }
    return BookshelfTile(
      title: comic.title,
      cover: cover,
      showSource: widget.showSource,
      showTypeBadge: false,
      sourceLabel: widget.showSource ? widget.entry.sourceLabel : null,
      selected: widget.selected,
      onTap:
          widget.selecting
              ? widget.onTap
              : widget.onOpen != null
              ? _open
              : widget.onTap,
      onLongPress: widget.onLongPress,
    );
  }
}

class _ShelfComicCard extends StatelessWidget {
  const _ShelfComicCard({
    required this.entry,
    required this.showSource,
    required this.selecting,
    required this.selected,
    this.onTap,
    this.onOpen,
    this.onLongPress,
  });

  final AllComicShelfEntry entry;
  final bool showSource, selecting, selected;
  final VoidCallback? onTap, onLongPress;
  final void Function(BookCoverFlight? flight, Object? heroTag)? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final comic = entry.bookmark.comic;
    return Stack(
      children: [
        ComicCoverCard(
          comic: comic,
          subtitle: showSource ? entry.sourceLabel : '',
          onTap: (heroTag) {
            if (selecting) {
              onTap?.call();
            } else {
              onOpen?.call(null, heroTag);
            }
          },
          onTapFlight:
              selecting || onOpen == null
                  ? null
                  : (flight, heroTag) => onOpen!(flight, heroTag),
          onLongPress: selecting ? null : onLongPress,
        ),
        if (selecting)
          Positioned(
            right: 0,
            top: 0,
            child: IgnorePointer(
              child: Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: selected ? colors.primary : colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? colors.primary : colors.outline,
                    width: 2,
                  ),
                ),
                child:
                    selected
                        ? Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: colors.onPrimary,
                        )
                        : null,
              ),
            ),
          ),
      ],
    );
  }
}

ShelfCover _shelfCover(LocalShelfEntry entry) {
  final aid = entry.book.aid, source = sourceOf(entry.book.aid);
  if (source == SourceId.wenku8) {
    final id = int.tryParse(aid);
    return (
      source: source,
      url:
          id == null || id <= 0
              ? ''
              : 'https://img.wenku8.com/image/${id ~/ 1000}/$aid/${aid}s.jpg',
    );
  }
  final cached = coverForBook(aid);
  return (source: source, url: cached.isEmpty ? entry.coverUrl : cached);
}

typedef ShelfSourceEntry = ({String value, String label, bool isComic});

List<ShelfSourceEntry> _shelfSourceEntries(
  BookshelfState state,
  List<AllComicShelfEntry> comicEntries, {
  required bool includeComics,
}) {
  final seen = <String>{};
  final entries = <ShelfSourceEntry>[
    (value: 'all', label: '全部书源', isComic: false),
  ];
  if (state.wenku8Enabled &&
      state.wenku8Books.isNotEmpty &&
      seen.add(SourceId.wenku8.name)) {
    entries.add((
      value: SourceId.wenku8.name,
      label: SourceId.wenku8.label,
      isComic: false,
    ));
  }
  for (final entry in state.localBooks.entries) {
    if (entry.value.isNotEmpty && seen.add(entry.key.name)) {
      entries.add((
        value: entry.key.name,
        label: entry.key.isRule ? '${entry.key.label}（导入）' : entry.key.label,
        isComic: false,
      ));
    }
  }
  if (includeComics) {
    final copyEntry =
        comicEntries
            .where((e) => e.sourceValue == comicDiscoverySourceValue)
            .firstOrNull;
    if (copyEntry != null && seen.add(copyEntry.sourceValue)) {
      entries.add((
        value: copyEntry.sourceValue,
        label: '${copyEntry.sourceLabel}（漫画）',
        isComic: true,
      ));
    }
    for (final entry in comicEntries) {
      if (seen.add(entry.sourceValue)) {
        entries.add((
          value: entry.sourceValue,
          label: '${entry.sourceLabel}（漫画）',
          isComic: true,
        ));
      }
    }
  }
  return entries;
}

SourceId? _resolveShelfNovelSource(BookshelfState state, String value) {
  if (value == SourceId.wenku8.name) return SourceId.wenku8;
  for (final key in state.localBooks.keys) {
    if (key.name == value) return key;
  }
  for (final source in availableSources) {
    if (source.name == value) return source;
  }
  for (final source in SourceId.values) {
    if (source.name == value) return source;
  }
  return null;
}

String _shelfSourceLabel(
  String effectiveValue, {
  required bool isAllSources,
  required bool showingComics,
  required SourceId? source,
  required List<ShelfSourceEntry> sourceEntries,
  required List<AllComicShelfEntry> comicEntries,
}) {
  if (isAllSources) return '全部书源';
  if (showingComics) {
    for (final entry in comicEntries) {
      if (entry.sourceValue == effectiveValue) return entry.sourceLabel;
    }
    return discoverySourceShortLabel(
      effectiveValue,
      items: [
        for (final e in sourceEntries) {'value': e.value, 'label': e.label},
      ],
    );
  }
  return source?.label ?? '全部书源';
}

Future<bool> _confirmAndRemoveShelfComic(
  BuildContext context,
  AllComicShelfEntry entry, {
  VoidCallback? onError,
}) async {
  final comic = entry.bookmark.comic;
  final confirm = await showAdaptiveDialog<bool>(
    context: context,
    builder:
        (c) => AlertDialog.adaptive(
          title: const Text('移除收藏'),
          content: Text('确定从书架移除《${comic.title}》吗？'),
          actions: [
            AppButton.text(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消'),
            ),
            AppButton.text(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('移除'),
            ),
          ],
        ),
  );
  if (confirm != true || !context.mounted) return false;
  try {
    await ComicWorkspaceController.instance.removeBookmarkForSource(
      entry.sourceValue,
      comic.pathWord,
    );
    return true;
  } catch (_) {
    onError?.call();
    return false;
  }
}

class _ShelfSourcePicker extends StatelessWidget {
  const _ShelfSourcePicker({
    required this.entries,
    required this.selectedValue,
    required this.selectedLabel,
    required this.onSelected,
    this.compact = false,
  });

  final List<ShelfSourceEntry> entries;
  final String selectedValue;
  final String selectedLabel;
  final ValueChanged<String> onSelected;
  final bool compact;

  Future<void> _pickSource(BuildContext context) async {
    final options = <int, String>{
      for (var i = 0; i < entries.length; i++) i: entries[i].label,
    };
    final currentIndex = entries.indexWhere((e) => e.value == selectedValue);
    final index = await chooseSetting(
      context,
      '书架筛选',
      options,
      currentIndex < 0 ? 0 : currentIndex,
    );
    if (!context.mounted || index == null) return;
    onSelected(entries[index].value);
  }

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onTap =
        entries.length <= 1 ? null : () => _pickSource(context);
    if (usesAppleGlass) {
      final pill = AppleGlassMenu(
        key: const ValueKey('bookshelf-source-filter-capsule'),
        label: selectedLabel,
        width: AppleGlassSourceGeometry.widthFor(
          MediaQuery.sizeOf(context).width,
        ),
        symbol: 'books.vertical',
        sourceStyle: true,
        selected: selectedValue,
        items: [
          for (final item in entries)
            {'value': item.value, 'label': item.label},
        ],
        semanticsLabel: '书架筛选，当前$selectedLabel',
        onSelect: onSelected,
      );
      if (compact) return pill;
      return SizedBox(
        height: 48,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, end: 16),
            child: pill,
          ),
        ),
      );
    }
    if (compact) {
      final colors = Theme.of(context).colorScheme;
      return SizedBox.expand(
        child: Tooltip(
          message: '切换书源：$selectedLabel',
          child: AppButton.tonalIcon(
            key: const ValueKey('bookshelf-source-filter-capsule'),
            onPressed: onTap,
            style:
                usesMaterialYou
                    ? FilledButton.styleFrom(
                      backgroundColor: colors.primaryContainer,
                      foregroundColor: colors.onPrimaryContainer,
                    )
                    : null,
            icon: const Icon(Icons.local_library_outlined, size: 20),
            label: Text(
              selectedLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: 48,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: AppButton.textIcon(
            icon: const Icon(Icons.expand_more_rounded),
            label: Text(selectedLabel),
            onPressed: onTap,
          ),
        ),
      ),
    );
  }
}

bool _matchesShelfBook(String query, String title, String author) =>
    query.isEmpty ||
    title.toLowerCase().contains(query) ||
    author.toLowerCase().contains(query);

class _ShelfSearchField extends StatefulWidget {
  const _ShelfSearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<_ShelfSearchField> createState() => _ShelfSearchFieldState();
}

class _ShelfSearchFieldState extends State<_ShelfSearchField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: AppTextField(
      key: const ValueKey('bookshelf-search'),
      controller: widget.controller,
      focusNode: _focus,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon:
            usesAppleGlass
                ? AppIconButton(
                  tooltip: '搜索书架',
                  icon: const Icon(Icons.search),
                  onPressed: _focus.requestFocus,
                )
                : const Icon(Icons.search_rounded),
        hintText: '查找书名、作者',
        border:
            usesMaterialYou
                ? null
                : const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(28)),
                ),
        suffixIcon:
            widget.controller.text.isEmpty
                ? null
                : AppIconButton(
                  tooltip: '清除搜索',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    widget.controller.clear();
                    widget.onChanged('');
                  },
                ),
      ),
      onChanged: widget.onChanged,
      onSubmitted: (_) => FocusScope.of(context).unfocus(),
    ),
  );
}

Future<void> _showShelfCapacity(BuildContext context, String tip) =>
    showAdaptiveDialog<void>(
      context: context,
      builder:
          (dialogContext) => AlertDialog.adaptive(
            title: const Text('书架容量'),
            content: Text(tip),
            actions: [
              if (usesMaterialYou)
                AppButton.text(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('知道了'),
                ),
            ],
          ),
    );

Future<bool> _confirmWenku8ShelfAction(
  BuildContext context,
  Wenku8ShelfAction action,
) async {
  if (!context.mounted) return false;
  final digits = RegExp(r'^\d{1,12}$');
  if (!digits.hasMatch(action.from) ||
      (action.to != '-1' && !digits.hasMatch(action.to)) ||
      !action.bids.every(digits.hasMatch)) {
    return false;
  }
  final apiHost = context.read<ApiHostCubit>().state;
  final effectiveHost = apiHost.isEmpty ? 'https://www.wenku8.net' : apiHost;
  final bidsJs = action.bids
      .map(
        (bid) => '''
      (function(){ var i=document.createElement('input');i.type='hidden';i.name='checkid[]';i.value='$bid';f.appendChild(i); })();
    ''',
      )
      .join('');
  final jsAction = '''
(function() {
var f = document.createElement('form');
f.method = 'POST';
f.action = '$effectiveHost/modules/article/bookcase.php';
$bidsJs
var fields = {classlist: '${action.from}', checkall: 'checkall', newclassid: '${action.to}', classid: '${action.from}'};
Object.keys(fields).forEach(function(k) {
  var i = document.createElement('input'); i.type = 'hidden'; i.name = k; i.value = fields[k];
  f.appendChild(i);
});
document.body.appendChild(f);
f.submit();
})();
''';
  return await showAdaptiveDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder:
            (dialog) => Dialog.fullscreen(
              child: CfActionLoader(
                apiHost: effectiveHost,
                jsAction: jsAction,
                successUrlKeyword: 'bookcase.php',
                successBodyKeyword: '处理成功',
                onSuccess: () => Navigator.pop(dialog, true),
                onError: (_) => Navigator.pop(dialog, false),
              ),
            ),
      ) ??
      false;
}
