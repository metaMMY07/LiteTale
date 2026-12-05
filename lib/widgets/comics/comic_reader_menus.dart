import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/reader_draggable_sheet.dart';

Brightness _comicReaderBarBrightness(BuildContext context) {
  final paperBg = Scaffold.maybeOf(context)?.widget.backgroundColor;
  if (paperBg != null) return ThemeData.estimateBrightnessForColor(paperBg);
  return Theme.of(context).brightness;
}

class ComicReaderTopBar extends StatelessWidget {
  const ComicReaderTopBar({
    super.key,
    required this.title,
    this.pageLabel = '',
    required this.onBack,
    this.onCatalog,
    this.onSettings,
    required this.onRetryChapter,
    this.onBookmark,
    this.bookmarked = false,
    this.bookmarkBusy = false,
  });

  final String title;
  // Preserved on the public signature for ReaderPage compatibility; not rendered.
  final String pageLabel;
  final VoidCallback onBack;
  // Preserved on the public signature for compatibility; controls live in bottom bar.
  final VoidCallback? onCatalog;
  final VoidCallback? onSettings;
  final VoidCallback onRetryChapter;
  final VoidCallback? onBookmark;
  final bool bookmarked;
  final bool bookmarkBusy;

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final barBrightness = _comicReaderBarBrightness(context);
    final neutralColor =
        barBrightness == Brightness.dark ? Colors.white : Colors.black;
    final bookmarkLabel = bookmarked ? '移除本页书签' : '添加本页书签';
    final bookmarkPressed = bookmarkBusy ? null : onBookmark;
    final surfaceColor =
        barBrightness == Brightness.dark
            ? Colors.black
            : colors.surface;

    final titleText = Text(
      title,
      key: const ValueKey('comic-reader-top-title'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.start,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
      style: TextStyle(
        fontSize: 16,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: apple ? neutralColor : colors.onSurface,
      ),
    );

    final compactButtonStyle = IconButton.styleFrom(
      fixedSize: const Size.square(44),
      minimumSize: const Size.square(44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.zero,
    );

    final row = Padding(
      key: const ValueKey('comic-reader-top-content'),
      padding: EdgeInsets.fromLTRB(apple ? 12 : 8, 2, apple ? 12 : 8, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (apple)
            IosReaderBackButton(
              onPressed: onBack,
              color: neutralColor,
              brightness: barBrightness,
              keepGlassInSheets: true,
            )
          else
            AppIconButton(
              tooltip: '返回',
              iconSize: 22,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              style: compactButtonStyle,
              color: colors.onSurface,
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
            ),
          SizedBox(width: apple ? 8 : 4),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: titleText,
            ),
          ),
          SizedBox(width: apple ? 8 : 4),
          if (apple)
            AppleGlassActions(
              key: const ValueKey('comic-reader-trailing-capsule'),
              brightness: barBrightness,
              keepGlassInSheets: true,
              actions: [
                AppleGlassAction(
                  id: 'reload',
                  label: '刷新本话',
                  symbol: 'arrow.clockwise',
                  fallbackIcon: CupertinoIcons.refresh,
                  onPressed: onRetryChapter,
                ),
                AppleGlassAction(
                  id: 'bookmark',
                  label: bookmarkLabel,
                  symbol: bookmarked ? 'bookmark.fill' : 'bookmark',
                  fallbackIcon:
                      bookmarked
                          ? CupertinoIcons.bookmark_fill
                          : CupertinoIcons.bookmark,
                  onPressed: bookmarkPressed,
                ),
              ],
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIconButton(
                  tooltip: '刷新本话',
                  iconSize: 22,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 44,
                  ),
                  style: compactButtonStyle,
                  color: colors.onSurface,
                  onPressed: onRetryChapter,
                  icon: const Icon(Icons.refresh_rounded),
                ),
                AppIconButton(
                  tooltip: bookmarkLabel,
                  iconSize: 22,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 44,
                  ),
                  style: compactButtonStyle,
                  color: bookmarked ? colors.primary : colors.onSurface,
                  onPressed: bookmarkPressed,
                  icon: Icon(
                    bookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                  ),
                ),
              ],
            ),
        ],
      ),
    );

    if (apple) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.0, 0.72, 1.0],
            colors: [
              surfaceColor.withValues(alpha: 0.86),
              surfaceColor.withValues(alpha: 0.52),
              surfaceColor.withValues(alpha: 0.0),
            ],
          ),
        ),
        child: SafeArea(bottom: false, child: row),
      );
    }

    return Material(
      color: colors.surfaceContainerHigh.withValues(alpha: 0.96),
      elevation: 0,
      child: SafeArea(bottom: false, child: row),
    );
  }
}

