import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:wild/l10n/app_strings.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_qjs/flutter_qjs.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/comics/venera/pixiv_comic_api.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/settings/source_import_controls.dart';
import 'package:wild/sources/rule_source_registry.dart' show fetchSourceImport;
import 'package:wild/comics/venera/source_catalog.dart';
import 'package:wild/pages/comics/comic_catalog_page.dart';
import 'package:wild/sources/book_source.dart'
    show activeSource, sourceRevision;
import 'package:wild/sources/source_api.dart' as novel_api;
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';
import 'package:wild/widgets/source_settings.dart';
import 'package:wild/widgets/wenku_webview.dart';
import 'package:wild/theme/material_you.dart';

final _openedSources = <String, OpenComicSource>{};
final _openingSources =
    <String, ({String digest, Future<OpenComicSource> future})>{};
VoidCallback? _registryListener;
bool _installed = false;

void _retireOpenedSource(OpenComicSource source) {
  unawaited(
    source.retire().catchError((Object error, StackTrace _) {
      debugPrint(
        'Comic source retire failed for ${source.entry.identity}: ${error.runtimeType}',
      );
    }),
  );
}

void _invalidateAndRetireSource(String identity, [OpenComicSource? source]) {
  ComicWorkspaceController.instance.sessionAuthority.invalidateSource(identity);
  if (source != null) _retireOpenedSource(source);
}

void _pruneOpenedSources(ComicSourceRegistry registry) {
  final byIdentity = {
    for (final entry in registry.entries) entry.identity: entry,
  };
  final staleOpeningKeys = <String>[];
  for (final entry in _openingSources.entries) {
    final current = byIdentity[entry.key];
    if (current == null || current.digest != entry.value.digest) {
      staleOpeningKeys.add(entry.key);
    }
  }
  for (final key in staleOpeningKeys) {
    _openingSources.remove(key);
  }
  final staleKeys = <String>[];
  for (final entry in _openedSources.entries) {
    final current = byIdentity[entry.key];
    if (current == null || current.digest != entry.value.entry.digest) {
      staleKeys.add(entry.key);
    }
  }
  for (final key in staleKeys) {
    final stale = _openedSources.remove(key);
    _invalidateAndRetireSource(key, stale);
  }
}

void _clearRemovedComicSourceSelection(String identity) {
  final sourceValue = 'comics:$identity';
  final controller = ComicWorkspaceController.instance;
  if (controller.selectedSource.value == sourceValue) {
    controller.setComicMode(false);
    controller.selectedSource.value = comicDiscoverySourceValue;
    unawaited(novel_api.persistActiveSourceValue(activeSource.value.name));
  }
  if (novel_api.bookshelfSelectedSource.value == sourceValue) {
    unawaited(novel_api.selectBookshelfSource('all'));
  }
  if (novel_api.historySelectedSource.value == sourceValue) {
    unawaited(novel_api.selectHistorySource('all'));
  }
}

