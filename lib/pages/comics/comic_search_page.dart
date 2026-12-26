import 'dart:async';
import 'dart:math' as math;

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_catalog_cubit.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';

import 'comic_home_page.dart';
import 'comic_routes.dart';

class ComicSearchPage extends StatefulWidget {
  const ComicSearchPage({super.key, required this.repository});

  final ComicRepository repository;

  @override
  State<ComicSearchPage> createState() => _ComicSearchPageState();
}

class _ComicSearchPageState extends State<ComicSearchPage> {
  late final ComicSearchCubit _cubit;
  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _cubit = ComicSearchCubit(widget.repository);
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 280) {
      unawaited(_cubit.loadMore());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    unawaited(_cubit.close());
    super.dispose();
  }

  void _submit(String text) {
    unawaited(_cubit.search(text));
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return BlocProvider.value(
      value: _cubit,
      child: Scaffold(
        appBar: AppBar(title: Text(context.ui('搜索'))),
        body: SafeArea(
          top: false,
          child: BlocBuilder<ComicSearchCubit, ComicSearchState>(
            builder: (context, state) {
              final searchGroups = [
                for (final group in widget.repository.api.searchOptionGroups)
                  if (group.options.isNotEmpty && group.visible(null)) group,
              ];
              Widget? filterBar;
              if (searchGroups.isNotEmpty) {
                if (apple) {
                  filterBar = Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final maxWidth = constraints.maxWidth;
                        final scale = MediaQuery.textScalerOf(
                          context,
                        ).scale(1.0);
                        final menuWidth = math.min(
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
                              for (final group in searchGroups)
                                Builder(
                                  builder: (context) {
                                    final current = resolveComicSourceOption(
                                      group,
                                      state.sourceOptions,
                                    );
                                    return AppleGlassMenu(
                                      key: ValueKey(
                                        'comic-search-option-${group.id}',
                                      ),
                                      label: current.label,
                                      selected: current.id,
                                      symbol: 'slider.horizontal.3',
                                      width: menuWidth,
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
                                            _cubit.selectSourceOption(
                                              group.id,
                                              value,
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
                  final labels = [
                    for (final group in searchGroups)
                      resolveComicSourceOption(
                        group,
                        state.sourceOptions,
                      ).label,
                  ];
                  filterBar = ComicFilterMenuButton(
                    buttonKey: const ValueKey('comic-search-filter-menu'),
                    tooltip: context.ui('搜索筛选'),
                    label: labels.join(' · '),
                    icon: Icons.filter_list_rounded,
                    groups: [
                      for (var gi = 0; gi < searchGroups.length; gi++)
                        buildComicSourceOptionFilterGroup(
                          searchGroups[gi],
                          gi,
                          state.sourceOptions,
                        ),
                    ],
                    onSelected: (value) {
                      final selection = parseComicSourceOptionSelection(
                        value,
                        searchGroups,
                      );
                      if (selection != null) {
                        unawaited(
                          _cubit.selectSourceOption(selection.$1, selection.$2),
                        );
                      }
                    },
                  );
                }
              }

              final Widget content;
              if (state.query.isEmpty) {
                content = AppEmptyState(
                  icon: Icons.manage_search_rounded,
                  message: context.ui('输入漫画名或作者进行搜索'),
                );
              } else if (state.loading && state.items.isEmpty) {
                content = const CenteredLoadingIndicator();
              } else if (state.error != null && state.items.isEmpty) {
                content = Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: SourceAccessRecoveryCard(
                      error: state.error,
                      broker: widget.repository.verification,
                      onRetry: () => _cubit.search(state.query),
                    ),
                  ),
                );
              } else if (state.items.isEmpty) {
                content = AppEmptyState(
                  icon: Icons.search_off_rounded,
                  message: context.ui('未找到相关漫画'),
                );
              } else {
                content = CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(12),
                      sliver: SliverGrid(
                        delegate: SliverChildBuilderDelegate((context, index) {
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
                        padding: const EdgeInsets.only(bottom: 24, top: 8),
                        child: Center(
                          child:
                              state.loadingMore
                                  ? const AppLoadingIndicator(size: 28)
                                  : state.hasMore
                                  ? OutlinedButton(
                                    onPressed:
                                        () => unawaited(_cubit.loadMore()),
                                    child: Text(context.ui('加载更多')),
                                  )
                                  : Text(
                                    context.uiFormat('已显示全部 {0} 条结果', [
                                      state.items.length,
                                    ]),
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                        ),
                      ),
                    ),
                  ],
                );
              }
              final searchField = Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: AppTextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: context.uiFormat('搜索{0}', [
                      widget.repository.config.site.displayName,
                    ]),
                    prefixIcon: AppIconButton(
                      tooltip: context.ui('搜索'),
                      icon: const Icon(Icons.search),
                      onPressed: () => _submit(_controller.text),
                    ),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_controller.text.isNotEmpty)
                          AppIconButton(
                            tooltip: context.ui('清空'),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _controller.clear();
                              setState(() {});
                              unawaited(_cubit.search(''));
                            },
                          ),
                        AppIconButton(
                          tooltip: context.ui('执行搜索'),
                          icon: const Icon(Icons.arrow_forward_rounded),
                          onPressed: () => _submit(_controller.text),
                        ),
                      ],
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _submit,
                ),
              );
              return Column(
                children: [
                  searchField,
                  if (filterBar != null) filterBar,
                  const SizedBox(height: 12),
                  Expanded(child: content),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
