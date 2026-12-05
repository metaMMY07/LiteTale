import 'dart:async';
import 'dart:math' as math;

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
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/source_picker_sheet.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_website.dart';

const comicDiscoverySourceValue = 'comics:copy';

enum _SiteAction { website, signIn, signOut }

bool _opensWebsiteInSettings(SourceId source) =>
    source == SourceId.bili ||
    source == SourceId.lnovel ||
    source == SourceId.huanmeng ||
    (source.isRule && source.ruleId == 'sfacg_public');

List<Map<String, String>> sourcePickerMenuItems({
  bool includeComics = false,
}) => [
  for (final item in api.availableSources)
    {
      'label': item.isRule ? '${item.label}（导入）' : item.label,
      'value': item.name,
    },
  if (includeComics)
    const {'label': '拷贝漫画（漫画）', 'value': comicDiscoverySourceValue},
];

Future<void> selectDiscoverySource(BuildContext context, SourceId value) async {
  if (value == activeSource.value) return;
  try {
    await api.selectSource(value);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('书源选择未能保存，请重试')));
    }
  }
}

Future<void> selectDiscoverySourceByName(
  BuildContext context,
  String name,
) async {
  for (final item in api.availableSources) {
    if (item.name == name) {
      await selectDiscoverySource(context, item);
      return;
    }
  }
}

Future<void> selectDiscoverySourceEntry(
  BuildContext context,
  String value,
) async {
  if (value == comicDiscoverySourceValue) {
    ComicWorkspaceController.instance.setComicMode(true);
    return;
  }
  ComicWorkspaceController.instance.setComicMode(false);
  await selectDiscoverySourceByName(context, value);
}

class SourceSettings extends StatelessWidget {
  const SourceSettings({
    super.key,
    this.extraIosRows = const [],
    this.extraMaterialRows = const [],
  });

  final List<Widget> extraIosRows;
  final List<Widget> extraMaterialRows;

  Future<void> _selectSource(BuildContext context, SourceId value) =>
      selectDiscoverySource(context, value);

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
            title: Text('${source.label}账号'),
            actions: [
              AppButton.text(
                onPressed:
                    () => Navigator.pop(dialogContext, _SiteAction.website),
                child: const Text('原站验证'),
              ),
              AppButton.text(
                onPressed:
                    () => Navigator.pop(dialogContext, _SiteAction.signIn),
                child: Text(signedIn ? '重新登录' : '登录'),
              ),
              if (signedIn)
                AppButton.text(
                  onPressed:
                      () => Navigator.pop(dialogContext, _SiteAction.signOut),
                  child: const Text('退出登录'),
                ),
              AppButton.text(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('取消'),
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
            ).showSnackBar(const SnackBar(content: Text('退出失败，请重试')));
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
            title: '当前书源',
            trailing: AppleGlassMenu(
              key: const ValueKey('source-picker-button'),
              label: source.label,
              selected: source.name,
              width: math.min(200, constraints.maxWidth * .47),
              textOnly: true,
              items: items,
              onSelect:
                  (name) =>
                      unawaited(selectDiscoverySourceByName(context, name)),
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
    if (context.mounted && selected != null && selected != source) {
      await _selectSource(context, selected);
    }
  }

  Widget _materialPickerRow(BuildContext context, SourceId source) =>
      MaterialSettingsRow(
        key: const ValueKey('source-picker-button'),
        icon: Icons.local_library_outlined,
        title: '当前书源',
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
                ? '原站登录'
                : opensWebsite
                ? '打开原网站'
                : '原站验证';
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
