import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/theme/ios_glass_theme.dart' show iosHomeTitleStyle;
import 'package:wild/widgets/bookshelf_grid.dart';
import 'package:wild/widgets/bookshelf_search_field.dart';
import 'package:wild/widgets/bookshelf_sheets.dart';
import 'package:wild/widgets/bookshelf_tile.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/models/book_detail_hint.dart';
import 'package:wild/services/epub/epub_library_query.dart';
import 'package:wild/services/epub/epub_models.dart';
import 'package:wild/services/epub/epub_parser.dart'
    show comicArchiveExtensions, localDocumentExtensions;
import 'package:wild/services/epub/local_epub_library.dart';
import 'package:wild/services/epub/local_epub_organization.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' as api;
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/cached_image.dart';
import 'package:wild/widgets/platform_controls.dart';

import 'local_epub_library_controls.dart';
import 'local_epub_comic_route.dart';

enum _EpubSection { all, novels, comics }

class LocalEpubLibraryPage extends StatefulWidget {
  const LocalEpubLibraryPage({
    super.key,
    this.library,
    this.pickFiles,
    this.folderId,
    this.startInComics = false,
  });
  final String? folderId;
  final bool startInComics;
  final LocalEpubLibrary? library;
  final Future<List<XFile>> Function()? pickFiles;

  @override
  State<LocalEpubLibraryPage> createState() => _LocalEpubLibraryPageState();
}

class _LocalEpubLibraryPageState extends State<LocalEpubLibraryPage> {
  late final _library = widget.library ?? LocalEpubLibrary.instance;
  late final _organization = _library.organization;
  late final _queue = _library.imports;
  final _search = TextEditingController();
  final _selected = <String>{};
  bool _picking = false, _busy = false, _selecting = false, _choosing = false;
  String? _error;
  String _query = '';

