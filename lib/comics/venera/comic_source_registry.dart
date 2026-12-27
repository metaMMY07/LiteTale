import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/comics/data/comic_api.dart';
import 'package:wild/services/source_cache_store.dart';
import 'venera_runtime.dart';
import 'venera_comic_api.dart';
import 'pixiv_comic_api.dart';
import 'venera_account_service.dart';
import 'browser_comic_account_service.dart';
import 'source_compatibility.dart';
import 'package:wild/sources/rule_source_registry.dart';
import 'package:wild/sources/rules/rule_source.dart';
import 'package:wild/comics/network/comic_cover_provider.dart';

class CombinedSourceImportResult {
  const CombinedSourceImportResult({
    required this.comics,
    required this.novels,
  });
  final List<ImportedComicSource> comics;
  final int novels;
}

class ImportedComicSource {
  const ImportedComicSource({
    required this.key,
    required this.name,
    required this.version,
    required this.kind,
    required this.digest,
  });
  final String key, name, version, kind, digest;
  String get identity => '${kind}_$key';
  Map<String, dynamic> toJson() => {
    'key': key,
    'name': name,
    'version': version,
    'kind': kind,
    'digest': digest,
  };
  factory ImportedComicSource.fromJson(Map m) => ImportedComicSource(
    key: '${m['key']}',
    name: '${m['name']}',
    version: '${m['version']}',
    kind: '${m['kind']}',
    digest: '${m['digest']}',
  );
}

class OpenComicSource {
  OpenComicSource(
    this.entry,
    this.repository, {
    this.runtime,
    this.metadata = const {},
    this.onClosed,
  });
  final ImportedComicSource entry;
  final ComicRepository repository;
  final VeneraRuntime? runtime;
  final Map<String, dynamic> metadata;
  final void Function()? onClosed;
  Future<void> close() async {
    await repository.close();
    await runtime?.close();
    onClosed?.call();
  }

  Future<void> retire() => repository.retire(
    afterClose: () async {
      await runtime?.close();
      onClosed?.call();
    },
  );
}

