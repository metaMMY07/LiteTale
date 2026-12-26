import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/press_feedback.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/settings/app_logs.dart';
import 'package:wild/theme/material_you.dart';

AppBar settingsAppBar(
  BuildContext context,
  String title, {
  List<Widget>? actions,
}) {
  if (!usesAppleGlass) return AppBar(title: Text(title), actions: actions);
  return AppBar(
    toolbarHeight: 48,
    leadingWidth: 60,
    leading:
        ModalRoute.of(context)?.impliesAppBarDismissal == true
            ? Padding(
              padding: const EdgeInsetsDirectional.only(start: 16),
              child: Center(
                child: IosReaderBackButton(
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
            )
            : null,
    title: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
    ),
    actions: actions,
  );
}

class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.child,
    this.color,
    this.margin,
    this.filled = false,
  });

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry? margin;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    if (usesAppleGlass) {
      return Padding(
        padding: margin ?? const EdgeInsets.all(4),
        child: IosGroupedCardSurface(
          color: color,
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );
    }
    if (usesMaterialYou) {
      final colors = Theme.of(context).colorScheme;
      return Card(
        color: color ?? materialRaisedSurface(colors),
        margin: margin,
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }
    return filled
        ? Card.filled(color: color, margin: margin, child: child)
        : Card(color: color, margin: margin, child: child);
  }
}

class IosSettingsSection extends StatelessWidget {
  const IosSettingsSection({
    super.key,
    required this.title,
    required this.rows,
  });

  final String title;
  final List<Widget> rows;

  static const double titleStartIndent = 56;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 8),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          IosGroupedCardSurface(
            color: theme.colorScheme.surface,
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < rows.length; index++) ...[
                  if (index > 0)
                    iosGroupedDivider(
                      context,
                      indent: const EdgeInsetsDirectional.only(
                        start: titleStartIndent,
                      ),
                    ),
                  rows[index],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class IosSettingsRow extends StatelessWidget {
  const IosSettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.value,
    this.trailing = const CupertinoListTileChevron(),
    this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;

  static const double minRowHeight = 56;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final titleText = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w400,
        color: colors.onSurface,
      ),
    );
    Widget row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minRowHeight),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Center(
                child: ExcludeSemantics(
                  child: Icon(
                    icon,
                    size: 22,
                    color: iconColor ?? colors.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child:
                    description == null || description!.isEmpty
                        ? titleText
                        : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            titleText,
                            const SizedBox(height: 2),
                            Text(
                              context.ui(description!),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
              ),
            ),
            if (value != null && value!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 16,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: trailing,
              ),
            ],
          ],
        ),
      ),
    );
    if (value != null && value!.isNotEmpty) {
      row = Semantics(value: value, child: row);
    }
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: IosPressFeedback(
        onTap: onTap,
        underlay: true,
        borderRadius: BorderRadius.zero,
        highlightColor:
            theme.brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.12),
        child: row,
      ),
    );
  }
}

/// Unified Material rounded grouped container with indented dividers.
class SettingsTileGroup extends StatelessWidget {
  const SettingsTileGroup({
    super.key,
    required this.children,
    this.dividerIndent = const EdgeInsetsDirectional.only(
      start: IosSettingsSection.titleStartIndent,
    ),
  });
  final List<Widget> children;
  final EdgeInsetsGeometry dividerIndent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color:
          usesMaterialYou
              ? materialRaisedSurface(colors)
              : colors.surfaceContainerHigh,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          usesMaterialYou ? materialCardRadius : 24,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Padding(
                padding: dividerIndent,
                child: Divider(
                  height: 1,
                  thickness: iosGroupedDividerThickness,
                  color: colors.onSurface.withValues(alpha: dark ? .14 : .12),
                ),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class MaterialSettingsSection extends StatelessWidget {
  const MaterialSettingsSection({
    super.key,
    this.title = '',
    required this.rows,
    this.groupKey,
    this.dividerIndent = const EdgeInsetsDirectional.only(
      start: IosSettingsSection.titleStartIndent,
    ),
  });

  final String title;
  final List<Widget> rows;
  final Key? groupKey;
  final EdgeInsetsGeometry dividerIndent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 8),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color:
                        usesMaterialYou
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                    fontWeight:
                        usesMaterialYou ? FontWeight.w700 : FontWeight.w600,
                    letterSpacing: usesMaterialYou ? 0.2 : null,
                  ),
                ),
              ),
            ),
          SettingsTileGroup(
            key: groupKey,
            dividerIndent: dividerIndent,
            children: rows,
          ),
        ],
      ),
    );
  }
}

