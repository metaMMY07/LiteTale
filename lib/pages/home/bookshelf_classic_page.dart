part of 'bookshelf_page.dart';

class _ClassicBookshelfPage extends StatefulWidget {
  const _ClassicBookshelfPage();

  @override
  State<_ClassicBookshelfPage> createState() => _ClassicBookshelfPageState();
}

class _ClassicBookshelfPageState extends State<_ClassicBookshelfPage> {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BookshelfCubit, BookshelfState>(
      builder: _buildMainScaffold,
    );
  }

  List<AllComicShelfEntry> _allComicEntries = const [];
  bool _comicsLoaded = false;
  int _comicLoadRequest = 0;
  bool _openingBook = false;
  bool _movingSelection = false;
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    final comics = ComicWorkspaceController.instance;
    _allComicEntries = comics.peekOpenBookmarks();
    unawaited(_loadAllComics());
    bookshelfSelectedSource.addListener(_onBookshelfSourceChanged);
    sourceRevision.addListener(_onLibraryOrRepoChanged);
    comics.libraryRevision.addListener(_onLibraryOrRepoChanged);
    comics.repositoryRevision.addListener(_onLibraryOrRepoChanged);
  }

  @override
  void dispose() {
    _search.dispose();
    final comics = ComicWorkspaceController.instance;
    bookshelfSelectedSource.removeListener(_onBookshelfSourceChanged);
    sourceRevision.removeListener(_onLibraryOrRepoChanged);
    comics.libraryRevision.removeListener(_onLibraryOrRepoChanged);
    comics.repositoryRevision.removeListener(_onLibraryOrRepoChanged);
    super.dispose();
  }

  void _onBookshelfSourceChanged() {
    if (!mounted) return;
    setState(() {});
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

  void _onPickSource(BookshelfCubit cubit, String value) {
    if (cubit.state.isSelecting) cubit.toggleSelectMode();
    unawaited(selectBookshelfSource(value));
  }

  Future<void> _confirmRemoveComic(AllComicShelfEntry entry) async {
    final removed = await _confirmAndRemoveShelfComic(
      context,
      entry,
      onError: () {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(context.ui('未能移除漫画，请重试。'))));
        }
      },
    );
    if (removed && mounted) await _loadAllComics();
  }

  Future<void> _openComic(AllComicShelfEntry entry) async {
    if (_openingBook) return;
    _openingBook = true;
    final route = ModalRoute.of(context);
    try {
      final repo =
          entry.repository ??
          await openComicRepositoryForSource(context, entry.sourceValue);
      if (repo == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.ui('该漫画源已移除，请重新导入后查看'))),
          );
        }
        return;
      }
      if (!mounted || route?.isCurrent == false) return;
      await openComicDetail(
        context,
        repository: repo,
        comic: entry.bookmark.comic,
      );
      if (mounted) {
        unawaited(_loadAllComics());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.ui('暂时无法打开这本漫画，请重试。'))));
      }
    } finally {
      _openingBook = false;
    }
  }

  Widget _buildMainScaffold(BuildContext context, BookshelfState state) {
    final cubit = context.read<BookshelfCubit>();
    final entries = _shelfSourceEntries(
      state,
      _allComicEntries,
      includeComics: true,
    );
    final saved = bookshelfSelectedSource.value;
    final stillLoading =
        !_comicsLoaded ||
        state.isLoadingLocalBooks ||
        (state.wenku8Enabled && state.status == BookshelfStatus.initial);
    final effectiveValue =
        saved == 'all' || entries.any((e) => e.value == saved) || stillLoading
            ? saved
            : 'all';
    final isAllSources = effectiveValue == 'all';
    final showingComics = effectiveValue.startsWith('comics:');
    final SourceId? source =
        (isAllSources || showingComics)
            ? null
            : _resolveShelfNovelSource(state, effectiveValue);
    final selectedValue = effectiveValue;
    final selectedLabel = _shelfSourceLabel(
      effectiveValue,
      isAllSources: isAllSources,
      showingComics: showingComics,
      source: source,
      sourceEntries: entries,
      comicEntries: _allComicEntries,
    );
    final wenku8Only =
        !showingComics && !isAllSources && source == SourceId.wenku8;
    final showWenku8 =
        !showingComics && state.wenku8Enabled && (source == null || wenku8Only);
    final selecting = wenku8Only && state.isSelecting;
    final query = selecting ? '' : _query.trim().toLowerCase();
    final books =
        showingComics
            ? const <LocalShelfEntry>[]
            : <LocalShelfEntry>[
                  if (showWenku8)
                    for (final book
                        in wenku8Only
                            ? state.getCurrentBooks() ?? const <BookcaseItem>[]
                            : state.wenku8Books)
                      (book: book, coverUrl: ''),
                  for (final entry in state.localBooks.entries)
                    if (source == null || source == entry.key) ...entry.value,
                ]
                .where(
                  (entry) => _matchesShelfBook(
                    query,
                    entry.book.title,
                    entry.book.author,
                  ),
                )
                .toList();
    final comicEntries =
        isAllSources
            ? _allComicEntries
            : showingComics
            ? _allComicEntries
                .where((entry) => entry.sourceValue == effectiveValue)
                .toList()
            : const <AllComicShelfEntry>[];
    final matchingComics =
        comicEntries
            .where(
              (entry) => _matchesShelfBook(
                query,
                entry.bookmark.comic.title,
                entry.bookmark.comic.authorLabel,
              ),
            )
            .toList();
    final totalItems = books.length + matchingComics.length;

    Future<void> refresh() async {
      await Future.wait([
        if (showWenku8) cubit.loadBookcases(),
        if (!showingComics && !wenku8Only)
          cubit.loadLocalShelves(refresh: true),
        if (isAllSources || showingComics) _loadAllComics(),
      ]);
      await cubit.refreshUnreadCounts();
    }

    final filters = _ShelfSourcePicker(
      entries: entries,
      selectedValue: selectedValue,
      selectedLabel: selectedLabel,
      compact: true,
      onSelected: (value) => _onPickSource(cubit, value),
    );
    final groups =
        !showingComics && wenku8Only && state.bookcases.isNotEmpty
            ? _shelfGroupChips(
              labels: state.bookcases.map((group) => group.title).toList(),
              index: state.bookcases.indexWhere(
                (group) => group.id == state.currentCaseId,
              ),
              onSelect:
                  (index) => cubit.selectBookcase(state.bookcases[index].id),
            )
            : null;
    final isRefreshing = !showingComics && showWenku8 && state.isRefreshing;
    final hasBooks = totalItems > 0;
    final padding = IosDockInsets.scrollPadding(
      context,
      const EdgeInsets.all(8),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(context.ui('我的书架')),
        automaticallyImplyLeading: false,
        leadingWidth: MediaQuery.sizeOf(context).width.clamp(0, 400) * .42,
        leading: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
          child: filters,
        ),
        actions: [
          if (supportsLocalEpub &&
              !selecting &&
              (!showingComics ||
                  Theme.of(context).platform == TargetPlatform.android))
            _shelfLocalLibraryButton(context, comics: showingComics),
          if (selecting) ...[
            AppIconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed:
                  state.selectedBids.isEmpty
                      ? null
                      : () => _showDeleteConfirmDialog(context),
            ),
            AppIconButton(
              icon: const Icon(Icons.move_to_inbox),
              onPressed:
                  state.selectedBids.isEmpty
                      ? null
                      : () => _showMoveDialog(context),
            ),
            AppIconButton(
              icon: const Icon(Icons.close),
              onPressed: cubit.toggleSelectMode,
            ),
          ] else if (wenku8Only && state.bookcases.isNotEmpty) ...[
            if (state.tip.isNotEmpty)
              AppIconButton(
                icon: const Icon(Icons.info_outline),
                onPressed: () => _showShelfCapacity(context, state.tip),
              ),
            AppIconButton(
              icon: const Icon(Icons.select_all),
              onPressed: () {
                FocusScope.of(context).unfocus();
                _search.clear();
                setState(() => _query = '');
                cubit.toggleSelectMode();
              },
            ),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(
            (groups == null ? 0 : 48) + (isRefreshing ? 3 : 0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (groups != null) groups,
              if (isRefreshing) const LinearProgressIndicator(minHeight: 3),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          if (showWenku8 && state.errorMessage != null)
            MaterialBanner(
              content: Text('文库8 · ${state.errorMessage!}'),
              actions: [
                if (wenku8Only)
                  const SourceWebsiteLink(source: SourceId.wenku8),
                AppButton.text(
                  onPressed: isRefreshing ? null : cubit.loadBookcases,
                  child: Text(context.ui('重试')),
                ),
              ],
            ),
          if (!showingComics && !wenku8Only && state.localReadFailed)
            MaterialBanner(
              content: Text(context.ui('部分本机收藏暂时无法读取')),
              actions: [
                AppButton.text(
                  onPressed:
                      state.isLoadingLocalBooks
                          ? null
                          : () => cubit.loadLocalShelves(refresh: true),
                  child: Text(context.ui('重试')),
                ),
              ],
            ),
          Expanded(
            child:
                wenku8Only && isRefreshing && state.getCurrentBooks() == null
                    ? SourceLoadingIndicator(
                      source: SourceId.wenku8,
                      requestKey: state.currentCaseId,
                    )
                    : RefreshIndicator.adaptive(
                      onRefresh: refresh,
                      child: CustomScrollView(
                        key: PageStorageKey(selectedValue),
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          if (!selecting)
                            SliverToBoxAdapter(
                              child: BookshelfSearchField(
                                controller: _search,
                                onChanged:
                                    (value) => setState(() => _query = value),
                              ),
                            ),
                          if (showWenku8 &&
                              state.status == BookshelfStatus.initial)
                            SliverToBoxAdapter(
                              child: Center(
                                child: AppButton.text(
                                  onPressed: cubit.loadBookcases,
                                  child: Text(context.ui('加载文库8书架')),
                                ),
                              ),
                            ),
                          if (!hasBooks && !isRefreshing)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.all(32),
                                child: Center(
                                  child:
                                      query.isNotEmpty && !stillLoading
                                          ? Text(context.ui('未找到匹配的书籍'))
                                          : showingComics
                                          ? (!_comicsLoaded
                                              ? const AppLoadingIndicator()
                                              : Text(context.ui('暂无收藏的漫画')))
                                          : !wenku8Only &&
                                              state.isLoadingLocalBooks
                                          ? const AppLoadingIndicator()
                                          : Text(context.ui('书架为空')),
                                ),
                              ),
                            ),
                          if (hasBooks)
                            SliverPadding(
                              padding: padding,
                              sliver: SliverGrid(
                                gridDelegate: const BookGridDelegate(
                                  childAspectRatio: 0.7,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                                delegate: SliverChildBuilderDelegate((
                                  context,
                                  index,
                                ) {
                                  if (index >= books.length) {
                                    final comicEntry =
                                        matchingComics[index - books.length];
                                    return ComicCoverCard(
                                      key: ValueKey(comicEntry.key),
                                      comic: comicEntry.bookmark.comic,
                                      subtitle:
                                          isAllSources
                                              ? comicEntry.sourceLabel
                                              : '',
                                      onTap: (_) => _openComic(comicEntry),
                                      onLongPress:
                                          () => _confirmRemoveComic(comicEntry),
                                    );
                                  }
                                  final entry = books[index];
                                  final item = entry.book;
                                  final cover = _shelfCover(entry);
                                  return _ShelfNovelCard(
                                    key: ValueKey(item.aid),
                                    title: item.title,
                                    cover: cover,
                                    unreadCount: state.unreadCounts[item.aid],
                                    showSource: source == null,
                                    selecting: selecting,
                                    selected: state.isBookSelected(item.bid),
                                    onTap:
                                        selecting
                                            ? () => cubit.toggleBookSelection(
                                              item.bid,
                                            )
                                            : null,
                                    onOpen:
                                        selecting
                                            ? null
                                            : (flight) => _openBook(
                                              item,
                                              cover.source,
                                              cover.url,
                                              flight,
                                            ),
                                    onLongPress:
                                        wenku8Only && !selecting
                                            ? () {
                                              cubit.toggleSelectMode();
                                              cubit.toggleBookSelection(
                                                item.bid,
                                              );
                                            }
                                            : null,
                                  );
                                }, childCount: totalItems),
                              ),
                            ),
                        ],
                      ),
                    ),
          ),
        ],
      ),
    );
  }

  Future<void> _openBook(
    BookcaseItem item,
    SourceId source,
    String cover, [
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
      // This source's existing site session is only active while selected.
      if (source == SourceId.bili && activeSource.value != source) {
        await selectSource(source);
      }
      if (!mounted || route?.isCurrent == false) return;
      BookDetailHint.remember(item.aid, item.title, cover);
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
      if (mounted) {
        unawaited(context.read<BookshelfCubit>().refreshUnreadCounts());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.ui('暂时无法打开这本书，请重试。'))));
      }
    } finally {
      pendingFlight?.image.dispose();
      _openingBook = false;
    }
  }

  Future<void> _showDeleteConfirmDialog(BuildContext context) async {
    final confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder:
          (dialog) => AlertDialog.adaptive(
            title: Text(context.ui('确认删除')),
            content: Text(context.ui('确定要删除选中的书籍吗？')),
            actions: [
              AppButton.text(
                onPressed: () => Navigator.pop(dialog),
                child: Text(context.ui('取消')),
              ),
              AppButton.text(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(context.ui('删除')),
              ),
            ],
          ),
    );
    if (confirmed == true && context.mounted) {
      await _moveSelection(context, '-1');
    }
  }

  Future<void> _showMoveDialog(BuildContext context) async {
    final state = context.read<BookshelfCubit>().state;
    final destination = await showAdaptiveDialog<String>(
      context: context,
      builder:
          (dialog) => AlertDialog.adaptive(
            title: Text(context.ui('移动到书架')),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: state.bookcases.length,
                itemBuilder: (context, index) {
                  final group = state.bookcases[index];
                  if (group.id == state.currentCaseId) {
                    return const SizedBox.shrink();
                  }
                  return ListTile(
                    title: Text(group.title),
                    onTap: () => Navigator.pop(dialog, group.id),
                  );
                },
              ),
            ),
            actions: [
              AppButton.text(
                onPressed: () => Navigator.pop(dialog),
                child: Text(context.ui('取消')),
              ),
            ],
          ),
    );
    if (destination != null && context.mounted) {
      await _moveSelection(context, destination);
    }
  }

  Future<void> _moveSelection(BuildContext context, String destination) async {
    if (_movingSelection) return;
    _movingSelection = true;
    try {
      await context.read<BookshelfCubit>().moveSelectedBooks(
        destination,
        confirm: (action) => _confirmWenku8ShelfAction(context, action),
      );
    } finally {
      _movingSelection = false;
    }
  }
}