/// Imports only after parsing succeeds, with atomic index replacement and
/// source-specific secure state. Importing never invokes source init/network.
class ComicSourceRegistry extends ChangeNotifier {
  ComicSourceRegistry({
    Directory? directory,
    FlutterSecureStorage? secure,
    RuleSourceRegistry? novelRegistry,
  }) : _directory = directory,
       _secure = secure ?? const FlutterSecureStorage(),
       _novelRegistry = novelRegistry ?? RuleSourceRegistry.instance;
  static final instance = ComicSourceRegistry();
  Directory? _directory;
  final FlutterSecureStorage _secure;
  final RuleSourceRegistry _novelRegistry;
  final _entries = <ImportedComicSource>[];
  Future<void>? _loading;
  bool _loaded = false;
  bool _disposed = false;
  int _tmpSequence = 0;
  Future<void> _writes = Future.value();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
  List<ImportedComicSource> get entries => List.unmodifiable(_entries);
  Future<Directory> get directory async =>
      _directory ??= Directory(
        '${(await getApplicationSupportDirectory()).path}/litetale_comics/sources',
      );
  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final file = File('${(await directory).path}/index.json');
      if (await file.exists()) {
        final values = jsonDecode(await file.readAsString());
        if (values is! List) throw const FormatException('漫画源索引格式错误');
        final parsed = <ImportedComicSource>[];
        for (final value in values.whereType<Map>()) {
          final entry = ImportedComicSource.fromJson(value);
          if (_validKey(entry.key) &&
              {'venera', 'pixiv'}.contains(entry.kind) &&
              !parsed.any((e) => e.identity == entry.identity)) {
            parsed.add(entry);
          }
        }
        _entries
          ..clear()
          ..addAll(parsed);
        if (parsed.isNotEmpty) _notify();
      }
      _loaded = true;
    } finally {
      _loading = null;
    }
  }

  bool _validKey(String key) => RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(key);
  String _secretKey(ImportedComicSource e) =>
      'litetale.comic.source.${e.identity}.state.v1';

  /// One file may contain both kinds of source. Counts are returned only after
  /// the corresponding registries have actually persisted their entries.
  Future<CombinedSourceImportResult> importSources(
    String content, {
    VeneraUiHandler? onUi,
  }) async {
    if (utf8.encode(content).length > 2 * 1024 * 1024) {
      throw const FormatException('书源文件超过 2 MiB');
    }
    final trimmed = content.trimLeft().replaceFirst('\uFEFF', '');
    if (!trimmed.startsWith('[') && !trimmed.startsWith('{')) {
      return CombinedSourceImportResult(
        comics: await importText(content, onUi: onUi),
        novels: 0,
      );
    }
    final decoded = jsonDecode(trimmed);
    final values = decoded is List ? decoded : [decoded];
    final novels = <RuleSourceDefinition>[];
    var hasComic = false;
    for (final value in values.whereType<Map>()) {
      final uri = Uri.tryParse('${value['bookSourceUrl']}');
      if (uri?.scheme != 'https' ||
          uri?.host != 'www.pixiv.net' ||
          uri?.userInfo.isNotEmpty == true) {
        continue;
      }
      if ('${value['bookSourceType']}' == '2') hasComic = true;
      if ('${value['bookSourceType'] ?? 0}' == '0') {
        novels.add(
          RuleSourceDefinition.fromLegadoJson(Map<String, dynamic>.from(value)),
        );
      }
    }
    if (!hasComic && novels.isEmpty) {
      throw const FormatException('JSON 中没有支持的 Pixiv 小说或漫画源');
    }
    // Validate novel definitions before writing either registry.
    if (novels.map((v) => v.id).toSet().length != novels.length) {
      throw const FormatException('文件包含重复的 Pixiv 小说源');
    }
    if (novels.isNotEmpty) {
      await _novelRegistry.load();
    }
    final comics =
        hasComic
            ? await importText(trimmed, onUi: onUi)
            : <ImportedComicSource>[];
    try {
      if (novels.isNotEmpty) {
        await _novelRegistry.install(novels, replace: true);
      }
    } catch (_) {
      if (comics.isNotEmpty) {
        throw StateError('漫画源已保存，小说源保存失败，请重新导入文件。');
      }
      rethrow;
    }
    return CombinedSourceImportResult(comics: comics, novels: novels.length);
  }

  Future<List<ImportedComicSource>> importText(
    String content, {
    VeneraUiHandler? onUi,
    String? expectedVeneraKey,
  }) async {
    await ensureLoaded();
    if (utf8.encode(content).length > 2 * 1024 * 1024) {
      throw const FormatException('漫画源文件超过 2 MiB');
    }
    final parsed = <ImportedComicSource>[];
    final trimmed = content.trimLeft().replaceFirst('\uFEFF', '');
    if (trimmed.startsWith('[') || trimmed.startsWith('{')) {
      final value = jsonDecode(trimmed);
      final rules = value is List ? value : [value];
      for (final raw in rules.whereType<Map>()) {
        // This attachment is a Legado bundle, not a Venera JS source. Its
        // Pixiv manga entry uses the native Pixiv API adapter; novel entries
        // are not silently converted into comic sources or executed as JS.
        final uri = Uri.tryParse('${raw['bookSourceUrl']}');
        if ('${raw['bookSourceType']}' == '2' &&
            uri?.scheme == 'https' &&
            uri?.host == 'www.pixiv.net' &&
            uri?.userInfo.isNotEmpty != true) {
          parsed.add(
            ImportedComicSource(
              key: 'manga',
              name: '${raw['bookSourceName'] ?? 'Pixiv 漫画'}',
              version: '${raw['lastUpdateTime'] ?? ''}',
              kind: 'pixiv',
              digest: sha256.convert(utf8.encode(content)).toString(),
            ),
          );
        }
      }
      if (parsed.isEmpty) {
        throw const FormatException('JSON 中没有支持的漫画源。小说规则请使用小说书源导入。');
      }
    } else {
      final runtime = VeneraRuntime(
        transport: ComicHttpTransport(),
        onUi: onUi,
        inspectionOnly: true,
      );
      try {
        final m = await runtime.load(compatibleVeneraScript(content));
        parsed.add(
          ImportedComicSource(
            key: '${m['key']}',
            name: '${m['name']}',
            version: '${m['version']}',
            kind: 'venera',
            digest: sha256.convert(utf8.encode(content)).toString(),
          ),
        );
      } finally {
        await runtime.close();
      }
    }
    final deduped = <String, ImportedComicSource>{};
    for (final entry in parsed) {
      if (!_validKey(entry.key)) {
        throw const FormatException('漫画源标识无效');
      }
      deduped[entry.identity] = entry;
    }
    final normalized = deduped.values.toList(growable: false);
    // Never let a catalog entry replace a different installed source.
    if (expectedVeneraKey != null &&
        (normalized.length != 1 ||
            normalized.single.kind != 'venera' ||
            normalized.single.key != expectedVeneraKey)) {
      throw const FormatException('漫画源标识与列表不符');
    }
    final next = _writes.catchError((Object _) {}).then((_) async {
      final folder = await directory;
      await folder.create(recursive: true);
      for (final entry in normalized) {
        // Content-addressed files keep the old installed version usable if
        // the index write fails or the process exits between the two writes.
        await _atomic(
          File(
            '${folder.path}/${entry.digest}.${entry.kind == 'venera' ? 'js' : 'json'}',
          ),
          content,
        );
      }
      final revised = [
        ..._entries.where(
          (old) => !normalized.any((n) => n.identity == old.identity),
        ),
        ...normalized,
      ];
      await _atomic(
        File('${folder.path}/index.json'),
        jsonEncode(revised.map((e) => e.toJson()).toList()),
      );
      _entries
        ..clear()
        ..addAll(revised);
      _notify();
    });
    _writes = next;
    await next;
    return normalized;
  }

  Future<void> _atomic(File target, String text) async {
    final temp = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}-${++_tmpSequence}.tmp',
    );
    var deletedExisting = false;
    try {
      await temp.writeAsString(text, flush: true);
      try {
        await temp.rename(target.path);
      } on FileSystemException {
        if (await target.exists()) {
          await target.delete();
          deletedExisting = true;
        }
        await temp.rename(target.path);
      }
    } catch (_) {
      if (!deletedExisting) {
        try {
          if (await temp.exists()) await temp.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> remove(ImportedComicSource entry) async {
    await ensureLoaded();
    final next = _writes.catchError((Object _) {}).then((_) async {
      final revised =
          _entries.where((e) => e.identity != entry.identity).toList();
      await _atomic(
        File('${(await directory).path}/index.json'),
        jsonEncode(revised.map((e) => e.toJson()).toList()),
      );
      _entries
        ..clear()
        ..addAll(revised);
      _notify();
      // Retain reading data, bookmarks and the source's own credentials. A
      // disable/remove operation must not erase a user's local library.
    });
    _writes = next;
    await next;
  }

  Future<OpenComicSource> open(
    ImportedComicSource entry, {
    VeneraUiHandler? onUi,
    SourceVerificationBroker? verification,
    SourceSessionAuthority? sessions,
  }) async {
    final folder = await directory;
    final content =
        await File(
          '${folder.path}/${entry.digest}.${entry.kind == 'venera' ? 'js' : 'json'}',
        ).readAsString();
    if (sha256.convert(utf8.encode(content)).toString() != entry.digest) {
      throw const FormatException('漫画源文件校验失败，请重新导入');
    }
    final transport = ComicHttpTransport(sessionAuthority: sessions);
    VeneraRuntime? runtime;
    final metadata = <String, dynamic>{};
    try {
      if (entry.kind == 'venera') {
        final state = await _secure.read(key: _secretKey(entry));
        runtime = VeneraRuntime(
          transport: transport,
          sourceId: entry.identity,
          sourceRevision: int.parse(entry.digest.substring(0, 7), radix: 16),
          data:
              state == null
                  ? {}
                  : Map<String, dynamic>.from(jsonDecode(state) as Map),
          onSave:
              (value) => _secure.write(
                key: _secretKey(entry),
                value: jsonEncode(value),
              ),
          onUi: onUi,
        );
        final compatible = compatibleVeneraScript(content);
        metadata.addAll(await runtime.load(compatible));
        if (compatible != content) {
          metadata['compatibilityNote'] = '已适配包子漫画首页标题与作者信息的页面结构，保留原始脚本。';
        }
        await runtime.initializeSource();
      }
      final base = runtime?.baseUrl ?? 'https://www.pixiv.net';
      final rt = runtime;
      final site = ComicSite(entry.identity, label: entry.name);
      final config = ComicSourceConfig(
        site: site,
        apiBase: base,
        webBase: base,
        userAgent: 'Mozilla/5.0',
        sourceRevision:
            rt?.sourceRevision ??
            int.parse(entry.digest.substring(0, 7), radix: 16),
        resolveBase: rt == null ? null : () => rt.baseUrl,
        resolveRevision: rt == null ? null : () => rt.settingsRevision,
      );
      final ComicApi api =
          runtime == null
              ? PixivComicApi(config: config, transport: transport)
              : VeneraComicApi(
                runtime: runtime,
                metadata: metadata,
                config: config,
                transport: transport,
              );
      final library = ComicLibraryService(
        FileComicLibraryStore(
          File('${folder.parent.path}/library_${entry.identity}.json'),
        ),
      );
      final account =
          runtime == null
              ? BrowserComicAccountService(
                config: config,
                transport: transport,
                verification: verification,
              )
              : VeneraAccountService(
                runtime: runtime,
                api: api as VeneraComicApi,
                config: config,
                transport: transport,
                verification: verification,
              );
      late final ComicRepository repo;
      final images = ComicImageRepository(
        config: config,
        transport: transport,
        accountGeneration: () => account.generation,
        refreshPage: (page) => repo.refreshImagePage(page),
        diskCache: SourceCacheStore.instance,
        diskScope: () => repo.diskCacheScope,
        loader:
            rt == null
                ? null
                : (page) async {
                  final bytes = await rt.loadImage(
                    page.url,
                    page.comicId,
                    page.chapterId,
                  );
                  return ComicImageBytes(
                    page: page,
                    bytes: bytes,
                    mimeType:
                        ComicImageRepository.imageMime(bytes) ??
                        'application/octet-stream',
                  );
                },
      );
      repo = ComicRepository(
        config: config,
        transport: transport,
        library: library,
        account: account,
        api: api,
        images: images,
        verification: verification,
        sessionAuthority: sessions,
        diskCache: SourceCacheStore.instance,
      );
      await repo.ensureReady();
      if (rt != null) {
        rt.onSettingsChanged = () {
          (api as VeneraComicApi).clearSourceState();
          repo.clearMemoryCaches();
          unawaited(repo.clearSourceDiskCache());
          repo.sessions.invalidateSource(config.site.id);
        };
      }
      Future<Uint8List> coverLoader(String url) async =>
          rt != null
              ? rt.loadImage(url, '', '', thumbnail: true)
              : (await transport.get(
                Uri.parse(url),
                headers: const {
                  'Referer': 'https://www.pixiv.net/',
                  'User-Agent': 'Mozilla/5.0',
                },
              )).bytes;
      ComicCoverSources.register(
        site.id,
        coverLoader,
        diskScope: () => repo.diskCacheScope,
        revision:
            () => Object.hash(
              entry.digest,
              rt?.instanceId,
              account.generation,
              rt?.settingsRevision,
            ),
      );
      return OpenComicSource(
        entry,
        repo,
        runtime: runtime,
        metadata: metadata,
        onClosed: () => ComicCoverSources.unregister(site.id, coverLoader),
      );
    } catch (_) {
      await runtime?.close();
      rethrow;
    }
  }
}
