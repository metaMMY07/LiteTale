import 'dart:async';
import 'dart:math' as math;

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_catalog_cubit.dart';
import 'package:wild/cubits/comics/comic_home_cubit.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';
import 'package:wild/widgets/source_settings.dart';
import 'package:wild/widgets/theme_reveal_host.dart';

import 'comic_routes.dart';

enum _ComicHomeTabKind {
  recommend('推荐'),
  category('分类'),
  rank('排行'),
  topics('专题');

  const _ComicHomeTabKind(this.label);
  final String label;
}

class ComicHomePage extends StatefulWidget {
  const ComicHomePage({
    super.key,
    required this.repository,
    this.sourceItems = const [],
    this.sourceSelected = 'comics:copy',
    this.onSelectSource,
    this.onOpenNovelSources,
  });

  final ComicRepository repository;
  final List<Map<String, String>> sourceItems;
  final String sourceSelected;
  final ValueChanged<String>? onSelectSource;
  final VoidCallback? onOpenNovelSources;

  @override
  State<ComicHomePage> createState() => _ComicHomePageState();
}

class _ComicHomePageState extends State<ComicHomePage>
    with SingleTickerProviderStateMixin {
  bool get _supportsRanking => widget.repository.api.supportsRanking;
  bool get _supportsTopics => widget.repository.api.supportsTopics;

  late final List<_ComicHomeTabKind> _tabs = [
    _ComicHomeTabKind.recommend,
    _ComicHomeTabKind.category,
    if (_supportsRanking) _ComicHomeTabKind.rank,
    if (_supportsTopics) _ComicHomeTabKind.topics,
  ];
  late final TabController _tabController = TabController(
    length: _tabs.length,
    vsync: this,
  );
  late final ComicHomeCubit _homeCubit = ComicHomeCubit(widget.repository)
    ..load();
  late final ComicCategoryCubit _categoryCubit = ComicCategoryCubit(
    widget.repository,
  )..init();
  late final ComicRankCubit? _rankCubit =
      _supportsRanking ? (ComicRankCubit(widget.repository)..load()) : null;
  final _themeButtonKey = GlobalKey();
  int _selectedSegment = 0;

  @override
  void initState() {
    super.initState();
    _tabController.addListener(() {
      if (_tabController.index != _selectedSegment && mounted) {
        setState(() => _selectedSegment = _tabController.index);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    unawaited(_homeCubit.close());
    unawaited(_categoryCubit.close());
    unawaited(_rankCubit?.close() ?? Future<void>.value());
    super.dispose();
  }

  Future<void> _switchTheme() async {
    final theme = context.read<ThemeCubit>();
    if (usesAppleGlass) {
      final mode = theme.state.themeMode;
      final dark =
          mode == ReaderThemeMode.dark ||
          (mode == ReaderThemeMode.auto &&
              MediaQuery.platformBrightnessOf(context) == Brightness.dark);
      void changeTheme() => unawaited(
        theme.setThemeMode(dark ? ReaderThemeMode.light : ReaderThemeMode.dark),
      );
      final reveal = ThemeRevealHost.maybeOf(context);
      if (reveal != null) {
        await reveal.revealFrom(
          triggerContext: context,
          changeTheme: changeTheme,
        );
      } else {
        changeTheme();
      }
      return;
    }
    final target =
        Theme.of(context).brightness == Brightness.dark
            ? ReaderThemeMode.light
            : ReaderThemeMode.dark;
    final reveal = ThemeRevealHost.maybeOf(context);
    if (reveal == null) {
      await theme.setThemeMode(target);
      return;
    }
    await reveal.revealFrom(
      triggerContext: _themeButtonKey.currentContext ?? context,
      changeTheme: () {
        unawaited(theme.setThemeMode(target));
      },
    );
  }

  Widget _buildIosSegments() {
    final labels = [for (final tab in _tabs) tab.label];
    void selectTab(int index) {
      _tabController.animateTo(index);
      setState(() => _selectedSegment = index);
    }

    if (labels.length == 4) {
      return AppleGlassSegments(
        index: _selectedSegment,
        thirdLabel: labels[2],
        lastLabel: labels[3],
        onSelect: selectTab,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: AppleGlassChoiceBar(
        labels: labels,
        index: _selectedSegment.clamp(0, labels.length - 1),
        onSelect: selectTab,
      ),
    );
  }

  Widget _buildSubNav() {
    if (usesAppleGlass) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: _buildIosSegments(),
      );
    }
    final colors = Theme.of(context).colorScheme;
    final tabs = TabBar(
      controller: _tabController,
      indicator:
          usesMaterialYou
              ? BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(24),
              )
              : null,
      indicatorSize: usesMaterialYou ? TabBarIndicatorSize.tab : null,
      indicatorPadding:
          usesMaterialYou ? const EdgeInsets.all(4) : EdgeInsets.zero,
      labelColor: usesMaterialYou ? colors.onPrimary : null,
      unselectedLabelColor: usesMaterialYou ? colors.onSurfaceVariant : null,
      labelStyle:
          usesMaterialYou
              ? Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)
              : null,
      dividerColor: usesMaterialYou ? Colors.transparent : null,
      tabs: [for (final tab in _tabs) Tab(text: context.ui(tab.label))],
    );
    if (!usesMaterialYou) return tabs;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Material(
        color: materialRaisedSurface(colors),
        shape: StadiumBorder(
          side: BorderSide(color: materialTonalOutline(colors)),
        ),
        clipBehavior: Clip.antiAlias,
        child: tabs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final sourceLabel = discoverySourceShortLabel(
      widget.sourceSelected,
      items: widget.sourceItems,
      fallback: '拷贝漫画',
    );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _homeCubit),
        BlocProvider.value(value: _categoryCubit),
        if (_rankCubit != null) BlocProvider.value(value: _rankCubit),
      ],
      child: IosTopBarScaffold(
        appBar:
            apple
                ? PreferredSize(
                  preferredSize: const Size.fromHeight(108),
                  child: SafeArea(
                    bottom: false,
                    child: Column(
                      children: [
                        AppleGlassToolbar(
                          source: sourceLabel,
                          sourceItems: widget.sourceItems,
                          sourceSelected: widget.sourceSelected,
                          onSelectSource: widget.onSelectSource,
                          onSource: widget.onOpenNovelSources,
                          onSearch:
                              () => openComicSearch(
                                context,
                                repository: widget.repository,
                              ),
                          onTheme: () => unawaited(_switchTheme()),
                        ),
                        _buildIosSegments(),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                )
                : AppBar(
                  leadingWidth:
                      MediaQuery.sizeOf(context).width.clamp(0, 400) * .42,
                  leading: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
                    child: Tooltip(
                      message: '切换书源：$sourceLabel',
                      child: AppButton.tonalIcon(
                        key: const ValueKey('discovery-source-switch'),
                        onPressed:
                            () =>
                                widget.onSelectSource != null
                                    ? _pickModeDialog()
                                    : widget.onOpenNovelSources?.call(),
                        style:
                            usesMaterialYou
                                ? FilledButton.styleFrom(
                                  backgroundColor: colors.primaryContainer,
                                  foregroundColor: colors.onPrimaryContainer,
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
                  title: Text(
                    usesMaterialYou ? context.ui('发现') : context.ui('漫画'),
                  ),
                  actions: [
                    if (usesMaterialYou)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: IconButton(
                          key: _themeButtonKey,
                          style: IconButton.styleFrom(
                            backgroundColor: colors.surfaceContainer,
                            foregroundColor: colors.onSurfaceVariant,
                          ),
                          icon: Icon(
                            dark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                          ),
                          tooltip:
                              dark
                                  ? context.ui('切换浅色模式')
                                  : context.ui('切换深色模式'),
                          onPressed: () => unawaited(_switchTheme()),
                        ),
                      )
                    else
                      AppIconButton(
                        icon: const Icon(Icons.search_rounded),
                        tooltip: context.ui('搜索漫画'),
                        onPressed:
                            () => openComicSearch(
                              context,
                              repository: widget.repository,
                            ),
                      ),
                  ],
                  bottom: PreferredSize(
                    preferredSize: Size.fromHeight(usesMaterialYou ? 132 : 48),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (usesMaterialYou)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                            child: Semantics(
                              button: true,
                              label: context.uiFormat('搜索{0}', [
                                widget.repository.config.site.displayName,
                              ]),
                              child: InkWell(
                                key: const ValueKey(
                                  'comic-discovery-search-bar',
                                ),
                                borderRadius: BorderRadius.circular(32),
                                onTap:
                                    () => openComicSearch(
                                      context,
                                      repository: widget.repository,
                                    ),
                                child: IgnorePointer(
                                  child: SearchBar(
                                    hintText: context.uiFormat('搜索{0}', [
                                      widget.repository.config.site.displayName,
                                    ]),
                                    leading: Icon(
                                      Icons.search_rounded,
                                      color: colors.primary,
                                    ),
                                    backgroundColor: WidgetStatePropertyAll(
                                      dark
                                          ? colors.surfaceContainerHighest
                                          : colors.surfaceContainerLowest,
                                    ),
                                    side: WidgetStatePropertyAll(
                                      BorderSide(
                                        color: colors.outlineVariant.withValues(
                                          alpha: dark ? .36 : .65,
                                        ),
                                      ),
                                    ),
                                    textStyle: WidgetStatePropertyAll(
                                      TextStyle(color: colors.onSurface),
                                    ),
                                    hintStyle: WidgetStatePropertyAll(
                                      TextStyle(color: colors.onSurfaceVariant),
                                    ),
                                    elevation: const WidgetStatePropertyAll(0),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        _buildSubNav(),
                      ],
                    ),
                  ),
                ),
        body: TabBarView(
          controller: _tabController,
          children: [
            for (final tab in _tabs)
              switch (tab) {
                _ComicHomeTabKind.recommend => _ComicRecommendTab(
                  repository: widget.repository,
                  onOpenCategory: (ordering, top) {
                    unawaited(
                      _categoryCubit.selectFilter(
                        ordering: ordering,
                        clearTheme: true,
                        top: top,
                        clearTop: top == null,
                      ),
                    );
                    final categoryIndex = _tabs.indexOf(
                      _ComicHomeTabKind.category,
                    );
                    if (categoryIndex >= 0) {
                      _tabController.animateTo(categoryIndex);
                    }
                  },
                  onOpenTopics: () {
                    final topicsIndex = _tabs.indexOf(_ComicHomeTabKind.topics);
                    if (topicsIndex >= 0) {
                      _tabController.animateTo(topicsIndex);
                    }
                  },
                ),
                _ComicHomeTabKind.category => _ComicCategoryTab(
                  repository: widget.repository,
                ),
                _ComicHomeTabKind.rank => _ComicRankTab(
                  repository: widget.repository,
                ),
                _ComicHomeTabKind.topics => _ComicTopicsTab(
                  repository: widget.repository,
                ),
              },
          ],
        ),
      ),
    );
  }

  Future<void> _pickModeDialog() async {
    final items = widget.sourceItems;
    if (items.isEmpty) {
      widget.onOpenNovelSources?.call();
      return;
    }
    final picked = await showDiscoverySourcePickerSheet(
      context,
      selectedValue: widget.sourceSelected,
      entries: discoveryEntriesFromMenuItems(items),
    );
    if (picked != null) widget.onSelectSource?.call(picked);
  }
}

class _ComicRecommendTab extends StatelessWidget {
  const _ComicRecommendTab({
    required this.repository,
    required this.onOpenCategory,
    required this.onOpenTopics,
  });

  final ComicRepository repository;
  final void Function(String ordering, String? top) onOpenCategory;
  final VoidCallback onOpenTopics;

  void _openCopySection(BuildContext context, CopyFeedSection section) {
    Navigator.of(context).push(
      HorizontalCoverPageRoute<void>(
        builder:
            (_) => _ComicPagedGridPage(
              repository: repository,
              title: section.title,
              loadPage:
                  (page) =>
                      repository.api.loadCopyFeedSection(section, page: page),
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ComicHomeCubit, ComicHomeState>(
      builder: (context, state) {
        if (state is ComicHomeLoading || state is ComicHomeInitial) {
          return const CenteredLoadingIndicator();
        }
        if (state is ComicHomeError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SourceAccessRecoveryCard(
                error: state.error,
                broker: repository.verification,
                onRetry:
                    () => context.read<ComicHomeCubit>().load(refresh: true),
              ),
            ),
          );
        }
        final feed = (state as ComicHomeLoaded).feed;
        final supportsTopics = repository.api.supportsTopics;
        final visibleSections = [
          for (final section in feed.sections)
            if (section.items.isNotEmpty) section,
        ];
        final hasLegacy =
            feed.recommendations.isNotEmpty ||
            feed.hot.isNotEmpty ||
            feed.newest.isNotEmpty ||
            feed.finished.isNotEmpty ||
            (supportsTopics && feed.topics.isNotEmpty);

        return RefreshIndicator.adaptive(
          onRefresh: () => context.read<ComicHomeCubit>().load(refresh: true),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              24 + IosDockInsets.bottomOf(context),
            ),
            children: [
              if (visibleSections.isNotEmpty)
                for (final section in visibleSections)
                  _ComicHorizontalSection(
                    title: section.title,
                    items: section.items,
                    repository: repository,
                    onMore:
                        (section.viewMore?.trim().isNotEmpty ?? false)
                            ? () => onOpenCategory('popular', null)
                            : null,
                  )
              else if (feed.sections.isNotEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: AppEmptyState(
                    icon: Icons.explore_outlined,
                    message: context.ui('暂无推荐内容'),
                  ),
                )
              else ...[
                if (feed.recommendations.isNotEmpty)
                  _ComicHorizontalSection(
                    title:
                        repository.api.supportsRanking || supportsTopics
                            ? context.ui('编辑推荐')
                            : context.ui('推荐作品'),
                    items: feed.recommendations,
                    repository: repository,
                    onMore:
                        () => _openCopySection(
                          context,
                          CopyFeedSection.recommendations,
                        ),
                  ),
                if (feed.hot.isNotEmpty)
                  _ComicHorizontalSection(
                    title: context.ui('热门连载'),
                    items: feed.hot,
                    repository: repository,
                    onMore:
                        () => _openCopySection(context, CopyFeedSection.hot),
                  ),
                if (feed.newest.isNotEmpty)
                  _ComicHorizontalSection(
                    title: context.ui('最近更新'),
                    items: feed.newest,
                    repository: repository,
                    onMore:
                        () => _openCopySection(context, CopyFeedSection.newest),
                  ),
                if (feed.finished.isNotEmpty)
                  _ComicHorizontalSection(
                    title: context.ui('已完结作品'),
                    items: feed.finished,
                    repository: repository,
                    onMore:
                        () =>
                            _openCopySection(context, CopyFeedSection.finished),
                  ),
                if (supportsTopics && feed.topics.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 8),
                    child: Row(
                      children: [
                        Text(
                          context.ui('专题推荐'),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: onOpenTopics,
                          child: Text(context.ui('全部专题')),
                        ),
                      ],
                    ),
                  ),
                  for (final topic in feed.topics.take(4))
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: SizedBox(
                          width: 56,
                          height: 44,
                          child: ComicCoverImage(
                            url: topic.coverUrl,
                            borderRadius: BorderRadius.circular(
                              usesMaterialYou ? materialCompactRadius : 8,
                            ),
                          ),
                        ),
                        title: Text(topic.title),
                        subtitle:
                            topic.brief.isNotEmpty
                                ? Text(
                                  topic.brief,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                                : null,
                        onTap:
                            () => openComicTopicDetail(
                              context,
                              repository: repository,
                              topic: topic,
                            ),
                      ),
                    ),
                ],
                if (!hasLegacy)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: AppEmptyState(
                      icon: Icons.explore_outlined,
                      message: context.ui('暂无推荐内容'),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ComicHorizontalSection extends StatelessWidget {
  const _ComicHorizontalSection({
    required this.title,
    required this.items,
    required this.repository,
    this.onMore,
  });

  final String title;
  final List<ComicSummary> items;
  final ComicRepository repository;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              if (onMore != null)
                TextButton(onPressed: onMore, child: Text(context.ui('更多'))),
            ],
          ),
        ),
        SizedBox(
          height: 224,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final comic = items[index];
              return SizedBox(
                width: 122,
                child: ComicCoverCard(
                  comic: comic,
                  config: repository.config,
                  onTap:
                      (heroTag) => openComicDetail(
                        context,
                        repository: repository,
                        comic: comic,
                        heroTag: heroTag,
                      ),
                  onTapFlight:
                      (flight, heroTag) => openComicDetail(
                        context,
                        repository: repository,
                        comic: comic,
                        heroTag: heroTag,
                        coverFlight: flight,
                      ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ComicCategoryTab extends StatefulWidget {
  const _ComicCategoryTab({required this.repository});
  final ComicRepository repository;

  @override
  State<_ComicCategoryTab> createState() => _ComicCategoryTabState();
}

class _ComicCategoryTabState extends State<_ComicCategoryTab> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 280) {
      unawaited(context.read<ComicCategoryCubit>().load(reset: false));
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  static const _allThemeValue = '__all__';

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return BlocBuilder<ComicCategoryCubit, ComicCategoryState>(
      builder: (context, state) {
        final cubit = context.read<ComicCategoryCubit>();
        final options = state.options;
        Widget? filterBar;
        if (options != null) {
          var activeOrderLabel = '';
          for (final sort in options.orders) {
            if (sort.id == state.ordering) {
              activeOrderLabel = sort.label;
              break;
            }
          }
          if (activeOrderLabel.isEmpty && options.orders.isNotEmpty) {
            activeOrderLabel = options.orders.first.label;
          }
          var activeThemeLabel = '全部题材';
          if (state.selectedTheme != null) {
            for (final theme in options.themes) {
              if (theme.pathWord == state.selectedTheme) {
                activeThemeLabel = theme.name;
                break;
              }
            }
          }
          final visibleSourceGroups = [
            for (final group in options.sourceOptions)
              if (group.options.isNotEmpty &&
                  group.visible(state.selectedTheme))
                group,
          ];
          if (apple) {
            filterBar = Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxWidth = constraints.maxWidth;
                  final scale = MediaQuery.textScalerOf(context).scale(1.0);
                  final sortWidth = math.min(
                    maxWidth,
                    (maxWidth * 0.42).clamp(
                      92.0 * scale.clamp(1.0, 1.35),
                      144.0,
                    ),
                  );
                  final themeWidth = math.min(
                    maxWidth,
                    (maxWidth * 0.54).clamp(
                      116.0 * scale.clamp(1.0, 1.35),
                      184.0,
                    ),
                  );
                  final optionWidth = math.min(
                    maxWidth,
                    (maxWidth * 0.48).clamp(
                      108.0 * scale.clamp(1.0, 1.35),
                      184.0,
                    ),
                  );
                  return Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (options.orders.isNotEmpty)
                          AppleGlassMenu(
                            key: const ValueKey('comic-category-sort-menu'),
                            label: activeOrderLabel,
                            selected: state.ordering,
                            symbol: 'arrow.up.arrow.down',
                            width: sortWidth,
                            items: [
                              for (final sort in options.orders)
                                {
                                  'group': '排序',
                                  'label': sort.label,
                                  'value': sort.id,
                                },
                            ],
                            onSelect:
                                (id) =>
                                    unawaited(cubit.selectFilter(ordering: id)),
                          ),
                        AppleGlassMenu(
                          key: const ValueKey('comic-category-theme-menu'),
                          label: activeThemeLabel,
                          selected: state.selectedTheme ?? _allThemeValue,
                          symbol: 'line.3.horizontal.decrease',
                          width: themeWidth,
                          items: [
                            const {
                              'group': '题材',
                              'label': '全部题材',
                              'value': _allThemeValue,
                            },
                            for (final theme in options.themes)
                              {
                                'group': '题材',
                                'label': theme.name,
                                'value': theme.pathWord,
                              },
                          ],
                          onSelect:
                              (value) => unawaited(
                                value == _allThemeValue
                                    ? cubit.selectFilter(clearTheme: true)
                                    : cubit.selectFilter(theme: value),
                              ),
                        ),
                        for (final group in visibleSourceGroups)
                          Builder(
                            builder: (context) {
                              final current = resolveComicSourceOption(
                                group,
                                state.sourceOptions,
                              );
                              return AppleGlassMenu(
                                key: ValueKey(
                                  'comic-category-source-option-${group.id}',
                                ),
                                label: current.label,
                                selected: current.id,
                                symbol: 'slider.horizontal.3',
                                width: optionWidth,
                                items: [
                                  for (final option in group.options)
                                    {
                                      'group': group.label,
                                      'label': option.label,
                                      'value': option.id,
                                    },
                                ],
                                onSelect:
                                    (value) => unawaited(
                                      cubit.selectFilter(
                                        sourceOptions: {
                                          ...state.sourceOptions,
                                          group.id: value,
                                        },
                                      ),
                                    ),
                              );
                            },
                          ),
                      ],
                    ),
                  );
                },
              ),
            );
          } else {
            final labelParts = [
              if (activeOrderLabel.isNotEmpty) activeOrderLabel,
              activeThemeLabel,
              for (final group in visibleSourceGroups)
                resolveComicSourceOption(group, state.sourceOptions).label,
            ];
            filterBar = ComicFilterMenuButton(
              buttonKey: const ValueKey('comic-category-filter-menu'),
              tooltip: context.ui('筛选分类与排序'),
              label: labelParts.join(' · '),
              icon: Icons.filter_list_rounded,
              groups: [
                if (options.orders.isNotEmpty)
                  ComicFilterGroup(
                    title: context.ui('排序'),
                    items: [
                      for (final sort in options.orders)
                        ComicFilterOption(
                          label: sort.label,
                          value: 'order:${sort.id}',
                          selected: state.ordering == sort.id,
                        ),
                    ],
                  ),
                ComicFilterGroup(
                  title: context.ui('题材'),
                  items: [
                    ComicFilterOption(
                      label: context.ui('全部题材'),
                      value: 'theme:$_allThemeValue',
                      selected: state.selectedTheme == null,
                    ),
                    for (final theme in options.themes)
                      ComicFilterOption(
                        label: theme.name,
                        value: 'theme:${theme.pathWord}',
                        selected: state.selectedTheme == theme.pathWord,
                      ),
                  ],
                ),
                for (var gi = 0; gi < visibleSourceGroups.length; gi++)
                  buildComicSourceOptionFilterGroup(
                    visibleSourceGroups[gi],
                    gi,
                    state.sourceOptions,
                  ),
              ],
              onSelected: (value) {
                if (value.startsWith('order:')) {
                  unawaited(cubit.selectFilter(ordering: value.substring(6)));
                } else if (value.startsWith('theme:')) {
                  final themeValue = value.substring(6);
                  unawaited(
                    themeValue == _allThemeValue
                        ? cubit.selectFilter(clearTheme: true)
                        : cubit.selectFilter(theme: themeValue),
                  );
                } else {
                  final selection = parseComicSourceOptionSelection(
                    value,
                    visibleSourceGroups,
                  );
                  if (selection != null) {
                    unawaited(
                      cubit.selectFilter(
                        sourceOptions: {
                          ...state.sourceOptions,
                          selection.$1: selection.$2,
                        },
                      ),
                    );
                  }
                }
              },
            );
          }
        }
        return Column(
          children: [
            if (filterBar != null) filterBar,
            Expanded(
              child:
                  state.loading && state.items.isEmpty
                      ? const CenteredLoadingIndicator()
                      : state.error != null && state.items.isEmpty
                      ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: SourceAccessRecoveryCard(
                            error: state.error,
                            broker: widget.repository.verification,
                            onRetry: () => cubit.load(reset: true),
                          ),
                        ),
                      )
                      : CustomScrollView(
                        controller: _scrollController,
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.all(12),
                            sliver: SliverGrid(
                              delegate: SliverChildBuilderDelegate((
                                context,
                                index,
                              ) {
                                final comic = state.items[index];
                                return ComicCoverCard(
                                  comic: comic,
                                  config: widget.repository.config,
                                  onTap:
                                      (heroTag) => openComicDetail(
                                        context,
                                        repository: widget.repository,
                                        comic: comic,
                                        heroTag: heroTag,
                                      ),
                                  onTapFlight:
                                      (flight, heroTag) => openComicDetail(
                                        context,
                                        repository: widget.repository,
                                        comic: comic,
                                        heroTag: heroTag,
                                        coverFlight: flight,
                                      ),
                                );
                              }, childCount: state.items.length),
                              gridDelegate: const BookGridDelegate(
                                preferredCardWidth: 160,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 12,
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: 8,
                                bottom: 24 + IosDockInsets.bottomOf(context),
                              ),
                              child: Center(
                                child:
                                    state.loadingMore
                                        ? const AppLoadingIndicator(size: 28)
                                        : state.hasMore
                                        ? OutlinedButton(
                                          onPressed:
                                              () => unawaited(
                                                cubit.load(reset: false),
                                              ),
                                          child: Text(context.ui('加载更多')),
                                        )
                                        : Text(context.ui('没有更多内容')),
                              ),
                            ),
                          ),
                        ],
                      ),
            ),
          ],
        );
      },
    );
  }
}