class MaterialSettingsRow extends StatelessWidget {
  const MaterialSettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.value,
    this.valueColor,
    this.trailing = const _DefaultMaterialChevron(),
    this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String? value;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;

  static const double minRowHeight = IosSettingsRow.minRowHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final titleText = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium?.copyWith(color: colors.onSurface),
    );
    Widget row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minRowHeight),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          usesMaterialYou ? 12 : 16,
          0,
          16,
          0,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (usesMaterialYou)
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color:
                      iconColor != null
                          ? iconColor!.withValues(alpha: 0.14)
                          : colors.secondaryContainer.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: 19,
                      color: iconColor ?? colors.onSecondaryContainer,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                width: 24,
                height: 24,
                child: Center(
                  child: ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: 22,
                      color: iconColor ?? colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            SizedBox(width: usesMaterialYou ? 12 : 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child:
                    description == null || description!.isEmpty
                        ? titleText
                        : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            titleText,
                            const SizedBox(height: 2),
                            Text(
                              context.ui(description!),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
              ),
            ),
            if (value != null && value!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: valueColor ?? colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: IconTheme(
                  data: IconThemeData(color: colors.onSurfaceVariant),
                  child: trailing!,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    if (value != null && value!.isNotEmpty) {
      row = Semantics(value: value, child: row);
    }
    if (onTap == null) return row;
    return PressableSurface(
      underlay: true,
      borderRadius: BorderRadius.zero,
      onTap: onTap,
      pressColor:
          theme.brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.12),
      child: row,
    );
  }
}

class _DefaultMaterialChevron extends StatelessWidget {
  const _DefaultMaterialChevron();

  @override
  Widget build(BuildContext context) => const Icon(Icons.chevron_right_rounded);
}

Color settingsSurfaceLayer(ColorScheme colors, Color role, double contrast) {
  if (usesAppleGlass) return Colors.transparent;
  // Older Android dynamic palettes omit the newer M3 surface roles. Their
  // Flutter fallback is the base surface, which erases the settings groups.
  return role == colors.surface
      ? Color.alphaBlend(
        colors.onSurface.withValues(alpha: contrast),
        colors.surface,
      )
      : role;
}

// Layout and grouping follow LightNovelReader 1.1.0 (Apache-2.0).
// See docs/LNR_SETTINGS_REFERENCE_REVIEW.md for the pinned reference.
void openSettingsPage(BuildContext context, Widget page) => Navigator.push(
  context,
  HorizontalCoverPageRoute(
    builder: (_) => page,
    cachePageDuringTransition: !usesAppleGlass,
  ),
);

Future<void> settingsAction(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (context.mounted && success != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(success)));
    }
  } catch (_) {
    await AppLogs.instance.record('error', '设置操作未能完成');
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.ui('操作未能完成，请重试'))));
    }
  }
}

