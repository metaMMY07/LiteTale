import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/sources/source_api.dart' as source_api;
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/source_access_recovery.dart';
import 'package:wild/widgets/source_settings.dart';

class BaoziSourceSettingsPage extends StatefulWidget {
  const BaoziSourceSettingsPage({
    super.key,
    this.settings,
    this.onOpenSource,
    this.repository,
  });

  final BaoziComicSettings? settings;
  final Future<void> Function(BuildContext context, String value)? onOpenSource;
  final ComicRepository? repository;

  @override
  State<BaoziSourceSettingsPage> createState() =>
      _BaoziSourceSettingsPageState();
}

class _BaoziSourceSettingsPageState extends State<BaoziSourceSettingsPage> {
  BaoziComicSettings get _settings =>
      widget.settings ?? BaoziComicSettings.instance;

  bool _busy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await _settings.ensureLoaded();
    if (mounted) setState(() {});
  }

  Future<void> _run(Future<void> Function() task, {String? feedback}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      await task();
      if (mounted && feedback != null) {
        setState(() => _statusMessage = feedback);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = '操作失败：$e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickOption({
    required String title,
    required List<({String id, String label})> options,
    required String current,
    required Future<void> Function(String value) onSelect,
  }) async {
    if (_busy) return;
    final picked = await _showOptionDialog(
      context,
      title: title,
      options: options,
      current: current,
    );
    if (picked == null || picked == current || !mounted) return;
    await _run(() => onSelect(picked));
  }

  Future<void> _openInDiscovery() async {
    if (_busy || !mounted) return;
    await _run(() async {
      final select = widget.onOpenSource ?? selectDiscoverySourceEntry;
      await select(context, baoziDiscoverySourceValue);
      await source_api.persistActiveSourceValue(baoziDiscoverySourceValue);
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        Navigator.maybePop(context);
      }
    });
  }

  Future<void> _verifyWebsite() async {
    if (_busy || !mounted) return;
    await _run(() async {
      await _settings.ensureLoaded();
      final repo =
          widget.repository ??
          ComicWorkspaceController.instance.repositoryForSiteIfOpen(
            ComicSite.baozi.id,
          );
      final target = Uri.parse('${_settings.baseUrl}/');
      final issue = SourceAccessIssue(
        kind: SourceAccessKind.verificationRequired,
        sourceId: ComicSite.baozi.id,
        sourceRevision: _settings.revision,
        resource: SourceAccessResource.discovery,
        target: target,
        verificationUri: target,
        statusCode: 403,
        expectedContent: SourceExpectedContent.html,
        message: '请在原站页面完成验证或检查线路连通性。',
      );
      if (!mounted) return;
      final expectedRevision = _settings.revision;
      final recovered = await Navigator.of(context).push<bool>(
        HorizontalCoverPageRoute<bool>(
          fullscreenDialog: true,
          builder:
              (_) => SourceAccessVerificationPage(
                issue: issue,
                sessionAuthority:
                    repo?.sessions ??
                    ComicWorkspaceController.instance.sessionAuthority,
                isStillValid:
                    (checked) =>
                        mounted &&
                        _settings.revision == expectedRevision &&
                        checked.sourceRevision == _settings.revision,
              ),
        ),
      );
      if (!mounted) return;
      if (recovered == true) {
        repo?.clearMemoryCaches();
        setState(() => _statusMessage = '原站会话已更新');
      }
    });
  }

  Future<void> _clearCache() async {
    await _run(() async {
      final repo =
          widget.repository ??
          ComicWorkspaceController.instance.repositoryForSiteIfOpen(
            ComicSite.baozi.id,
          );
      repo?.clearMemoryCaches();
      await repo?.clearSourceDiskCache();
      ComicWorkspaceController.instance.notifyLibraryChanged();
    }, feedback: '已清理包子漫画缓存');
  }

  String _languageLabel(String id) =>
      BaoziComicSettings.supportedLanguages
          .firstWhere(
            (item) => item.id == id,
            orElse: () => (id: id, label: id),
          )
          .label;

  String _cdnLabel(String id) =>
      BaoziComicSettings.supportedCdnDomains
          .firstWhere(
            (item) => item.id == id,
            orElse: () => (id: id, label: id),
          )
          .label;

  String _qualityLabel(String id) =>
      BaoziComicSettings.supportedImageQualities
          .firstWhere(
            (item) => item.id == id,
            orElse: () => (id: id, label: id),
          )
          .label;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final apple = usesAppleGlass;
        final colors = Theme.of(context).colorScheme;
        final body = LeftAlignedScrollView(
          phoneInset: apple ? 16 : (usesMaterialYou ? 20 : 16),
          tabletInset: 32,
          bottomInset: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_statusMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _statusMessage!,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.primary),
                  ),
                ),
              if (apple) ...[
                IosSettingsSection(
                  key: const ValueKey('baozi-info-section'),
                  title: '内置漫画源',
                  rows: [
                    IosSettingsRow(
                      icon: CupertinoIcons.book,
                      title: '包子漫画',
                      value: _settings.baseUrl,
                    ),
                  ],
                ),
                IosSettingsSection(
                  key: const ValueKey('baozi-route-section'),
                  title: '线路与画质',
                  rows: [
                    IosSettingsRow(
                      key: const ValueKey('baozi-setting-language'),
                      icon: CupertinoIcons.globe,
                      title: '简繁站点',
                      value: _languageLabel(_settings.language),
                      trailing: const CupertinoListTileChevron(),
                      onTap:
                          () => _pickOption(
                            title: '简繁站点',
                            options: BaoziComicSettings.supportedLanguages,
                            current: _settings.language,
                            onSelect: (v) => _settings.update(language: v),
                          ),
                    ),
                    IosSettingsRow(
                      key: const ValueKey('baozi-setting-domain'),
                      icon: CupertinoIcons.link,
                      title: '分流域名',
                      value: _settings.domain,
                      trailing: const CupertinoListTileChevron(),
                      onTap:
                          () => _pickOption(
                            title: '分流域名',
                            options: [
                              for (final d in BaoziComicSettings.supportedDomains)
                                (id: d, label: d),
                            ],
                            current: _settings.domain,
                            onSelect: (v) => _settings.update(domain: v),
                          ),
                    ),
                    IosSettingsRow(
                      key: const ValueKey('baozi-setting-cdn'),
                      icon: CupertinoIcons.cloud,
                      title: '图床节点',
                      value: _cdnLabel(_settings.cdnDomain),
                      trailing: const CupertinoListTileChevron(),
                      onTap:
                          () => _pickOption(
                            title: '图床节点',
                            options: BaoziComicSettings.supportedCdnDomains,
                            current: _settings.cdnDomain,
                            onSelect: (v) => _settings.update(cdnDomain: v),
                          ),
                    ),
                    IosSettingsRow(
                      key: const ValueKey('baozi-setting-quality'),
                      icon: CupertinoIcons.photo,
                      title: '图片质量',
                      value: _qualityLabel(_settings.imageQuality),
                      trailing: const CupertinoListTileChevron(),
                      onTap:
                          () => _pickOption(
                            title: '图片质量',
                            options: BaoziComicSettings.supportedImageQualities,
                            current: _settings.imageQuality,
                            onSelect: (v) => _settings.update(imageQuality: v),
                          ),
                    ),
                  ],
                ),
                IosSettingsSection(
                  key: const ValueKey('baozi-actions-section'),
                  title: '操作',
                  rows: [
                    IosSettingsRow(
                      key: const ValueKey('baozi-open-discovery'),
                      icon: CupertinoIcons.compass,
                      title: '在发现页打开包子漫画',
                      onTap: _busy ? null : _openInDiscovery,
                    ),
                    IosSettingsRow(
                      key: const ValueKey('baozi-verify-site'),
                      icon: CupertinoIcons.checkmark_shield,
                      title: '原站验证与会话刷新',
                      onTap: _busy ? null : _verifyWebsite,
                    ),
                    IosSettingsRow(
                      key: const ValueKey('baozi-clear-cache'),
                      icon: CupertinoIcons.trash,
                      title: '清除包子漫画缓存',
                      onTap: _busy ? null : _clearCache,
                    ),
                    IosSettingsRow(
                      key: const ValueKey('baozi-reset-settings'),
                      icon: CupertinoIcons.arrow_counterclockwise,
                      title: '恢复默认线路设置',
                      onTap:
                          _busy
                              ? null
                              : () => _run(
                                _settings.resetToDefaults,
                                feedback: '已恢复默认线路设置',
                              ),
                    ),
                  ],
                ),
              ] else ...[
                MaterialSettingsSection(
                  key: const ValueKey('baozi-info-section'),
                  title: '内置漫画源',
                  rows: [
                    MaterialSettingsRow(
                      icon: Icons.menu_book_outlined,
                      title: '包子漫画',
                      value: _settings.baseUrl,
                    ),
                  ],
                ),
                MaterialSettingsSection(
                  key: const ValueKey('baozi-route-section'),
                  title: '线路与画质',
                  rows: [
                    MaterialSettingsRow(
                      key: const ValueKey('baozi-setting-language'),
                      icon: Icons.translate_rounded,
                      title: '简繁站点',
                      value: _languageLabel(_settings.language),
                      trailing: const Icon(Icons.unfold_more_rounded),
                      onTap:
                          () => _pickOption(
                            title: '简繁站点',
                            options: BaoziComicSettings.supportedLanguages,
                            current: _settings.language,
                            onSelect: (v) => _settings.update(language: v),
                          ),
                    ),
                    MaterialSettingsRow(
                      key: const ValueKey('baozi-setting-domain'),
                      icon: Icons.public_rounded,
                      title: '分流域名',
                      value: _settings.domain,
                      trailing: const Icon(Icons.unfold_more_rounded),
                      onTap:
                          () => _pickOption(
                            title: '分流域名',
                            options: [
                              for (final d in BaoziComicSettings.supportedDomains)
                                (id: d, label: d),
                            ],
                            current: _settings.domain,
                            onSelect: (v) => _settings.update(domain: v),
                          ),
                    ),
                    MaterialSettingsRow(
                      key: const ValueKey('baozi-setting-cdn'),
                      icon: Icons.cloud_outlined,
                      title: '图床节点',
                      value: _cdnLabel(_settings.cdnDomain),
                      trailing: const Icon(Icons.unfold_more_rounded),
                      onTap:
                          () => _pickOption(
                            title: '图床节点',
                            options: BaoziComicSettings.supportedCdnDomains,
                            current: _settings.cdnDomain,
                            onSelect: (v) => _settings.update(cdnDomain: v),
                          ),
                    ),
                    MaterialSettingsRow(
                      key: const ValueKey('baozi-setting-quality'),
                      icon: Icons.high_quality_outlined,
                      title: '图片质量',
                      value: _qualityLabel(_settings.imageQuality),
                      trailing: const Icon(Icons.unfold_more_rounded),
                      onTap:
                          () => _pickOption(
                            title: '图片质量',
                            options: BaoziComicSettings.supportedImageQualities,
                            current: _settings.imageQuality,
                            onSelect: (v) => _settings.update(imageQuality: v),
                          ),
                    ),
                  ],
                ),
                MaterialSettingsSection(
                  key: const ValueKey('baozi-actions-section'),
                  title: '操作',
                  rows: [
                    MaterialSettingsRow(
                      key: const ValueKey('baozi-open-discovery'),
                      icon: Icons.explore_outlined,
                      title: '在发现页打开包子漫画',
                      onTap: _busy ? null : _openInDiscovery,
                    ),
                    MaterialSettingsRow(
                      key: const ValueKey('baozi-verify-site'),
                      icon: Icons.verified_user_outlined,
                      title: '原站验证与会话刷新',
                      onTap: _busy ? null : _verifyWebsite,
                    ),
                    MaterialSettingsRow(
                      key: const ValueKey('baozi-clear-cache'),
                      icon: Icons.cleaning_services_outlined,
                      title: '清除包子漫画缓存',
                      onTap: _busy ? null : _clearCache,
                    ),
                    MaterialSettingsRow(
                      key: const ValueKey('baozi-reset-settings'),
                      icon: Icons.restart_alt_rounded,
                      title: '恢复默认线路设置',
                      onTap:
                          _busy
                              ? null
                              : () => _run(
                                _settings.resetToDefaults,
                                feedback: '已恢复默认线路设置',
                              ),
                    ),
                  ],
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
                child: Text(
                  '包子漫画为内置直连漫画源，完整保留原有收藏与阅读进度；如遇到分流访问受限，可切换域名或完成原站验证。',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
            ],
          ),
        );
        final appBar = settingsAppBar(context, '包子漫画');
        return apple
            ? IosTopBarScaffold(appBar: appBar, body: body)
            : Scaffold(appBar: appBar, body: body);
      },
    );
  }
}

Future<String?> _showOptionDialog(
  BuildContext context, {
  required String title,
  required List<({String id, String label})> options,
  required String current,
}) {
  if (usesAppleGlass) {
    return showCupertinoModalPopup<String>(
      context: context,
      builder:
          (dialogContext) => CupertinoActionSheet(
            title: Text(title),
            actions: [
              for (final option in options)
                CupertinoActionSheetAction(
                  isDefaultAction: option.id == current,
                  onPressed: () => Navigator.pop(dialogContext, option.id),
                  child: Text(
                    option.id == current
                        ? '${option.label} ✓'
                        : option.label,
                  ),
                ),
            ],
            cancelButton: CupertinoActionSheetAction(
              isDestructiveAction: false,
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
          ),
    );
  }
  return showDialog<String>(
    context: context,
    builder:
        (dialogContext) => SimpleDialog(
          title: Text(title),
          children: [
            for (final option in options)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, option.id),
                child: Row(
                  children: [
                    Icon(
                      option.id == current
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color:
                          option.id == current
                              ? Theme.of(dialogContext).colorScheme.primary
                              : Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(option.label)),
                  ],
                ),
              ),
          ],
        ),
  );
}