class _ComicRankTab extends StatelessWidget {
  const _ComicRankTab({required this.repository});
  final ComicRepository repository;

  static const _dateEntries = [('day', '日榜'), ('week', '周榜'), ('month', '月榜')];
  static const _audienceEntries = [('male', '男频'), ('female', '女频')];

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return BlocBuilder<ComicRankCubit, ComicRankState>(
      builder: (context, state) {
        final cubit = context.read<ComicRankCubit>();
        final dateLabel =
            _dateEntries
                .firstWhere(
                  (e) => e.$1 == state.dateType,
                  orElse: () => _dateEntries.first,
                )
                .$2;
        final audienceLabel =
            _audienceEntries
                .firstWhere(
                  (e) => e.$1 == state.audienceType,
                  orElse: () => _audienceEntries.first,
                )
                .$2;
        final Widget filterBar;
        if (apple) {
          filterBar = Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxWidth = constraints.maxWidth;
                final scale = MediaQuery.textScalerOf(context).scale(1.0);
                final pillWidth = math.min(
                  maxWidth,
                  (maxWidth * 0.42).clamp(92.0 * scale.clamp(1.0, 1.35), 136.0),
                );
                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      AppleGlassMenu(
                        key: const ValueKey('comic-rank-date-menu'),
                        label: dateLabel,
                        selected: state.dateType,
                        symbol: 'calendar',
                        width: pillWidth,
                        items: [
                          for (final entry in _dateEntries)
                            {
                              'group': '榜单周期',
                              'label': entry.$2,
                              'value': entry.$1,
                            },
                        ],
                        onSelect:
                            (value) =>
                                unawaited(cubit.setFilter(dateType: value)),
                      ),
                      AppleGlassMenu(
                        key: const ValueKey('comic-rank-audience-menu'),
                        label: audienceLabel,
                        selected: state.audienceType,
                        symbol: 'person.2',
                        width: pillWidth,
                        items: [
                          for (final entry in _audienceEntries)
                            {
                              'group': '受众频道',
                              'label': entry.$2,
                              'value': entry.$1,
                            },
                        ],
                        onSelect:
                            (value) =>
                                unawaited(cubit.setFilter(audienceType: value)),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        } else {
          filterBar = ComicFilterMenuButton(
            buttonKey: const ValueKey('comic-rank-filter-menu'),
            tooltip: context.ui('筛选榜单周期与频道'),
            label: '$dateLabel · $audienceLabel',
            icon: Icons.filter_list_rounded,
            groups: [
              ComicFilterGroup(
                title: context.ui('榜单周期'),
                items: [
                  for (final entry in _dateEntries)
                    ComicFilterOption(
                      label: entry.$2,
                      value: 'date:${entry.$1}',
                      selected: state.dateType == entry.$1,
                    ),
                ],
              ),
              ComicFilterGroup(
                title: context.ui('受众频道'),
                items: [
                  for (final entry in _audienceEntries)
                    ComicFilterOption(
                      label: entry.$2,
                      value: 'audience:${entry.$1}',
                      selected: state.audienceType == entry.$1,
                    ),
                ],
              ),
            ],
            onSelected: (value) {
              if (value.startsWith('date:')) {
                unawaited(cubit.setFilter(dateType: value.substring(5)));
              } else if (value.startsWith('audience:')) {
                unawaited(cubit.setFilter(audienceType: value.substring(9)));
              }
            },
          );
        }
        return Column(
          children: [
            filterBar,
            Expanded(
              child:
                  state.loading && state.items.isEmpty
                      ? const CenteredLoadingIndicator()
                      : state.error != null && state.items.isEmpty
                      ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: SourceAccessRecoveryCard(
                            error: state.error,
                            broker: repository.verification,
                            onRetry: () => cubit.load(reset: true),
                          ),
                        ),
                      )
                      : CustomScrollView(
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.all(12),
                            sliver: SliverGrid(
                              delegate: SliverChildBuilderDelegate((
                                context,
                                index,
                              ) {
                                final comic = state.items[index];
                                return ComicCoverCard(
                                  comic: comic,
                                  config: repository.config,
                                  badge: '#${index + 1}',
                                  onTap:
                                      (heroTag) => openComicDetail(
                                        context,
                                        repository: repository,
                                        comic: comic,
                                        heroTag: heroTag,
                                      ),
                                  onTapFlight:
                                      (flight, heroTag) => openComicDetail(
                                        context,
                                        repository: repository,
                                        comic: comic,
                                        heroTag: heroTag,
                                        coverFlight: flight,
                                      ),
                                );
                              }, childCount: state.items.length),
                              gridDelegate: const BookGridDelegate(
                                preferredCardWidth: 160,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 12,
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: 8,
                                bottom: 24 + IosDockInsets.bottomOf(context),
                              ),
                              child: Center(
                                child:
                                    state.loadingMore
                                        ? const AppLoadingIndicator(size: 28)
                                        : state.hasMore
                                        ? OutlinedButton(
                                          onPressed:
                                              () => unawaited(
                                                cubit.load(reset: false),
                                              ),
                                          child: Text(context.ui('加载更多')),
                                        )
                                        : Text(context.ui('到底了')),
                              ),
                            ),
                          ),
                        ],
                      ),
            ),
          ],
        );
      },
    );
  }
}

