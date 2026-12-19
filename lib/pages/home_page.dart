import 'dart:async';

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/theme/material_you.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/pages/home/more_page.dart';
import 'package:wild/pages/home/index_page.dart';
import 'package:wild/pages/home/history_cubit.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/sources/source_api.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/widgets/fluid_navigation_bar.dart';
import 'package:wild/widgets/fluid_navigation_glyph.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/app_sheet_dock.dart';
import 'package:wild/widgets/home_tab_transition.dart';
import 'package:wild/widgets/source_settings.dart';

import 'home/bookshelf_page.dart';
import 'home/history_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.tabSelection});

  final ValueListenable<int>? tabSelection;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _currentIndex = 0;
  late final HistoryCubit _historyCubit;
  late final StreamSubscription<AuthState> _authSubscription;
  late List<Widget> _tabPages = _createTabPages();

  List<Widget> _createTabPages() {
    final comicMode = ComicWorkspaceController.instance.comicModeActive.value;
    final sourceKey =
        '${activeSource.value}:${sourceRevision.value}:comics=$comicMode:${ComicWorkspaceController.instance.selectedSource.value}:${ComicWorkspaceController.instance.repositoryRevision.value}';
    final discoveryPage =
        comicMode
            ? ComicRepositoryBuilder(
              key: ValueKey('comic-discovery:$sourceKey'),
              builder:
                  (context, repo) => ComicHomePage(
                    repository: repo,
                    sourceItems: sourcePickerMenuItems(includeComics: true),
                    sourceSelected:
                        ComicWorkspaceController.instance.selectedSource.value,
                    onSelectSource:
                        (name) => unawaited(
                          selectDiscoverySourceEntry(context, name),
                        ),
                    onOpenNovelSources:
                        () => unawaited(
                          selectDiscoverySourceEntry(
                            context,
                            activeSource.value.name,
                          ),
                        ),
                  ),
            )
            : (usesAppleGlass
                ? IndexPage(sourceScope: sourceKey)
                : IndexPage(key: ValueKey('index:$sourceKey')));
    return [
      if (comicMode && usesAppleGlass)
        AppleDetailGlass(child: discoveryPage)
      else
        discoveryPage,
      const BookshelfPage(),
      const HistoryPage(),
      MorePage(key: usesAppleGlass ? null : ValueKey(activeSource.value)),
    ];
  }

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.tabSelection?.value ?? 0;
    widget.tabSelection?.addListener(_selectExternalTab);
    _historyCubit = HistoryCubit()..load();
    unawaited(ComicWorkspaceController.instance.ensureSettingsLoaded());
    // 加载书架数据
    _loadBookshelf();
    _authSubscription = context.read<AuthCubit>().stream.listen((_) {
      if (mounted) _loadBookshelf();
    });
    wenku8ShelfRevision.addListener(_wenku8ScopeChanged);
    activeSource.addListener(_sourceChanged);
    ComicWorkspaceController.instance.selectedSource.addListener(
      _sourceChanged,
    );
    ComicWorkspaceController.instance.repositoryRevision.addListener(
      _sourceChanged,
    );
    sourceRevision.addListener(_sourceChanged);
    ComicWorkspaceController.instance.comicModeActive.addListener(
      _sourceChanged,
    );
    // 自动签到
    _autoSign();
  }

  Future<void> _autoSign() async {
    if (activeSource.value != SourceId.wenku8 ||
        context.read<AuthCubit>().state.status != AuthStatus.authenticated) {
      return;
    }
    try {
      final signed = await autoSign();
      if (signed && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.ui('今日已自动签到')),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        // ScaffoldMessenger.of(context).showSnackBar(
        //   SnackBar(
        //     content: Text('签到失败: $e'),
        //     duration: const Duration(seconds: 2),
        //   ),
        // );
      }
    }
  }

  @override
  void dispose() {
    widget.tabSelection?.removeListener(_selectExternalTab);
    activeSource.removeListener(_sourceChanged);
    ComicWorkspaceController.instance.selectedSource.removeListener(
      _sourceChanged,
    );
    ComicWorkspaceController.instance.repositoryRevision.removeListener(
      _sourceChanged,
    );
    sourceRevision.removeListener(_sourceChanged);
    ComicWorkspaceController.instance.comicModeActive.removeListener(
      _sourceChanged,
    );
    wenku8ShelfRevision.removeListener(_wenku8ScopeChanged);
    unawaited(_authSubscription.cancel());
    _historyCubit.close();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabSelection != widget.tabSelection) {
      oldWidget.tabSelection?.removeListener(_selectExternalTab);
      widget.tabSelection?.addListener(_selectExternalTab);
      _selectExternalTab();
    }
  }

  void _selectExternalTab() {
    if (widget.tabSelection case final tabs?) {
      _onDestinationSelected(tabs.value);
    }
  }

  void _loadBookshelf() {
    final shelf = context.read<BookshelfCubit>();
    final enabled =
        context.read<AuthCubit>().state.status == AuthStatus.authenticated;
    shelf.setWenku8Enabled(enabled);
    unawaited(shelf.loadLocalShelves());
    if (enabled &&
        (activeSource.value == SourceId.wenku8 ||
            bookshelfSelectedSource.value == SourceId.wenku8.name ||
            bookshelfSelectedSource.value == 'all' ||
            _currentIndex == 1) &&
        shelf.state.status == BookshelfStatus.initial) {
      unawaited(shelf.loadBookcases());
    }
  }

  void _wenku8ScopeChanged() {
    if (mounted) context.read<BookshelfCubit>().invalidateWenku8();
  }

  void _sourceChanged() {
    if (!mounted) return;
    setState(() => _tabPages = _createTabPages());
    _loadBookshelf();
    _autoSign();
  }

  void _onDestinationSelected(int index) {
    if (_currentIndex != index) {
      setState(() {
        _currentIndex = index;
      });
      // 切换到历史页面时刷新数据
      if (index == 2) {
        _historyCubit.load(keepContent: true);
      }
    }
    if (index == 1) {
      _loadBookshelf();
      unawaited(context.read<BookshelfCubit>().refreshUnreadCounts());
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _historyCubit,
      child: BlocBuilder<UpdateCubit, UpdateState>(
        builder: (context, state) {
          final destinations = [
            FluidNavigationDestination(
              icon:
                  usesMaterialYou
                      ? Icons.explore_outlined
                      : Icons.home_outlined,
              selectedIcon:
                  usesMaterialYou ? Icons.explore_rounded : Icons.home,
              label: usesMaterialYou ? context.ui('发现') : context.ui('首页'),
              symbol: FluidNavSymbol.compass,
            ),
            FluidNavigationDestination(
              icon: Icons.bookmarks_outlined,
              selectedIcon: Icons.bookmarks_rounded,
              label: context.ui('书架'),
              symbol: FluidNavSymbol.ribbonBook,
            ),
            FluidNavigationDestination(
              icon: Icons.history_outlined,
              selectedIcon: Icons.history_rounded,
              label: context.ui('历史'),
              symbol: FluidNavSymbol.history,
            ),
            FluidNavigationDestination(
              icon:
                  usesMaterialYou
                      ? Icons.person_outline_rounded
                      : Icons.more_horiz_outlined,
              selectedIcon:
                  usesMaterialYou ? Icons.person_rounded : Icons.more_horiz,
              label: usesMaterialYou ? context.ui('我的') : context.ui('更多'),
              symbol: FluidNavSymbol.person,
              showBadge: state.updateInfo != null,
            ),
          ];
          return Scaffold(
            extendBody:
                usesMaterialYou ||
                (usesAppleGlass && widget.tabSelection == null),
            body:
                usesAppleGlass || usesMaterialYou
                    ? HomeTabTransition(
                      index: _currentIndex,
                      children: _tabPages,
                    )
                    : IndexedStack(
                      index: _currentIndex,
                      children: [
                        for (var i = 0; i < _tabPages.length; i++)
                          TickerMode(
                            enabled: _currentIndex == i,
                            child: _tabPages[i],
                          ),
                      ],
                    ),
            bottomNavigationBar:
                usesAppleGlass
                    ? (widget.tabSelection == null
                        ? AppleGlassBottomBar(
                          index: _currentIndex,
                          onSelect: _onDestinationSelected,
                        )
                        : null)
                    : AppSheetDockReveal(
                      child:
                          usesMaterialYou
                              ? FluidNavigationBar(
                                destinations: destinations,
                                selectedIndex: _currentIndex,
                                onDestinationSelected: _onDestinationSelected,
                              )
                              : NavigationBar(
                                selectedIndex: _currentIndex,
                                onDestinationSelected: _onDestinationSelected,
                                destinations: [
                                  for (final destination in destinations)
                                    NavigationDestination(
                                      icon: Badge(
                                        isLabelVisible: destination.showBadge,
                                        label: Text(context.ui('新')),
                                        child: Icon(destination.icon),
                                      ),
                                      selectedIcon: Badge(
                                        isLabelVisible: destination.showBadge,
                                        label: Text(context.ui('新')),
                                        child: Icon(destination.selectedIcon),
                                      ),
                                      label: destination.label,
                                    ),
                                ],
                              ),
                    ),
          );
        },
      ),
    );
  }
}
