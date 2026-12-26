import 'dart:async';

import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/theme/ios_glass_theme.dart' show iosHomeTitleStyle;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/sources/source_api.dart' as w8;
import 'package:wild/sources/book_source.dart';
import 'package:wild/services/read_request.dart';
import 'package:intl/intl.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/pages/novel/novel_info_page.dart';
import 'package:wild/pages/novel/reader_route.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/comic_library_tabs.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';
import 'package:wild/services/reading_progress.dart';
import 'package:wild/settings/settings_widgets.dart' show chooseSetting;
import 'package:wild/models/book_detail_hint.dart';
import 'package:wild/widgets/source_settings.dart'
    show comicDiscoverySourceValue, discoverySourceShortLabel;

import 'history_cubit.dart';
import 'package:wild/services/epub/local_epub_library.dart';
import 'package:wild/pages/local_epub_comic_route.dart';

enum _HistoryTabSegment { novel, localEpub }

String historyChapterCapsuleLabel(w8.ReadingHistory history) {
  final title = history.chapterTitle.trim();
  if (title.isNotEmpty) return title;
  if (history.progressPage > 0 &&
      history.progressPage != scrollReaderProgressPage) {
    return '第 ${history.progressPage} 页';
  }
  final cid = history.chapterId.trim();
  if (cid.isNotEmpty) return '章节 $cid';
  return '最近阅读';
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, this.sourceScope});

  final String? sourceScope;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<AllComicHistoryEntry> _allComicHistories = const [];
  bool _comicHistoryLoaded = false;
  int _comicLoadRequest = 0;

  @override
  void initState() {
    super.initState();
    final comics = ComicWorkspaceController.instance;
    _allComicHistories = comics.peekOpenHistory();
    unawaited(_loadAllComicHistory());
    sourceRevision.addListener(_onLibraryOrRepoChanged);
    comics.libraryRevision.addListener(_onLibraryOrRepoChanged);
    comics.repositoryRevision.addListener(_onLibraryOrRepoChanged);
  }

  @override
  void dispose() {
    final comics = ComicWorkspaceController.instance;
    sourceRevision.removeListener(_onLibraryOrRepoChanged);
    comics.libraryRevision.removeListener(_onLibraryOrRepoChanged);
    comics.repositoryRevision.removeListener(_onLibraryOrRepoChanged);
    super.dispose();
  }

  void _onLibraryOrRepoChanged() {
    if (!mounted) return;
    unawaited(_loadAllComicHistory());
  }

  Future<void> _loadAllComicHistory() async {
    final req = ++_comicLoadRequest;
    final loaded = await ComicWorkspaceController.instance.loadAllHistory();
    if (!mounted || req != _comicLoadRequest) return;
    setState(() {
      _allComicHistories = loaded;
      _comicHistoryLoaded = true;
    });
  }

  Future<ComicRepository?> _resolveComicRepo(AllComicHistoryEntry entry) async {
    if (entry.repository case final repo?) return repo;
    final opened = await ComicWorkspaceController.instance
        .openRepositoryForSource(entry.sourceValue);
    if (opened != null) return opened;
    if (!mounted) return null;
    return openComicRepositoryForSource(context, entry.sourceValue);
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final cubit = context.read<HistoryCubit>();
    final localOnly = context.select((HistoryCubit value) => value.localOnly);
    final selectedSegment =
        localOnly && supportsLocalEpub
            ? _HistoryTabSegment.localEpub
            : _HistoryTabSegment.novel;

    final comics = ComicWorkspaceController.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        w8.historySelectedSource,
        sourceRevision,
        comics.libraryRevision,
        comics.repositoryRevision,
      ]),
      builder:
          (context, _) => BlocBuilder<HistoryCubit, HistoryState>(
            key: ValueKey(widget.sourceScope),
            builder: (context, historyState) {
              final allNovels =
                  historyState is HistoryLoaded
                      ? historyState.histories
                      : const <w8.ReadingHistory>[];
              final entries = _historySourceEntries(
                allNovels,
                _allComicHistories,
              );
              final saved = w8.historySelectedSource.value;
              final stillLoading =
                  historyState is HistoryInitial ||
                  historyState is HistoryLoading ||
                  !_comicHistoryLoaded;
              final effectiveValue =
                  (saved == 'all' ||
                          entries.any((e) => e.value == saved) ||
                          stillLoading)
                      ? saved
                      : 'all';
              final isAllSources = effectiveValue == 'all';
              final showingComics = effectiveValue.startsWith('comics:');
              final selectedNovelSource =
                  (isAllSources || showingComics)
                      ? null
                      : _resolveHistoryNovelSource(allNovels, effectiveValue);
              final sourceLabel =
                  isAllSources
                      ? context.ui("全部书源")
                      : _historySourceLabel(
                        effectiveValue,
                        isAllSources: isAllSources,
                        showingComics: showingComics,
                        source: selectedNovelSource,
                        entries: entries,
                        comicEntries: _allComicHistories,
                      );

              void onSelectSource(String value) {
                if (cubit.localOnly && value != SourceId.localEpub.name) {
                  cubit.showLocal(false);
                }
                unawaited(w8.selectHistorySource(value));
              }

              Future<void> clearHistory() async {
                final targetLabel =
                    !showingComics && cubit.localOnly
                        ? SourceId.localEpub.label
                        : sourceLabel;
                final confirm = await showAdaptiveDialog<bool>(
                  context: context,
                  builder:
                      (context) => AlertDialog.adaptive(
                        title: Text(context.ui('清空历史')),
                        content: Text(
                          context.uiFormat(
                            context.ui('确定要清空{0}的阅读历史吗？此操作不可恢复。'),
                            [targetLabel],
                          ),
                        ),
                        actions: [
                          AppButton.text(
                            onPressed: () => Navigator.pop(context, false),
                            child: Text(context.ui('取消')),
                          ),
                          AppButton.text(
                            onPressed: () => Navigator.pop(context, true),
                            child: Text(context.ui('确定')),
                          ),
                        ],
                      ),
                );
                if (confirm == true) {
                  if (!showingComics && cubit.localOnly) {
                    await w8.deleteAllHistory(source: SourceId.localEpub);
                    if (context.mounted) await cubit.load();
                  } else if (isAllSources) {
                    await Future.wait([
                      w8.deleteAllReadingHistoryAllSources(),
                      comics.clearAllComicHistory(),
                    ]);
                    if (context.mounted) {
                      await Future.wait([cubit.load(), _loadAllComicHistory()]);
                    }
                  } else if (showingComics) {
                    await comics.clearHistoryForSource(effectiveValue);
                    await _loadAllComicHistory();
                  } else if (selectedNovelSource != null) {
                    await w8.deleteAllHistory(source: selectedNovelSource);
                    if (context.mounted) await cubit.load();
                  }
                }
              }

              final iosLeadingWidth =
                  apple
                      ? AppleGlassSourceGeometry.widthFor(
                            MediaQuery.sizeOf(context).width,
                          ) +
                          AppleGlassSourceGeometry.leadingInset
                      : null;
              final androidLeadingWidth =
                  apple
                      ? null
                      : MediaQuery.sizeOf(context).width.clamp(0, 400) * .42;
              final menuItems = [
                for (final e in entries)
                  {
                    'value': e.value,
                    'label': e.value == 'all' ? context.ui('全部书源') : e.label,
                  },
              ];

              return IosTopBarScaffold(
                appBar: AppBar(
                  title: Text(
                    apple ? context.ui('历史') : context.ui('阅读历史'),
                    style: apple ? iosHomeTitleStyle : null,
                  ),
                  centerTitle: apple,
                  automaticallyImplyLeading: false,
                  leadingWidth: apple ? iosLeadingWidth : androidLeadingWidth,
                  leading:
                      apple
                          ? Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: AppleGlassSourceGeometry.leadingInset,
                            ),
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: AppleGlassMenu(
                                key: const ValueKey('history-source-switch'),
                                label: sourceLabel,
                                width: AppleGlassSourceGeometry.widthFor(
                                  MediaQuery.sizeOf(context).width,
                                ),
                                symbol: 'books.vertical',
                                sourceStyle: true,
                                selected: effectiveValue,
                                items: menuItems,
                                semanticsLabel: context.uiFormat('切换历史书源，当前{0}', [sourceLabel]),
                                onSelect: onSelectSource,
                              ),
                            ),
                          )
                          : Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
                            child: Tooltip(
                              message: context.uiFormat('切换书源：{0}', [sourceLabel]),
                              child: AppButton.tonalIcon(
                                key: const ValueKey('history-source-switch'),
                                onPressed:
                                    entries.length <= 1
                                        ? null
                                        : () async {
                                          final options = <int, String>{
                                            for (
                                              var i = 0;
                                              i < entries.length;
                                              i++
                                            )
                                              i:
                                                  entries[i].value == 'all'
                                                      ? context.ui('全部书源')
                                                      : entries[i].label,
                                          };
                                          final currentIndex = entries
                                              .indexWhere(
                                                (e) =>
                                                    e.value == effectiveValue,
                                              );
                                          final index = await chooseSetting(
                                            context,
                                            context.ui('阅读历史筛选'),
                                            options,
                                            currentIndex < 0 ? 0 : currentIndex,
                                          );
                                          if (index != null &&
                                              context.mounted) {
                                            onSelectSource(
                                              entries[index].value,
                                            );
                                          }
                                        },
                                style:
                                    usesMaterialYou
                                        ? FilledButton.styleFrom(
                                          backgroundColor:
                                              Theme.of(
                                                context,
                                              ).colorScheme.primaryContainer,
                                          foregroundColor:
                                              Theme.of(
                                                context,
                                              ).colorScheme.onPrimaryContainer,
                                        )
                                        : null,
                                icon: const Icon(
                                  Icons.local_library_outlined,
                                  size: 20,
                                ),
                                label: Text(
                                  sourceLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                  actions: [
                    if (apple)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 12),
                        child: Center(
                          child: AppleGlassActions(
                            actions: [
                              AppleGlassAction(
                                id: 'clear-history',
                                label: context.ui('清空历史'),
                                symbol: 'trash',
                                fallbackIcon: CupertinoIcons.trash,
                                onPressed: clearHistory,
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      AppIconButton(
                        tooltip: context.ui('清空历史'),
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: clearHistory,
                      ),
                  ],
                  bottom:
                      !showingComics && !apple && supportsLocalEpub
                          ? PreferredSize(
                            preferredSize: Size.fromHeight(
                              usesMaterialYou ? 64 : 56,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: AppSegmentedButton<_HistoryTabSegment>(
                                segments: [
                                  ButtonSegment(
                                    value: _HistoryTabSegment.novel,
                                    label: Text(
                                      isAllSources
                                          ? context.ui('全部书源')
                                          : (selectedNovelSource?.label ??
                                              sourceLabel),
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: _HistoryTabSegment.localEpub,
                                    label: Text(context.ui('本地书籍')),
                                  ),
                                ],
                                selected: {selectedSegment},
                                onSelectionChanged: (selection) {
                                  cubit.showLocal(
                                    selection.single ==
                                        _HistoryTabSegment.localEpub,
                                  );
                                },
                              ),
                            ),
                          )
                          : null,
                ),
                body: _buildBody(
                  context,
                  apple: apple,
                  cubit: cubit,
                  historyState: historyState,
                  allNovels: allNovels,
                  isAllSources: isAllSources,
                  showingComics: showingComics,
                  effectiveValue: effectiveValue,
                  selectedNovelSource: selectedNovelSource,
                ),
              );
            },
          ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required bool apple,
    required HistoryCubit cubit,
    required HistoryState historyState,
    required List<w8.ReadingHistory> allNovels,
    required bool isAllSources,
    required bool showingComics,
    required String effectiveValue,
    required SourceId? selectedNovelSource,
  }) {
    final comics = ComicWorkspaceController.instance;
    final listPadding =
        apple
            ? IosDockInsets.scrollPadding(
              context,
              const EdgeInsets.only(top: 4, bottom: 12),
            )
            : EdgeInsets.fromLTRB(
              0,
              4,
              0,
              24 + IosDockInsets.bottomOf(context),
            );

    if (showingComics && !cubit.localOnly) {
      final filteredComics =
          _allComicHistories
              .where((entry) => entry.sourceValue == effectiveValue)
              .toList();
      if (!_comicHistoryLoaded && filteredComics.isEmpty) {
        return const CenteredLoadingIndicator();
      }
      if (filteredComics.isEmpty) {
        return AppEmptyState(
          icon: Icons.history_rounded,
          message: context.ui('暂无阅读历史'),
        );
      }
      return RefreshIndicator.adaptive(
        onRefresh: _loadAllComicHistory,
        child: ListView.builder(
          key: PageStorageKey('history/comics/$effectiveValue'),
          cacheExtent: apple ? 160 : null,
          padding: listPadding,
          itemCount: filteredComics.length,
          itemBuilder: (context, index) {
            final comicEntry = filteredComics[index];
            return ComicHistoryEntryCard(
              key: ValueKey(comicEntry.key),
              entry: comicEntry.progress,
              sourceLabel: comicEntry.sourceLabel,
              resolveRepository: () => _resolveComicRepo(comicEntry),
              onDelete: () async {
                await comics.removeHistoryForSource(
                  comicEntry.sourceValue,
                  comicEntry.progress.comicId,
                );
                await _loadAllComicHistory();
              },
            );
          },
        ),
      );
    }

    if (cubit.localOnly || (!isAllSources && selectedNovelSource != null)) {
      if (historyState is HistoryLoading && allNovels.isEmpty) {
        return const CenteredLoadingIndicator();
      }
      if (historyState is HistoryError) {
        return Center(child: Text(context.uiField('加载失败', historyState.message)));
      }
      final targetSource =
          cubit.localOnly ? SourceId.localEpub : selectedNovelSource!;
      final filtered =
          allNovels
              .where((h) => w8.trySourceOf(h.novelId) == targetSource)
              .toList();
      if (filtered.isEmpty) {
        return AppEmptyState(
          icon: Icons.history_rounded,
          message: context.ui('暂无阅读历史'),
        );
      }
      final indexes = {
        for (var i = 0; i < filtered.length; i++) filtered[i].novelId: i,
      };
      return RefreshIndicator.adaptive(
        onRefresh: () => cubit.load(),
        child: ListView.builder(
          cacheExtent: apple ? 160 : null,
          padding: apple || usesMaterialYou ? listPadding : null,
          itemCount: filtered.length,
          findChildIndexCallback:
              (key) => key is ValueKey<String> ? indexes[key.value] : null,
          itemBuilder: (context, index) {
            final history = filtered[index];
            return _HistoryItem(
              key: ValueKey(history.novelId),
              history: history,
            );
          },
        ),
      );
    }

    // Combined "全部书源" (novels + comics)
    final loadingNovels =
        historyState is HistoryInitial || historyState is HistoryLoading;
    if (loadingNovels &&
        !_comicHistoryLoaded &&
        allNovels.isEmpty &&
        _allComicHistories.isEmpty) {
      return const CenteredLoadingIndicator();
    }
    if (historyState is HistoryError && _allComicHistories.isEmpty) {
      return Center(child: Text(context.uiField('加载失败', historyState.message)));
    }
    final combined =
        <({int ts, w8.ReadingHistory? novel, AllComicHistoryEntry? comic})>[
          for (final h in allNovels)
            (ts: _historyTimestampMs(h.lastReadAt), novel: h, comic: null),
          for (final c in _allComicHistories)
            (
              ts: c.progress.updatedAt.millisecondsSinceEpoch,
              novel: null,
              comic: c,
            ),
        ]..sort((a, b) => b.ts.compareTo(a.ts));

    if (combined.isEmpty) {
      if (loadingNovels || !_comicHistoryLoaded) {
        return const CenteredLoadingIndicator();
      }
      return AppEmptyState(
        icon: Icons.history_rounded,
        message: context.ui('暂无阅读历史'),
      );
    }

    return RefreshIndicator.adaptive(
      onRefresh: () => Future.wait([cubit.load(), _loadAllComicHistory()]),
      child: ListView.builder(
        key: const PageStorageKey('history/all'),
        cacheExtent: apple ? 160 : null,
        padding: listPadding,
        itemCount: combined.length,
        itemBuilder: (context, index) {
          final item = combined[index];
          if (item.comic case final comicEntry?) {
            return ComicHistoryEntryCard(
              key: ValueKey(comicEntry.key),
              entry: comicEntry.progress,
              sourceLabel: comicEntry.sourceLabel,
              resolveRepository: () => _resolveComicRepo(comicEntry),
              onDelete: () async {
                await comics.removeHistoryForSource(
                  comicEntry.sourceValue,
                  comicEntry.progress.comicId,
                );
                await _loadAllComicHistory();
              },
            );
          }
          final history = item.novel!;
          return _HistoryItem(
            key: ValueKey('novel-${history.novelId}'),
            history: history,
            showSource: true,
          );
        },
      ),
    );
  }
}

typedef _HistorySourceEntry = ({String value, String label, bool isComic});

int _historyTimestampMs(Object? v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is BigInt) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

List<_HistorySourceEntry> _historySourceEntries(
  List<w8.ReadingHistory> novels,
  List<AllComicHistoryEntry> comics,
) {
  final seen = <String>{};
  final entries = <_HistorySourceEntry>[
    (value: 'all', label: '全部书源', isComic: false),
  ];
  final novelSources = <SourceId>{
    for (final h in novels)
      if (w8.trySourceOf(h.novelId) case final source?) source,
  };
  for (final source in [...w8.availableSources, ...SourceId.values]) {
    if (novelSources.contains(source) && seen.add(source.name)) {
      entries.add((
        value: source.name,
        label: source.isRule ? '${source.label}（导入）' : source.label,
        isComic: false,
      ));
    }
  }
  for (final source in novelSources) {
    if (seen.add(source.name)) {
      entries.add((value: source.name, label: source.label, isComic: false));
    }
  }
  final copyEntry =
      comics
          .where((e) => e.sourceValue == comicDiscoverySourceValue)
          .firstOrNull;
  if (copyEntry != null && seen.add(copyEntry.sourceValue)) {
    entries.add((
      value: copyEntry.sourceValue,
      label: '${copyEntry.sourceLabel}（漫画）',
      isComic: true,
    ));
  }
  for (final entry in comics) {
    if (seen.add(entry.sourceValue)) {
      entries.add((
        value: entry.sourceValue,
        label: '${entry.sourceLabel}（漫画）',
        isComic: true,
      ));
    }
  }
  return entries;
}

SourceId? _resolveHistoryNovelSource(
  List<w8.ReadingHistory> novels,
  String value,
) {
  for (final h in novels) {
    final s = w8.trySourceOf(h.novelId);
    if (s != null && s.name == value) return s;
  }
  for (final source in [...w8.availableSources, ...SourceId.values]) {
    if (source.name == value) return source;
  }
  return null;
}

String _historySourceLabel(
  String effectiveValue, {
  required bool isAllSources,
  required bool showingComics,
  required SourceId? source,
  required List<_HistorySourceEntry> entries,
  required List<AllComicHistoryEntry> comicEntries,
}) {
  if (isAllSources) return '全部书源';
  if (showingComics) {
    for (final entry in comicEntries) {
      if (entry.sourceValue == effectiveValue) return entry.sourceLabel;
    }
    return discoverySourceShortLabel(
      effectiveValue,
      items: [
        for (final e in entries) {'value': e.value, 'label': e.label},
      ],
    );
  }
  return source?.label ?? '全部书源';
}

class _HistoryItem extends StatelessWidget {
  final w8.ReadingHistory history;
  final bool showSource;

  const _HistoryItem({
    super.key,
    required this.history,
    this.showSource = false,
  });

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('yyyy-MM-dd HH:mm');
    final lastReadAt = DateTime.fromMillisecondsSinceEpoch(
      _historyTimestampMs(history.lastReadAt),
    );
    final colorScheme = Theme.of(context).colorScheme;
    final historyCubit = context.read<HistoryCubit>();
    final source = w8.trySourceOf(history.novelId);
    Future<void> open(Future<void> Function() navigate) async {
      if (ModalRoute.of(context)?.isCurrent == false) return;
      if (source == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.ui('此书源已移除或记录无效，请重新导入后查看'))),
        );
        return;
      }
      final scope = bookNavigationScope(history.novelId);
      final selection = w8.historySelectedSource.value;
      final local = historyCubit.localOnly;
      final handled =
          source == SourceId.localEpub &&
          await tryOpenLocalComic(
            context,
            LocalEpubLibrary.instance,
            history.novelId,
          );
      if (!handled && context.mounted) await navigate();
      if (context.mounted &&
          ModalRoute.of(context)?.isCurrent != false &&
          selection == w8.historySelectedSource.value &&
          local == historyCubit.localOnly &&
          scope == bookNavigationScope(history.novelId)) {
        await historyCubit.load(keepContent: true);
      }
    }

    return IosSolidCard(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      clipBehavior: usesMaterialYou ? Clip.antiAlias : Clip.none,
      pressFeedback: true,
      child: InkWell(
        onTap: () async {
          BookDetailHint.remember(
            history.novelId,
            history.novelName,
            history.cover,
          );
          await open(
            () => pushAndWaitForPageExit(
              context,
              novelInfoRoute(
                RouteSettings(
                  name: novelInfoRouteName,
                  arguments: {
                    'novelId': history.novelId,
                    'initialHistory': history,
                  },
                ),
              ),
            ),
          );
        },
        onLongPress: () {
          showAdaptiveDialog(
            context: context,
            builder:
                (dialogContext) => AlertDialog.adaptive(
                  title: Text(context.ui('删除历史记录')),
                  content: Text(
                    context.uiFormat('确定要删除《{0}》的阅读历史吗？', [
                      history.novelName,
                    ]),
                  ),
                  actions: [
                    AppButton.text(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: Text(context.ui('取消')),
                    ),
                    AppButton.text(
                      onPressed: () async {
                        Navigator.pop(dialogContext);
                        try {
                          await historyCubit.deleteHistory(history.novelId);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(context.ui('已删除阅读历史')),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(context.uiField('删除失败', e)),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        }
                      },
                      child: Text(context.ui('确定')),
                    ),
                  ],
                ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (source == null ||
                  (source == SourceId.localEpub && history.cover.isEmpty))
                Container(
                  width: 80,
                  height: 120,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(
                      usesMaterialYou ? materialInnerRadius : 4,
                    ),
                  ),
                  child: Icon(
                    Icons.menu_book_rounded,
                    color: colorScheme.onPrimaryContainer,
                  ),
                )
              else
                BookCoverImage(
                  url: history.cover,
                  source: source,
                  width: 80,
                  height: 120,
                  fit: BoxFit.cover,
                  borderRadius: BorderRadius.circular(
                    usesMaterialYou ? materialInnerRadius : 4,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      history.novelName,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.uiField(context.ui('作者'), history.author),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    if (showSource) ...[
                      const SizedBox(height: 2),
                      Text(
                        context.uiField(
                          context.ui('来源'),
                          source?.label ?? context.ui('已移除书源'),
                        ),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      context.uiField(
                        context.ui('最后阅读'),
                        dateFormat.format(lastReadAt),
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Builder(
                      builder: (context) {
                        Future<void> resumeChapter() async {
                          try {
                            await open(() async {
                              final detail = await historyCubit.loadDetail(
                                history.novelId,
                              );
                              final novelInfo = detail.info,
                                  volumes = detail.volumes;

                              if (!context.mounted) return;

                              await pushNovelReader(
                                context,
                                RouteSettings(
                                  name: novelReaderRouteName,
                                  arguments: {
                                    'novelId': history.novelId,
                                    'chapterId': history.chapterId,
                                    'title': history.chapterTitle,
                                    'volumes': volumes,
                                    'novelInfo': novelInfo,
                                    'initialPage': history.progressPage,
                                    if (history.novelId.startsWith('epub:') ||
                                        history.progressPage ==
                                            scrollReaderProgressPage)
                                      'initialTextOffset': history.progress,
                                  },
                                ),
                                fromDetail: false,
                              );
                            });
                          } catch (e) {
                            if (e is ReadCancelled) return;
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(context.uiField('加载失败', e)),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                                margin: const EdgeInsets.only(bottom: 16),
                              ),
                            );
                          }
                        }

                        if (usesAppleGlass) {
                          final chapterLabel = historyChapterCapsuleLabel(
                            history,
                          );
                          return Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: IosAccentPillButton(
                              key: ValueKey(
                                'history-chapter-capsule-${history.novelId}',
                              ),
                              label: chapterLabel,
                              minHeight: 36,
                              fontSize: 14,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              semanticsLabel: context.uiField('继续阅读', chapterLabel),
                              onPressed: resumeChapter,
                            ),
                          );
                        }

                        if (usesMaterialYou) {
                          return Material(
                            color: colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(18),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: resumeChapter,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.play_arrow_rounded,
                                      size: 18,
                                      color: colorScheme.onSecondaryContainer,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${context.ui('继续阅读')} - ${history.chapterTitle}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.labelLarge?.copyWith(
                                          color:
                                              colorScheme.onSecondaryContainer,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }

                        return InkWell(
                          onTap: resumeChapter,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer.withValues(
                                alpha: 0.3,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: RichText(
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              text: TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Icon(
                                      Icons.book,
                                      size: 16,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                  const TextSpan(text: ' '),
                                  TextSpan(
                                    text:
                                        '${context.ui('继续阅读')} - ${history.chapterTitle}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: colorScheme.primary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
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