class ComicReaderBottomBar extends StatefulWidget {
  const ComicReaderBottomBar({
    super.key,
    required this.pageIndex,
    required this.pageCount,
    required this.revision,
    required this.mode,
    required this.hasPreviousChapter,
    required this.hasNextChapter,
    required this.onSeekPage,
    required this.onPreviousChapter,
    required this.onNextChapter,
    this.onCatalog,
    this.onComments,
    this.onSettings,
    this.commentCount,
  });

  final int pageIndex;
  final int pageCount;
  final String revision;
  // Preserved on signature for ReaderPage compatibility; not printed in footer.
  final ComicReaderMode mode;
  final bool hasPreviousChapter;
  final bool hasNextChapter;
  final ValueChanged<int> onSeekPage;
  final VoidCallback onPreviousChapter;
  final VoidCallback onNextChapter;
  final VoidCallback? onCatalog;
  final VoidCallback? onComments;
  final VoidCallback? onSettings;
  final int? commentCount;

  @override
  State<ComicReaderBottomBar> createState() => _ComicReaderBottomBarState();
}

class _ComicReaderBottomBarState extends State<ComicReaderBottomBar> {
  double? _dragValue;

  @override
  void didUpdateWidget(covariant ComicReaderBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) {
      _dragValue = null;
    }
  }

  Widget _buildBottomIconButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    required Color foregroundColor,
    int? badgeCount,
  }) {
    final disabledColor = foregroundColor.withValues(alpha: 0.35);
    final Widget iconWidget = Icon(icon, size: AppleGlassActions.defaultIconSize);
    final Widget decoratedIcon =
        badgeCount != null && badgeCount >= 0
            ? Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                iconWidget,
                Positioned(
                  top: -5,
                  right: -10,
                  child: DecoratedBox(
                    key: const ValueKey('comic-reader-comment-badge'),
                    decoration: BoxDecoration(
                      color:
                          usesAppleGlass
                              ? foregroundColor
                              : Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      child: Text(
                        badgeCount > 999 ? '999+' : '$badgeCount',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color:
                              usesAppleGlass
                                  ? (_comicReaderBarBrightness(context) ==
                                          Brightness.dark
                                      ? Colors.black
                                      : Colors.white)
                                  : Theme.of(context).colorScheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
            : iconWidget;

    return Expanded(
      child: Center(
        child: IconButton(
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(44),
            minimumSize: const Size.square(44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.zero,
            foregroundColor: foregroundColor,
            disabledForegroundColor: disabledColor,
          ),
          iconSize: AppleGlassActions.defaultIconSize,
          onPressed: onPressed,
          icon: decoratedIcon,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final barBrightness = _comicReaderBarBrightness(context);
    final neutralColor =
        barBrightness == Brightness.dark ? Colors.white : Colors.black;
    final actionForeground = apple ? neutralColor : colors.onSurface;
    final maxPage = widget.pageCount <= 1 ? 1.0 : (widget.pageCount - 1).toDouble();
    final current =
        _dragValue ??
        (widget.pageCount <= 0
            ? 0.0
            : widget.pageIndex.clamp(0, widget.pageCount - 1).toDouble());
    final previewPage = current.round().clamp(
      0,
      widget.pageCount <= 0 ? 0 : widget.pageCount - 1,
    );
    final pageText =
        widget.pageCount <= 0
            ? '0 / 0'
            : '第 ${previewPage + 1} / ${widget.pageCount} 页';

    final pageTextWidget = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 92),
      child: Text(
        pageText,
        key: const ValueKey('comic-reader-bottom-page-label'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
        style: (theme.textTheme.labelSmall ?? const TextStyle(fontSize: 12))
            .copyWith(
              fontSize: 12,
              height: 1.2,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: apple ? neutralColor : colors.onSurfaceVariant,
            ),
      ),
    );

    final Widget progressRow;
    if (widget.pageCount > 1) {
      final slider =
          apple
              ? AppleGlassSlider(
                value: current.clamp(0.0, maxPage),
                min: 0,
                max: maxPage,
                interactionRevision: widget.revision,
                onChangeStart: (v) => setState(() => _dragValue = v),
                onChanged: (v) => setState(() => _dragValue = v),
                onChangeEnd: (v) {
                  setState(() => _dragValue = null);
                  widget.onSeekPage(v.round());
                },
                onChangeCancel: () => setState(() => _dragValue = null),
              )
              : SizedBox(
                height: 44,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 16,
                    ),
                  ),
                  child: Slider(
                    value: current.clamp(0.0, maxPage),
                    min: 0,
                    max: maxPage,
                    onChangeStart: (v) => setState(() => _dragValue = v),
                    onChanged: (v) => setState(() => _dragValue = v),
                    onChangeEnd: (v) {
                      setState(() => _dragValue = null);
                      widget.onSeekPage(v.round());
                    },
                  ),
                ),
              );
      progressRow = SizedBox(
        height: 44,
        child: Row(
          children: [
            Expanded(child: slider),
            const SizedBox(width: 8),
            pageTextWidget,
          ],
        ),
      );
    } else {
      progressRow = SizedBox(height: 24, child: Center(child: pageTextWidget));
    }

    final actionsRow = SizedBox(
      height: 44,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildBottomIconButton(
            tooltip: '上一话',
            icon:
                apple
                    ? CupertinoIcons.backward_end_fill
                    : Icons.skip_previous_rounded,
            onPressed:
                widget.hasPreviousChapter ? widget.onPreviousChapter : null,
            foregroundColor: actionForeground,
          ),
          _buildBottomIconButton(
            tooltip: '目录',
            icon:
                apple
                    ? CupertinoIcons.list_bullet
                    : Icons.format_list_bulleted_rounded,
            onPressed: widget.onCatalog,
            foregroundColor: actionForeground,
          ),
          _buildBottomIconButton(
            tooltip: '本话评论',
            icon:
                apple
                    ? CupertinoIcons.bubble_left
                    : Icons.chat_bubble_outline_rounded,
            onPressed: widget.onComments,
            foregroundColor: actionForeground,
            badgeCount: widget.commentCount,
          ),
          _buildBottomIconButton(
            tooltip: '阅读设置',
            icon: apple ? CupertinoIcons.gear : Icons.settings_outlined,
            onPressed: widget.onSettings,
            foregroundColor: actionForeground,
          ),
          _buildBottomIconButton(
            tooltip: '下一话',
            icon:
                apple
                    ? CupertinoIcons.forward_end_fill
                    : Icons.skip_next_rounded,
            onPressed: widget.hasNextChapter ? widget.onNextChapter : null,
            foregroundColor: actionForeground,
          ),
        ],
      ),
    );

    final inner = Padding(
      key: const ValueKey('comic-reader-bottom-content'),
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [progressRow, const SizedBox(height: 2), actionsRow],
      ),
    );

    final Widget surface =
        apple
            ? AppleGlassSurface(
              brightness: barBrightness,
              keepGlassInSheets: true,
              child: inner,
            )
            : Material(
              color: colors.surfaceContainerHigh.withValues(alpha: 0.96),
              elevation: 2,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: inner,
            );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
        child: surface,
      ),
    );
  }
}