class _ComicTopicsTab extends StatefulWidget {
  const _ComicTopicsTab({required this.repository});
  final ComicRepository repository;

  @override
  State<_ComicTopicsTab> createState() => _ComicTopicsTabState();
}

class _ComicTopicsTabState extends State<_ComicTopicsTab> {
  final List<ComicTopic> _topics = [];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final nextPage = reset ? 0 : _page + 1;
    try {
      final list = await widget.repository.topics(page: nextPage);
      if (!mounted) return;
      setState(() {
        if (reset) _topics.clear();
        _topics.addAll(list);
        _page = nextPage;
        _hasMore = list.length >= 18;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _topics.isEmpty) {
      return const CenteredLoadingIndicator();
    }
    if (_error != null && _topics.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SourceAccessRecoveryCard(
            error: _error,
            broker: widget.repository.verification,
            onRetry: () => _load(reset: true),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        14,
        10,
        14,
        24 + IosDockInsets.bottomOf(context),
      ),
      itemCount: _topics.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _topics.length) {
          return Center(
            child: OutlinedButton(
              onPressed: _loading ? null : () => unawaited(_load()),
              child: Text(
                _loading ? context.ui('加载中...') : context.ui('加载更多专题'),
              ),
            ),
          );
        }
        final topic = _topics[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: SizedBox(
              width: 60,
              height: 46,
              child: ComicCoverImage(
                url: topic.coverUrl,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            title: Text(topic.title),
            subtitle:
                topic.brief.isNotEmpty
                    ? Text(
                      topic.brief,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    )
                    : null,
            onTap:
                () => openComicTopicDetail(
                  context,
                  repository: widget.repository,
                  topic: topic,
                ),
          ),
        );
      },
    );
  }
}

