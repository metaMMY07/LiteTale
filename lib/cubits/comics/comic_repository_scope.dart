import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/source_access_recovery.dart';

enum ComicReaderMode {
  verticalStrip('纵向条漫'),
  singlePageLtr('单页左→右'),
  singlePageRtl('单页右→左');

  const ComicReaderMode(this.label);
  final String label;
}

class ComicReaderSettings {
  const ComicReaderSettings({
    this.mode = ComicReaderMode.verticalStrip,
    this.reverseCatalog = false,
    this.keepScreenOn = false,
  });

  final ComicReaderMode mode;
  final bool reverseCatalog;
  final bool keepScreenOn;

  ComicReaderSettings copyWith({
    ComicReaderMode? mode,
    bool? reverseCatalog,
    bool? keepScreenOn,
  }) => ComicReaderSettings(
    mode: mode ?? this.mode,
    reverseCatalog: reverseCatalog ?? this.reverseCatalog,
    keepScreenOn: keepScreenOn ?? this.keepScreenOn,
  );
}

/// Shared coordinator for the CopyManga feature slice.
///
/// Allows tests to inject an in-memory [ComicRepository] while production lazily
/// opens the real platform-backed [ComicRepository.open] on first comic entry.
class ComicWorkspaceController {
  ComicWorkspaceController._();
  static final ComicWorkspaceController instance = ComicWorkspaceController._();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final ValueNotifier<bool> comicModeActive = ValueNotifier<bool>(false);
  final ValueNotifier<int> libraryRevision = ValueNotifier<int>(0);
  final ValueNotifier<ComicReaderSettings> readerSettings =
      ValueNotifier<ComicReaderSettings>(const ComicReaderSettings());

  final SourceSessionAuthority sessionAuthority = SourceSessionAuthority();
  ComicRepository? _repository;
  Future<ComicRepository>? _opening;
  Future<void>? _loadingSettings;
  bool _settingsLoaded = false;
  bool Function(SourceAccessIssue issue)? _customValidity;

  ComicRepository? get repositoryIfOpen => _repository;