class ComicReaderSettingsBinding {
  ComicReaderSettingsBinding(
    this.context, {
    ComicReaderSettings? initial,
    required ValueChanged<ComicReaderSettings> onChanged,
  }) : _current =
           initial ?? ComicWorkspaceController.instance.readerSettings.value,
       _onChanged = onChanged;

  final BuildContext context;
  ComicReaderSettings _current;
  final ValueChanged<ComicReaderSettings> _onChanged;

  Map<String, Object?> snapshot({ComicReaderSettings? override}) {
    final value = override ?? _current;
    final brightness = _comicReaderBarBrightness(context);
    final colors = Theme.of(context).colorScheme;
    return {
      'title': '漫画阅读设置',
      'dark': brightness == Brightness.dark,
      'accent': colors.primary.toARGB32(),
      'sections': [
        {
          'title': '阅读',
          'rows': [
            {
              'id': 'mode',
              'kind': 'choice',
              'icon': 'book.pages',
              'title': '阅读模式',
              'value': value.mode.label,
              'choices': [for (final mode in ComicReaderMode.values) mode.label],
            },
            {
              'id': 'reverseCatalog',
              'kind': 'toggle',
              'icon': 'arrow.up.arrow.down',
              'title': '目录倒序',
              'value': value.reverseCatalog,
            },
            {
              'id': 'keepScreenOn',
              'kind': 'toggle',
              'icon': 'sun.max',
              'title': '保持屏幕常亮',
              'value': value.keepScreenOn,
            },
          ],
        },
      ],
    };
  }