class ComicCategoryPage extends StatelessWidget {
  const ComicCategoryPage({
    super.key,
    required this.repository,
    this.title = '分类浏览',
    this.initialOrdering = 'popular',
    this.initialTheme,
    this.initialTop,
  });

  final ComicRepository repository;
  final String title;
  final String initialOrdering;
  final String? initialTheme;
  final String? initialTop;

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return BlocProvider(
      create:
          (_) => ComicCategoryCubit(
            repository,
            initialOrdering: initialOrdering,
            initialTheme: initialTheme,
            initialTop: initialTop,
          )..init(),
      child: IosTopBarScaffold(
        appBar: AppBar(
          title: Text(title),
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
        body: _ComicCategoryTab(repository: repository),
      ),
    );
  }
}

class ComicTopicDetailPage extends StatelessWidget {
  const ComicTopicDetailPage({
    super.key,
    required this.repository,
    required this.topic,
  });

  final ComicRepository repository;
  final ComicTopic topic;

  @override
  Widget build(BuildContext context) => _ComicPagedGridPage(
    repository: repository,
    title: topic.title,
    loadPage: (page) => repository.topicComics(topic.pathWord, page: page),
  );
}

class _ComicPagedGridPage extends StatefulWidget {
  const _ComicPagedGridPage({
    required this.repository,
    required this.title,
    required this.loadPage,
  });

