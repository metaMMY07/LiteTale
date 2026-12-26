import 'dart:async';
import 'dart:math' as math;

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/pages/auth_cubit.dart';
import 'package:wild/pages/login_page.dart';
import 'package:wild/pages/shelf_login_page.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/shelf_session.dart';
import 'package:wild/sources/source_api.dart' as api;
import 'package:wild/sources/source_website.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/source_picker_sheet.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_website.dart';

const comicDiscoverySourceValue = 'comics:copy';

typedef ComicDiscoverySourceProvider = List<DiscoverySourceEntry> Function();
typedef ComicDiscoverySourceHandler =
    FutureOr<bool> Function(BuildContext context, String value);

/// Optional extension point for Codex / JS-imported comic sources.
ComicDiscoverySourceProvider? comicDiscoverySourceProvider;

/// Optional selection handler for non-built-in comic discovery sources.
ComicDiscoverySourceHandler? comicDiscoverySourceHandler;

class DiscoverySourceEntry {
  const DiscoverySourceEntry({
    required this.value,
    required this.label,
    this.isComic = false,
    this.isImported = false,
  });

  final String value;
  final String label;
  final bool isComic;
  final bool isImported;

  Map<String, String> toMenuItem() => {'label': label, 'value': value};
}

bool isComicDiscoverySourceValue(String value) =>
    value == comicDiscoverySourceValue || value.startsWith('comics:');

List<DiscoverySourceEntry> comicDiscoveryEntries() {
  const builtIn = DiscoverySourceEntry(
    value: comicDiscoverySourceValue,
    label: '拷贝漫画（漫画）',
    isComic: true,
  );
  final extra = comicDiscoverySourceProvider?.call() ?? const [];
  final entries = <DiscoverySourceEntry>[builtIn];
  final seen = <String>{builtIn.value};
  for (final item in extra) {
    if (seen.add(item.value)) {
      entries.add(item);
    }
  }
  return entries;
}

List<DiscoverySourceEntry> discoverySourceEntries({
  bool includeComics = false,
}) => [
  for (final item in api.availableSources)
    DiscoverySourceEntry(
      value: item.name,
      label: item.isRule ? '${item.label}（导入）' : item.label,
      isImported: item.isRule,
    ),
  if (includeComics) ...comicDiscoveryEntries(),
];

List<DiscoverySourceEntry> discoveryEntriesFromMenuItems(
  List<Map<String, String>> items,
) => [
  for (final item in items)
    if ((item['value'] ?? '').isNotEmpty)
      DiscoverySourceEntry(
        value: item['value']!,
        label: item['label'] ?? item['value']!,
        isComic: isComicDiscoverySourceValue(item['value']!),
        isImported: (item['label'] ?? '').contains('（导入）'),
      ),
];

String discoverySourceShortLabel(
  String value, {
  List<Map<String, String>> items = const [],
  String fallback = '拷贝漫画',
}) {
  for (final item in items) {
    if (item['value'] == value) {
      final raw = (item['label'] ?? '').trim();
      if (raw.isNotEmpty) {
        return raw.replaceFirst(RegExp(r'（(?:漫画|导入)）$'), '');
      }
    }
  }
  for (final entry in discoverySourceEntries(includeComics: true)) {
    if (entry.value == value) {
      return entry.label.replaceFirst(RegExp(r'（(?:漫画|导入)）$'), '');
    }
  }
  return fallback;
}

enum _SiteAction { website, signIn, signOut }

bool _opensWebsiteInSettings(SourceId source) =>
    source == SourceId.bili ||
    source == SourceId.lnovel ||
    source == SourceId.huanmeng ||
    (source.isRule && source.ruleId == 'sfacg_public');

List<Map<String, String>> sourcePickerMenuItems({bool includeComics = false}) =>
    [
      for (final entry in discoverySourceEntries(includeComics: includeComics))
        entry.toMenuItem(),
    ];

Future<void> selectDiscoverySource(
  BuildContext context,
  SourceId value, {
  bool force = false,
}) async {
  if (!force && value == activeSource.value) return;
  try {
    await api.selectSource(value);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.ui('书源选择未能保存，请重试'))));
    }
  }
}

Future<void> selectDiscoverySourceByName(
  BuildContext context,
  String name, {
  bool force = false,
}) async {
  for (final item in api.availableSources) {
    if (item.name == name) {
      await selectDiscoverySource(context, item, force: force);
      return;
    }
  }
}

Future<void> selectDiscoverySourceEntry(
  BuildContext context,
  String value,
) async {
  if (isComicDiscoverySourceValue(value)) {
    final controller = ComicWorkspaceController.instance;
    final handler = comicDiscoverySourceHandler;
    if (handler != null) {
      final handled = await handler(context, value);
      if (!handled && value == comicDiscoverySourceValue) {
        await controller.selectCopySource();
      }
    } else if (value == comicDiscoverySourceValue) {
      await controller.selectCopySource();
    }
    if (controller.comicModeActive.value &&
        controller.selectedSource.value == value) {
      await api.persistActiveSourceValue(value);
    }
    return;
  }
  final wasComic = ComicWorkspaceController.instance.comicModeActive.value;
  ComicWorkspaceController.instance.setComicMode(false);
  await selectDiscoverySourceByName(context, value, force: wasComic);
}