  Future<Map<String, Object?>> change(Map<Object?, Object?> event) async {
    final id = event['id'];
    final raw = event['value'];
    var next = _current;
    if (id == 'mode' && raw is String) {
      for (final mode in ComicReaderMode.values) {
        if (mode.label == raw) {
          next = next.copyWith(mode: mode);
          break;
        }
      }
    } else if (id == 'reverseCatalog' && raw is bool) {
      next = next.copyWith(reverseCatalog: raw);
    } else if (id == 'keepScreenOn' && raw is bool) {
      next = next.copyWith(keepScreenOn: raw);
    }
    _current = next;
    _onChanged(next);
    return {'configuration': snapshot(override: next)};
  }
}

/// Shared panel rendered inside Android/fallback half-sheet and settings page.
class ComicReaderSettingsPanel extends StatelessWidget {
  const ComicReaderSettingsPanel({
    super.key,
    required this.current,
    required this.onChanged,
    this.scrollController,
    this.dragHandle,
    this.fullScreen = false,
  });

  final ComicReaderSettings current;
  final ValueChanged<ComicReaderSettings> onChanged;
  final ScrollController? scrollController;
  final Widget? dragHandle;
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final background =
        apple
            ? IosSystemColors.color('background', theme.brightness)
            : colors.surfaceContainerLow;