Widget _shelfLocalLibraryButton(BuildContext context, {bool comics = false}) {
  final label = comics ? context.ui('本地漫画') : context.ui('本地书籍');
  void openLibrary() => Navigator.of(context).push(
    HorizontalCoverPageRoute(
      builder: (_) => LocalEpubLibraryPage(startInComics: comics),
    ),
  );
  if (MediaQuery.sizeOf(context).width < 600) {
    return AppIconButton(
      tooltip: label,
      icon: const Icon(Icons.folder_open_rounded),
      onPressed: openLibrary,
    );
  }
  return AppButton.textIcon(
    icon: const Icon(Icons.folder_open_rounded),
    label: Text(label),
    onPressed: openLibrary,
  );
}

Widget _shelfGroupChips({
  required List<String> labels,
  required int index,
  required ValueChanged<int> onSelect,
}) => SizedBox(
  height: 48,
  child: ListView.separated(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    itemCount: labels.length,
    separatorBuilder: (_, __) => const SizedBox(width: 8),
    itemBuilder:
        (context, i) => Center(
          child: FilterChip(
            label: Text(labels[i]),
            selected: i == index,
            onSelected: (selected) {
              if (selected) onSelect(i);
            },
          ),
        ),
  ),
);

class _ShelfNovelCard extends StatefulWidget {
  const _ShelfNovelCard({
    super.key,
    required this.title,
    required this.cover,
    required this.unreadCount,
    required this.showSource,
    required this.selecting,
    required this.selected,
    this.onTap,
    this.onOpen,
    this.onLongPress,
  });

