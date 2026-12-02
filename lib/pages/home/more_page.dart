import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/settings/reader_settings_page.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_glass_theme.dart' show iosHomeTitleStyle;
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/pages/home/account_page.dart';
import 'package:wild/pages/home/settings_page.dart';
import 'package:wild/pages/home/font_settings_page.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/pages/novel/novel_download_page.dart';
import 'package:wild/settings/source_settings_page.dart';
import 'package:wild/settings/reading_statistics_page.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/comic_account_page.dart';
import 'package:wild/pages/comics/comic_home_page.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/source_settings.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<UpdateCubit, UpdateState>(
      builder: (context, state) {
        if (usesAppleGlass) return _iosPage(context, state);
        if (usesMaterialYou) return _mobilePage(context, state);
        return Scaffold(
          appBar: AppBar(title: const Text('更多')),
          body: LeftAlignedScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('下载'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      HorizontalCoverPageRoute(
                        builder: (context) => const NovelDownloadPage(),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('账户'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      HorizontalCoverPageRoute(
                        builder: (context) => const AccountPage(),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('显示'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      HorizontalCoverPageRoute(
                        builder: (context) => const SettingsPage(),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.text_fields_rounded),
                  title: const Text('字体设置'),
                  subtitle: const Text('全局界面与小说阅读字体'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      () => Navigator.push(
                        context,
                        HorizontalCoverPageRoute(
                          builder: (_) => const FontSettingsPage(),
                        ),
                      ),
                ),
                ListTile(
                  leading: const Icon(Icons.collections_bookmark_outlined),
                  title: const Text('拷贝漫画'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openComicHome(context),
                ),
                ListTile(
                  leading: const Icon(Icons.manage_accounts_outlined),
                  title: const Text('拷贝漫画账号与内存缓存'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openComicAccount(context),
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('关于'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.updateInfo != null)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '新版本',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () {
                    Navigator.pushNamed(context, '/about');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _iosPage(BuildContext context, UpdateState state) {
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    void open(Widget page) => openSettingsPage(context, page);

    return IosTopBarScaffold(
      appBar: AppBar(
        title: const Text('我的', style: iosHomeTitleStyle),
        centerTitle: true,
        automaticallyImplyLeading: false,
        leadingWidth: canPop ? 60 : null,
        leading:
            canPop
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
      body: RepaintBoundary(
        child: SafeArea(
          top: false,
          bottom: false,
          child: LeftAlignedScrollView(
            key: const PageStorageKey('ios-more-scroll'),
            phoneInset: 16,
            topInset: 8,
            bottomInset:
                20 +
                MediaQuery.paddingOf(context).bottom -
                IosDockInsets.bottomOf(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IosSettingsSection(
                  key: const ValueKey('more-navigation-card'),
                  title: '账号',
                  rows: [
                    IosSettingsRow(
                      key: const ValueKey('more-entry-source'),
                      icon: CupertinoIcons.person_crop_circle,
                      title: '书源与账号',
                      onTap: () => open(const SourceSettingsPage()),
                    ),
                  ],
                ),
                IosSettingsSection(
                  title: '通用',
                  rows: [
                    IosSettingsRow(
                      icon: CupertinoIcons.book,
                      title: '阅读',
                      onTap: () => open(const ReaderSettingsPage()),
                    ),
                    IosSettingsRow(
                      key: const ValueKey('more-entry-display'),
                      icon: CupertinoIcons.paintbrush,
                      title: '外观',
                      onTap:
                          () => open(const SettingsPage(appearanceOnly: true)),
                    ),
                  ],
                ),
                IosSettingsSection(
                  title: '数据',
                  rows: [
                    IosSettingsRow(
                      icon: CupertinoIcons.arrow_down_to_line,
                      title: '离线下载',
                      onTap: () => open(const NovelDownloadPage()),
                    ),
                    IosSettingsRow(
                      icon: CupertinoIcons.chart_bar,
                      title: '阅读统计',
                      onTap: () => open(const ReadingStatisticsPage()),
                    ),
                    IosSettingsRow(
                      icon: CupertinoIcons.archivebox,
                      title: '缓存',
                      onTap: () => open(const CacheSettingsPage()),
                    ),
                  ],
                ),
                IosSettingsSection(
                  title: '漫画',
                  rows: [
                    IosSettingsRow(
                      key: const ValueKey('more-entry-comics-home'),
                      icon: CupertinoIcons.collections,
                      title: '拷贝漫画',
                      onTap: () => _openComicHome(context),
                    ),
                    IosSettingsRow(
                      key: const ValueKey('more-entry-comics-account'),
                      icon: CupertinoIcons.person_crop_square,
                      title: '拷贝漫画账号与内存缓存',
                      onTap: () => _openComicAccount(context),
                    ),
                    IosSettingsRow(
                      key: const ValueKey('more-entry-comics-settings'),
                      icon: CupertinoIcons.slider_horizontal_3,
                      title: '漫画阅读设置',
                      onTap: () => _openComicSettings(context),
                    ),
                  ],
                ),
                IosSettingsSection(
                  title: '关于',
                  rows: [
                    IosSettingsRow(
                      key: const ValueKey('more-entry-about'),
                      icon: CupertinoIcons.info_circle,
                      title: '应用相关',
                      value: state.updateInfo == null ? null : '发现新版本',
                      onTap: () => Navigator.pushNamed(context, '/about'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mobilePage(BuildContext context, UpdateState state) {
    final colors = Theme.of(context).colorScheme;
    void open(Widget page) => openSettingsPage(context, page);

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: BlocBuilder<AuthCubit, AuthState>(
        builder:
            (context, auth) => ListenableBuilder(
              listenable: Listenable.merge([activeSource, sourceRevision]),
              builder: (context, _) {
                final source = activeSource.value;
                final loggedInName =
                    source == SourceId.wenku8 &&
                            auth.status == AuthStatus.authenticated &&
                            (auth.username?.isNotEmpty ?? false)
                        ? auth.username!
                        : null;
                final sourceSummary =
                    loggedInName == null
                        ? source.label
                        : '${source.label} · $loggedInName';
                return LeftAlignedScrollView(
                  key: const PageStorageKey('android-more-scroll'),
                  phoneInset: 20,
                  tabletInset: 32,
                  topInset: 8,
                  // The home Scaffold extends beneath its navigation bar. Reserve
                  // its inherited inset so the final row can scroll above the bar.
                  bottomInset:
                      20 +
                      MediaQuery.paddingOf(context).bottom -
                      IosDockInsets.bottomOf(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MaterialSettingsSection(
                        title: '账号',
                        groupKey: const ValueKey('more-navigation-card'),
                        rows: [
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-source'),
                            icon: Icons.person_outline_rounded,
                            title: '书源与账号',
                            value: sourceSummary,
                            onTap: () => open(const SourceSettingsPage()),
                          ),
                        ],
                      ),
                      MaterialSettingsSection(
                        title: '通用',
                        rows: [
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-reader'),
                            icon: Icons.menu_book_outlined,
                            title: '阅读',
                            onTap: () => open(const ReaderSettingsPage()),
                          ),
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-display'),
                            icon: Icons.palette_outlined,
                            title: '外观',
                            onTap:
                                () => open(
                                  const SettingsPage(appearanceOnly: true),
                                ),
                          ),
                        ],
                      ),
                      MaterialSettingsSection(
                        title: '数据',
                        rows: [
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-download'),
                            icon: Icons.download_outlined,
                            title: '离线下载',
                            onTap: () => open(const NovelDownloadPage()),
                          ),
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-statistics'),
                            icon: Icons.insights_outlined,
                            title: '阅读统计',
                            onTap: () => open(const ReadingStatisticsPage()),
                          ),
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-cache'),
                            icon: Icons.cleaning_services_outlined,
                            title: '缓存',
                            onTap: () => open(const CacheSettingsPage()),
                          ),
                        ],
                      ),
                      MaterialSettingsSection(
                        title: '漫画',
                        rows: [
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-comics-home'),
                            icon: Icons.auto_stories_outlined,
                            title: '拷贝漫画',
                            onTap: () => _openComicHome(context),
                          ),
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-comics-account'),
                            icon: Icons.manage_accounts_outlined,
                            title: '拷贝漫画账号与内存缓存',
                            onTap: () => _openComicAccount(context),
                          ),
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-comics-settings'),
                            icon: Icons.tune_rounded,
                            title: '漫画阅读设置',
                            onTap: () => _openComicSettings(context),
                          ),
                        ],
                      ),
                      MaterialSettingsSection(
                        title: '关于',
                        rows: [
                          MaterialSettingsRow(
                            key: const ValueKey('more-entry-about'),
                            icon: Icons.info_outline_rounded,
                            title: '应用相关',
                            value: state.updateInfo == null ? null : '发现新版本',
                            valueColor:
                                state.updateInfo == null
                                    ? null
                                    : colors.primary,
                            onTap: () => Navigator.pushNamed(context, '/about'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
      ),
    );
  }

  void _openComicHome(BuildContext context) {
    Navigator.of(context).push(
      HorizontalCoverPageRoute<void>(
        builder:
            (routeContext) => ComicRepositoryBuilder(
              builder:
                  (_, repo) => ComicHomePage(
                    repository: repo,
                    sourceItems: sourcePickerMenuItems(includeComics: true),
                    sourceSelected: comicDiscoverySourceValue,
                    onSelectSource: (name) {
                      Navigator.of(routeContext).pop();
                      if (name != comicDiscoverySourceValue) {
                        selectDiscoverySourceEntry(context, name);
                      }
                    },
                    onOpenNovelSources: () {
                      ComicWorkspaceController.instance.setComicMode(false);
                      Navigator.of(routeContext).pop();
                    },
                  ),
            ),
      ),
    );
  }

  void _openComicAccount(BuildContext context) {
    Navigator.of(context).push(
      HorizontalCoverPageRoute<void>(
        builder:
            (_) => ComicRepositoryBuilder(
              builder: (_, repo) => ComicAccountPage(repository: repo),
            ),
      ),
    );
  }

  void _openComicSettings(BuildContext context) {
    final controller = ComicWorkspaceController.instance;
    showComicReaderSettingsSheet(
      context,
      current: controller.readerSettings.value,
      onChanged: controller.updateReaderSettings,
    );
  }
}
