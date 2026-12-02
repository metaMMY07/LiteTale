import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';

class ComicReaderTopBar extends StatelessWidget {
  const ComicReaderTopBar({
    super.key,
    required this.title,
    required this.pageLabel,
    required this.onBack,
    required this.onCatalog,
    required this.onSettings,
    required this.onRetryChapter,
  });

  final String title;
  final String pageLabel;
  final VoidCallback onBack;
  final VoidCallback onCatalog;
  final VoidCallback onSettings;
  final VoidCallback onRetryChapter;

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final barBrightness = theme.brightness;
    final subtitleStyle = theme.textTheme.labelSmall?.copyWith(
      color: colors.onSurfaceVariant,
    );

    final titleBlock = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: apple ? 0.85 : 0.92),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(pageLabel, style: subtitleStyle),
        ],
      ),
    );

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            if (apple)
              IosReaderBackButton(
                onPressed: onBack,
                keepGlassInSheets: true,
              )
            else
              ReaderControlSurface(
                child: AppIconButton(
                  tooltip: '返回',
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back),
                ),
              ),
            const SizedBox(width: 10),
            Expanded(child: titleBlock),
            const SizedBox(width: 10),
            if (apple)
              AppleGlassActions(
                brightness: barBrightness,
                keepGlassInSheets: true,
                actions: [
                  AppleGlassAction(
                    id: 'catalog',
                    label: '目录',
                    symbol: 'list.bullet',
                    fallbackIcon: CupertinoIcons.list_bullet,
                    onPressed: onCatalog,
                  ),
                  AppleGlassAction(
                    id: 'reload',
                    label: '刷新本话',
                    symbol: 'arrow.clockwise',
                    fallbackIcon: CupertinoIcons.refresh,
                    onPressed: onRetryChapter,
                  ),
                  AppleGlassAction(
                    id: 'settings',
                    label: '阅读设置',
                    symbol: 'gearshape',
                    fallbackIcon: CupertinoIcons.gear,
                    onPressed: onSettings,
                  ),
                ],
              )
            else
              ReaderControlSurface(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIconButton(
                      tooltip: '目录',
                      onPressed: onCatalog,
                      icon: const Icon(Icons.list_alt_rounded),
                    ),
                    AppIconButton(
                      tooltip: '刷新本话',
                      onPressed: onRetryChapter,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    AppIconButton(
                      tooltip: '阅读设置',
                      onPressed: onSettings,
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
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
  });

  final int pageIndex;
  final int pageCount;
  final String revision;
  final ComicReaderMode mode;
  final bool hasPreviousChapter;
  final bool hasNextChapter;
  final ValueChanged<int> onSeekPage;
  final VoidCallback onPreviousChapter;
  final VoidCallback onNextChapter;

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

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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

    final panel = Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: apple ? 0.88 : 0.94),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              TextButton(
                onPressed: widget.hasPreviousChapter ? widget.onPreviousChapter : null,
                child: const Text('上一话'),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    widget.pageCount <= 0
                        ? '0 / 0'
                        : '第 ${previewPage + 1} / ${widget.pageCount} 页 · ${widget.mode.label}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: widget.hasNextChapter ? widget.onNextChapter : null,
                child: const Text('下一话'),
              ),
            ],
          ),
          if (widget.pageCount > 1)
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
                : Slider(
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
        ],
      ),
    );

    return SafeArea(top: false, child: panel);
  }
}

Future<void> showComicReaderSettingsSheet(
  BuildContext context, {
  required ComicReaderSettings current,
  required ValueChanged<ComicReaderSettings> onChanged,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: !usesAppleGlass,
    builder: (context) {
      var local = current;
      return StatefulBuilder(
        builder: (context, setModalState) {
          void update(ComicReaderSettings next) {
            setModalState(() => local = next);
            onChanged(next);
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '漫画阅读设置',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('阅读模式', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<ComicReaderMode>(
                    segments: [
                      for (final mode in ComicReaderMode.values)
                        ButtonSegment(value: mode, label: Text(mode.label)),
                    ],
                    selected: {local.mode},
                    onSelectionChanged:
                        (s) => update(local.copyWith(mode: s.first)),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('目录倒序'),
                    subtitle: const Text('调整目录与阅读内章节清单顺序'),
                    value: local.reverseCatalog,
                    onChanged:
                        (v) => update(local.copyWith(reverseCatalog: v)),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

Future<ComicChapter?> showComicChapterPickerSheet(
  BuildContext context, {
  required List<ComicChapter> chapters,
  required String currentChapterId,
  required bool reverseOrder,
}) async {
  final list = reverseOrder ? chapters.reversed.toList() : chapters;
  return showModalBottomSheet<ComicChapter>(
    context: context,
    showDragHandle: !usesAppleGlass,
    isScrollControlled: true,
    builder: (context) {
      final height = MediaQuery.sizeOf(context).height * 0.65;
      return SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '章节目录 (${list.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final ch = list[index];
                  final selected = ch.id == currentChapterId;
                  return ListTile(
                    selected: selected,
                    title: Text(ch.name),
                    trailing:
                        selected
                            ? const Icon(Icons.menu_book_rounded, size: 18)
                            : null,
                    onTap: () => Navigator.pop(context, ch),
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}
