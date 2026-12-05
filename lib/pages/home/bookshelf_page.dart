import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/models/book_detail_hint.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/comic_library_tabs.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/pages/local_epub_library_page.dart';
import 'package:wild/services/bookshelf_organization.dart';
import 'package:wild/settings/settings_widgets.dart' show chooseSetting;
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart'
    show LocalShelfEntry, coverForBook, selectSource;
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
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/theme/ios_glass_theme.dart' show iosHomeTitleStyle;
import 'package:wild/widgets/novel_card.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_website.dart';

part 'bookshelf_classic_page.dart';

enum _ShelfMode { browse, select, reorder }

typedef _ShelfScope =
    ({
      SourceId? source,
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
  const _OrganizedBookshelfPage() : folderId = null, initialSource = null;

  const _OrganizedBookshelfPage.folder({
    required this.folderId,
    required this.initialSource,
  });

  final String? folderId;
  final SourceId? initialSource;

  @override
  State<_OrganizedBookshelfPage> createState() =>
      _OrganizedBookshelfPageState();
}

class _OrganizedBookshelfPageState extends State<_OrganizedBookshelfPage> {
  late SourceId? _sourceFilter = widget.initialSource;
  bool _showingComics = ComicWorkspaceController.instance.comicModeActive.value;
  late final BookshelfCubit _cubit = context.read<BookshelfCubit>();
  BookshelfOrganization get _organization => _cubit.organization;
  _ShelfMode _mode = _ShelfMode.browse;
  _ShelfScope? _editingScope;
  final _selection = <String>{};
  bool _busy = false, _openingBook = false;

  @override
  void initState() {
    super.initState();
    unawaited(_organization.load());
    if (widget.folderId == null && widget.initialSource == null) {
      ComicWorkspaceController.instance.comicModeActive.addListener(
        _syncComicMode,
      );
    }
  }

  @override
  void dispose() {
    if (widget.folderId == null && widget.initialSource == null) {
      ComicWorkspaceController.instance.comicModeActive.removeListener(
        _syncComicMode,
      );
    }
    super.dispose();
  }

  void _syncComicMode() {
    if (!mounted) return;
    final active = ComicWorkspaceController.instance.comicModeActive.value;
    if (_showingComics == active) return;
    setState(() {
      _showingComics = active;
      _editingScope = null;
      _mode = _ShelfMode.browse;
      _selection.clear();
    });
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
    final showingComics = _showingComics && folderId == null;
    final sources = _shelfSources(state);
    final source =
        folderId != null || sources.contains(_sourceFilter)
            ? _sourceFilter
            : null;
    final wenku8Only = !showingComics && source == SourceId.wenku8;
    final showWenku8 =
        !showingComics && state.wenku8Enabled && (source == null || wenku8Only);
    final scope = (
      source: source,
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
        source == null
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
    final ids =
        folderId == null
            ? _organization.rootKeys(books.keys, source: source)
            : [
              for (final id in folder?.books ?? const <String>[])
                if (books.containsKey(id)) id,
            ];
    final selected =
        mode == _ShelfMode.select
            ? ids.where(_selection.contains).toSet()
            : <String>{};
    final selectedBooks = selected.where(books.containsKey).toSet();
    final selectedFolders = selected.difference(selectedBooks);
    final destinations =
        selectedBooks.isEmpty || selectedFolders.isNotEmpty
            ? const <BookshelfDestination>[]
            : _destinations(state, scope, selectedBooks);
    final editAvailable = _organization.isReady && !_busy;
    final actions = <AppleGlassAction>[
      if (showingComics)
        ...[]
      else if (!editing) ...[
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
              editAvailable && ids.isNotEmpty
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
                  ? () => _move(scope, selectedBooks, destinations)
                  : null,
        ),
        AppleGlassAction(
          id: 'delete',
          label: '删除所选项目',
          symbol: 'trash',
          fallbackIcon: apple ? CupertinoIcons.trash : Icons.delete_outline,
          onPressed:
              editAvailable && selected.isNotEmpty
                  ? () => _delete(scope, selectedBooks, selectedFolders)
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
    final showFilters = !editing && folderId == null;
    final showGroups =
        showFilters && wenku8Only && state.bookcases.isNotEmpty;
    final sourceLeading = apple && showFilters;
    final sourceLeadingWidth =
        sourceLeading
            ? AppleGlassSourceGeometry.widthFor(
                  MediaQuery.sizeOf(context).width,
                ) +
                AppleGlassSourceGeometry.leadingInset
            : null;
    final bottomFilters = showFilters && !apple;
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
        folder?.title ?? (folderId == null ? (apple ? '书架' : '我的书架') : '文件夹');
    final routeScope =
        '${source?.name ?? 'all'}/${scope.group ?? ''}/${folderId ?? ''}';

    return IosTopBarScaffold(
      appBar: AppBar(
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: apple ? iosHomeTitleStyle : null,
        ),
        centerTitle: apple && !editing,
        automaticallyImplyLeading: folderId != null,
        leadingWidth: sourceLeading ? sourceLeadingWidth : null,
        leading:
            sourceLeading
                ? Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppleGlassSourceGeometry.leadingInset,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _ShelfSourcePicker(
                      sources: sources,
                      source: source,
                      showingComics: showingComics,
                      onSelectComics:
                          folderId == null
                              ? () {
                                ComicWorkspaceController.instance.setComicMode(
                                  true,
                                );
                                setState(() {
                                  _showingComics = true;
                                  _editingScope = null;
                                  _mode = _ShelfMode.browse;
                                  _selection.clear();
                                });
                              }
                              : null,
                      compact: true,
                      onSelected: (value) {
                        ComicWorkspaceController.instance.setComicMode(false);
                        setState(() {
                          _showingComics = false;
                          _sourceFilter = value;
                          _editingScope = null;
                          _mode = _ShelfMode.browse;
                          _selection.clear();
                        });
                      },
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
            if (showFilters && supportsLocalEpub && !showingComics)
              _shelfLocalLibraryButton(context),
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
            (bottomFilters ? 48 : 0) +
                (showGroups ? (apple ? 60 : 48) : 0) +
                (refreshing || _busy ? 3 : 0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (bottomFilters)
                _ShelfSourcePicker(
                  sources: sources,
                  source: source,
                  showingComics: showingComics,
                  onSelectComics:
                      folderId == null
                          ? () {
                            ComicWorkspaceController.instance.setComicMode(
                              true,
                            );
                            setState(() {
                              _showingComics = true;
                              _editingScope = null;
                              _mode = _ShelfMode.browse;
                              _selection.clear();
                            });
                          }
                          : null,
                  onSelected: (value) {
                    ComicWorkspaceController.instance.setComicMode(false);
                    setState(() {
                      _showingComics = false;
                      _sourceFilter = value;
                      _editingScope = null;
                      _mode = _ShelfMode.browse;
                      _selection.clear();
                    });
                  },
                ),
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
      body:
          showingComics
              ? ComicRepositoryBuilder(
                builder: (_, repo) => ComicBookshelfView(repository: repo),
              )
              : RefreshIndicator.adaptive(
        onRefresh:
            () => _refresh(showWenku8: showWenku8, wenku8Only: wenku8Only),
        child: CustomScrollView(
          key: PageStorageKey('bookshelf/$routeScope'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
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
            if (!wenku8Only && state.localReadFailed)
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
            if (ids.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child:
                        refreshing || (!wenku8Only && state.isLoadingLocalBooks)
                            ? const AppLoadingIndicator()
                            : Text(folderId == null ? '书架为空' : '文件夹为空'),
                  ),
                ),
              ),
            if (ids.isNotEmpty)
              SliverPadding(
                padding: padding,
                sliver: BookshelfGrid(
                  key: ValueKey(scope),
                  ids: ids,
                  showSource: source == null,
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
                          allRootKeys: _organization.rootKeys(allBooks.keys),
                        ),
                      ),
                  tile: (context, id) {
                    final selecting = mode == _ShelfMode.select;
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
                    final previews =
                        tileFolder.books
                            .where(books.containsKey)
                            .take(4)
                            .map((bookId) => _shelfCover(books[bookId]!))
                            .toList();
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
                              : () => _openFolder(tileFolder, source),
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
  }) async {
    if (_busy) return;
    await Future.wait([
      if (showWenku8) _cubit.loadBookcases(),
      if (!wenku8Only) _cubit.loadLocalShelves(refresh: true),
    ]);
    await _cubit.refreshUnreadCounts();
  }

  void _setMode(_ShelfScope scope, _ShelfMode mode, {String? selectedId}) =>
      setState(() {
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
              ? _organization.createFolder(title, source: scope.source)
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
          folder.visibleFor(scope.source) &&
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
    Set<String> folders,
  ) async {
    final confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder:
          (dialog) => AlertDialog.adaptive(
            title: const Text('删除所选项目？'),
            content: Text(
              [
                if (books.isNotEmpty) '所选 ${books.length} 本书将从书架移除。',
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
      final removed = await _cubit.removeShelfBooks(
        books,
        confirm:
            (action) async =>
                mounted && await _confirmWenku8ShelfAction(context, action),
      );
      await _organization.removeItems(books: removed, folderIds: folders);
      if (!mounted) return;
      setState(() => _selection.removeAll({...removed, ...folders}));
      final remaining = books.length - removed.length;
      if (remaining > 0) _message('有 $remaining 本书未能移除，可重试。');
    });
  }

  void _openFolder(BookshelfFolder folder, SourceId? source) =>
      Navigator.of(context).push(
        HorizontalCoverPageRoute(
          builder:
              (_) => _OrganizedBookshelfPage.folder(
                folderId: folder.id,
                initialSource: source,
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
      cover = Hero(
        tag: _coverFlight.tag,
        transitionOnUserGestures: true,
        createRectTween: BookCoverFlight.rectTween,
        child: cover,
      );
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

List<SourceId?> _shelfSources(BookshelfState state) => [
  null,
  if (state.wenku8Enabled) SourceId.wenku8,
  for (final entry in state.localBooks.entries)
    if (entry.value.isNotEmpty) entry.key,
];

class _ShelfSourcePicker extends StatelessWidget {
  const _ShelfSourcePicker({
    required this.sources,
    required this.source,
    required this.onSelected,
    this.showingComics = false,
    this.onSelectComics,
    this.compact = false,
  });

  final List<SourceId?> sources;
  final SourceId? source;
  final ValueChanged<SourceId?> onSelected;
  final bool showingComics;
  final VoidCallback? onSelectComics;
  final bool compact;

  Future<void> _pickSource(BuildContext context) async {
    final options = <int, String>{
      for (var i = 0; i < sources.length; i++) i: sources[i]?.label ?? '全部书源',
      if (onSelectComics != null) sources.length: '拷贝漫画',
    };
    final currentIndex =
        showingComics && onSelectComics != null
            ? sources.length
            : sources.indexOf(source);
    final index = await chooseSetting(context, '书架筛选', options, currentIndex);
    if (!context.mounted || index == null) return;
    if (onSelectComics != null && index == sources.length) {
      onSelectComics!();
      return;
    }
    onSelected(sources[index]);
  }

  @override
  Widget build(BuildContext context) {
    final labelText = showingComics ? '拷贝漫画' : (source?.label ?? '全部书源');
    final VoidCallback? onTap =
        sources.length == 1 && onSelectComics == null
            ? null
            : () => _pickSource(context);
    if (usesAppleGlass) {
      final pill = AppleGlassMenu(
        key: const ValueKey('bookshelf-source-filter-capsule'),
        label: labelText,
        width: AppleGlassSourceGeometry.widthFor(
          MediaQuery.sizeOf(context).width,
        ),
        symbol: 'books.vertical',
        sourceStyle: true,
        selected:
            showingComics && onSelectComics != null
                ? 'comics:copy'
                : (source?.name ?? 'all'),
        items: [
          for (final item in sources)
            {'value': item?.name ?? 'all', 'label': item?.label ?? '全部书源'},
          if (onSelectComics != null)
            const {'value': 'comics:copy', 'label': '拷贝漫画'},
        ],
        semanticsLabel: '书架筛选，当前$labelText',
        onSelect: (value) {
          if (onSelectComics != null && value == 'comics:copy') {
            onSelectComics!();
            return;
          }
          for (final candidate in sources) {
            if ((candidate?.name ?? 'all') == value) {
              onSelected(candidate);
              break;
            }
          }
        },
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
    return SizedBox(
      height: 48,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: AppButton.textIcon(
            icon: const Icon(Icons.expand_more_rounded),
            label: Text(labelText),
            onPressed: onTap,
          ),
        ),
      ),
    );
  }
}

Future<void> _showShelfCapacity(BuildContext context, String tip) =>
    showAdaptiveDialog<void>(
      context: context,
      builder:
          (_) => AlertDialog.adaptive(
            title: const Text('书架容量'),
            content: Text(tip),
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