  final String title;
  final ShelfCover cover;
  final int? unreadCount;
  final bool showSource, selecting, selected;
  final VoidCallback? onTap, onLongPress;
  final ValueChanged<BookCoverFlight?>? onOpen;

  @override
  State<_ShelfNovelCard> createState() => _ShelfNovelCardState();
}

class _ShelfNovelCardState extends State<_ShelfNovelCard> {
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
  void didUpdateWidget(_ShelfNovelCard oldWidget) {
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
    final colors = Theme.of(context).colorScheme;
    final count = widget.unreadCount;
    final animate = _animates && !widget.selecting;

    final content = Stack(
      children: [
        NovelCard(
          title: widget.title,
          coverUrl: widget.cover.url,
          source: widget.cover.source,
          padding: const EdgeInsets.all(8.0),
          author: widget.showSource ? widget.cover.source.label : null,
          showAuthor: widget.showSource,
          transitionTag: animate ? _coverFlight.tag : null,
          onImage: animate ? _coverFlight.updateImage : null,
          onCoverLayout: animate ? _coverFlight.updateViewport : null,
          coverBadge:
              count != null && count > 0 ? BookshelfUnreadBadge(count) : null,
        ),
        if (widget.selecting)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              width: 24,
              height: 24,
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: widget.selected ? colors.primary : colors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.selected ? colors.primary : colors.outline,
                  width: 2,
                ),
              ),
              child:
                  widget.selected
                      ? Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: colors.onPrimary,
                      )
                      : null,
            ),
          ),
      ],
    );
    final onTap =
        widget.selecting
            ? widget.onTap
            : widget.onOpen != null
            ? _open
            : widget.onTap;
    if (usesMaterialYou || usesAppleGlass) {
      return Semantics(
        button: onTap != null,
        selected: widget.selected,
        child: BookCardInk(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: widget.onLongPress,
          child: IgnorePointer(ignoring: widget.selecting, child: content),
        ),
      );
    }
    return GestureDetector(
      onTap: onTap,
      onLongPress: widget.onLongPress,
      child: content,
    );
  }
}