void installComicSourceIntegration() {
  final registry = ComicSourceRegistry.instance;
  final controller = ComicWorkspaceController.instance;

  Future<void> withImportedLibraryFile(
    String sourceValue,
    Future<void> Function(ComicLibraryService service) action,
  ) async {
    final identity =
        sourceValue.startsWith('comics:')
            ? sourceValue.substring(7)
            : sourceValue;
    final folder = await registry.directory;
    final libraryFile = File('${folder.parent.path}/library_$identity.json');
    if (!await libraryFile.exists()) return;
    final service = ComicLibraryService(FileComicLibraryStore(libraryFile));
    await service.ensureLoaded();
    await action(service);
  }

  controller.sourceRepositoryOpener = (value) async {
    await registry.ensureLoaded();
    final source =
        registry.entries
            .where((s) => 'comics:${s.identity}' == value)
            .firstOrNull;
    if (source == null) return null;
    final cached = _openedSources[source.identity];
    if (cached?.entry.digest == source.digest) return cached!.repository;
    final pending = _openingSources[source.identity];
    if (pending != null && pending.digest == source.digest) {
      return (await pending.future).repository;
    }
    late final Future<OpenComicSource> future;
    future = _openImportedComicSourceNow(source).whenComplete(() {
      if (identical(_openingSources[source.identity]?.future, future)) {
        _openingSources.remove(source.identity);
      }
    });
    _openingSources[source.identity] = (digest: source.digest, future: future);
    return (await future).repository;
  };
  controller.importedBookmarksLoader = () async {
    await registry.ensureLoaded();
    if (registry.entries.isEmpty) return const <AllComicShelfEntry>[];
    final folder = await registry.directory;
    final entries = <AllComicShelfEntry>[];
    for (final source in registry.entries) {
      final opened = _openedSources[source.identity];
      if (opened != null && opened.entry.digest == source.digest) {
        for (final bookmark in opened.repository.bookmarks) {
          entries.add(
            AllComicShelfEntry(
              sourceValue: 'comics:${source.identity}',
              sourceLabel: source.name,
              bookmark: bookmark,
              repository: opened.repository,
            ),
          );
        }
        continue;
      }
      final libraryFile = File(
        '${folder.parent.path}/library_${source.identity}.json',
      );
      if (!await libraryFile.exists()) continue;
      final service = ComicLibraryService(FileComicLibraryStore(libraryFile));
      await service.ensureLoaded();
      for (final bookmark in service.bookmarks) {
        entries.add(
          AllComicShelfEntry(
            sourceValue: 'comics:${source.identity}',
            sourceLabel: source.name,
            bookmark: bookmark,
          ),
        );
      }
    }
    return entries;
  };
  controller.importedBookmarkRemover = (sourceValue, comicId) async {
    final identity =
        sourceValue.startsWith('comics:')
            ? sourceValue.substring(7)
            : sourceValue;
    final opened = _openedSources[identity];
    if (opened != null) {
      await opened.repository.removeBookmark(comicId);
      return;
    }
    await withImportedLibraryFile(
      sourceValue,
      (service) => service.removeBookmark(comicId),
    );
  };
  controller.importedHistoryLoader = () async {
    await registry.ensureLoaded();
    if (registry.entries.isEmpty) return const <AllComicHistoryEntry>[];
    final folder = await registry.directory;
    final entries = <AllComicHistoryEntry>[];
    for (final source in registry.entries) {
      final opened = _openedSources[source.identity];
      if (opened != null && opened.entry.digest == source.digest) {
        for (final progress in opened.repository.history) {
          entries.add(
            AllComicHistoryEntry(
              sourceValue: 'comics:${source.identity}',
              sourceLabel: source.name,
              progress: progress,
              repository: opened.repository,
            ),
          );
        }
        continue;
      }
      final libraryFile = File(
        '${folder.parent.path}/library_${source.identity}.json',
      );
      if (!await libraryFile.exists()) continue;
      final service = ComicLibraryService(FileComicLibraryStore(libraryFile));
      await service.ensureLoaded();
      for (final progress in service.history) {
        entries.add(
          AllComicHistoryEntry(
            sourceValue: 'comics:${source.identity}',
            sourceLabel: source.name,
            progress: progress,
          ),
        );
      }
    }
    return entries;
  };
  controller.importedHistoryRemover = (sourceValue, comicId) async {
    final identity =
        sourceValue.startsWith('comics:')
            ? sourceValue.substring(7)
            : sourceValue;
    final opened = _openedSources[identity];
    if (opened != null) {
      await opened.repository.removeHistory(comicId);
      return;
    }
    await withImportedLibraryFile(
      sourceValue,
      (service) => service.removeHistory(comicId),
    );
  };
  controller.importedHistoryClearer = (sourceValue) async {
    if (sourceValue == 'all') {
      await registry.ensureLoaded();
      for (final source in registry.entries) {
        final opened = _openedSources[source.identity];
        if (opened != null) {
          await opened.repository.clearHistory();
          continue;
        }
        await withImportedLibraryFile(
          'comics:${source.identity}',
          (service) => service.clearHistory(),
        );
      }
      return;
    }
    final identity =
        sourceValue.startsWith('comics:')
            ? sourceValue.substring(7)
            : sourceValue;
    final opened = _openedSources[identity];
    if (opened != null) {
      await opened.repository.clearHistory();
      return;
    }
    await withImportedLibraryFile(
      sourceValue,
      (service) => service.clearHistory(),
    );
  };
  _registryListener ??= () {
    _pruneOpenedSources(registry);
    sourceRevision.value++;
  };
  registry.removeListener(_registryListener!);
  registry.addListener(_registryListener!);
  if (_installed) return;
  _installed = true;
  comicDiscoverySourceProvider =
      () => [
        for (final source in registry.entries)
          DiscoverySourceEntry(
            value: 'comics:${source.identity}',
            label: '${source.name}（漫画）',
            isComic: true,
            isImported: true,
          ),
      ];
  comicDiscoverySourceHandler = (context, value) async {
    final controller = ComicWorkspaceController.instance;
    final selection = ++controller.sourceSelectionGeneration;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      if (value == comicDiscoverySourceValue) {
        await controller.selectCopySource();
        return true;
      }
      await registry.ensureLoaded();
      if (!context.mounted) return true;
      final source =
          registry.entries
              .where((s) => 'comics:${s.identity}' == value)
              .firstOrNull;
      if (source == null) return false;
      final opened = await openImportedComicSource(context, source);
      if (!context.mounted) return true;
      if (selection != controller.sourceSelectionGeneration) return true;
      final latest =
          registry.entries
              .where((s) => s.identity == source.identity)
              .firstOrNull;
      if (latest == null || latest.digest != source.digest) return true;
      controller.attachRepository(opened.repository);
      controller.selectedSource.value = value;
      controller.setComicMode(true);
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(
          SnackBar(content: Text(context.uiField('漫画源打开失败', e))),
        );
      } else {
        messenger?.showSnackBar(
          SnackBar(content: Text(context.uiField('漫画源打开失败', e))),
        );
      }
      return true;
    }
  };
  unawaited(registry.ensureLoaded().catchError((Object _) {}));
}

Future<OpenComicSource> openImportedComicSource(
  BuildContext context,
  ImportedComicSource source,
) {
  final cached = _openedSources[source.identity];
  if (cached?.entry.digest == source.digest) {
    return Future<OpenComicSource>.value(cached!);
  }
  final pending = _openingSources[source.identity];
  if (pending != null && pending.digest == source.digest) {
    return pending.future;
  }
  late final Future<OpenComicSource> future;
  future = _openImportedComicSourceNow(source).whenComplete(() {
    if (identical(_openingSources[source.identity]?.future, future)) {
      _openingSources.remove(source.identity);
    }
  });
  _openingSources[source.identity] = (digest: source.digest, future: future);
  return future;
}

Future<OpenComicSource> _openImportedComicSourceNow(
  ImportedComicSource source,
) async {
  final controller = ComicWorkspaceController.instance;
  final authority = controller.sessionAuthority;
  final broker = SourceVerificationBroker(
    sessionAuthority: authority,
    presenter: NavigatorSourceVerificationPresenter(
      navigatorKey: controller.navigatorKey,
      sessionAuthority: authority,
      isStillValid: (issue) {
        final current = _openedSources[source.identity];
        if (current == null) return false;
        return current.entry.digest == source.digest &&
            current.repository.account.generation == issue.accountGeneration;
      },
    ),
  );
  final result = await ComicSourceRegistry.instance.open(
    source,
    verification: broker,
    sessions: authority,
    onUi: (message) {
      final active = controller.navigatorKey.currentContext;
      if (active == null) throw StateError('当前没有可显示的漫画页面');
      return _handleSourceUi(active, message);
    },
  );
  final latest =
      ComicSourceRegistry.instance.entries
          .where((s) => s.identity == source.identity)
          .firstOrNull;
  if (latest == null || latest.digest != source.digest) {
    _invalidateAndRetireSource(source.identity, result);
    throw StateError(
      latest == null
          ? '漫画源「${source.name}」已被移除'
          : '漫画源「${source.name}」已更新，请重新打开',
    );
  }
  final previous = _openedSources[source.identity];
  if (previous != null && previous.entry.digest != source.digest) {
    _invalidateAndRetireSource(source.identity, previous);
  }
  _openedSources[source.identity] = result;
  return result;
}

Future<ComicRepository?> openComicRepositoryForSource(
  BuildContext context,
  String sourceValue,
) async {
  if (sourceValue == comicDiscoverySourceValue) {
    return ComicWorkspaceController.instance.ensureCopyRepository();
  }
  final registry = ComicSourceRegistry.instance;
  await registry.ensureLoaded();
  if (!context.mounted) return null;
  final entry =
      registry.entries
          .where((s) => 'comics:${s.identity}' == sourceValue)
          .firstOrNull;
  if (entry == null) return null;
  final opened = await openImportedComicSource(context, entry);
  return opened.repository;
}