  final ComicRepository repository;
  final String title;
  final Future<ComicListPage> Function(int page) loadPage;

  @override
  State<_ComicPagedGridPage> createState() => _ComicPagedGridPageState();
}

class _ComicPagedGridPageState extends State<_ComicPagedGridPage> {
  final List<ComicSummary> _items = [];
  int _page = 0;
  bool _hasMore = true;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final nextPage = reset ? 0 : _page + 1;
    try {
      final result = await widget.loadPage(nextPage);
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(result.items);
        _page = nextPage;
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return IosTopBarScaffold(
      appBar: AppBar(
        title: Text(widget.title),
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
      body:
          _loading && _items.isEmpty
              ? const CenteredLoadingIndicator()
              : _error != null && _items.isEmpty
              ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SourceAccessRecoveryCard(
                    error: _error,
                    broker: widget.repository.verification,
                    onRetry: () => _load(reset: true),
                  ),
                ),
              )
              : _items.isEmpty
              ? Center(child: Text(context.ui('暂无漫画')))
              : CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.all(12),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final comic = _items[index];
                        return ComicCoverCard(
                          comic: comic,
                          config: widget.repository.config,
                          onTap:
                              (heroTag) => openComicDetail(
                                context,
                                repository: widget.repository,
                                comic: comic,
                                heroTag: heroTag,
                              ),
                          onTapFlight:
                              (flight, heroTag) => openComicDetail(
                                context,
                                repository: widget.repository,
                                comic: comic,
                                heroTag: heroTag,
                                coverFlight: flight,
                              ),
                        );
                      }, childCount: _items.length),
                      gridDelegate: const BookGridDelegate(
                        preferredCardWidth: 160,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 12,
                      ),
                    ),
                  ),
                  if (_error != null)
                    SliverToBoxAdapter(
                      child: SourceAccessRecoveryCard(
                        error: _error,
                        broker: widget.repository.verification,
                        compact: true,
                        onRetry: _load,
                      ),
                    )
                  else if (_hasMore)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: OutlinedButton(
                            onPressed:
                                _loading ? null : () => unawaited(_load()),
                            child: Text(
                              _loading
                                  ? context.ui('加载中...')
                                  : context.ui('加载更多'),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
    );
  }
}