class SettingsGroup extends StatefulWidget {
  const SettingsGroup({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.initiallyExpanded = true,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  final bool initiallyExpanded;

  @override
  State<SettingsGroup> createState() => _SettingsGroupState();
}

class _SettingsGroupState extends State<SettingsGroup> {
  late bool expanded = widget.initiallyExpanded;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: AppleGlassSurface(
        child: Material(
          color: settingsSurfaceLayer(colors, colors.surfaceContainerLow, 0.04),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              IosPressFeedback(
                passive: true,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: () => setState(() => expanded = !expanded),
                  child: Semantics(
                    button: true,
                    expanded: expanded,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: settingsSurfaceLayer(
                                colors,
                                colors.surfaceContainerHigh,
                                0.10,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              widget.icon,
                              color: colors.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              widget.title,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Icon(
                            expanded ? Icons.expand_less : Icons.expand_more,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (expanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Column(
                      children: [
                        for (var i = 0; i < widget.children.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          widget.children[i],
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsEntry extends StatelessWidget {
  const SettingsEntry({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.option,
    this.trailing,
    this.onTap,
    this.filled = true,
  });
  final IconData icon;
  final String title;
  final String? description;
  final String? option;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color:
          usesAppleGlass
              ? Colors.transparent
              : filled
              ? settingsSurfaceLayer(colors, colors.surfaceContainerHigh, 0.07)
              : colors.surface,
      child: IosPressFeedback(
        passive: true,
        enabled: onTap != null,
        underlay: true,
        borderRadius: BorderRadius.zero,
        highlightColor:
            dark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
        child: ListTile(
          leading: Icon(
            icon,
            color: usesAppleGlass ? colors.onSurface : colors.onSurfaceVariant,
            size: 22,
          ),
          title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
          subtitle:
              description == null && option == null
                  ? null
                  : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (description != null)
                        Text(
                          context.ui(description!),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      if (option != null)
                        Text(
                          option!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.primary),
                        ),
                    ],
                  ),
          trailing: trailing,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 2,
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    required this.value,
    required this.onChanged,
    this.filled = false,
  });
  final IconData icon;
  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool filled;
  @override
  Widget build(BuildContext context) => SettingsEntry(
    icon: icon,
    title: title,
    description: description,
    filled: filled,
    onTap: onChanged == null ? null : () => onChanged!(!value),
    trailing: AppSwitch(value: value, onChanged: onChanged),
  );
}

class SettingsSectionLabel extends StatelessWidget {
  const SettingsSectionLabel(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: usesMaterialYou ? theme.colorScheme.primary : null,
          fontWeight: usesMaterialYou ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
    );
  }
}

Future<T?> chooseSetting<T>(
  BuildContext context,
  String title,
  Map<T, String> options,
  T selected,
) => showAdaptiveDialog<T>(
  context: context,
  builder: (context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog.adaptive(
      title: Text(title),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: 360,
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in options.entries)
                  if (usesMaterialYou)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      child: Material(
                        color:
                            entry.key == selected
                                ? colors.secondaryContainer.withValues(
                                  alpha: 0.72,
                                )
                                : Colors.transparent,
                        borderRadius: BorderRadius.circular(
                          materialInnerRadius,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: AppRadioListTile<T>(
                          title: Text(
                            entry.value,
                            style: TextStyle(
                              fontWeight:
                                  entry.key == selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                              color:
                                  entry.key == selected
                                      ? colors.onSecondaryContainer
                                      : colors.onSurface,
                            ),
                          ),
                          value: entry.key,
                          groupValue: selected,
                          onChanged: (v) => Navigator.pop(context, v),
                        ),
                      ),
                    )
                  else
                    AppRadioListTile<T>(
                      title: Text(entry.value),
                      value: entry.key,
                      groupValue: selected,
                      onChanged: (v) => Navigator.pop(context, v),
                    ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        AppButton.text(
          onPressed: () => Navigator.pop(context),
          child: Text(context.ui('取消')),
        ),
      ],
    );
  },
);

Future<double?> promptNumericSettingValue(
  BuildContext context, {
  required String title,
  required double value,
  required double min,
  required double max,
  int decimals = 0,
  double? step,
  String unit = '',
}) => showAdaptiveDialog<double>(
  context: context,
  builder:
      (_) => _NumericSettingDialog(
        title: title,
        value: value,
        min: min,
        max: max,
        decimals: decimals,
        step: step,
        unit: unit,
      ),
);

class _NumericSettingDialog extends StatefulWidget {
  const _NumericSettingDialog({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.decimals,
    required this.step,
    required this.unit,
  });

  final String title, unit;
  final double value, min, max;
  final int decimals;
  final double? step;

  @override
  State<_NumericSettingDialog> createState() => _NumericSettingDialogState();
}

class _NumericSettingDialogState extends State<_NumericSettingDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.value.toStringAsFixed(widget.decimals);
    _controller = TextEditingController(text: initial)
      ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _controller.text
        .trim()
        .replaceAll('，', '.')
        .replaceAll(',', '.');
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite) {
      setState(() => _error = '请输入有效数字');
      return;
    }
    var clamped = parsed.clamp(widget.min, widget.max).toDouble();
    final step = widget.step;
    if (step != null && step > 0) {
      clamped =
          (widget.min + ((clamped - widget.min) / step).round() * step)
              .clamp(widget.min, widget.max)
              .toDouble();
    }
    final rounded = double.parse(clamped.toStringAsFixed(widget.decimals));
    Navigator.pop(context, rounded);
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.unit.trim();
    final suffix = unit.isEmpty ? '' : ' $unit';
    final range =
        '${widget.min.toStringAsFixed(widget.decimals)}$suffix – '
        '${widget.max.toStringAsFixed(widget.decimals)}$suffix';
    final stepHint =
        widget.step != null && widget.step! >= 100
            ? context.uiFormat('（按 {0} 步进）', [widget.step!.round()])
            : '';
    return AlertDialog.adaptive(
      title: Text(context.uiFormat('设置{0}', [widget.title])),
      content: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.uiFormat('允许范围：{0}{1}', [range, stepHint]),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            AppTextField(
              key: const ValueKey('numeric-setting-input'),
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.numberWithOptions(
                decimal: widget.decimals > 0,
              ),
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: widget.value.toStringAsFixed(widget.decimals),
                suffixIcon:
                    unit.isEmpty
                        ? null
                        : Padding(
                          padding: const EdgeInsetsDirectional.only(end: 12),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              unit,
                              style: Theme.of(
                                context,
                              ).textTheme.bodyMedium?.copyWith(
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        AppButton.text(
          onPressed: () => Navigator.pop(context),
          child: Text(context.ui('取消')),
        ),
        AppButton.filled(onPressed: _submit, child: Text(context.ui('确定'))),
      ],
    );
  }
}

Future<Color?> pickSettingsColor(
  BuildContext context,
  String title,
  Color initial, {
  bool hexInputBar = true,
  List<ColorLabelType> labelTypes = const [
    ColorLabelType.rgb,
    ColorLabelType.hsv,
    ColorLabelType.hsl,
  ],
  String confirmLabel = '保存',
}) {
  var value = initial;
  return showDialog<Color>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      final apple = usesAppleGlass;
      final surfaceColor =
          apple
              ? IosSystemColors.color('surface', theme.brightness)
              : theme.colorScheme.surfaceContainerHigh;
      return Dialog(
        backgroundColor: surfaceColor,
        surfaceTintColor: Colors.transparent,
        elevation: apple ? 8 : 6,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape:
            apple
                ? iosGroupedCardShape
                : RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 360,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Text(
                  title,
                  textAlign: apple ? TextAlign.center : TextAlign.start,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final pickerWidth = constraints.maxWidth.clamp(
                        220.0,
                        320.0,
                      );
                      return Theme(
                        data: theme.copyWith(canvasColor: surfaceColor),
                        child: ColorPicker(
                          pickerColor: initial,
                          onColorChanged: (v) => value = v.withValues(alpha: 1),
                          colorPickerWidth: pickerWidth,
                          pickerAreaHeightPercent: 0.56,
                          pickerAreaBorderRadius: const BorderRadius.all(
                            Radius.circular(12),
                          ),
                          enableAlpha: false,
                          hexInputBar: hexInputBar,
                          labelTypes: labelTypes,
                          displayThumbColor: true,
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (apple) ...[
                iosGroupedDivider(dialogContext),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: CupertinoButton(
                          borderRadius: BorderRadius.zero,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text(context.ui('取消')),
                        ),
                      ),
                      VerticalDivider(
                        width: 1,
                        thickness: iosGroupedDividerThickness,
                        color: iosGroupedDividerColor(dialogContext),
                      ),
                      Expanded(
                        child: CupertinoButton(
                          borderRadius: BorderRadius.zero,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          onPressed: () => Navigator.pop(dialogContext, value),
                          child: Text(
                            confirmLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: Text(context.ui('取消')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, value),
                        child: Text(confirmLabel),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