/// Opens the imported source settings page matching [repository] without routing
/// non-Copy repositories into [ComicAccountPage].
Future<void> openComicSourceSettingsForRepository(
  BuildContext context,
  ComicRepository repository,
) async {
  final registry = ComicSourceRegistry.instance;
  final siteId = repository.config.site.id;
  OpenComicSource? opened =
      _openedSources.values
          .where((s) => identical(s.repository, repository))
          .firstOrNull ??
      _openedSources[siteId];
  if (opened == null) {
    await registry.ensureLoaded();
    if (!context.mounted) return;
    final registered =
        registry.entries.where((s) => s.identity == siteId).firstOrNull;
    if (registered != null) {
      opened = await openImportedComicSource(context, registered);
    } else {
      final kind =
          repository.api is PixivComicApi ||
                  siteId == 'pixiv' ||
                  siteId.startsWith('pixiv_')
              ? 'pixiv'
              : 'venera';
      final key =
          siteId.startsWith('${kind}_')
              ? siteId.substring(kind.length + 1)
              : siteId;
      opened = OpenComicSource(
        ImportedComicSource(
          key: key,
          name: repository.config.site.displayName,
          version: '',
          kind: kind,
          digest: siteId,
        ),
        repository,
      );
    }
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    HorizontalCoverPageRoute<void>(
      builder:
          (_) => ImportedComicSourceSettingsPage(
            source: opened!,
            registry: registry,
          ),
    ),
  );
}

class _LoadingDialogEntry {
  _LoadingDialogEntry({
    required this.id,
    required this.navigator,
    required this.route,
    required this.onCancel,
  });

  final int id;
  final NavigatorState navigator;
  final DialogRoute<void> route;
  final JSInvokable? onCancel;
  bool programCanceled = false;
  bool closed = false;
  bool callbackHandled = false;
  final Completer<void> completed = Completer<void>();
}

int _nextLoadingId = 1;
final _loadingDialogs = <int, _LoadingDialogEntry>{};

void _freeJsCallback(Object? callback) {
  if (callback is JSInvokable) callback.free();
}

void _finishLoadingEntry(_LoadingDialogEntry entry) {
  if (entry.closed) return;
  entry.closed = true;
  _loadingDialogs.remove(entry.id);
  final cb = entry.onCancel;
  if (cb != null && !entry.callbackHandled) {
    entry.callbackHandled = true;
    if (!entry.programCanceled) {
      try {
        final res = cb([]);
        if (res is Future) {
          unawaited(
            res.catchError((Object _) {}).whenComplete(() => cb.free()),
          );
        } else {
          cb.free();
        }
      } catch (_) {
        cb.free();
      }
    } else {
      cb.free();
    }
  }
  if (!entry.completed.isCompleted) {
    entry.completed.complete();
  }
}

@visibleForTesting
FutureOr<Object?> handleComicSourceUi(
  BuildContext context,
  Map<String, dynamic> message,
) => _handleSourceUi(context, message);

FutureOr<Object?> _handleSourceUi(
  BuildContext context,
  Map<String, dynamic> message,
) {
  switch (message['function']) {
    case 'showMessage':
      if (!context.mounted) return null;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text('${message['message'] ?? ''}')));
      return null;
    case 'launchUrl':
      return _launchSourceUrl(message['url']);
    case 'showDialog':
      return _showSourceDialog(context, message);
    case 'showSelectDialog':
      return _showSourceSelectDialog(context, message);
    case 'showInputDialog':
      return _showSourceInputDialog(context, message);
    case 'showLoading':
      return _showSourceLoadingDialog(context, message);
    case 'cancelLoading':
      return _cancelSourceLoadingDialog((message['id'] as num?)?.toInt());
  }
  throw UnsupportedError('此源操作暂未识别：${message['function']}');
}

Future<Object?> _launchSourceUrl(Object? rawUrl) async {
  final uri = Uri.tryParse('${rawUrl ?? ''}');
  if (uri != null && {'http', 'https'}.contains(uri.scheme)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  return null;
}

int _showSourceLoadingDialog(
  BuildContext context,
  Map<String, dynamic> message,
) {
  final rawCancel = message['onCancel'];
  final onCancel = rawCancel is JSInvokable ? rawCancel : null;
  if (!context.mounted) {
    onCancel?.free();
    return 0;
  }
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  if (navigator == null) {
    onCancel?.free();
    return 0;
  }
  final id = _nextLoadingId++;
  final cancellable = onCancel != null;
  late final DialogRoute<void> route;
  route = DialogRoute<void>(
    context: context,
    barrierDismissible: cancellable,
    builder: (dialogContext) {
      final apple = usesAppleGlass;
      void dismissByUser() {
        if (!route.isActive) return;
        if (route.isCurrent) {
          navigator.pop();
        } else {
          navigator.removeRoute(route);
        }
      }

      return PopScope(
        canPop: cancellable,
        child: Center(
          child:
              apple
                  ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: CupertinoColors.systemBackground
                          .resolveFrom(dialogContext)
                          .withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AppLoadingIndicator(size: 28),
                          if (cancellable) ...[
                            const SizedBox(height: 12),
                            CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              minSize: 32,
                              onPressed: dismissByUser,
                              child: Text(context.ui('取消')),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                  : Material(
                    type: MaterialType.card,
                    shape: const StadiumBorder(),
                    color:
                        Theme.of(
                          dialogContext,
                        ).colorScheme.surfaceContainerHigh,
                    elevation: 4,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: cancellable ? 18 : 20,
                        vertical: 14,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AppLoadingIndicator(size: 28),
                          if (cancellable) ...[
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: dismissByUser,
                              child: Text(context.ui('取消')),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
        ),
      );
    },
  );
  final entry = _LoadingDialogEntry(
    id: id,
    navigator: navigator,
    route: route,
    onCancel: onCancel,
  );
  _loadingDialogs[id] = entry;
  unawaited(route.popped.whenComplete(() => _finishLoadingEntry(entry)));
  unawaited(navigator.push(route));
  return id;
}

Future<Object?> _cancelSourceLoadingDialog(int? id) async {
  if (id == null) return null;
  final entry = _loadingDialogs.remove(id);
  if (entry == null) return null;
  entry.programCanceled = true;
  try {
    if (entry.route.isActive) {
      if (entry.route.isCurrent) {
        entry.navigator.pop();
      } else {
        entry.navigator.removeRoute(entry.route);
      }
      await entry.route.completed.timeout(
        const Duration(seconds: 1),
        onTimeout: () {},
      );
    }
  } catch (_) {
    // Ignore detached navigator during teardown.
  } finally {
    _finishLoadingEntry(entry);
  }
  return null;
}

Future<Object?> _showSourceDialog(
  BuildContext context,
  Map<String, dynamic> message,
) async {
  final actions = message['actions'] as List? ?? const [];
  try {
    if (!context.mounted) return null;
    final index = await showAdaptiveDialog<int>(
      context: context,
      builder:
          (c) => AlertDialog.adaptive(
            title: Text('${message['title'] ?? ''}'),
            content: Text('${message['content'] ?? ''}'),
            actions: [
              for (var i = 0; i < actions.length; i++)
                TextButton(
                  onPressed: () => Navigator.pop(c, i),
                  child: Text('${actions[i]['text']}'),
                ),
            ],
          ),
    );
    if (index != null && index >= 0 && index < actions.length) {
      final callback = actions[index]['callback'];
      if (callback is JSInvokable) {
        await Future<dynamic>.value(callback([]));
      }
    }
  } finally {
    for (final action in actions) {
      if (action is Map) _freeJsCallback(action['callback']);
    }
  }
  return null;
}

Future<int?> _showSourceSelectDialog(
  BuildContext context,
  Map<String, dynamic> message,
) async {
  if (!context.mounted) return null;
  final title = '${message['title'] ?? ''}';
  final rawOptions = message['options'] as List? ?? const [];
  final options = [for (final item in rawOptions) '$item'];
  if (options.isEmpty) return null;
  final rawInitial = (message['initialIndex'] as num?)?.toInt();
  final initialIndex =
      rawInitial != null && rawInitial >= 0 && rawInitial < options.length
          ? rawInitial
          : null;
  if (usesAppleGlass) {
    return showCupertinoModalPopup<int>(
      context: context,
      builder:
          (sheetContext) => CupertinoActionSheet(
            title: title.isEmpty ? null : Text(title),
            actions: [
              for (var i = 0; i < options.length; i++)
                CupertinoActionSheetAction(
                  isDefaultAction: i == initialIndex,
                  onPressed: () => Navigator.pop(sheetContext, i),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          options[i],
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (i == initialIndex) ...[
                        const SizedBox(width: 6),
                        const Icon(CupertinoIcons.checkmark_alt, size: 18),
                      ],
                    ],
                  ),
                ),
            ],
            cancelButton: CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheetContext),
              child: Text(context.ui('取消')),
            ),
          ),
    );
  }
  return _showMaterialSelectSheet(
    context,
    title: title.isEmpty ? context.ui('请选择') : title,
    options: options,
    selectedIndex: initialIndex ?? -1,
  );
}

