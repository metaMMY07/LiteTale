import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:wild/pages/comics/comic_routes.dart';
import 'package:wild/services/source_cache_store.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/settings/comic_network_settings_page.dart';
import 'package:wild/sources/source_api.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/source_settings.dart';
import 'rule_source_manager.dart';
import 'package:wild/pages/comics/baozi_source_settings_page.dart';
import 'package:wild/pages/comics/comic_source_manager_page.dart';

class SourceSettingsPage extends StatelessWidget {
  const SourceSettingsPage({super.key});

  void _manageSources(BuildContext context) => Navigator.of(
    context,
  ).push(HorizontalCoverPageRoute(builder: (_) => const _ManageSourcesPage()));

  void _openNetwork(BuildContext context) =>
      openSettingsPage(context, const ComicNetworkSettingsPage());

  @override
  Widget build(BuildContext context) {
    if (usesAppleGlass) {
      return IosTopBarScaffold(
        appBar: settingsAppBar(context, '书源与账号'),
        body: LeftAlignedScrollView(
          bottomInset: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SourceSettings(
                extraIosRows: [
                  IosSettingsRow(
                    key: const ValueKey('source-card-manage'),
                    icon: CupertinoIcons.folder,
                    title: '添加与管理书源',
                    onTap: () => _manageSources(context),
                  ),
                ],
              ),
              IosSettingsSection(
                key: const ValueKey('source-comics-account-section'),
                title: '漫画',
                rows: [
                  IosSettingsRow(
                    icon: CupertinoIcons.add,
                    title: '添加与管理漫画源',
                    onTap:
                        () => Navigator.of(context).push(
                          HorizontalCoverPageRoute(
                            builder: (_) => const ComicSourceManagerPage(),
                          ),
                        ),
                  ),
                  IosSettingsRow(
                    key: const ValueKey('source-card-comics-account'),
                    icon: CupertinoIcons.person_crop_square,
                    title: '拷贝漫画账号与内存缓存',
                    onTap: () => openComicAccountPage(context),
                  ),
                  IosSettingsRow(
                    icon: CupertinoIcons.antenna_radiowaves_left_right,
                    title: '网络',
                    onTap: () => _openNetwork(context),
                  ),
                  IosSettingsRow(
                    key: const ValueKey('source-card-baozi-settings'),
                    icon: CupertinoIcons.book,
                    title: '包子漫画线路与缓存',
                    onTap:
                        () => Navigator.of(context).push(
                          HorizontalCoverPageRoute(
                            builder: (_) => const BaoziSourceSettingsPage(),
                          ),
                        ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: settingsAppBar(context, '书源与账号'),
      body: LeftAlignedScrollView(
        phoneInset: usesMaterialYou ? 20 : 16,
        tabletInset: 32,
        bottomInset: 28,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SourceSettings(
              extraMaterialRows: [
                MaterialSettingsRow(
                  key: const ValueKey('source-card-manage'),
                  icon: Icons.library_add_outlined,
                  title: '添加与管理书源',
                  onTap: () => _manageSources(context),
                ),
              ],
            ),
            MaterialSettingsSection(
              key: const ValueKey('source-comics-account-section'),
              title: '漫画',
              rows: [
                MaterialSettingsRow(
                  icon: Icons.library_add_outlined,
                  title: '添加与管理漫画源',
                  onTap:
                      () => Navigator.of(context).push(
                        HorizontalCoverPageRoute(
                          builder: (_) => const ComicSourceManagerPage(),
                        ),
                      ),
                ),
                MaterialSettingsRow(
                  key: const ValueKey('source-card-comics-account'),
                  icon: Icons.manage_accounts_outlined,
                  title: '拷贝漫画账号与内存缓存',
                  onTap: () => openComicAccountPage(context),
                ),
                MaterialSettingsRow(
                  icon: Icons.alt_route_rounded,
                  title: '网络',
                  onTap: () => _openNetwork(context),
                ),
                MaterialSettingsRow(
                  key: const ValueKey('source-card-baozi-settings'),
                  icon: Icons.menu_book_outlined,
                  title: '包子漫画线路与缓存',
                  onTap:
                      () => Navigator.of(context).push(
                        HorizontalCoverPageRoute(
                          builder: (_) => const BaoziSourceSettingsPage(),
                        ),
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ManageSourcesPage extends StatelessWidget {
  const _ManageSourcesPage();

  @override
  Widget build(BuildContext context) => IosTopBarScaffold(
    appBar: settingsAppBar(context, '管理书源'),
    body: LeftAlignedCustomScrollView(
      bottomInset: 28,
      slivers: [
        const RuleSourceManager(),
        if (!usesAppleGlass)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: MaterialSettingsSection(
                title: '缓存',
                rows: [
                  MaterialSettingsRow(
                    icon: Icons.cleaning_services_outlined,
                    title: '清除接口缓存',
                    description: '保留账号、书架和阅读记录',
                    trailing: null,
                    onTap: () => _clearCache(context),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class CacheSettingsPage extends StatelessWidget {
  const CacheSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = SourceCacheStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final stats = store.stats();
        final detailSize = _formatCacheBytes(stats.detailBytes);
        final chapterSize = _formatCacheBytes(stats.chapterBytes);
        final imageSize = _formatCacheBytes(stats.imageBytes);
        final totalSize = _formatCacheBytes(stats.totalBytes);
        final limitMb = stats.maxImageBytes ~/ (1024 * 1024);
        final apple = usesAppleGlass;

        Widget buildRow({
          required IconData materialIcon,
          required IconData cupertinoIcon,
          required String title,
          required String value,
          bool showChevron = false,
          VoidCallback? onTap,
        }) {
          if (apple) {
            return IosSettingsRow(
              icon: cupertinoIcon,
              title: title,
              value: value,
              trailing: showChevron ? const CupertinoListTileChevron() : null,
              onTap: onTap,
            );
          }
          return MaterialSettingsRow(
            icon: materialIcon,
            title: title,
            value: value,
            trailing:
                showChevron
                    ? Icon(
                      Icons.chevron_right_rounded,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    )
                    : null,
            onTap: onTap,
          );
        }

        final clearRows = [
          buildRow(
            materialIcon: Icons.menu_book_outlined,
            cupertinoIcon: CupertinoIcons.book,
            title: '清除接口与详情缓存',
            value: detailSize,
            showChevron: true,
            onTap: () => _clearCache(context, detailCount: stats.detailCount),
          ),
          buildRow(
            materialIcon: Icons.article_outlined,
            cupertinoIcon: CupertinoIcons.doc_text,
            title: '清除章节正文缓存',
            value: chapterSize,
            showChevron: true,
            onTap:
                () => _confirmClear(
                  context,
                  title: '清除章节正文缓存',
                  message:
                      '当前已缓存 ${stats.chapterCount} 章正文。保留离线下载、本地 EPUB、书架和阅读进度；下次阅读对应章节时将重新加载。',
                  action: clearChapterCache,
                  success: '章节正文缓存已清除',
                ),
          ),
          buildRow(
            materialIcon: Icons.image_outlined,
            cupertinoIcon: CupertinoIcons.photo,
            title: '清除封面与插图缓存',
            value: imageSize,
            showChevron: true,
            onTap:
                () => _confirmClear(
                  context,
                  title: '清除封面与插图缓存',
                  message:
                      '当前已缓存 ${stats.imageCount} 张封面与插图。保留离线下载与本地 EPUB；下次查看时将重新加载图片。',
                  action: clearImageCache,
                  success: '封面与插图缓存已清除',
                ),
          ),
          buildRow(
            materialIcon: Icons.cleaning_services_outlined,
            cupertinoIcon: CupertinoIcons.trash,
            title: '清除全部缓存',
            value: totalSize,
            showChevron: true,
            onTap:
                () => _confirmClear(
                  context,
                  title: '清除全部缓存',
                  message:
                      '将清除 ${stats.detailCount} 本详情、${stats.chapterCount} 章正文及 ${stats.imageCount} 张图片缓存，但保留账号、书架、阅读记录、书签笔记、离线下载与本地 EPUB。',
                  action: clearAllAppCaches,
                  success: '全部缓存已清除',
                ),
          ),
        ];

        final policyRows = [
          buildRow(
            materialIcon: Icons.storage_outlined,
            cupertinoIcon: CupertinoIcons.folder,
            title: '图片缓存上限',
            value: '$limitMb MB',
            showChevron: true,
            onTap: () => _pickImageQuota(context, limitMb),
          ),
          buildRow(
            materialIcon: Icons.bookmark_outline_rounded,
            cupertinoIcon: CupertinoIcons.bookmark,
            title: '常驻保护书籍',
            value: '${stats.pinnedBookCount} 本',
          ),
        ];

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (apple) ...[
              IosSettingsSection(
                key: const ValueKey('cache-settings-section'),
                title: '缓存清理',
                rows: clearRows,
              ),
              IosSettingsSection(title: '缓存策略', rows: policyRows),
            ] else ...[
              MaterialSettingsSection(
                key: const ValueKey('cache-settings-section'),
                title: '缓存清理',
                rows: clearRows,
              ),
              MaterialSettingsSection(title: '缓存策略', rows: policyRows),
            ],
          ],
        );

        if (!apple) {
          return Scaffold(
            appBar: settingsAppBar(context, '缓存'),
            body: LeftAlignedScrollView(
              phoneInset: usesMaterialYou ? 20 : 16,
              tabletInset: 32,
              bottomInset: 24,
              child: content,
            ),
          );
        }

        return IosTopBarScaffold(
          appBar: settingsAppBar(context, '缓存'),
          body: LeftAlignedScrollView(bottomInset: 24, child: content),
        );
      },
    );
  }
}

String _formatCacheBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

Future<void> _clearCache(BuildContext context, {int? detailCount}) =>
    _confirmClear(
      context,
      title: '清除接口与详情缓存',
      message:
          detailCount == null
              ? '下次打开页面时会重新获取目录和列表数据。'
              : '当前已缓存 $detailCount 本详情与目录（含文库8接口缓存）。清除后下次打开页面时会重新获取目录和列表数据。',
      action: cleanAllWebCache,
      success: '接口与详情缓存已清除',
    );

Future<void> _confirmClear(
  BuildContext context, {
  required String title,
  required String message,
  required Future<void> Function() action,
  required String success,
}) async {
  final yes = await showAdaptiveDialog<bool>(
    context: context,
    builder:
        (ctx) => AlertDialog.adaptive(
          title: Text(title),
          content: Text(message),
          actions: [
            AppButton.text(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            AppButton.filled(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('清除'),
            ),
          ],
        ),
  );
  if (yes == true && context.mounted) {
    await settingsAction(context, action, success: success);
  }
}

Future<void> _pickImageQuota(BuildContext context, int currentMb) async {
  const options = <int, String>{100: '100 MB', 200: '200 MB', 500: '500 MB'};
  final selected = await chooseSetting<int>(
    context,
    '图片缓存上限',
    options,
    currentMb,
  );
  if (selected != null && context.mounted) {
    await settingsAction(
      context,
      () => SourceCacheStore.instance.setMaxImageBytes(selected * 1024 * 1024),
      success: '图片缓存上限已设为 $selected MB',
    );
  }
}
