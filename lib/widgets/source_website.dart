import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wild/cubits/api_host_cubit.dart';
import 'package:wild/services/bili_browser.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_website.dart';
import 'apple_glass_chrome.dart' show usesAppleGlass;
import 'app_loading_indicator.dart';
import 'platform_controls.dart';
import 'source_access_recovery.dart';

Future<void> openSourceWebsite(
  BuildContext context,
  Uri uri, {
  LaunchMode mode = LaunchMode.externalApplication,
}) async {
  try {
    if (await launchUrl(uri, mode: mode)) return;
  } catch (_) {
    // Launch failures do not change the pending read, source or login state.
  }
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text('无法打开浏览器，可复制网址后手动访问')));
  }
}

class SourceWebsiteLink extends StatelessWidget {
  const SourceWebsiteLink({
    super.key,
    required this.source,
    this.readError,
    this.showAddress = true,
    this.textAlign = TextAlign.center,
    this.inlineAction,
    this.filledAction = false,
    this.actionMinHeight,
    this.actionSpacing = 12,
  });
  final SourceId source;
  final Object? readError;
  final bool showAddress;
  final TextAlign textAlign;
  final Widget? inlineAction;
  final bool filledAction;
  final double? actionMinHeight;
  final double actionSpacing;

  @override
  Widget build(BuildContext context) {
    if (source == SourceId.localEpub) return const SizedBox.shrink();
    final host = context.select((ApiHostCubit? cubit) => cubit?.state);
    final chapter = switch ((source, readError)) {
      (SourceId.bili, BiliSiteBrowserUnsupported(:final target)) => target,
      (
        SourceId.bili,
        BiliSiteVerificationRequired(
          kind: BiliProbeKind.chapter,
          contentRequired: true,
          :final target,
        ),
      ) =>
        target,
      _ => null,
    };
    final uri = chapter ?? sourceWebsite(source, wenku8Host: host);
    if (uri == null) return const SizedBox.shrink();
    final buttonStyle =
        actionMinHeight == null
            ? null
            : ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(0, actionMinHeight!)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            );
    final openLabel = Text(chapter == null ? '打开原网站' : '在浏览器打开原站章节');
    final openButton =
        filledAction
            ? AppButton.filledIcon(
              onPressed: () => openSourceWebsite(context, uri),
              style: buttonStyle,
              icon: const Icon(Icons.open_in_browser_rounded),
              label: openLabel,
            )
            : AppButton.outlinedIcon(
              onPressed: () => openSourceWebsite(context, uri),
              style: buttonStyle,
              icon: const Icon(Icons.open_in_browser_rounded),
              label: openLabel,
            );
    final actionsRow =
        inlineAction == null
            ? openButton
            : SourceErrorActionRow(
              action: openButton,
              reload: inlineAction!,
              spacing: actionSpacing,
              alignment:
                  textAlign == TextAlign.center
                      ? Alignment.center
                      : AlignmentDirectional.centerStart,
            );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          textAlign == TextAlign.center
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
      children: [
        if (showAddress) ...[
          SelectableText(
            '$uri',
            textAlign: textAlign,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (inlineAction != null) const SizedBox(height: 12),
        ],
        if (chapter != null && defaultTargetPlatform == TargetPlatform.iOS)
          AppButton.outlinedIcon(
            onPressed:
                () => openSourceWebsite(
                  context,
                  chapter,
                  mode: LaunchMode.inAppBrowserView,
                ),
            icon: const Icon(Icons.language_rounded),
            label: const Text('在应用内用 Safari 阅读'),
          ),
        actionsRow,
      ],
    );
  }
}

/// Keep the pill and circular reload beside one another even with large text.
/// Only the pill yields width; the reload always retains its circular geometry.
class SourceErrorActionRow extends StatelessWidget {
  const SourceErrorActionRow({
    super.key,
    required this.reload,
    this.action,
    this.spacing = 12,
    this.alignment = Alignment.center,
  });

  final Widget? action;
  final Widget reload;
  final double spacing;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (action != null) ...[
          Flexible(child: action!),
          SizedBox(width: spacing),
        ],
        reload,
      ],
    ),
  );
}

/// Circular solid reload icon button paired alongside source website actions.
class SourceReloadIconButton extends StatelessWidget {
  const SourceReloadIconButton({
    super.key,
    required this.onPressed,
    this.tooltip = '重新加载',
    this.size = 48,
  });