Widget? _buildSourceInputImage(Object? raw) {
  if (raw == null) return null;
  Uint8List? bytes;
  String? networkUrl;
  if (raw is Uint8List) {
    bytes = raw;
  } else if (raw is ByteBuffer) {
    bytes = raw.asUint8List();
  } else if (raw is List) {
    bytes = Uint8List.fromList([
      for (final item in raw)
        if (item is num) item.toInt(),
    ]);
  } else if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null && uri.scheme == 'data') {
        bytes = uri.data?.contentAsBytes();
      } else if (uri != null && {'http', 'https'}.contains(uri.scheme)) {
        networkUrl = trimmed;
      }
    }
  }
  if (bytes == null && networkUrl == null) return null;
  final imageWidget =
      bytes != null
          ? Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          )
          : Image.network(
            networkUrl!,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 160),
        child: imageWidget,
      ),
    ),
  );
}

Future<String?> _showSourceInputDialog(
  BuildContext context,
  Map<String, dynamic> message,
) async {
  final rawValidator = message['validator'];
  final validator = rawValidator is JSInvokable ? rawValidator : null;
  try {
    if (!context.mounted) return null;
    final title = '${message['title'] ?? ''}';
    final hint = '${message['hint'] ?? ''}';
    final imagePreview = _buildSourceInputImage(message['image']);
    if (usesAppleGlass) {
      return await showCupertinoDialog<String>(
        context: context,
        builder:
            (_) => _SourceInputDialog(
              title: title,
              hint: hint,
              imagePreview: imagePreview,
              validator: validator,
              apple: true,
            ),
      );
    }
    return await showDialog<String>(
      context: context,
      builder:
          (_) => _SourceInputDialog(
            title: title,
            hint: hint,
            imagePreview: imagePreview,
            validator: validator,
            apple: false,
          ),
    );
  } finally {
    validator?.free();
  }
}

class _SourceInputDialog extends StatefulWidget {
  const _SourceInputDialog({
    required this.title,
    required this.hint,
    required this.imagePreview,
    required this.validator,
    required this.apple,
  });

  final String title;
  final String hint;
  final Widget? imagePreview;
  final JSInvokable? validator;
  final bool apple;

  @override
  State<_SourceInputDialog> createState() => _SourceInputDialogState();
}

class _SourceInputDialogState extends State<_SourceInputDialog> {
  final _input = TextEditingController();
  String? _errorText;
  bool _validating = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_validating) return;
    final value = _input.text;
    final validator = widget.validator;
    if (validator != null) {
      setState(() {
        _validating = true;
        _errorText = null;
      });
      try {
        final result = await Future<dynamic>.value(validator([value]));
        if (!mounted) return;
        if (result is String && result.isNotEmpty) {
          setState(() {
            _validating = false;
            _errorText = result;
          });
          return;
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _validating = false;
          _errorText = '$e';
        });
        return;
      }
    }
    if (mounted) Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.apple) {
      return CupertinoAlertDialog(
        title: Text(widget.title),
        content: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.imagePreview != null) widget.imagePreview!,
              CupertinoTextField(
                controller: _input,
                placeholder: widget.hint.isEmpty ? null : widget.hint,
                enabled: !_validating,
                onSubmitted: (_) => unawaited(_submit()),
              ),
              if (_errorText != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _errorText!,
                    style: TextStyle(
                      fontSize: 12,
                      color: CupertinoColors.systemRed.resolveFrom(context),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: _validating ? null : () => Navigator.pop(context),
            child: Text(context.ui('取消')),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: _validating ? null : () => unawaited(_submit()),
            child: Text(context.ui('确定')),
          ),
        ],
      );
    }

    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.imagePreview != null) widget.imagePreview!,
          TextField(
            controller: _input,
            enabled: !_validating,
            decoration: InputDecoration(
              hintText: widget.hint.isEmpty ? null : widget.hint,
              errorText: _errorText,
            ),
            onSubmitted: (_) => unawaited(_submit()),
          ),
        ],
      ),
      actions: [
        AppButton.text(
          onPressed: _validating ? null : () => Navigator.pop(context),
          child: Text(context.ui('取消')),
        ),
        AppButton.filled(
          onPressed: _validating ? null : () => unawaited(_submit()),
          child: Text(context.ui('确定')),
        ),
      ],
    );
  }
}