  _EpubSection _section = _EpubSection.all;
  bool _checkedLegacy = false;
  bool _opening = false, _reordering = false;
  bool get _ios => Theme.of(context).platform == TargetPlatform.iOS;
  String get _importLabel => context.ui(
    _ios
        ? '导入文件'
        : _android
        ? '导入书籍'
        : '导入 EPUB',
  );
  bool get _android => Theme.of(context).platform == TargetPlatform.android;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((_android || _ios) && !_checkedLegacy) {
      _checkedLegacy = true;
      if (_ios) {
        _section =
            widget.startInComics ||
                    (widget.folderId == null &&
                        !_library.books.any(
                          (book) => !_library.isComic(book.id),
                        ))
                ? _EpubSection.comics
                : _EpubSection.novels;
      } else if (widget.startInComics) {
        _section = _EpubSection.comics;
      }
      unawaited(_indexOlderBooks());
    }
  }

  Future<void> _indexOlderBooks() async {
    for (final book in _library.books) {
      if (!mounted) return;
      if (_library.comicIndex(book.id) != null) continue;
      try {
        await _library.ensureComicIndex(book.id);
      } catch (_) {
        // A damaged book must not block the rest of the library.
      }
    }
  }

  bool get _canEdit => !_busy && !_picking && !_queue.isRunning;

  Future<void> _import() async {
    if (!_canEdit) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final files =
          await (widget.pickFiles?.call() ??
              openFiles(
                acceptedTypeGroups: [
                  XTypeGroup(
                    label: context.ui('本地书籍'),
                    extensions: [
                      'epub',
                      if (_ios || _android) ...comicArchiveExtensions,
                      if (_android || _ios) ...[
                        ...localDocumentExtensions,
                        'pdf',
                      ],
                    ],
                    mimeTypes: const [
                      'application/epub+zip',
                      'application/zip',
                      'application/octet-stream',
                      'application/vnd.comicbook+zip',
                      'application/x-cbz',
                      'application/pdf',
                      'text/plain',
                      'text/markdown',
                      'text/html',
                      'application/xhtml+xml',
                      'application/xml',
                      'application/x-fictionbook+xml',
                      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                    ],
                    // Files providers can expose CBZ as untyped data. The
                    // library checks the extension and validates every page.
                    uniformTypeIdentifiers:
                        _ios
                            ? const ['public.data']
                            : const ['org.idpf.epub-container'],
                  ),
                ],
              ));
      if (files.isEmpty || !mounted) return;
      String? target;
      if (!_ios &&
          _organization.isReady &&
          _organization.collections.isNotEmpty) {
        setState(() => _choosing = true);
        target = await chooseEpubCollection(
          context,
          _organization,
          title: context.uiFormat('导入 {0} 本', [files.length]),
          initial: _organization.selectedCollection,
          allowUnfiled: true,
        );
        if (mounted) setState(() => _choosing = false);
        if (target == null || !mounted) return;
      }
      if (!_ios &&
          _organization.isReady &&
          _organization.selectedCollection !=
              (target == null || target.isEmpty ? allEpubs : target)) {
        // Display the target shelf so successful imports are visible immediately.
        // A preference write failure must not stop the archive import.
        try {
          await _organization.selectCollection(
            target == null || target.isEmpty ? allEpubs : target,
          );
        } catch (_) {}
        if (!mounted) return;
      }
      _search.clear();
      setState(() {
        _query = '';
        _selected.clear();
        _selecting = false;
        _picking = false;
      });
      // The queue is library-owned and continues after this route leaves.
      await _queue.start(
        files,
        collectionId: target == '' ? null : target,
        afterImport: _invalidateImportedPresentation,
      );
      if (mounted && _ios) {
        final added =
            _queue.items
                .map((item) => item.result?.book)
                .whereType<LocalEpubBook>();
        if (added.isNotEmpty &&
            !added.any(
              (b) =>
                  _library.isComic(b.id) == (_section == _EpubSection.comics),
            )) {
          setState(
            () =>
                _section =
                    _library.isComic(added.first.id)
                        ? _EpubSection.comics
                        : _EpubSection.novels,
          );
        }
      }
      if (mounted && _android && _section != _EpubSection.all) {
        final imported =
            _queue.items
                .map((item) => item.result?.book)
                .whereType<LocalEpubBook>();
        if (imported.any(
          (book) =>
              _library.isComic(book.id) != (_section == _EpubSection.comics),
        )) {
          setState(() => _section = _EpubSection.all);
        }
      }
    } catch (error) {
      if (mounted) {
        setState(
          () =>
              _error =
                  error is EpubImportException
                      ? error.message
                      : '未能导入，请检查文件、文件提供器或存储空间后重试。',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _picking = false;
          _choosing = false;
        });
      }
    }
  }

  Future<void> _organize(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        setState(
          () =>
              _error =
                  error is EpubOrganizationException
                      ? error.message
                      : '未能保存分类，请稍后重试。',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectCollection(String id) async {
    await _organize(() => _organization.selectCollection(id));
    if (mounted) {
      setState(() {
        _selected.clear();
        _selecting = false;
      });
    }
  }

  Future<void> _addToCollection(Set<String> bookIds) async {
    if (!_canEdit || !_organization.isReady || bookIds.isEmpty) return;
    if (_organization.collections.isEmpty) {
      await _manageCollections();
      if (!mounted || _organization.collections.isEmpty) return;
    }
    final target = await chooseEpubCollection(
      context,
      _organization,
      title: context.uiFormat('将 {0} 本加入分类', [bookIds.length]),
    );
    if (target == null || !mounted) return;
    await _organize(
      () => _organization.addBooks(target, bookIds.where(_library.contains)),
    );
  }

  Future<void> _manageCollections() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LocalEpubCollectionsPage(library: _library),
      ),
    );
    if (mounted) {
      setState(() {
        _selected.clear();
        _selecting = false;
      });
    }
  }

  Future<void> _open(LocalEpubBook book) async {
    if (!mounted || _opening || !_library.contains(book.id)) return;
    if (_organization.isReady) {
      unawaited(_organization.recordOpened(book.id).catchError((Object _) {}));
    }
    _opening = true;
    try {
      if (await tryOpenLocalComic(context, _library, book.id)) return;
      if (!mounted ||
          ModalRoute.of(context)?.isCurrent == false ||
          !identical(_library.book(book.id), book)) {
        return;
      }
      BookDetailHint.remember(book.id, book.title, book.coverUrl);
      await Navigator.pushNamed(context, '/novel/info', arguments: book.id);
    } finally {
      _opening = false;
    }
  }

  Future<void> _remove(LocalEpubBook book) async {
    if (!_canEdit) return;
    final confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog.adaptive(
            title: Text(context.ui('移除本地书籍')),
            content: Text(context.uiFormat('移除《{0}》及其本机阅读记录？原文件会保留。', [book.title])),
            actions: [
              AppButton.text(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.ui('取消')),
              ),
              AppButton.filled(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(context.ui('移除')),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _deleteBook(book);
    } catch (_) {
      if (mounted) setState(() => _error = '移除或分类清理未能完成，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteBook(LocalEpubBook book) async {
    if (identical(_library, LocalEpubLibrary.instance)) {
      await api.removeLocalEpub(book.id);
    } else {
      await _library.remove(book.id);
    }
    if (book.coverUrl.isNotEmpty) {
      await CachedImageProvider(
        book.coverUrl,
        source: SourceId.localEpub,
      ).evict();
    }
  }

  void _bookDetails(LocalEpubBook book) {
    final categories = _organization.collections
        .where((c) => _organization.contains(c.id, book.id))
        .map((c) => c.name)
        .join('、');
    showAdaptiveDialog<void>(
      context: context,
      builder:
          (ctx) => AlertDialog.adaptive(
            title: Text(book.title),
            content: SingleChildScrollView(
              child: Text(
                [
                  if (book.author.isNotEmpty) '作者：${book.author}',
                  if ((_android || _ios) && _library.isComic(book.id))
                    '页数：${_library.comicIndex(book.id)!.assets.length}'
                  else
                    '章节：${book.chapters.length}',
                  '文件：${book.fileName}',
                  if (book.language.isNotEmpty) '语言：${book.language}',
                  '分类：${categories.isEmpty ? '未分类' : categories}',
                  if (book.warnings.isNotEmpty) '\n${book.warnings.join('\n')}',
                ].join('\n'),
              ),
            ),
            actions: [
              AppButton.text(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.ui('完成')),
              ),
            ],
          ),
    );
  }

  void _toggleSelection(String id) => setState(() {
    _selecting = true;
    if (!_selected.add(id)) _selected.remove(id);
  });

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([_library, _organization, _queue]),
    builder: (context, _) {
      final libraryBooks = _library.books;
      final all =
          (!_android && !_ios) || _section == _EpubSection.all
              ? libraryBooks
              : libraryBooks
                  .where(
                    (b) =>
                        _library.isComic(b.id) ==
                        (_section == _EpubSection.comics),
                  )
                  .toList();
      if (_ios) return _iosShelf(all);
      _selected.removeWhere((id) => !_library.contains(id));
      final books = queryLocalEpubs(all, _organization, query: _query);
      final active =
          _organization.isReady ? _organization.selectedCollection : allEpubs;
      final error =
          _error ?? _library.initializationError ?? _organization.loadError;
      final colors = Theme.of(context).colorScheme;
      return IosTopBarScaffold(
        appBar: AppBar(
          title: Text(
            _selecting ? '已选 ${_selected.length} 本' : context.ui('本地书籍'),
          ),
          leading:
              _selecting
                  ? AppIconButton(
                    tooltip: context.ui('退出多选'),
                    icon: const Icon(Icons.close),
                    onPressed:
                        () => setState(() {
                          _selecting = false;
                          _selected.clear();
                        }),
                  )
                  : null,
          actions: [
            if (_selecting)
              AppButton.text(
                onPressed:
                    () => setState(() {
                      if (books.every((b) => _selected.contains(b.id))) {
                        _selected.clear();
                      } else {
                        _selected.addAll(books.map((b) => b.id));
                      }
                    }),
                child: Text(
                  books.isNotEmpty &&
                          books.every((b) => _selected.contains(b.id))
                      ? context.ui('取消全选')
                      : context.ui('全选'),
                ),
              ),
            if (!_selecting && all.isNotEmpty)
              AppIconButton(
                tooltip: context.ui('多选书籍'),
                icon: const Icon(Icons.checklist_rounded),
                onPressed:
                    _canEdit ? () => setState(() => _selecting = true) : null,
              ),
            if (!_selecting)
              AppIconButton(
                tooltip: _importLabel,
                icon: const Icon(Icons.file_open_outlined),
                onPressed:
                    _canEdit && _library.initializationError == null
                        ? _import
                        : null,
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: CustomScrollView(
            slivers: [
              if (_android)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                    child: AppSegmentedButton<_EpubSection>(
                      key: const ValueKey('epub-sections'),
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: _EpubSection.all,
                          label: Text(context.ui('全部书籍')),
                        ),
                        ButtonSegment(
                          value: _EpubSection.novels,
                          label: Text(context.ui('小说')),
                        ),
                        ButtonSegment(
                          value: _EpubSection.comics,
                          label: Text(context.ui('漫画')),
                        ),
                      ],
                      selected: {_section},
                      onSelectionChanged:
                          _busy
                              ? null
                              : (value) => setState(() {
                                _section = value.single;
                                _selected.clear();
                                _selecting = false;
                              }),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: AppTextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: context.ui('查找本地书名、作者'),
                      border:
                          usesMaterialYou
                              ? null
                              : const OutlineInputBorder(
                                borderRadius: BorderRadius.all(
                                  Radius.circular(28),
                                ),
                              ),
                      suffixIcon:
                          usesMaterialYou && _query.isNotEmpty
                              ? AppIconButton(
                                tooltip: context.ui('清除搜索'),
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _search.clear();
                                  setState(() {
                                    _query = '';
                                    _selected.clear();
                                  });
                                },
                              )
                              : null,
                    ),
                    onChanged:
                        (value) => setState(() {
                          _query = value;
                          _selected.clear();
                        }),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: AppDropdownButtonFormField<String>(
                          key: const ValueKey('epub-collection-filter'),
                          value: active,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: context.ui('分类书架'),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: allEpubs,
                              child: Text(
                                context.uiFormat('全部 ({0})', [all.length]),
                              ),
                            ),
                            DropdownMenuItem(
                              value: unfiledEpubs,
                              child: Text(
                                context.uiFormat('未分类 ({0})', [
                                  all
                                      .where((b) => _organization.isUnfiled(b.id))
                                      .length,
                                ]),
                              ),
                            ),
                            for (final c in _organization.collections)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  '${c.name} (${all.where((b) => _organization.contains(c.id, b.id)).length})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged:
                              _organization.isReady && !_busy && !_picking
                                  ? (id) {
                                    if (id != null) {
                                      unawaited(_selectCollection(id));
                                    }
                                  }
                                  : null,
                        ),
                      ),
                      AppPopupMenuButton<EpubLibrarySort>(
                        tooltip: context.ui('书籍排序'),
                        icon: const Icon(Icons.sort_rounded),
                        enabled: _organization.isReady && !_busy,
                        onSelected:
                            (sort) =>
                                _organize(() => _organization.setSort(sort)),
                        itemBuilder:
                            (_) => [
                              for (final sort in EpubLibrarySort.values)
                                PopupMenuItem(
                                  value: sort,
                                  child: Text(
                                    '${_organization.sort == sort ? '✓ ' : ''}${_sortLabel(sort)}',
                                  ),
                                ),
                            ],
                      ),
                      AppIconButton(
                        tooltip: context.ui('管理分类'),
                        icon: const Icon(Icons.folder_copy_outlined),
                        onPressed:
                            _organization.isReady && _canEdit
                                ? _manageCollections
                                : null,
                      ),
                    ],
                  ),
                ),
              ),
              if ((_picking && !_choosing) || _busy)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const AppLoadingIndicator(size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _picking
                                ? context.ui('正在准备文件，可在文件选择器中多选…')
                                : context.ui('正在处理本地书籍…'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              SliverToBoxAdapter(child: EpubImportPanel(queue: _queue)),
              if (error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: IosSolidCard.filled(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(error, style: TextStyle(color: colors.error)),
                            if (_library.initializationError != null ||
                                _organization.loadError != null)
                              AppButton.text(
                                onPressed:
                                    !_canEdit
                                        ? null
                                        : () => _organize(() async {
                                          if (_library.initializationError !=
                                              null) {
                                            await _library
                                                .retryInitialization();
                                          } else {
                                            await _organization
                                                .retryInitialization();
                                          }
                                        }),
                                child: Text(context.ui('重试')),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (_organization.warning != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(_organization.warning!),
                  ),
                ),
              if (_library.loadWarnings.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(
                      [
                        ..._library.loadWarnings.take(3),
                        if (_library.loadWarnings.length > 3)
                          '另有 ${_library.loadWarnings.length - 3} 条本地书库提示。',
                      ].join('\n'),
                    ),
                  ),
                ),
              if (all.any((b) => b.needsStyleUpgrade))
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(
                      context.ui('旧版导入的书籍可再次选择原 EPUB 来更新原书样式，阅读记录会保留。'),
                    ),
                  ),
                ),
              if (_selecting)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AppButton.filledIcon(
                          onPressed:
                              _selected.isNotEmpty &&
                                      _canEdit &&
                                      _organization.isReady
                                  ? () => _addToCollection({..._selected})
                                  : null,
                          icon: const Icon(Icons.drive_file_move_outlined),
                          label: Text(context.ui('加入分类')),
                        ),
                        if (_organization.hasCollection(active))
                          AppButton.outlined(
                            onPressed:
                                _selected.isNotEmpty && _canEdit
                                    ? () => _organize(() async {
                                      await _organization.removeBooks(active, {
                                        ..._selected,
                                      });
                                      if (mounted) {
                                        setState(() => _selected.clear());
                                      }
                                    })
                                    : null,
                            child: Text(context.ui('从当前分类移出')),
                          ),
                      ],
                    ),
                  ),
                ),
              if (books.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_stories_outlined,
                            size: 64,
                            color: colors.primary,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            _query.trim().isNotEmpty
                                ? context.ui('没有找到这本书')
                                : all.isEmpty
                                ? switch (_section) {
                                  _EpubSection.comics => context.ui('还没有本地漫画'),
                                  _EpubSection.novels => context.ui('还没有本地小说'),
                                  _EpubSection.all => context.ui('把喜欢的故事放进书架'),
                                }
                                : context.ui('这个分类还没有书籍'),
                            style: Theme.of(context).textTheme.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _query.trim().isNotEmpty
                                ? context.ui('试试其他书名或作者。')
                                : all.isEmpty
                                ? _section == _EpubSection.comics
                                    ? '导入漫画 EPUB、CBZ、ZIP 或 PDF，按页连续阅读。'
                                    : _android
                                    ? '支持 EPUB、TXT、PDF、Markdown、HTML、DOCX、FB2、CBZ 和 ZIP。'
                                    : context.ui('可一次选择多本 EPUB，离线保留原书排版。')
                                : context.ui('在「全部」中长按书籍，即可批量加入分类。'),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          if (all.isEmpty)
                            AppButton.filledIcon(
                              onPressed: _canEdit ? _import : null,
                              icon: const Icon(Icons.add_rounded),
                              label: Text(_importLabel),
                            ),
                          if (all.isEmpty)
                            Padding(
                              padding: EdgeInsets.only(top: 16),
                              child: Text(
                                context.ui('仅支持未加密文件，每本最大 128 MB。'),
                                textAlign: TextAlign.center,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (books.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                  sliver: SliverGrid.builder(
                    gridDelegate: const BookGridDelegate(
                      childAspectRatio: .64,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: books.length,
                    itemBuilder: (_, index) => _bookCard(books[index]),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  void _editShelf({
    bool selecting = false,
    bool reorder = false,
    String? selectedId,
  }) {
    FocusScope.of(context).unfocus();
    if (selectedId == null) _search.clear();
    setState(() {
      if (selectedId == null) _query = '';
      _selected.clear();
      if (selectedId != null) _selected.add(selectedId);
      _selecting = selecting;
      _reordering = reorder;
    });
  }

  Future<void> _folderName(EpubCollection? folder) async {
    final name = await showBookshelfFolderName(
      context,
      initialName: folder?.name,
    );
    if (!mounted || name == null) return;
    await _organize(() async {
      if (folder == null) {
        await _organization.createCollection(name);
      } else {
        await _organization.renameCollection(folder.id, name);
      }
      if (mounted) _editShelf();
    });
  }

  Future<void> _moveLocal(List<String> ids) async {
    final destination = await showBookshelfMoveSheet(
      context,
      bookCount: ids.length,
      destinations: [
        if (widget.folderId != null ||
            ids.any((id) => !_organization.isUnfiled(id)))
          (title: context.ui('移回本地书架'), folderId: null, siteGroupId: null),
        for (final folder in _organization.collections)
          if (folder.id != widget.folderId)
            (title: folder.name, folderId: folder.id, siteGroupId: null),
      ],
    );
    if (!mounted || destination == null) return;
    await _organize(() async {
      await _organization.moveBooks(destination.folderId, ids);
      if (mounted) _editShelf();
    });
  }

  Future<void> _removeLocalSelection() async {
    final ids = _selected.toList();
    final confirm = await showAdaptiveDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog.adaptive(
            title: Text(
              context.uiFormat('移除选中的 {0} 项？', [ids.length]),
            ),
            content: Text(context.ui('删除文件夹会保留其中的书。移除书籍会删除本地副本和阅读记录，原文件会保留。')),
            actions: [
              AppButton.text(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.ui('取消')),
              ),
              AppButton.text(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(context.ui('移除')),
              ),
            ],
          ),
    );
    if (!mounted || confirm != true) return;
    await _organize(() async {
      for (final id in ids) {
        if (_organization.hasCollection(id)) {
          await _organization.removeCollection(id);
        } else if (_library.book(id) case final book?) {
          await _deleteBook(book);
        }
      }
      if (mounted) _editShelf();
    });
  }

  Widget _iosShelf(List<LocalEpubBook> all) {
    final folderId = widget.folderId;
    final folder =
        _organization.collections.where((c) => c.id == folderId).firstOrNull;
    final root = folderId == null;
    final comics = _section == _EpubSection.comics;
    final searching = _query.trim().isNotEmpty;
    final books = {
      for (final book in queryLocalEpubs(
        all,
        _organization,
        query: _query,
        collectionId: folderId ?? (searching ? allEpubs : unfiledEpubs),
      ))
        book.id: book,
    };
    final folders = {
      if (root && !searching)
        for (final c in _organization.collections) c.id: c,
    };
    final scope = '${_section.name}/${folderId ?? allEpubs}';
    final ids = _organization.orderedShelf(scope, [
      ...folders.keys,
      ...books.keys,
    ]);
    _selected.removeWhere(
      (id) => !books.containsKey(id) && !folders.containsKey(id),
    );
    final selectedBooks = _selected.where(books.containsKey).toList();
    final editable = _canEdit && _organization.isReady;
    final error =
        _error ??
        _library.initializationError ??
        _organization.loadError ??
        _organization.warning ??
        _library.loadWarnings.firstOrNull;
    final actions = <AppleGlassAction>[
      if (!_selecting) ...[
        if (root)
          AppleGlassAction(
            id: 'import',
            label: _importLabel,
            symbol: 'plus',
            fallbackIcon: CupertinoIcons.add,
            onPressed:
                _canEdit && _library.initializationError == null
                    ? _import
                    : null,
          ),
        AppleGlassAction(
          id: root ? 'new-folder' : 'rename-folder',
          label: root ? context.ui('新建文件夹') : context.ui('重命名文件夹'),
          symbol: root ? 'folder.badge.plus' : 'pencil',
          fallbackIcon:
              root ? CupertinoIcons.folder_badge_plus : CupertinoIcons.pencil,
          onPressed: editable ? () => _folderName(folder) : null,
        ),
        AppleGlassAction(
          id: 'edit',
          label: context.ui('编辑书架'),
          symbol: 'square.and.pencil',
          fallbackIcon: CupertinoIcons.square_pencil,
          onPressed:
              editable && ids.isNotEmpty
                  ? () => _editShelf(selecting: true)
                  : null,
        ),
      ] else ...[
        AppleGlassAction(
          id: 'interaction',
          label: _reordering ? context.ui('切换到多选') : context.ui('切换到拖动排序'),
          symbol: _reordering ? 'checkmark.circle' : 'arrow.up.arrow.down',
          fallbackIcon:
              _reordering
                  ? CupertinoIcons.check_mark_circled
                  : CupertinoIcons.arrow_up_arrow_down,
          onPressed:
              editable
                  ? () => _editShelf(selecting: true, reorder: !_reordering)
                  : null,
        ),
        AppleGlassAction(
          id: 'move',
          label: context.ui('移动所选书籍'),
          symbol: 'folder',
          fallbackIcon: CupertinoIcons.folder,
          onPressed:
              editable &&
                      selectedBooks.isNotEmpty &&
                      (!root || _organization.collections.isNotEmpty)
                  ? () => _moveLocal(selectedBooks)
                  : null,
        ),
        AppleGlassAction(
          id: 'delete',
          label: context.ui('删除所选项目'),
          symbol: 'trash',
          fallbackIcon: CupertinoIcons.trash,
          onPressed:
              editable && _selected.isNotEmpty ? _removeLocalSelection : null,
        ),
        AppleGlassAction(
          id: 'close',
          label: context.ui('退出编辑'),
          symbol: 'xmark',
          fallbackIcon: CupertinoIcons.xmark,
          onPressed: _busy ? null : () => _editShelf(),
        ),
      ],
    ];
    final width = MediaQuery.sizeOf(context).width;
    final leadingWidth = AppleGlassSourceGeometry.widthFor(width);
    final picker = root && !_selecting;
    final title =
        folder?.name ?? (width < 390 ? context.ui('本地') : context.ui('本地阅读'));
    Widget cover(LocalEpubBook book) =>
        book.coverUrl.isEmpty
            ? ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: const Center(child: Icon(CupertinoIcons.book, size: 44)),
            )
            : BookshelfBookCover((
              url: book.coverUrl,
              source: SourceId.localEpub,
            ));
    return AppleDetailGlass(
      child: IosTopBarScaffold(
        appBar: AppBar(
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: iosHomeTitleStyle,
          ),
          centerTitle: !_selecting,
          titleSpacing: width < 390 ? 4 : 8,
          automaticallyImplyLeading: false,
          leadingWidth:
              picker
                  ? leadingWidth + AppleGlassSourceGeometry.leadingInset
                  : null,
          leading:
              picker
                  ? Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppleGlassSourceGeometry.leadingInset,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppleGlassMenu(
                        key: const ValueKey('local-shelf-section'),
                        label: comics ? context.ui('漫画') : context.ui('小说'),
                        width: leadingWidth,
                        symbol: 'books.vertical',
                        sourceStyle: true,
                        selected: _section.name,
                        items: [
                          {'value': 'comics', 'label': context.ui('漫画')},
                          {'value': 'novels', 'label': context.ui('小说')},
                        ],
                        onSelect: (value) {
                          if (value == _section.name || !mounted) return;
                          _section = _EpubSection.values.byName(value);
                          _editShelf();
                        },
                      ),
                    ),
                  )
                  : !root
                  ? Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: Center(
                      child: AppleGlassActions(
                        actions: [
                          AppleGlassAction(
                            id: 'back',
                            label: context.ui('返回'),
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
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: AppleGlassActions(animateChanges: true, actions: actions),
            ),
          ],
        ),
        body: CustomScrollView(
          key: PageStorageKey('local/$scope'),
          slivers: [
            if (!_selecting)
              SliverToBoxAdapter(
                child: BookshelfSearchField(
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            if (_busy || _picking)
              const SliverToBoxAdapter(
                child: Center(child: AppLoadingIndicator(size: 24)),
              ),
            SliverToBoxAdapter(child: EpubImportPanel(queue: _queue)),
            if (error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    children: [
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      if (_library.initializationError != null ||
                          _organization.loadError != null)
                        AppButton.text(
                          onPressed:
                              !_canEdit
                                  ? null
                                  : () => _organize(
                                    _library.initializationError != null
                                        ? _library.retryInitialization
                                        : _organization.retryInitialization,
                                  ),
                          child: Text(context.ui('重试')),
                        ),
                    ],
                  ),
                ),
              ),
            if (ids.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    searching
                        ? context.ui('没有匹配的书籍')
                        : !root
                        ? context.ui('文件夹为空')
                        : comics
                        ? context.ui('还没有本地漫画')
                        : context.ui('还没有本地小说'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: IosDockInsets.scrollPadding(
                  context,
                  const EdgeInsets.fromLTRB(16, 4, 16, 12),
                ),
                sliver: BookshelfGrid(
                  ids: ids,
                  showSource: true,
                  reordering: _reordering && editable,
                  onReorder:
                      (order) => _organize(
                        () => _organization.saveShelfOrder(scope, order),
                      ),
                  tile: (ctx, id) {
                    final book = books[id];
                    return BookshelfTile(
                      key: ValueKey('local-book-$id'),
                      title: book?.title ?? folders[id]!.name,
                      folder: book == null,
                      showSource: true,
                      sourceLabel: book?.author,
                      selected: _selected.contains(id),
                      cover:
                          book != null
                              ? IgnorePointer(
                                ignoring: _selecting,
                                child: cover(book),
                              )
                              : BookshelfFolderCover(
                                all
                                    .where(
                                      (b) => _organization.contains(id, b.id),
                                    )
                                    .take(4)
                                    .map(cover)
                                    .toList(),
                              ),
                      onLongPress:
                          editable && !_selecting
                              ? () =>
                                  _editShelf(selecting: true, selectedId: id)
                              : null,
                      onTap:
                          _busy || _reordering
                              ? null
                              : () {
                                if (_selecting) {
                                  _toggleSelection(id);
                                } else if (book != null) {
                                  _open(book);
                                } else {
                                  Navigator.of(context).push(
                                    HorizontalCoverPageRoute<void>(
                                      builder:
                                          (_) => LocalEpubLibraryPage(
                                            library: _library,
                                            folderId: id,
                                            startInComics: comics,
                                          ),
                                    ),
                                  );
                                }
                              },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bookCard(LocalEpubBook book) {
    final colors = Theme.of(context).colorScheme;
    final selected = _selected.contains(book.id);
    return Semantics(
      selected: _selecting ? selected : null,
      child: IosSolidCard(
        key: ValueKey('local-book-${book.id}'),
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        pressFeedback: true,
        child: InkWell(
          onTap:
              _busy
                  ? null
                  : () => _selecting ? _toggleSelection(book.id) : _open(book),
          onLongPress: _canEdit ? () => _toggleSelection(book.id) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    book.coverUrl.isEmpty
                        ? ColoredBox(
                          color: colors.primaryContainer,
                          child: Center(
                            child: Icon(
                              Icons.menu_book_rounded,
                              size: 56,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        )
                        : TooltipVisibility(
                          visible: !_android,
                          child: IgnorePointer(
                            ignoring: _selecting,
                            child: BookCoverImage(
                              url: book.coverUrl,
                              source: SourceId.localEpub,
                              fit: _android ? BoxFit.cover : BoxFit.contain,
                              borderRadius:
                                  _android ? BorderRadius.circular(24) : null,
                              preferPaintedSize: _android,
                              cacheWidth: _android ? null : 480,
                            ),
                          ),
                        ),
                    if ((_android || _ios) &&
                        _library.isComic(book.id) &&
                        !_selecting)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            child: Text(
                              '${book.format == 'pdf' ? 'PDF' : '漫画'} · ${_library.comicIndex(book.id)!.assets.length} 页',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: colors.onPrimaryContainer),
                            ),
                          ),
                        ),
                      ),
                    if (_selecting)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surface,
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              selected
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color:
                                  selected ? colors.primary : colors.onSurface,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    if (!_selecting)
                      AppPopupMenuButton<String>(
                        tooltip: context.uiFormat('{0}的操作', [book.title]),
                        enabled: _canEdit,
                        onSelected: (action) {
                          if (action == 'remove') {
                            unawaited(_remove(book));
                          } else if (action == 'switch-type') {
                            unawaited(
                              _organize(() async {
                                final comic = !_library.isComic(book.id);
                                await _organization.setComicType(
                                  book.id,
                                  comic,
                                );
                                if (mounted && _section != _EpubSection.all) {
                                  setState(
                                    () =>
                                        _section =
                                            comic
                                                ? _EpubSection.comics
                                                : _EpubSection.novels,
                                  );
                                }
                              }),
                            );
                          } else if (action == 'classify') {
                            unawaited(_addToCollection({book.id}));
                          } else {
                            _bookDetails(book);
                          }
                        },
                        itemBuilder:
                            (_) => [
                              if (_android &&
                                  book.format == 'epub' &&
                                  _organization.isReady &&
                                  _library
                                          .comicIndex(book.id)
                                          ?.assets
                                          .isNotEmpty ==
                                      true)
                                PopupMenuItem(
                                  value: 'switch-type',
                                  child: Text(
                                    _library.isComic(book.id)
                                        ? context.ui('移到小说')
                                        : context.ui('移到漫画'),
                                  ),
                                ),
                              PopupMenuItem(
                                value: 'classify',
                                child: Text(context.ui('加入分类')),
                              ),
                              PopupMenuItem(
                                value: 'info',
                                child: Text(context.ui('书籍信息')),
                              ),
                              PopupMenuItem(
                                value: 'remove',
                                child: Text(context.ui('移除书籍')),
                              ),
                            ],
                      )
                    else
                      const SizedBox(height: 44, width: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _sortLabel(EpubLibrarySort sort) => switch (sort) {
  EpubLibrarySort.imported => '导入时间',
  EpubLibrarySort.title => '书名',
  EpubLibrarySort.author => '作者',
  EpubLibrarySort.recent => '最近打开',
};

void _invalidateImportedPresentation(EpubImportResult result) {
  if (result.upgraded) api.invalidateLocalEpubPresentation(result.book.id);
}