  final VoidCallback? onPressed;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dimension = math.max(44.0, size);
    if (!usesAppleGlass) {
      return Semantics(
        container: true,
        button: true,
        enabled: onPressed != null,
        label: tooltip,
        onTap: onPressed,
        child: IconButton.filled(
          onPressed: onPressed,
          tooltip: tooltip,
          style: IconButton.styleFrom(
            fixedSize: Size.square(dimension),
            minimumSize: Size.square(dimension),
            padding: EdgeInsets.zero,
            shape: const CircleBorder(),
            backgroundColor: colors.primary,
            foregroundColor: colors.onPrimary,
          ),
          icon: const Icon(Icons.refresh_rounded, size: 22),
        ),
      );
    }
    final enabled = onPressed != null;
    final fill =
        enabled ? colors.primary : colors.primary.withValues(alpha: 0.52);
    final ink =
        enabled ? colors.onPrimary : colors.onPrimary.withValues(alpha: 0.65);
    return SizedBox.square(
      dimension: dimension,
      child: Semantics(
        container: true,
        button: true,
        enabled: enabled,
        label: tooltip,
        onTap: onPressed,
        excludeSemantics: true,
        child: Tooltip(
          message: tooltip,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: fill,
              shape: const CircleBorder(),
            ),
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              minSize: dimension,
              borderRadius: BorderRadius.circular(999),
              pressedOpacity: 0.9,
              onPressed: onPressed,
              child: Center(
                child: Icon(Icons.refresh_rounded, size: 20, color: ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Unified failure action block: URL line above a solid website pill and a
/// matching circular solid reload button on one row.
class SourceErrorActions extends StatelessWidget {
  const SourceErrorActions({
    super.key,
    required this.source,
    required this.onReload,
    this.readError,
    this.showAddress = true,
    this.textAlign = TextAlign.center,
    this.reloadTooltip = '重新加载',
  });

  final SourceId source;
  final VoidCallback? onReload;
  final Object? readError;
  final bool showAddress;
  final TextAlign textAlign;
  final String reloadTooltip;

  @override
  Widget build(BuildContext context) {
    if (sourceAccessIssueOf(readError) != null) {
      return SourceAccessRecoveryCard(
        error: readError,
        fallbackWebsiteUrl: sourceWebsite(source)?.toString(),
        onRetry: () async => onReload?.call(),
      );
    }
    final reload = SourceReloadIconButton(
      onPressed: onReload,
      tooltip: reloadTooltip,
    );
    if (source == SourceId.localEpub) return reload;
    return SourceWebsiteLink(
      source: source,
      readError: readError,
      showAddress: showAddress,
      textAlign: textAlign,
      filledAction: true,
      actionMinHeight: 48,
      inlineAction: reload,
    );
  }
}

/// An inline hint, not another request/timeout or an automatically opened page.
/// The deadline is tied to a single load, unaffected by ordinary rebuilds.
class SourceLoadingIndicator extends StatefulWidget {
  const SourceLoadingIndicator({
    super.key,
    required this.source,
    this.requestKey,
    this.message,
    this.action,
    this.delay = const Duration(seconds: 8),
    this.size,
    this.centered = true,
  });
  final SourceId source;
  final Object? requestKey;
  final String? message;
  final Widget? action;
  final Duration delay;
  final double? size;
  final bool centered;

  @override
  State<SourceLoadingIndicator> createState() => _SourceLoadingIndicatorState();
}

class _SourceLoadingIndicatorState extends State<SourceLoadingIndicator> {
  Timer? _timer;
  bool _slow = false;
  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _timer?.cancel();
    _slow = false;
    if (widget.source == SourceId.localEpub || widget.action != null) return;
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void didUpdateWidget(covariant SourceLoadingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.requestKey != widget.requestKey ||
        oldWidget.delay != widget.delay ||
        (oldWidget.action == null) != (widget.action == null)) {
      _start();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppLoadingIndicator(size: widget.size),
          if (widget.message != null) ...[
            const SizedBox(height: 16),
            Text(widget.message!, textAlign: TextAlign.center),
          ],
          if (widget.action case final action?) ...[
            const SizedBox(height: 16),
            action,
          ] else if (_slow) ...[
            const SizedBox(height: 16),
            const Text('加载较久，可打开原网站对照访问情况。', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            SourceWebsiteLink(source: widget.source),
          ],
        ],
      ),
    );
    return widget.centered
        ? Center(child: content)
        : ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .35,
          ),
          child: content,
        );
  }
}