Future<int?> _showMaterialSelectSheet(
  BuildContext context, {
  required String title,
  required List<String> options,
  required int selectedIndex,
}) {
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: usesMaterialYou,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final colors = theme.colorScheme;
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.68,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleLarge),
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
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: options.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final selected = i == selectedIndex;
                    return Material(
                      color:
                          selected
                              ? colors.secondaryContainer
                              : materialRaisedSurface(colors),
                      borderRadius: BorderRadius.circular(
                        materialControlRadius,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        selected: selected,
                        title: Text(
                          options[i],
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w400,
                            color:
                                selected
                                    ? colors.onSecondaryContainer
                                    : colors.onSurface,
                          ),
                        ),
                        trailing:
                            selected
                                ? Icon(
                                  Icons.check_rounded,
                                  color: colors.onSecondaryContainer,
                                )
                                : null,
                        onTap: () => Navigator.pop(sheetContext, i),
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

class ComicSourceManagerPage extends StatefulWidget {
  const ComicSourceManagerPage({
    super.key,
    this.registry,
    this.pickFile,
    this.fetch = fetchSourceImport,
    this.openSource,
  });

  final ComicSourceRegistry? registry;
  final Future<XFile?> Function()? pickFile;
  final Future<String> Function(Uri) fetch;
  final Future<OpenComicSource> Function(
    BuildContext context,
    ImportedComicSource source,
  )?
  openSource;

  @override
  State<ComicSourceManagerPage> createState() => _ComicSourceManagerPageState();
}

class _ComicSourceManagerPageState extends State<ComicSourceManagerPage> {
  ComicSourceRegistry get registry =>
      widget.registry ?? ComicSourceRegistry.instance;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    registry.addListener(_changed);
    unawaited(_load());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      await registry.ensureLoaded();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  void dispose() {
    registry.removeListener(_changed);
    super.dispose();
  }

  Future<void> _import() async {
    if (busy) return;
    final input = await chooseSourceImport(context, '导入漫画源');
    if (!mounted || busy || input == null) return;
    String? link;
    if (input == SourceImportInput.link) {
      link = await showSourceInput(
        context,
        '导入漫画源链接',
        'HTTPS JSON 或 JS 文件地址',
        url: true,
      );
      if (!mounted || link == null || link.trim().isEmpty) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final String text;
      if (link != null) {
        final uri = Uri.tryParse(link.trim());
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          throw const FormatException('请输入 HTTPS 书源文件链接');
        }
        text = await widget.fetch(uri);
        if (!mounted) return;
        final catalog = VeneraCatalogEntry.parse(uri, text);
        if (catalog != null) {
          await registry.ensureLoaded();
          if (!mounted) return;
          final count = await Navigator.of(context).push<int>(
            HorizontalCoverPageRoute<int>(
              builder:
                  (_) => ComicCatalogPage(
                    entries: catalog,
                    registry: registry,
                    fetch: widget.fetch,
                  ),
            ),
          );
          if (mounted && count != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(context.uiFormat('已导入 {0} 个漫画源', [count])),
              ),
            );
          }
          return;
        }
      } else {
        final file =
            await (widget.pickFile?.call() ??
                openFile(
                  acceptedTypeGroups: [
                    XTypeGroup(
                      label: context.ui('漫画源'),
                      extensions: ['js', 'json'],
                      uniformTypeIdentifiers: [
                        'public.javascript',
                        'public.json',
                        'public.text',
                      ],
                    ),
                  ],
                ));
        if (file == null || !mounted) return;
        if (await file.length() > 2 * 1024 * 1024) {
          throw const FormatException('文件超过 2 MiB');
        }
        text = utf8
            .decode(await file.readAsBytes(), allowMalformed: false)
            .replaceFirst('\uFEFF', '');
      }
      if (!mounted) return;
      final result = await registry.importSources(
        text,
        onUi: (m) => _handleSourceUi(context, m),
      );
      if (!mounted) return;
      final feedback = _importFeedback(result);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(feedback)));
    } catch (e) {
      if (mounted) {
        final message = e is FormatException ? context.ui(e.message) : '$e';
        setState(() => error = context.uiField('导入失败', message));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _importFeedback(CombinedSourceImportResult result) {
    final comics = result.comics;
    final novels = result.novels;
    if (comics.isEmpty && novels <= 0) {
      throw const FormatException('未导入任何有效书源');
    }
    final names = comics.map((s) => s.name).join('、');
    if (comics.isNotEmpty && novels > 0) {
      return context.uiFormat('已导入 {0} 个漫画源（{1}）与 {2} 个小说源', [
        comics.length,
        names,
        novels,
      ]);
    }
    if (comics.isNotEmpty) {
      return context.uiFormat('已导入 {0} 个漫画源：{1}', [comics.length, names]);
    }
    return context.uiFormat('已导入 {0} 个小说源', [novels]);
  }

  Future<void> _confirmRemove(ImportedComicSource source) async {
    if (busy || !mounted) return;
    final confirmed = await _showConfirmRemoveDialog(context, source.name);
    if (confirmed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await registry.remove(source);
      final stale = _openedSources[source.identity];
      if (stale != null && stale.entry.digest == source.digest) {
        _openedSources.remove(source.identity);
        _invalidateAndRetireSource(source.identity, stale);
      }
      _clearRemovedComicSourceSelection(source.identity);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.uiFormat('已移除「{0}」，书架与阅读历史已保留', [source.name]),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = context.uiField('移除失败', e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _settings(ImportedComicSource source) async {
    if (busy || !mounted || ModalRoute.of(context)?.isCurrent == false) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final open = widget.openSource ?? openImportedComicSource;
      final opened = await open(context, source);
      if (!mounted) return;
      await Navigator.of(context).push(
        HorizontalCoverPageRoute<void>(
          builder:
              (_) => ImportedComicSourceSettingsPage(
                source: opened,
                registry: registry,
              ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final colors = Theme.of(context).colorScheme;
    final entries = registry.entries;

    final content = LeftAlignedScrollView(
      phoneInset: apple ? 16 : (usesMaterialYou ? 20 : 16),
      tabletInset: 32,
      bottomInset: 28,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: TextStyle(color: colors.error)),
            ),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: CenteredLoadingIndicator(),
            ),
          if (apple) ...[
            IosSettingsSection(
              key: const ValueKey('comic-source-import-section'),
              title: context.ui('导入'),
              rows: [
                IosSettingsRow(
                  key: const ValueKey('comic-source-import'),
                  icon: CupertinoIcons.add,
                  title: context.ui('导入漫画源'),
                  onTap: busy ? null : _import,
                ),
              ],
            ),
            if (entries.isNotEmpty)
              IosSettingsSection(
                key: const ValueKey('comic-source-list-section'),
                title: context.ui('已导入漫画源'),
                rows: [
                  for (final source in entries)
                    IosSettingsRow(
                      key: ValueKey('comic-source-row-${source.identity}'),
                      icon: CupertinoIcons.book,
                      title: source.name,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CupertinoButton(
                            key: ValueKey(
                              'remove-comic-source-${source.identity}',
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minSize: 32,
                            onPressed:
                                busy ? null : () => _confirmRemove(source),
                            child: Icon(
                              CupertinoIcons.trash,
                              size: 19,
                              color: colors.error,
                            ),
                          ),
                          const CupertinoListTileChevron(),
                        ],
                      ),
                      onTap: busy ? null : () => _settings(source),
                    ),
                ],
              ),
          ] else ...[
            MaterialSettingsSection(
              key: const ValueKey('comic-source-import-section'),
              title: context.ui('导入'),
              rows: [
                MaterialSettingsRow(
                  key: const ValueKey('comic-source-import'),
                  icon: Icons.library_add_outlined,
                  title: context.ui('导入漫画源'),
                  onTap: busy ? null : _import,
                ),
              ],
            ),
            if (entries.isNotEmpty)
              MaterialSettingsSection(
                key: const ValueKey('comic-source-list-section'),
                title: context.ui('已导入漫画源'),
                rows: [
                  for (final source in entries)
                    MaterialSettingsRow(
                      key: ValueKey('comic-source-row-${source.identity}'),
                      icon: Icons.menu_book_outlined,
                      title: source.name,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: ValueKey(
                              'remove-comic-source-${source.identity}',
                            ),
                            tooltip: context.ui('移除漫画源'),
                            onPressed:
                                busy ? null : () => _confirmRemove(source),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: colors.error,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                      onTap: busy ? null : () => _settings(source),
                    ),
                ],
              ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
            child: Text(
              context.ui(
                '支持从本地文件或链接导入 Venera 脚本与 Pixiv JSON。输入 Venera 列表链接后可勾选漫画源。移除漫画源会保留书架收藏与阅读历史。',
              ),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
    final appBar = settingsAppBar(context, context.ui('漫画源'));
    return apple
        ? IosTopBarScaffold(appBar: appBar, body: content)
        : Scaffold(appBar: appBar, body: content);
  }
}

Future<bool?> _showConfirmRemoveDialog(BuildContext context, String name) {
  final content = Text(
    context.uiFormat('移除「{0}」后，仍保留此漫画源的书架收藏与阅读历史；重新导入后可继续使用。', [name]),
  );
  if (usesAppleGlass) {
    return showCupertinoDialog<bool>(
      context: context,
      builder:
          (dialogContext) => CupertinoAlertDialog(
            title: Text(context.ui('移除漫画源')),
            content: content,
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(context.ui('取消')),
              ),
              CupertinoDialogAction(
                isDestructiveAction: true,
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(context.ui('移除')),
              ),
            ],
          ),
    );
  }
  return showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(context.ui('移除漫画源')),
          content: content,
          actions: [
            AppButton.text(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.ui('取消')),
            ),
            AppButton.filled(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.ui('移除')),
            ),
          ],
        ),
  );
}

class ImportedComicSourceSettingsPage extends StatefulWidget {
  const ImportedComicSourceSettingsPage({
    super.key,
    required this.source,
    this.registry,
    this.onOpenSource,
    this.verificationWebViewFactory,
    this.onConfirmVerificationSession,
  });

  final OpenComicSource source;
  final ComicSourceRegistry? registry;
  final Future<void> Function(BuildContext context, String value)? onOpenSource;
  final WenkuWebView Function()? verificationWebViewFactory;
  final Future<bool> Function(SourceAccessIssue issue, WenkuWebView web)?
  onConfirmVerificationSession;

  @override
  State<ImportedComicSourceSettingsPage> createState() =>
      _ImportedComicSourceSettingsPageState();
}

class _ImportedComicSourceSettingsPageState
    extends State<ImportedComicSourceSettingsPage> {
  String? error;
  bool busy = false;

  ComicSourceRegistry get _registry =>
      widget.registry ?? ComicSourceRegistry.instance;

  Future<void> _run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _login() async {
    if (busy || !mounted) return;
    final user = TextEditingController();
    final password = TextEditingController();
    try {
      final bool? ok;
      if (usesAppleGlass) {
        ok = await showCupertinoDialog<bool>(
          context: context,
          builder:
              (dialogContext) => CupertinoAlertDialog(
                title: Text(context.ui('登录账号')),
                content: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CupertinoTextField(
                        controller: user,
                        placeholder: context.ui('账号'),
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 8),
                      CupertinoTextField(
                        controller: password,
                        placeholder: context.ui('密码'),
                        obscureText: true,
                      ),
                    ],
                  ),
                ),
                actions: [
                  CupertinoDialogAction(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: Text(context.ui('取消')),
                  ),
                  CupertinoDialogAction(
                    isDefaultAction: true,
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: Text(context.ui('登录')),
                  ),
                ],
              ),
        );
      } else {
        ok = await showDialog<bool>(
          context: context,
          builder:
              (dialogContext) => AlertDialog(
                title: Text(context.ui('登录账号')),
                content: SizedBox(
                  width: 340,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: user,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: context.ui('账号'),
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: password,
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => Navigator.pop(dialogContext, true),
                        decoration: InputDecoration(
                          labelText: context.ui('密码'),
                          prefixIcon: Icon(Icons.lock_outline_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  AppButton.text(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: Text(context.ui('取消')),
                  ),
                  AppButton.filled(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: Text(context.ui('登录')),
                  ),
                ],
              ),
        );
      }
      if (ok == true && mounted) {
        final username = user.text;
        final pass = password.text;
        await _run(
          () => widget.source.repository.account.loginWithPassword(
            username: username,
            password: pass,
          ),
        );
      }
    } finally {
      user.dispose();
      password.dispose();
    }
  }

  String _optionLabel(dynamic option) =>
      option is Map
          ? '${option['text'] ?? option['label'] ?? option['value'] ?? ''}'
          : '$option';

  dynamic _optionValue(dynamic option) =>
      option is Map ? option['value'] : option;

  Future<void> _pickMaterialOption({
    required String title,
    required String settingKey,
    required List<dynamic> options,
    required int selectedIndex,
  }) async {
    if (busy || widget.source.runtime == null || options.isEmpty) return;
    final picked = await _showMaterialSelectSheet(
      context,
      title: title,
      options: [for (final option in options) _optionLabel(option)],
      selectedIndex: selectedIndex,
    );
    if (picked != null && picked >= 0 && picked < options.length && mounted) {
      await _run(
        () => widget.source.runtime!.updateSetting(
          settingKey,
          _optionValue(options[picked]),
        ),
      );
    }
  }

  Future<void> _openInDiscovery() async {
    if (busy || !mounted) return;
    await _run(() async {
      final select = widget.onOpenSource ?? selectDiscoverySourceEntry;
      await select(context, 'comics:${widget.source.entry.identity}');
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        Navigator.maybePop(context);
      }
    });
  }

  Future<void> _removeSource() async {
    if (busy || !mounted) return;
    final confirmed = await _showConfirmRemoveDialog(
      context,
      widget.source.entry.name,
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await _registry.remove(widget.source.entry);
      final stale = _openedSources[widget.source.entry.identity];
      if (stale != null && stale.entry.digest == widget.source.entry.digest) {
        _openedSources.remove(widget.source.entry.identity);
        _invalidateAndRetireSource(widget.source.entry.identity, stale);
      }
      _clearRemovedComicSourceSelection(widget.source.entry.identity);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.uiFormat('已移除「{0}」，书架与阅读历史已保留', [
                widget.source.entry.name,
              ]),
            ),
          ),
        );
        Navigator.maybePop(context);
      }
    });
  }

  SourceAccessIssue? _pixivLastAccessIssue(Object api) =>
      api is PixivComicApi ? api.lastAccessIssue : null;

  Future<void> _verifyPixivSource() async {
    if (busy || !mounted) return;
    final repo = widget.source.repository;
    final fallbackTarget =
        Uri.https('www.pixiv.net', '/ajax/search/illustrations/漫画', const {
          'lang': 'zh',
          'word': '漫画',
          'p': '1',
          'type': 'manga',
          'mode': 'safe',
          's_mode': 's_tag_full',
        });
    final issue =
        _pixivLastAccessIssue(repo.api) ??
        SourceAccessIssue(
          kind: SourceAccessKind.loginRequired,
          sourceId: repo.config.site.id,
          sourceRevision: repo.config.sourceRevision,
          accountGeneration: repo.account.generation,
          resource: SourceAccessResource.other,
          target: fallbackTarget,
          verificationUri: Uri.parse('https://www.pixiv.net/'),
          expectedContent: SourceExpectedContent.json,
          requestHeaders: const {
            'User-Agent': 'Mozilla/5.0',
            'Referer': 'https://www.pixiv.net/',
            'Accept': 'application/json',
          },
          message: context.ui('请在原站完成验证或登录，确认后将复核接口返回的可读 JSON 状态。'),
        );
    final confirmed = await Navigator.of(context).push<bool>(
      HorizontalCoverPageRoute<bool>(
        fullscreenDialog: true,
        builder:
            (_) => SourceAccessVerificationPage(
              issue: issue,
              sessionAuthority:
                  ComicWorkspaceController.instance.sessionAuthority,
              webViewFactory: widget.verificationWebViewFactory,
              onConfirmSession: widget.onConfirmVerificationSession,
              isStillValid:
                  (checked) =>
                      mounted &&
                      checked.accountGeneration == repo.account.generation,
            ),
      ),
    );
    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.ui('已完成原站验证'))));
    }
  }

  Widget _buildSettingRow(
    BuildContext context, {
    required String keyName,
    required Map config,
    required dynamic value,
    required bool apple,
  }) {
    final rt = widget.source.runtime;
    final title = '${config['title'] ?? keyName}';
    final type = '${config['type'] ?? ''}';

    if (type == 'switch') {
      final checked = value == true;
      Future<void> toggle(bool next) =>
          _run(() => rt!.updateSetting(keyName, next));
      final switchControl = AppSwitch(
        key: ValueKey('comic-source-setting-switch-$keyName'),
        value: checked,
        onChanged: busy || rt == null ? null : (v) => unawaited(toggle(v)),
      );
      return apple
          ? IosSettingsRow(
            key: ValueKey('comic-source-setting-$keyName'),
            icon: CupertinoIcons.slider_horizontal_3,
            title: title,
            trailing: switchControl,
            onTap:
                busy || rt == null ? null : () => unawaited(toggle(!checked)),
          )
          : MaterialSettingsRow(
            key: ValueKey('comic-source-setting-$keyName'),
            icon: Icons.tune_rounded,
            title: title,
            trailing: switchControl,
            onTap:
                busy || rt == null ? null : () => unawaited(toggle(!checked)),
          );
    }

    if (type == 'callback') {
      void invoke() =>
          unawaited(_run(() => rt!.call('settings.$keyName.callback')));
      return apple
          ? IosSettingsRow(
            key: ValueKey('comic-source-setting-$keyName'),
            icon: CupertinoIcons.bolt,
            title: title,
            trailing: const CupertinoListTileChevron(),
            onTap: busy || rt == null ? null : invoke,
          )
          : MaterialSettingsRow(
            key: ValueKey('comic-source-setting-$keyName'),
            icon: Icons.play_circle_outline_rounded,
            title: title,
            onTap: busy || rt == null ? null : invoke,
          );
    }

    final options = config['options'] as List? ?? const [];
    var selectedIndex = -1;
    for (var i = 0; i < options.length; i++) {
      final optionValue = _optionValue(options[i]);
      if (optionValue == value || '$optionValue' == '$value') {
        selectedIndex = i;
        break;
      }
    }
    final displayValue =
        selectedIndex >= 0
            ? _optionLabel(options[selectedIndex])
            : (value == null ? '' : '$value');

    if (apple) {
      return LayoutBuilder(
        key: ValueKey('comic-source-setting-$keyName'),
        builder:
            (context, constraints) => IosSettingsRow(
              icon: CupertinoIcons.list_bullet,
              title: title,
              trailing: AppleGlassMenu(
                key: ValueKey('comic-source-setting-menu-$keyName'),
                label: displayValue.isEmpty ? context.ui('选择') : displayValue,
                selected: selectedIndex >= 0 ? '$selectedIndex' : null,
                width: math.min(200.0, constraints.maxWidth * 0.47),
                textOnly: true,
                items: [
                  for (var i = 0; i < options.length; i++)
                    {'label': _optionLabel(options[i]), 'value': '$i'},
                ],
                onSelect: (picked) {
                  final idx = int.tryParse(picked);
                  if (idx != null &&
                      idx >= 0 &&
                      idx < options.length &&
                      !busy &&
                      rt != null) {
                    unawaited(
                      _run(
                        () => rt.updateSetting(
                          keyName,
                          _optionValue(options[idx]),
                        ),
                      ),
                    );
                  }
                },
              ),
            ),
      );
    }

    return MaterialSettingsRow(
      key: ValueKey('comic-source-setting-$keyName'),
      icon: Icons.tune_rounded,
      title: title,
      value: displayValue.isEmpty ? null : displayValue,
      valueColor: Theme.of(context).colorScheme.primary,
      trailing: const Icon(Icons.unfold_more_rounded),
      onTap:
          busy || rt == null || options.isEmpty
              ? null
              : () => unawaited(
                _pickMaterialOption(
                  title: title,
                  settingKey: keyName,
                  options: options,
                  selectedIndex: selectedIndex,
                ),
              ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final colors = Theme.of(context).colorScheme;
    final source = widget.source;
    final rt = source.runtime;
    final settings = (source.metadata['settings'] as Map?) ?? const {};
    final saved = rt?.data['settings'] as Map?;
    final hasAccount = rt != null && source.metadata['account'] == true;
    final isPixiv =
        source.entry.kind == 'pixiv' || source.repository.api is PixivComicApi;
    final loggedIn = source.repository.account.isLoggedIn;

    final actionRows = <Widget>[
      apple
          ? IosSettingsRow(
            key: const ValueKey('comic-source-open-discovery'),
            icon: CupertinoIcons.compass,
            title: context.ui('在发现页打开此漫画源'),
            onTap: busy ? null : _openInDiscovery,
          )
          : MaterialSettingsRow(
            key: const ValueKey('comic-source-open-discovery'),
            icon: Icons.explore_outlined,
            title: context.ui('在发现页打开此漫画源'),
            onTap: busy ? null : _openInDiscovery,
          ),
      if (isPixiv)
        apple
            ? IosSettingsRow(
              key: const ValueKey('comic-source-pixiv-verify'),
              icon: CupertinoIcons.checkmark_shield,
              title: context.ui('原站验证'),
              onTap: busy ? null : () => unawaited(_verifyPixivSource()),
            )
            : MaterialSettingsRow(
              key: const ValueKey('comic-source-pixiv-verify'),
              icon: Icons.verified_user_outlined,
              title: context.ui('原站验证'),
              onTap: busy ? null : () => unawaited(_verifyPixivSource()),
            ),
      if (hasAccount)
        apple
            ? IosSettingsRow(
              key: const ValueKey('comic-source-account-row'),
              icon: CupertinoIcons.person_crop_circle,
              title: loggedIn ? context.ui('退出账号') : context.ui('登录账号'),
              onTap:
                  busy
                      ? null
                      : () => unawaited(
                        loggedIn
                            ? _run(source.repository.account.logout)
                            : _login(),
                      ),
            )
            : MaterialSettingsRow(
              key: const ValueKey('comic-source-account-row'),
              icon: Icons.manage_accounts_outlined,
              title: loggedIn ? context.ui('退出账号') : context.ui('登录账号'),
              onTap:
                  busy
                      ? null
                      : () => unawaited(
                        loggedIn
                            ? _run(source.repository.account.logout)
                            : _login(),
                      ),
            ),
    ];

    final settingRows = <Widget>[
      for (final entry in settings.entries)
        if (entry.value is Map)
          _buildSettingRow(
            context,
            keyName: '${entry.key}',
            config: entry.value as Map,
            value:
                saved != null && saved.containsKey('${entry.key}')
                    ? saved['${entry.key}']
                    : (entry.value as Map)['default'],
            apple: apple,
          ),
    ];

    final removeRow =
        apple
            ? IosSettingsRow(
              key: const ValueKey('comic-source-remove-button'),
              icon: CupertinoIcons.trash,
              iconColor: colors.error,
              title: context.ui('移除此漫画源'),
              description: context.ui('保留书架收藏与阅读历史'),
              trailing: null,
              onTap: busy ? null : _removeSource,
            )
            : MaterialSettingsRow(
              key: const ValueKey('comic-source-remove-button'),
              icon: Icons.delete_outline_rounded,
              iconColor: colors.error,
              title: context.ui('移除此漫画源'),
              description: context.ui('保留书架收藏与阅读历史'),
              trailing: null,
              onTap: busy ? null : _removeSource,
            );
    final compatibilityNote =
        '${source.metadata['compatibilityNote'] ?? ''}'.trim();

    final body = LeftAlignedScrollView(
      phoneInset: apple ? 16 : (usesMaterialYou ? 20 : 16),
      tabletInset: 32,
      bottomInset: 28,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: TextStyle(color: colors.error)),
            ),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: CenteredLoadingIndicator(),
            ),
          if (apple) ...[
            IosSettingsSection(title: context.ui('使用与账号'), rows: actionRows),
            if (settingRows.isNotEmpty)
              IosSettingsSection(title: context.ui('源设置'), rows: settingRows),
            IosSettingsSection(title: context.ui('管理'), rows: [removeRow]),
          ] else ...[
            MaterialSettingsSection(
              title: context.ui('使用与账号'),
              rows: actionRows,
            ),
            if (settingRows.isNotEmpty)
              MaterialSettingsSection(
                title: context.ui('源设置'),
                rows: settingRows,
              ),
            MaterialSettingsSection(title: context.ui('管理'), rows: [removeRow]),
          ],
          if (compatibilityNote.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
              child: Text(
                compatibilityNote,
                key: const ValueKey('comic-source-compatibility-note'),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
    final appBar = settingsAppBar(context, source.entry.name);
    return apple
        ? IosTopBarScaffold(appBar: appBar, body: body)
        : Scaffold(appBar: appBar, body: body);
  }
}