    final body = ListView(
      controller: scrollController,
      padding: EdgeInsets.fromLTRB(
        apple ? 16 : (usesMaterialYou ? 20 : 16),
        fullScreen ? 12 : 4,
        apple ? 16 : (usesMaterialYou ? 20 : 16),
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (!fullScreen) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '漫画阅读设置',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (apple)
          IosSettingsSection(
            title: '阅读',
            rows: [
              IosSettingsRow(
                icon: CupertinoIcons.book,
                title: '阅读模式',
                value: current.mode.label,
                trailing: AppleGlassMenu(
                  label: current.mode.label,
                  selected: current.mode.name,
                  textOnly: true,
                  items: [
                    for (final m in ComicReaderMode.values)
                      {'value': m.name, 'label': m.label},
                  ],
                  onSelect: (name) {
                    for (final m in ComicReaderMode.values) {
                      if (m.name == name) {
                        onChanged(current.copyWith(mode: m));
                        break;
                      }
                    }
                  },
                ),
              ),
              IosSettingsRow(
                icon: CupertinoIcons.arrow_up_arrow_down,
                title: '目录倒序',
                trailing: Switch.adaptive(
                  value: current.reverseCatalog,
                  onChanged:
                      (v) => onChanged(current.copyWith(reverseCatalog: v)),
                ),
              ),
              IosSettingsRow(
                icon: CupertinoIcons.sun_max,
                title: '保持屏幕常亮',
                trailing: Switch.adaptive(
                  value: current.keepScreenOn,
                  onChanged:
                      (v) => onChanged(current.copyWith(keepScreenOn: v)),
                ),
              ),
            ],
          )
        else
          MaterialSettingsSection(
            title: '阅读',
            rows: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('阅读模式', style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 10),
                    SegmentedButton<ComicReaderMode>(
                      segments: [
                        for (final mode in ComicReaderMode.values)
                          ButtonSegment(value: mode, label: Text(mode.label)),
                      ],
                      selected: {current.mode},
                      onSelectionChanged:
                          (s) => onChanged(current.copyWith(mode: s.first)),
                    ),
                  ],
                ),
              ),
              SwitchListTile.adaptive(
                secondary: const Icon(Icons.swap_vert_rounded),
                title: const Text('目录倒序'),
                subtitle: const Text('调整详情页与阅读内章节顺序'),
                value: current.reverseCatalog,
                onChanged:
                    (v) => onChanged(current.copyWith(reverseCatalog: v)),
              ),
              SwitchListTile.adaptive(
                secondary: const Icon(Icons.brightness_high_outlined),
                title: const Text('保持屏幕常亮'),
                value: current.keepScreenOn,
                onChanged:
                    (v) => onChanged(current.copyWith(keepScreenOn: v)),
              ),
            ],
          ),
      ],
    );

    if (fullScreen) return body;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: ColoredBox(
        color: background,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dragHandle != null) dragHandle!,
              Flexible(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared comic reading preferences screen exposed under "我的 -> 阅读 -> 漫画阅读".
class ComicReaderSettingsPage extends StatefulWidget {
  const ComicReaderSettingsPage({super.key});

  @override
  State<ComicReaderSettingsPage> createState() =>
      _ComicReaderSettingsPageState();
}

class _ComicReaderSettingsPageState extends State<ComicReaderSettingsPage> {
  @override
  void initState() {
    super.initState();
    unawaited(ComicWorkspaceController.instance.ensureSettingsLoaded());
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return ValueListenableBuilder<ComicReaderSettings>(
      valueListenable: ComicWorkspaceController.instance.readerSettings,
      builder: (context, current, _) {
        final binding = ComicReaderSettingsBinding(
          context,
          initial: current,
          onChanged: ComicWorkspaceController.instance.updateReaderSettings,
        );
        Widget body;
        if (apple) {
          final supported = AppleReaderPanel.knownSupport;
          if (supported == true) {
            body = AppleReaderSettingsView(
              configuration: binding.snapshot,
              onChange: binding.change,
            );
          } else if (supported == null) {
            body = FutureBuilder<bool>(
              future: AppleReaderPanel.available,
              builder:
                  (context, snap) =>
                      snap.data == true
                          ? AppleReaderSettingsView(
                            configuration: binding.snapshot,
                            onChange: binding.change,
                          )
                          : _flutterSettingsScroll(context, current),
            );
          } else {
            body = _flutterSettingsScroll(context, current);
          }
        } else {
          body = _flutterSettingsScroll(context, current);
        }
        return IosTopBarScaffold(
          appBar: settingsAppBar(context, '漫画阅读'),
          body: body,
        );
      },
    );
  }

  Widget _flutterSettingsScroll(
    BuildContext context,
    ComicReaderSettings current,
  ) => ComicReaderSettingsPanel(
    current: current,
    onChanged: ComicWorkspaceController.instance.updateReaderSettings,
    fullScreen: true,
  );
}

Future<void> showComicReaderSettingsSheet(
  BuildContext context, {
  required ComicReaderSettings current,
  required ValueChanged<ComicReaderSettings> onChanged,
}) async {
  if (usesAppleGlass && await AppleReaderPanel.available) {
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;
    final binding = ComicReaderSettingsBinding(
      context,
      initial: current,
      onChanged: onChanged,
    );
    await AppleReaderPanel.show(
      context,
      configuration: binding.snapshot,
      onChange: binding.change,
    );
    return;
  }
  if (!context.mounted) return;
  var local = current;
  final panel = StatefulBuilder(
    builder:
        (context, setModalState) => ReaderDraggableSheet(
          handleKey: const ValueKey('comic-reader-settings-drag-handle'),
          snapToPages: Theme.of(context).platform == TargetPlatform.android,
          initialChildSize: MediaQuery.sizeOf(context).height < 500 ? .85 : .48,
          builder:
              (context, controller, handle) => ComicReaderSettingsPanel(
                scrollController: controller,
                dragHandle: handle,
                current: local,
                onChanged: (next) {
                  setModalState(() => local = next);
                  onChanged(next);
                },
              ),
        ),
  );
  if (usesAppleGlass) {
    await showCupertinoModalPopup<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => Material(type: MaterialType.transparency, child: panel),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    showDragHandle: false,
    enableDrag: Theme.of(context).platform != TargetPlatform.android,
    elevation: 0,
    useSafeArea: true,
    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width),
    builder: (_) => panel,
  );
}