  Future<File> _settingsFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/litetale_comics/reader_settings.json');
  }

  Future<void> ensureSettingsLoaded() {
    if (_settingsLoaded) return Future<void>.value();
    return _loadingSettings ??= _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final file = await _settingsFile();
      if (await file.exists()) {
        final raw = jsonDecode(await file.readAsString());
        if (raw is Map<String, dynamic>) {
          final modeName = raw['mode']?.toString();
          var mode = readerSettings.value.mode;
          if (modeName != null) {
            for (final item in ComicReaderMode.values) {
              if (item.name == modeName) {
                mode = item;
                break;
              }
            }
          }
          final reverse =
              raw['reverseCatalog'] is bool
                  ? raw['reverseCatalog'] as bool
                  : readerSettings.value.reverseCatalog;
          final keepScreen =
              raw['keepScreenOn'] is bool
                  ? raw['keepScreenOn'] as bool
                  : readerSettings.value.keepScreenOn;
          readerSettings.value = ComicReaderSettings(
            mode: mode,
            reverseCatalog: reverse,
            keepScreenOn: keepScreen,
          );
        }
      }
      _settingsLoaded = true;
    } catch (_) {
      // Keep in-memory defaults when app support storage is unavailable (e.g. unit tests).
    } finally {
      _loadingSettings = null;
    }
  }

  Future<ComicRepository> ensureRepository() {
    unawaited(ensureSettingsLoaded());
    final existing = _repository;
    if (existing != null) return Future<ComicRepository>.value(existing);
    return _opening ??= _openDefault();
  }

  Future<ComicRepository> _openDefault() async {
    final transport = ComicHttpTransport(
      sessionAuthority: sessionAuthority,
      sessionScope:
          () => SourceSessionScope(
            sourceId: ComicSite.copy.id,
            sourceRevision: 0,
            accountGeneration: _repository?.account.generation ?? 0,
          ),
    );
    final presenter = NavigatorSourceVerificationPresenter(
      navigatorKey: navigatorKey,
      sessionAuthority: sessionAuthority,
      isStillValid: (issue) {
        if (_customValidity?.call(issue) == false) return false;
        final repo = _repository;
        if (repo == null) return true;
        return issue.accountGeneration == repo.account.generation;
      },
    );
    final repo = await ComicRepository.open(
      transport: transport,
      verification: SourceVerificationBroker(
        presenter: presenter,
        sessionAuthority: sessionAuthority,
      ),
    );
    _repository = repo;
    libraryRevision.value++;
    return repo;
  }

  /// Replaces the shared repository for isolated UI/integration tests.
  void attachRepository(
    ComicRepository repository, {
    bool attachDefaultPresenter = true,
    bool Function(SourceAccessIssue issue)? isStillValid,
  }) {
    _opening = null;
    _repository = repository;
    _customValidity = isStillValid;
    if (attachDefaultPresenter && repository.verification.presenter == null) {
      repository.verification.presenter = NavigatorSourceVerificationPresenter(
        navigatorKey: navigatorKey,
        isStillValid: (issue) {
          if (_customValidity?.call(issue) == false) return false;
          return issue.accountGeneration == repository.account.generation;
        },
      );
    }
    libraryRevision.value++;
  }

  void notifyLibraryChanged() {
    libraryRevision.value++;
  }

  /// Invalidates active verification prompts and cached browser session grants
  /// for CopyManga when account authentication or scope changes.
  void invalidateCopySession() {
    sessionAuthority.invalidateSource(ComicSite.copy.id);
    _repository?.verification.cancelAll();
  }

  void setComicMode(bool active) {
    if (comicModeActive.value == active) return;
    comicModeActive.value = active;
  }

  void updateReaderSettings(ComicReaderSettings next) {
    readerSettings.value = next;
    _settingsLoaded = true;
    unawaited(_persistSettings(next));
  }

  Future<void> _persistSettings(ComicReaderSettings next) async {
    try {
      final file = await _settingsFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'mode': next.mode.name,
          'reverseCatalog': next.reverseCatalog,
          'keepScreenOn': next.keepScreenOn,
        }),
      );
    } catch (_) {
      // Ignore storage errors in isolated widget tests without path_provider.
    }
  }

  Future<void> clearCaches() async {
    final repo = _repository;
    if (repo == null) return;
    repo.images.clear();
    notifyLibraryChanged();
  }

  Future<void> dispose() async {
    final repo = _repository;
    _repository = null;
    _opening = null;
    sessionAuthority.clear();
    if (repo != null) await repo.close();
  }
}

/// Renders [builder] immediately when the shared [ComicRepository] is already
/// available, or opens it lazily while keeping loading and error states local.
class ComicRepositoryBuilder extends StatefulWidget {
  const ComicRepositoryBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, ComicRepository repository)
  builder;

  @override
  State<ComicRepositoryBuilder> createState() => _ComicRepositoryBuilderState();
}

class _ComicRepositoryBuilderState extends State<ComicRepositoryBuilder> {
  Future<ComicRepository>? _future;

  void _ensureFuture() {
    final controller = ComicWorkspaceController.instance;
    if (controller.repositoryIfOpen == null) {
      _future ??= controller.ensureRepository();
    }
  }

  @override
  void initState() {
    super.initState();
    _ensureFuture();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ComicWorkspaceController.instance;
    final openRepo = controller.repositoryIfOpen;
    if (openRepo != null) {
      return widget.builder(context, openRepo);
    }
    _ensureFuture();
    return FutureBuilder<ComicRepository>(
      future: _future,
      builder: (context, snapshot) {
        final repo = snapshot.data ?? controller.repositoryIfOpen;
        if (repo != null) {
          return widget.builder(context, repo);
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('拷贝漫画初始化失败：${snapshot.error}'),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    onPressed: () {
                      setState(() {
                        _future = controller.ensureRepository();
                      });
                    },
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          );
        }
        return const Center(child: CenteredLoadingIndicator());
      },
    );
  }
}
