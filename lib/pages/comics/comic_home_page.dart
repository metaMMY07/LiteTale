import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_catalog_cubit.dart';
import 'package:wild/cubits/comics/comic_home_cubit.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';
import 'package:wild/widgets/theme_reveal_host.dart';

import 'comic_routes.dart';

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
  late final TabController _tabController = TabController(length: 4, vsync: this);
  late final ComicHomeCubit _homeCubit =
      ComicHomeCubit(widget.repository)..load();
  late final ComicCategoryCubit _categoryCubit =
      ComicCategoryCubit(widget.repository)..init();
  late final ComicRankCubit _rankCubit =
      ComicRankCubit(widget.repository)..load();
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
    unawaited(_rankCubit.close());
    super.dispose();
  }

  Future<void> _switchTheme() async {
    final theme = context.read<ThemeCubit>();
    final dark =
        theme.state.themeMode == ReaderThemeMode.dark ||
        (theme.state.themeMode == ReaderThemeMode.auto &&
            Theme.of(context).brightness == Brightness.dark);
    final nextMode = dark ? ReaderThemeMode.light : ReaderThemeMode.dark;
    final reveal = ThemeRevealHost.maybeOf(context);
    if (reveal != null) {
      await reveal.revealFrom(
        triggerContext: _themeButtonKey.currentContext ?? context,
        changeTheme: () => unawaited(theme.setThemeMode(nextMode)),
      );
    } else {
      await theme.setThemeMode(nextMode);
    }
  }

  Widget _buildSubNav() {
    if (usesAppleGlass) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: AppleGlassSegments(
          index: _selectedSegment,
          thirdLabel: '排行',
          lastLabel: '专题',
          onSelect: (index) {
            _tabController.animateTo(index);
            setState(() => _selectedSegment = index);
          },
        ),
      );
    }
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: TabBar(
        controller: _tabController,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator:
            usesMaterialYou
                ? BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(24),
                )
                : null,
        labelColor: usesMaterialYou ? colors.onPrimary : null,
        tabs: const [
          Tab(text: '推荐'),
          Tab(text: '分类'),
          Tab(text: '排行'),
          Tab(text: '专题'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _homeCubit),
        BlocProvider.value(value: _categoryCubit),
        BlocProvider.value(value: _rankCubit),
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
                          source: '拷贝漫画',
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
                        AppleGlassSegments(
                          index: _selectedSegment,
                          thirdLabel: '排行',
                          lastLabel: '专题',
                          onSelect: (index) {
                            _tabController.animateTo(index);
                            setState(() => _selectedSegment = index);
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                )
                : AppBar(
                  title: Row(
                    children: [
                      FilledButton.tonalIcon(
                        key: const ValueKey('discovery-source-switch'),
                        onPressed:
                            () =>
                                widget.onSelectSource != null
                                    ? _pickModeDialog()
                                    : widget.onOpenNovelSources?.call(),
                        icon: const Icon(
                          Icons.auto_stories_rounded,
                          size: 18,
                        ),
                        label: const Text('拷贝漫画'),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      key: _themeButtonKey,
                      tooltip: '切换深浅色模式',
                      onPressed: () => unawaited(_switchTheme()),
                      icon: Icon(
                        Theme.of(context).brightness == Brightness.dark
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                      ),
                    ),
                    IconButton(
                      tooltip: '搜索漫画',
                      onPressed:
                          () => openComicSearch(
                            context,
                            repository: widget.repository,
                          ),
                      icon: const Icon(Icons.search_rounded),
                    ),
                  ],
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(52),
                    child: _buildSubNav(),
                  ),
                ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _ComicRecommendTab(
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
                _tabController.animateTo(1);
              },
              onOpenTopics: () => _tabController.animateTo(3),
            ),
            _ComicCategoryTab(repository: widget.repository),
            _ComicRankTab(repository: widget.repository),
            _ComicTopicsTab(repository: widget.repository),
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
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder:
          (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in items)
                  ListTile(
                    leading: Icon(
                      item['value'] == 'comics:copy'
                          ? Icons.collections_bookmark_rounded
                          : Icons.menu_book_outlined,
                    ),
                    title: Text(item['label'] ?? ''),
                    trailing:
                        item['value'] == widget.sourceSelected
                            ? const Icon(Icons.check_rounded)
                            : null,
                    onTap: () => Navigator.pop(context, item['value']),
                  ),
              ],
            ),
          ),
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

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return BlocBuilder<ComicHomeCubit, ComicHomeState>(
      builder: (context, state) {
        if (state is ComicHomeLoading || state is ComicHomeInitial) {
          return Center(
            child:
                apple
                    ? const CupertinoActivityIndicator()
                    : const CircularProgressIndicator(),
          );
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
              if (feed.recommendations.isNotEmpty)
                _ComicHorizontalSection(
                  title: '编辑推荐',
                  items: feed.recommendations,
                  repository: repository,
                  onMore: () => onOpenCategory('popular', null),
                ),
              if (feed.hot.isNotEmpty)
                _ComicHorizontalSection(
                  title: '热门连载',
                  items: feed.hot,
                  repository: repository,
                  onMore: () => onOpenCategory('popular', null),
                ),
              if (feed.newest.isNotEmpty)
                _ComicHorizontalSection(
                  title: '最近更新',
                  items: feed.newest,
                  repository: repository,
                  onMore: () => onOpenCategory('datetime_updated', null),
                ),
              if (feed.finished.isNotEmpty)
                _ComicHorizontalSection(
                  title: '已完结作品',
                  items: feed.finished,
                  repository: repository,
                  onMore: () => onOpenCategory('popular', 'finish'),
                ),
              if (feed.topics.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  child: Row(
                    children: [
                      Text(
                        '专题推荐',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: onOpenTopics,
                        child: const Text('全部专题'),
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
                          borderRadius: BorderRadius.circular(8),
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
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (onMore != null)
                TextButton(onPressed: onMore, child: const Text('更多')),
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

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return BlocBuilder<ComicCategoryCubit, ComicCategoryState>(
      builder: (context, state) {
        final cubit = context.read<ComicCategoryCubit>();
        final options = state.options;
        return Column(
          children: [
            if (options != null)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: Row(
                  children: [
                    for (final sort in options.orders)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          label: Text(sort.label),
                          selected: state.ordering == sort.id,
                          onSelected:
                              (_) => unawaited(
                                cubit.selectFilter(ordering: sort.id),
                              ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: const Text('全部题材'),
                        selected: state.selectedTheme == null,
                        onSelected:
                            (_) => unawaited(
                              cubit.selectFilter(clearTheme: true),
                            ),
                      ),
                    ),
                    for (final theme in options.themes)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          label: Text(theme.name),
                          selected: state.selectedTheme == theme.pathWord,
                          onSelected:
                              (_) => unawaited(
                                cubit.selectFilter(theme: theme.pathWord),
                              ),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child:
                  state.loading && state.items.isEmpty
                      ? Center(
                        child:
                            apple
                                ? const CupertinoActivityIndicator()
                                : const CircularProgressIndicator(),
                      )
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
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final comic = state.items[index];
                                  return ComicCoverCard(
                                    comic: comic,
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
                                },
                                childCount: state.items.length,
                              ),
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
                                        ? (apple
                                            ? const CupertinoActivityIndicator()
                                            : const CircularProgressIndicator())
                                        : state.hasMore
                                        ? OutlinedButton(
                                          onPressed:
                                              () => unawaited(
                                                cubit.load(reset: false),
                                              ),
                                          child: const Text('加载更多'),
                                        )
                                        : const Text('没有更多内容'),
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

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return BlocBuilder<ComicRankCubit, ComicRankState>(
      builder: (context, state) {
        final cubit = context.read<ComicRankCubit>();
        return Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: Row(
                children: [
                  for (final entry in const [
                    ('day', '日榜'),
                    ('week', '周榜'),
                    ('month', '月榜'),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(entry.$2),
                        selected: state.dateType == entry.$1,
                        onSelected:
                            (_) => unawaited(
                              cubit.setFilter(dateType: entry.$1),
                            ),
                      ),
                    ),
                  for (final entry in const [('male', '男频'), ('female', '女频')])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(entry.$2),
                        selected: state.audienceType == entry.$1,
                        onSelected:
                            (_) => unawaited(
                              cubit.setFilter(audienceType: entry.$1),
                            ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child:
                  state.loading && state.items.isEmpty
                      ? Center(
                        child:
                            apple
                                ? const CupertinoActivityIndicator()
                                : const CircularProgressIndicator(),
                      )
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
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final comic = state.items[index];
                                  return ComicCoverCard(
                                    comic: comic,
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
                                },
                                childCount: state.items.length,
                              ),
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
                                        ? (apple
                                            ? const CupertinoActivityIndicator()
                                            : const CircularProgressIndicator())
                                        : state.hasMore
                                        ? OutlinedButton(
                                          onPressed:
                                              () => unawaited(
                                                cubit.load(reset: false),
                                              ),
                                          child: const Text('加载更多'),
                                        )
                                        : const Text('到底了'),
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
    final apple = usesAppleGlass;
    if (_loading && _topics.isEmpty) {
      return Center(
        child:
            apple
                ? const CupertinoActivityIndicator()
                : const CircularProgressIndicator(),
      );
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
              child: Text(_loading ? '加载中...' : '加载更多专题'),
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

class ComicTopicDetailPage extends StatefulWidget {
  const ComicTopicDetailPage({
    super.key,
    required this.repository,
    required this.topic,
  });

  final ComicRepository repository;
  final ComicTopic topic;

  @override
  State<ComicTopicDetailPage> createState() => _ComicTopicDetailPageState();
}

class _ComicTopicDetailPageState extends State<ComicTopicDetailPage> {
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
      final result = await widget.repository.topicComics(
        widget.topic.pathWord,
        page: nextPage,
      );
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
        title: Text(widget.topic.title),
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
              ? Center(
                child:
                    apple
                        ? const CupertinoActivityIndicator()
                        : const CircularProgressIndicator(),
              )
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
              : CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.all(12),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final comic = _items[index];
                          return ComicCoverCard(
                            comic: comic,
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
                        },
                        childCount: _items.length,
                      ),
                      gridDelegate: const BookGridDelegate(
                        preferredCardWidth: 160,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 12,
                      ),
                    ),
                  ),
                  if (_hasMore)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: OutlinedButton(
                            onPressed:
                                _loading ? null : () => unawaited(_load()),
                            child: Text(_loading ? '加载中...' : '加载更多'),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
    );
  }
}