final _comicChapterSlide = Tween<Offset>(
  begin: const Offset(0, 1),
  end: Offset.zero,
).chain(CurveTween(curve: readerPanelSlideCurve));

Future<ComicChapter?> showComicChapterPickerSheet(
  BuildContext context, {
  required List<ComicChapter> chapters,
  required String currentChapterId,
  required bool reverseOrder,
}) async {
  final list = reverseOrder ? chapters.reversed.toList() : chapters;
  if (usesAppleGlass && await AppleReaderPanel.available) {
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
      return null;
    }
    final brightness = _comicReaderBarBrightness(context);
    final colors = Theme.of(context).colorScheme;
    final byId = <String, ComicChapter>{};
    final rows = <Map<String, Object?>>[];
    for (final ch in list) {
      byId[ch.id] = ch;
      rows.add({
        'id': ch.id,
        'kind': 'chapter',
        'title': ch.name,
        'value': ch.id == currentChapterId,
      });
    }
    final selection = await AppleReaderPanel.show(
      context,
      configuration:
          () => {
            'title': '目录',
            'dark': brightness == Brightness.dark,
            'accent': colors.primary.toARGB32(),
            'sections': [
              {'title': '', 'rows': rows},
            ],
          },
    );
    return byId[selection?['id']];
  }
  if (!context.mounted) return null;
  if (Theme.of(context).platform == TargetPlatform.android) {
    if (ModalRoute.of(context)?.isCurrent == false) return null;
    final animate = !MediaQuery.disableAnimationsOf(context);
    final duration = animate ? readerPanelSlideDuration : Duration.zero;
    final route = PageRouteBuilder<ComicChapter>(
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      pageBuilder:
          (_, _, _) => _AndroidComicChapterPage(
            chapters: list,
            currentChapterId: currentChapterId,
          ),
      transitionsBuilder:
          (_, animation, _, child) =>
              animate
                  ? SlideTransition(
                    position: animation.drive(_comicChapterSlide),
                    child: child,
                  )
                  : child,
    );
    final picked = await Navigator.of(context).push(route);
    await route.completed;
    return picked;
  }
  final sheet = ReaderDraggableSheet(
    handleKey: const ValueKey('comic-reader-chapter-drag-handle'),
    builder:
        (context, controller, handle) => _ComicChapterPanel(
          chapters: list,
          currentChapterId: currentChapterId,
          scrollController: controller,
          dragHandle: handle,
          onSelect: (ch) => Navigator.pop(context, ch),
        ),
  );
  if (usesAppleGlass) {
    return showCupertinoModalPopup<ComicChapter>(
      context: context,
      useRootNavigator: false,
      builder: (_) => Material(type: MaterialType.transparency, child: sheet),
    );
  }
  return showModalBottomSheet<ComicChapter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    showDragHandle: false,
    elevation: 0,
    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width),
    builder: (_) => sheet,
  );
}