ComicSortOption resolveComicSourceOption(
  ComicSourceOptionGroup group,
  Map<String, String> selected,
) {
  final targetId = selected[group.id] ?? group.initialValue;
  if (targetId != null) {
    for (final option in group.options) {
      if (option.id == targetId) return option;
    }
  }
  return group.options.first;
}

ComicFilterGroup buildComicSourceOptionFilterGroup(
  ComicSourceOptionGroup group,
  int groupIndex,
  Map<String, String> selected,
) {
  final current = resolveComicSourceOption(group, selected);
  return ComicFilterGroup(
    title: group.label,
    items: [
      for (var oi = 0; oi < group.options.length; oi++)
        ComicFilterOption(
          label: group.options[oi].label,
          value: 'opt:$groupIndex:$oi',
          selected: current.id == group.options[oi].id,
        ),
    ],
  );
}

(String, String)? parseComicSourceOptionSelection(
  String value,
  List<ComicSourceOptionGroup> groups,
) {
  if (!value.startsWith('opt:')) return null;
  final parts = value.substring(4).split(':');
  if (parts.length != 2) return null;
  final gi = int.tryParse(parts[0]);
  final oi = int.tryParse(parts[1]);
  if (gi == null ||
      oi == null ||
      gi < 0 ||
      gi >= groups.length ||
      oi < 0 ||
      oi >= groups[gi].options.length) {
    return null;
  }
  return (groups[gi].id, groups[gi].options[oi].id);
}