Future<String?> showDiscoverySourcePickerSheet(
  BuildContext context, {
  required String selectedValue,
  List<DiscoverySourceEntry>? entries,
  bool includeComics = true,
}) {
  if (ModalRoute.of(context)?.isCurrent == false) return Future.value(null);
  final list = entries ?? discoverySourceEntries(includeComics: includeComics);
  if (list.isEmpty) return Future.value(null);
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: usesMaterialYou,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final colors = theme.colorScheme;
      if (!usesMaterialYou) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
            ),
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 8),
              itemCount: list.length,
              itemBuilder: (context, index) {
                final entry = list[index];
                final selected = entry.value == selectedValue;
                return ListTile(
                  key: ValueKey('discovery-source-option-${entry.value}'),
                  leading: Icon(
                    entry.isComic
                        ? Icons.collections_bookmark_rounded
                        : Icons.menu_book_outlined,
                  ),
                  title: Text(entry.label),
                  trailing: selected ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.pop(sheetContext, entry.value),
                );
              },
            ),
          ),
        );
      }
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 2, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.ui('切换发现源'),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    AppIconButton(
                      tooltip: context.ui('关闭'),
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  cacheExtent: 800,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final entry = list[index];
                    final selected = entry.value == selectedValue;
                    final badge =
                        entry.isComic
                            ? (entry.isImported ? '导入漫画' : '漫画')
                            : (entry.isImported ? '导入书源' : '小说');
                    return Semantics(
                      selected: selected,
                      button: true,
                      child: Material(
                        key: ValueKey('discovery-source-option-${entry.value}'),
                        color:
                            selected
                                ? colors.secondaryContainer
                                : materialRaisedSurface(colors),
                        borderRadius: BorderRadius.circular(
                          materialControlRadius,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.pop(sheetContext, entry.value),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color:
                                        selected
                                            ? colors.primary.withValues(
                                              alpha: 0.14,
                                            )
                                            : colors.surfaceContainerHighest
                                                .withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    entry.isComic
                                        ? Icons.collections_bookmark_rounded
                                        : Icons.menu_book_rounded,
                                    size: 19,
                                    color:
                                        selected
                                            ? colors.onSecondaryContainer
                                            : colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    entry.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          color:
                                              selected
                                                  ? colors.onSecondaryContainer
                                                  : colors.onSurface,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: ShapeDecoration(
                                    color:
                                        selected
                                            ? colors.primary.withValues(
                                              alpha: 0.14,
                                            )
                                            : colors.surfaceContainerHighest
                                                .withValues(alpha: 0.75),
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(
                                    badge,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color:
                                          selected
                                              ? colors.onSecondaryContainer
                                              : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                if (selected) ...[
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.check_rounded,
                                    size: 20,
                                    color: colors.onSecondaryContainer,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> pickAndSelectDiscoverySource(
  BuildContext context, {
  required String selectedValue,
  List<DiscoverySourceEntry>? entries,
  bool includeComics = true,
}) async {
  final picked = await showDiscoverySourcePickerSheet(
    context,
    selectedValue: selectedValue,
    entries: entries,
    includeComics: includeComics,
  );
  if (picked != null && context.mounted) {
    await selectDiscoverySourceEntry(context, picked);
  }
}

class SourceSettings extends StatelessWidget {
  const SourceSettings({
    super.key,
    this.extraIosRows = const [],
    this.extraMaterialRows = const [],
  });

  final List<Widget> extraIosRows;
  final List<Widget> extraMaterialRows;

  Future<void> _selectSource(BuildContext context, SourceId value) async {
    final wasComic = ComicWorkspaceController.instance.comicModeActive.value;
    ComicWorkspaceController.instance.setComicMode(false);
    await selectDiscoverySource(context, value, force: wasComic);
  }

  Future<void> _openAccount(
    BuildContext context,
    SourceId source,
    Uri website,
  ) async {
    final wenku8 = source == SourceId.wenku8;
    final signedIn =
        wenku8
            ? context.read<AuthCubit>().state.status == AuthStatus.authenticated
            : ShelfSession.instance.signedIn.value;
    final action = await showAdaptiveDialog<_SiteAction>(
      context: context,
      useRootNavigator: false,
      builder:
          (dialogContext) => AlertDialog.adaptive(
            title: Text(context.uiFormat('{0}账号', [source.label])),
            actions: [
              AppButton.text(
                onPressed:
                    () => Navigator.pop(dialogContext, _SiteAction.website),
                child: Text(context.ui('原站验证')),
              ),
              AppButton.text(
                onPressed:
                    () => Navigator.pop(dialogContext, _SiteAction.signIn),
                child: Text(signedIn ? context.ui('重新登录') : context.ui('登录')),
              ),
              if (signedIn)
                AppButton.text(
                  onPressed:
                      () => Navigator.pop(dialogContext, _SiteAction.signOut),
                  child: Text(context.ui('退出登录')),
                ),
              AppButton.text(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(context.ui('取消')),
              ),
            ],
          ),
    );
    if (!context.mounted || activeSource.value != source) return;
    switch (action) {
      case _SiteAction.website:
        await openSourceVerification(context, source, website: website);
      case _SiteAction.signIn:
        await Navigator.of(context).push(
          HorizontalCoverPageRoute(
            builder: (_) => wenku8 ? const LoginPage() : const ShelfLoginPage(),
          ),
        );
        if (activeSource.value == source) sourceRevision.value++;
      case _SiteAction.signOut:
        try {
          if (wenku8) {
            await api.logout();
            if (context.mounted) context.read<AuthCubit>().logout();
          } else {
            await ShelfSession.instance.logout();
            api.clearShelfSessionCache();
          }
          if (activeSource.value == source) sourceRevision.value++;
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(context.ui('退出失败，请重试'))));
          }
        }
      case null:
        break;
    }
  }

  Widget _iosPickerRow(BuildContext context, SourceId source) {
    final items = sourcePickerMenuItems();
    return LayoutBuilder(
      key: const ValueKey('source-card-current'),
      builder:
          (context, constraints) => IosSettingsRow(
            icon: CupertinoIcons.book,
            title: context.ui('当前书源'),
            trailing: AppleGlassMenu(
              key: const ValueKey('source-picker-button'),
              label: source.label,
              selected: source.name,
              width: math.min(200, constraints.maxWidth * .47),
              textOnly: true,
              items: items,
              onSelect: (name) {
                final wasComic =
                    ComicWorkspaceController.instance.comicModeActive.value;
                ComicWorkspaceController.instance.setComicMode(false);
                unawaited(
                  selectDiscoverySourceByName(context, name, force: wasComic),
                );
              },
            ),
          ),
    );
  }

  Future<void> _pickMaterialSource(
    BuildContext context,
    SourceId source,
  ) async {
    final selected = await showSourcePicker(
      context,
      value: source,
      sources: api.availableSources,
    );
    if (context.mounted && selected != null) {
      final wasComic = ComicWorkspaceController.instance.comicModeActive.value;
      if (wasComic || selected != source) {
        await _selectSource(context, selected);
      }
    }
  }

  Widget _materialPickerRow(BuildContext context, SourceId source) =>
      MaterialSettingsRow(
        key: const ValueKey('source-picker-button'),
        icon: Icons.local_library_outlined,
        title: context.ui('当前书源'),
        value: source.label,
        valueColor: Theme.of(context).colorScheme.primary,
        trailing: const Icon(Icons.unfold_more_rounded),
        onTap: () => _pickMaterialSource(context, source),
      );

  @override
  Widget build(BuildContext context) {
    final host = context.select((ApiHostCubit? cubit) => cubit?.state);
    return ListenableBuilder(
      listenable: Listenable.merge([activeSource, sourceRevision]),
      builder: (context, _) {
        final source = activeSource.value;
        final website = sourceWebsite(source, wenku8Host: host);
        final hasAccount =
            source == SourceId.wenku8 || source == SourceId.lightNovelShelf;
        final opensWebsite = _opensWebsiteInSettings(source);
        final title =
            hasAccount
                ? context.ui('原站登录')
                : opensWebsite
                ? context.ui('打开原网站')
                : context.ui('原站验证');
        if (usesAppleGlass) {
          return IosSettingsSection(
            key: const ValueKey('source-settings-section'),
            title: '',
            rows: [
              _iosPickerRow(context, source),
              if (website != null)
                _siteRow(
                  context,
                  source,
                  website,
                  hasAccount,
                  opensWebsite,
                  title,
                ),
              ...extraIosRows,
            ],
          );
        }
        return MaterialSettingsSection(
          key: const ValueKey('source-settings-section'),
          rows: [
            _materialPickerRow(context, source),
            if (website != null)
              _siteRow(
                context,
                source,
                website,
                hasAccount,
                opensWebsite,
                title,
              ),
            ...extraMaterialRows,
          ],
        );
      },
    );
  }

  Widget _siteRow(
    BuildContext context,
    SourceId source,
    Uri website,
    bool hasAccount,
    bool opensWebsite,
    String title,
  ) {
    void open() {
      if (hasAccount) {
        _openAccount(context, source, website);
      } else if (opensWebsite) {
        openSourceWebsite(context, website);
      } else {
        openSourceVerification(context, source, website: website);
      }
    }

    if (usesAppleGlass) {
      return IosSettingsRow(
        key: const ValueKey('source-card-website'),
        icon: CupertinoIcons.arrow_up_right_square,
        title: title,
        trailing: null,
        onTap: open,
      );
    }
    return MaterialSettingsRow(
      key: const ValueKey('source-card-website'),
      icon: Icons.open_in_new_rounded,
      title: title,
      trailing: null,
      onTap: open,
    );
  }
}