class _AndroidComicChapterPage extends StatefulWidget {
  const _AndroidComicChapterPage({
    required this.chapters,
    required this.currentChapterId,
  });

  final List<ComicChapter> chapters;
  final String currentChapterId;

  @override
  State<_AndroidComicChapterPage> createState() =>
      _AndroidComicChapterPageState();
}

class _AndroidComicChapterPageState extends State<_AndroidComicChapterPage> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('comic-reader-chapter-page'),
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    appBar: AppBar(title: const Text('目录')),
    body: _ComicChapterPanel(
      chapters: widget.chapters,
      currentChapterId: widget.currentChapterId,
      scrollController: _scrollController,
      fullScreen: true,
      onSelect: (ch) => Navigator.pop(context, ch),
    ),
  );
}

class _ComicChapterPanel extends StatefulWidget {
  const _ComicChapterPanel({
    required this.chapters,
    required this.currentChapterId,
    required this.scrollController,
    required this.onSelect,
    this.dragHandle,
    this.fullScreen = false,
  });

  final List<ComicChapter> chapters;
  final String currentChapterId;
  final ScrollController scrollController;
  final ValueChanged<ComicChapter> onSelect;
  final Widget? dragHandle;
  final bool fullScreen;

  @override
  State<_ComicChapterPanel> createState() => _ComicChapterPanelState();
}

class _ComicChapterPanelState extends State<_ComicChapterPanel> {
  bool _positioned = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final extent = 72.0 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2);
    if (!_positioned) {
      _positioned = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.scrollController.hasClients) return;
        final index = widget.chapters.indexWhere(
          (ch) => ch.id == widget.currentChapterId,
        );
        if (index > 0) {
          widget.scrollController.jumpTo(
            (index * extent - 100).clamp(
              0.0,
              widget.scrollController.position.maxScrollExtent,
            ),
          );
        }
      });
    }
    final background =
        usesAppleGlass
            ? IosSystemColors.color('background', Theme.of(context).brightness)
            : colors.surfaceContainerLow;
    return ClipRRect(
      borderRadius:
          widget.fullScreen
              ? BorderRadius.zero
              : const BorderRadius.vertical(top: Radius.circular(28)),
      child: ColoredBox(
        color: background,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              if (!widget.fullScreen) ...[
                widget.dragHandle ??
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        width: 36,
                        height: 5,
                        decoration: BoxDecoration(
                          color: colors.onSurfaceVariant.withValues(alpha: .4),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '目录 (${widget.chapters.length})',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭目录',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
              ],
              Expanded(
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(
                    context,
                  ).copyWith(overscroll: false),
                  child: ListView.builder(
                    controller: widget.scrollController,
                    itemExtent: extent,
                    itemCount: widget.chapters.length,
                    itemBuilder: (context, index) {
                      final ch = widget.chapters[index];
                      final selected = ch.id == widget.currentChapterId;
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        child: Material(
                          color:
                              selected
                                  ? colors.secondaryContainer
                                  : widget.fullScreen
                                  ? materialRaisedSurface(colors)
                                  : Colors.transparent,
                          borderRadius: BorderRadius.circular(
                            widget.fullScreen ? 16 : 12,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            key: ValueKey('comic-reader-chapter-$index'),
                            title: Text(
                              ch.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: selected,
                            selectedColor: colors.onSecondaryContainer,
                            tileColor: Colors.transparent,
                            selectedTileColor: Colors.transparent,
                            trailing:
                                selected ? const Icon(Icons.check) : null,
                            onTap: () => widget.onSelect(ch),
                          ),
                        ),
                      );
                    },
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