class ComicFilterOption {
  const ComicFilterOption({
    required this.label,
    required this.value,
    required this.selected,
  });

  final String label;
  final String value;
  final bool selected;
}

class ComicFilterGroup {
  const ComicFilterGroup({required this.title, required this.items});

  final String title;
  final List<ComicFilterOption> items;
}

class ComicFilterMenuButton extends StatelessWidget {
  const ComicFilterMenuButton({
    super.key,
    required this.buttonKey,
    required this.tooltip,
    required this.label,
    required this.icon,
    required this.groups,
    required this.onSelected,
  });

  final Key buttonKey;
  final String tooltip;
  final String label;
  final IconData icon;
  final List<ComicFilterGroup> groups;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final popupWidth = (MediaQuery.sizeOf(context).width - 32).clamp(
            0.0,
            320.0,
          );
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppPopupMenuButton<String>(
              key: buttonKey,
              tooltip: tooltip,
              onSelected: onSelected,
              constraints: BoxConstraints.tightFor(width: popupWidth),
              itemBuilder: (context) {
                final entries = <PopupMenuEntry<String>>[];
                for (var i = 0; i < groups.length; i++) {
                  final group = groups[i];
                  if (i > 0) entries.add(const PopupMenuDivider());
                  entries.add(
                    PopupMenuItem<String>(
                      enabled: false,
                      child: Text(
                        group.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  );
                  for (final option in group.items) {
                    entries.add(
                      PopupMenuItem<String>(
                        value: option.value,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  option.label,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color:
                                        option.selected ? colors.primary : null,
                                    fontWeight:
                                        option.selected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                  ),
                                ),
                              ),
                              if (option.selected) ...[
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: colors.primary,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                }
                return entries;
              },
              child: Container(
                constraints: BoxConstraints(
                  minHeight: usesMaterialYou ? 44 : 38,
                  maxWidth: constraints.maxWidth,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: usesMaterialYou ? colors.secondaryContainer : null,
                  border:
                      usesMaterialYou
                          ? null
                          : Border.all(color: theme.dividerColor),
                  borderRadius: BorderRadius.circular(usesMaterialYou ? 24 : 8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color:
                          usesMaterialYou
                              ? colors.onSecondaryContainer
                              : colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color:
                              usesMaterialYou
                                  ? colors.onSecondaryContainer
                                  : colors.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_drop_down,
                      color:
                          usesMaterialYou ? colors.onSecondaryContainer : null,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
