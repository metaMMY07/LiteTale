import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/comics/venera/source_catalog.dart';
import 'package:wild/l10n/app_strings.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/platform_controls.dart';

class ComicCatalogPage extends StatefulWidget {
  const ComicCatalogPage({
    super.key,
    required this.entries,
    required this.registry,
    required this.fetch,
  });

  final List<VeneraCatalogEntry> entries;
  final ComicSourceRegistry registry;
  final Future<String> Function(Uri) fetch;

  @override
  State<ComicCatalogPage> createState() => _ComicCatalogPageState();
}

class _ComicCatalogPageState extends State<ComicCatalogPage> {
  final selected = <VeneraCatalogEntry>{};
  final errors = <VeneraCatalogEntry, String>{};
  String? progress;
  int saved = 0;

  Future<void> _save() async {
    if (progress != null || selected.isEmpty) return;
    final pending = selected.toList();
    errors.clear();
    var completed = false;
    // Only keep one script and one inspection runtime alive at a time.
    try {
      for (final (i, entry) in pending.indexed) {
        setState(() => progress = '${i + 1} / ${pending.length}');
        try {
          final script = await widget.fetch(entry.url);
          if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
          await widget.registry.importText(script, expectedVeneraKey: entry.key);
          selected.remove(entry);
          saved++;
        } catch (error) {
          if (!mounted) return;
          errors[entry] =
              error is FormatException
                  ? context.ui(error.message)
                  : context.ui('导入失败');
        }
        if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      }
      completed = true;
    } finally {
      if (mounted) setState(() => progress = null);
    }
    if (completed &&
        errors.isEmpty &&
        mounted &&
        ModalRoute.of(context)?.isCurrent != false) {
      Navigator.pop(context, saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final installed = {
      for (final source in widget.registry.entries)
        if (source.kind == 'venera') source.key: source.version,
    };
    final appBar = settingsAppBar(
      context,
      context.ui('选择漫画源'),
      actions: [
        AppButton.text(
          onPressed: selected.isEmpty || progress != null ? null : _save,
          child: Text(progress ?? '${context.ui('导入')} (${selected.length})'),
        ),
      ],
    );
    final rows = [for (final e in widget.entries) _row(e, installed[e.key])];
    final host = widget.entries.first.url.host;
    final body = LeftAlignedScrollView(
      topInset: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              context.ui('仅导入你信任的脚本。勾选已安装的源会替换原版本。'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (errors.isNotEmpty)
            Text(
              context.uiFormat('已导入 {0} 个，失败 {1} 个。可重试失败项。', [
                saved,
                errors.length,
              ]),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (apple)
            IosSettingsSection(title: host, rows: rows)
          else
            MaterialSettingsSection(title: host, rows: rows),
        ],
      ),
    );
    return apple
        ? IosTopBarScaffold(appBar: appBar, body: body)
        : Scaffold(appBar: appBar, body: body);
  }

  Widget _row(VeneraCatalogEntry entry, String? installed) {
    final checked = selected.contains(entry);
    final detail = [
      if (entry.version.isNotEmpty) entry.version,
      if (installed != null) '${context.ui('已安装')} $installed',
      if (errors[entry] case final error?) error,
    ].join(' · ');
    void toggle() => setState(() {
      if (!selected.add(entry)) selected.remove(entry);
      errors.remove(entry);
    });
    final tap = progress == null ? toggle : null;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      checked: checked,
      child:
          usesAppleGlass
              ? IosSettingsRow(
                icon:
                    checked
                        ? CupertinoIcons.check_mark_circled_solid
                        : CupertinoIcons.circle,
                iconColor: checked ? colors.primary : colors.onSurfaceVariant,
                title: entry.name,
                description: detail.isEmpty ? null : detail,
                trailing: null,
                onTap: tap,
              )
              : MaterialSettingsRow(
                icon: checked ? Icons.check_box : Icons.check_box_outline_blank,
                title: entry.name,
                description: detail.isEmpty ? null : detail,
                trailing: null,
                onTap: tap,
              ),
    );
  }
}
