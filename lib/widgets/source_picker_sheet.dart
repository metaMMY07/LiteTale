import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_website.dart';
import 'package:wild/theme/material_you.dart';
import 'apple_glass_chrome.dart';
import 'platform_controls.dart';
import 'source_website.dart';

/// Choosing a source and opening its website are independent actions.
/// Dismissing this sheet never changes the current source or its account.
Future<SourceId?> showSourcePicker(
  BuildContext context, {
  required SourceId value,
  required List<SourceId> sources,
}) async {
  if (ModalRoute.of(context)?.isCurrent == false) return null;
  FocusManager.instance.primaryFocus?.unfocus();
  final host = context.read<ApiHostCubit?>()?.state;
  final choices = List<SourceId>.unmodifiable(sources);
  Widget sheet(BuildContext context) =>
      _SourceChoices(value: value, sources: choices, wenku8Host: host);
  if (usesAppleGlass) {
    return showCupertinoModalPopup<SourceId>(
      context: context,
      builder:
          (context) => SafeArea(
            top: false,
            child: AppleGlassCard(
              margin: EdgeInsets.zero,
              child: sheet(context),
            ),
          ),
    );
  }
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  final route = ModalBottomSheetRoute<SourceId>(
    capturedThemes: InheritedTheme.capture(
      from: context,
      to: navigator.context,
    ),
    barrierLabel: localizations.scrimLabel,
    barrierOnTapHint: localizations.scrimOnTapHint(
      localizations.bottomSheetLabel,
    ),
    modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    sheetAnimationStyle:
        MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
    builder: sheet,
  );
  final selected = await navigator.push(route);
  // Source selection can invalidate and rebuild discovery, shelf and history.
  // Let the sheet finish closing before the caller starts that work.
  await route.completed;
  return selected;
}

class _SourceChoices extends StatelessWidget {
  const _SourceChoices({
    required this.value,
    required this.sources,
    this.wenku8Host,
  });
  final SourceId value;
  final List<SourceId> sources;
  final String? wenku8Host;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.ui('选择书源'),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  AppIconButton(
                    tooltip: context.ui('关闭'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: sources.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final source = sources[index];
                  final active = source == value;
                  final uri = sourceWebsite(source, wenku8Host: wenku8Host);
                  final tile = InkWell(
                    onTap: () => Navigator.pop(context, source),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.local_library_outlined,
                                color:
                                    active
                                        ? colors.onSecondaryContainer
                                        : colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  source.label,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color:
                                        active
                                            ? colors.onSecondaryContainer
                                            : colors.onSurface,
                                  ),
                                ),
                              ),
                              if (uri != null)
                                AppIconButton(
                                  tooltip: context.uiFormat('{0}原站验证', [
                                    source.label,
                                  ]),
                                  onPressed:
                                      () => openSourceVerification(
                                        context,
                                        source,
                                        website: uri,
                                      ),
                                  icon: const Icon(
                                    Icons.open_in_browser_rounded,
                                  ),
                                ),
                              if (active) const Icon(Icons.check_rounded),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            uri == null
                                ? (source.isRule
                                    ? '导入的书源 · 原网址未配置'
                                    : context.ui('本地书籍'))
                                : '$uri',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color:
                                  active
                                      ? colors.onSecondaryContainer
                                      : colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                  return Semantics(
                    selected: active,
                    child:
                        usesAppleGlass
                            ? AppleGlassCard(
                              key: ValueKey('source-option-${source.name}'),
                              margin: EdgeInsets.zero,
                              color: active ? colors.secondaryContainer : null,
                              child: tile,
                            )
                            : Material(
                              key: ValueKey('source-option-${source.name}'),
                              color:
                                  active
                                      ? colors.secondaryContainer
                                      : materialRaisedSurface(colors),
                              borderRadius: BorderRadius.circular(
                                materialCardRadius,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: tile,
                            ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
