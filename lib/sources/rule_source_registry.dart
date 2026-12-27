import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:wild/services/source_import_file.dart'
    show maxSourceImportBytes;
import 'package:wild/src/rust/api/database.dart' as db;
import 'rules/rule_source.dart';
import 'rules/legado_compatibility.dart';

class InstalledRuleSource {
  const InstalledRuleSource(
    this.definition, {
    this.enabled = true,
    this.builtIn = false,
    this.updateTime,
  });
  final RuleSourceDefinition definition;
  final bool enabled, builtIn;
  final int? updateTime;

  InstalledRuleSource copyWith({
    bool? enabled,
    RuleSourceDefinition? definition,
  }) => InstalledRuleSource(
    definition ?? this.definition,
    enabled: enabled ?? this.enabled,
    builtIn: builtIn,
    updateTime: updateTime,
  );
}

enum SourceImportStatus { added, updated, unchanged, older, conflict, invalid }

class SourceImportItem {
  const SourceImportItem({
    required this.status,
    this.definition,
    this.existing,
    this.updateTime,
    this.error,
    this.notices = const [],
    this.name,
  });
  final SourceImportStatus status;
  final RuleSourceDefinition? definition;
  final InstalledRuleSource? existing;
  final int? updateTime;
  final String? error;
  final List<String> notices;
  final String? name;
}

int? _positiveUpdateTime(Object? value) {
  final number = switch (value) {
    final int n => n,
    final String s => int.tryParse(s.trim()),
    _ => null,
  };
  return number != null && number > 0 ? number : null;
}

String _importUrlKey(String value) {
  final uri = Uri.parse(value);
  return (uri.path.isEmpty ? uri.replace(path: '/') : uri).toString();
}

final _legacyLegadoId = RegExp(r'^legado_[0-9a-f]{16}$');
final _savedCopyId = RegExp(r'_copy_[0-9]+$');

bool _sameLegadoIdentity(InstalledRuleSource entry, String urlKey) {
  final installed = entry.definition;
  if (_savedCopyId.hasMatch(installed.id)) return false;
  final savedKey = installed.importKey;
  if (savedKey != null) return _importUrlKey(savedKey) == urlKey;
  // Older Android imports saved the full address as baseUrl but did not
  // record importKey. Only recognize known Legado identities.
  return !entry.builtIn &&
      (_legacyLegadoId.hasMatch(installed.id) ||
          installed.version == 'legado-unknown') &&
      _importUrlKey(installed.baseUrl.toString()) == urlKey;
}

SourceImportStatus _compareImport(
  RuleSourceDefinition definition,
  int? updateTime,
  InstalledRuleSource? existing,
) {
  if (existing == null) return SourceImportStatus.added;
  final previous = existing.updateTime;
  if (previous != null && updateTime != null) {
    if (updateTime < previous) return SourceImportStatus.older;
    if (updateTime > previous) return SourceImportStatus.updated;
  }
  return definition.sameImportDefinition(existing.definition)
      ? SourceImportStatus.unchanged
      : SourceImportStatus.updated;
}

List<SourceImportItem> inspectSourceImport(
  String raw, {
  Iterable<InstalledRuleSource> installedSources = const [],
}) {
  if (raw.length > maxSourceImportBytes ||
      utf8.encode(raw).length > maxSourceImportBytes) {
    throw const FormatException('书源文件不能超过 2 MB');
  }
  final input = raw.trim();
  if (input.isEmpty) throw const FormatException('没有可导入的书源');
  final decoded = jsonDecode(
    input.startsWith('\uFEFF') ? input.substring(1) : input,
  );
  final list = decoded is List ? decoded : [decoded];
  if (list.isEmpty) throw const FormatException('文件中没有书源');
  if (list.length > 100) throw const FormatException('一次最多导入 100 个书源');
  final installed = {
    for (final entry in installedSources) entry.definition.id: entry,
  };
  final ids = <String>{};
  final urlKeys = <String>{};
  return list.map((value) {
    try {
      if (value is! Map) throw const FormatException('书源必须是 JSON 对象');
      final map = Map<String, dynamic>.from(value);
      RuleSourceDefinition definition;
      InstalledRuleSource? existing;
      String? identity;
      String? conflict;
      int? updateTime;
      var notices = <String>[];
      if (map.containsKey('bookSourceUrl')) {
        try {
          definition = RuleSourceDefinition.fromLegadoJson(map);
        } on RuleSourceException {
          final converted = convertLegadoSource(map);
          definition = RuleSourceDefinition.fromJson(converted.definition);
          notices = converted.notices;
        }
        final key =
            Uri.parse((map['bookSourceUrl'] as String).trim()).toString();
        final urlKey = _importUrlKey(key);
        identity = urlKey;
        final matches =
            installed.values
                .where((entry) => _sameLegadoIdentity(entry, urlKey))
                .toList();
        existing =
            matches
                .where((entry) => entry.definition.id == definition.id)
                .firstOrNull;
        if (existing == null && matches.length == 1) existing = matches.single;
        if (existing == null && matches.length > 1) {
          conflict = '同一网址匹配到多个已导入书源，可另存为新书源。';
        } else if (existing == null && installed.containsKey(definition.id)) {
          conflict = '该书源 ID 已被其他书源使用，可另存为新书源。';
        }
        final canonical = definition.toJson(id: existing?.definition.id);
        (canonical['source'] as Map<String, dynamic>)['importKey'] = key;
        definition = RuleSourceDefinition.fromJson(canonical);
        updateTime = _positiveUpdateTime(map['lastUpdateTime']);
      } else {
        definition = RuleSourceDefinition.fromJson(map);
        existing = installed[definition.id];
        if (existing != null &&
            existing.definition.baseUrl.origin != definition.baseUrl.origin) {
          conflict = '该书源 ID 已用于其他站点，可另存为新书源。';
        }
      }
      if (!definition.capabilities.detail ||
          !definition.capabilities.catalog ||
          !definition.capabilities.content) {
        throw const FormatException('阅读书源需要详情、目录和正文规则');
      }
      if (!definition.capabilities.discover &&
          !definition.capabilities.search) {
        throw const FormatException('书源需要提供发现或搜索入口');
      }
      if (ids.contains(definition.id) ||
          (identity != null && urlKeys.contains(identity))) {
        throw const FormatException('同一批导入包含重复书源。');
      }
      ids.add(definition.id);
      if (identity != null) urlKeys.add(identity);
      return SourceImportItem(
        status:
            conflict != null
                ? SourceImportStatus.conflict
                : _compareImport(definition, updateTime, existing),
        definition: definition,
        existing: existing,
        updateTime: updateTime,
        notices: List.unmodifiable([
          if (conflict != null) conflict,
          ...notices,
        ]),
        name: definition.name,
      );
    } catch (error) {
      final name =
          value is Map
              ? value['bookSourceName'] ??
                  (value['source'] is Map ? value['source']['name'] : null)
              : null;
      return SourceImportItem(
        status: SourceImportStatus.invalid,
        error: '$error',
        name: name is String ? name : null,
      );
    }
  }).toList();
}

Future<String> fetchSourceImport(Uri uri) async {
  if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
    throw const FormatException('请输入 HTTPS 书源文件链接');
  }
  final client = http.Client();
  try {
    return await (() async {
      // A direct JSON link only. Redirects are explicit failures so the URL in
      // the import preview remains the address actually requested.
      final response = await client.send(
        http.Request('GET', uri)..followRedirects = false,
      );
      if (response.statusCode != 200) {
        throw StateError('书源下载失败（HTTP ${response.statusCode}）');
      }
      var length = 0;
      final chunks = <int>[];
      await for (final chunk in response.stream) {
        length += chunk.length;
        if (length > maxSourceImportBytes) {
          throw const FormatException('书源文件不能超过 2 MB');
        }
        chunks.addAll(chunk);
      }
      return utf8.decode(chunks).replaceFirst('\uFEFF', '');
    })().timeout(const Duration(seconds: 15));
  } finally {
    client.close();
  }
}

class RuleSourceRegistry extends ChangeNotifier {
  RuleSourceRegistry({
    Future<String> Function()? read,
    Future<void> Function(String)? write,
  }) : _read = read ?? (() => db.loadProperty(key: propertyKey)),
       _write =
           write ?? ((raw) => db.saveProperty(key: propertyKey, value: raw));
  static final instance = RuleSourceRegistry();
  static const propertyKey = 'litetale.rule_sources_v1';
  // Retire only previously bundled entries. Explicit user imports remain data.
  static const _retiredBuiltIns = {'wikisource_zh', 'dushuzhijia_classics'};
  final Future<String> Function() _read;
  final Future<void> Function(String) _write;
  final _entries = <String, InstalledRuleSource>{};
  final _revisions = <String, int>{};
  final _origins = <String, String>{};
  Future<void> _writes = Future.value();
  Future<void>? _loading;
  bool _loaded = false;
  bool _disposed = false;
  String? warning;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
  List<InstalledRuleSource> get entries => List.unmodifiable(_entries.values);
  InstalledRuleSource? operator [](String id) => _entries[id];
  int revision(String id) => _revisions[id] ?? 0;

  Future<void> load({List<Map<String, dynamic>>? builtIns}) {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load(builtIns).whenComplete(() => _loading = null);
  }
  Future<void> _load(List<Map<String, dynamic>>? builtIns) async {
    final defaults =
        builtIns ??
        (jsonDecode(
                  await rootBundle.loadString(
                    'assets/book_sources/bundled.json',
                  ),
                )
                as List)
            .map((v) => Map<String, dynamic>.from(v as Map))
            .toList();
    final next = <String, InstalledRuleSource>{};
    for (final raw in defaults) {
      final source = RuleSourceDefinition.fromJson(raw);
      if (_retiredBuiltIns.contains(source.id)) continue;
      next[source.id] = InstalledRuleSource(source, builtIn: true);
    }
    String raw;
    try {
      raw = await _read().timeout(const Duration(seconds: 3));
    } catch (_) {
      raw = '';
      warning = '已保存书源暂时无法读取，可重启后重试。';
    }
    if (raw.isNotEmpty) {
      try {
        final saved = jsonDecode(raw) as Map;
        if (saved['version'] != 1) throw const FormatException('不支持的书源存储版本');
        final origins = saved['origins'];
        if (origins is Map) {
          for (final entry in origins.entries) {
            if (entry.key is String && entry.value is String) {
              _origins[entry.key as String] = entry.value as String;
            }
          }
        }
        final items = saved['entries'] as List;
        if (items.length > 100) throw const FormatException('保存的书源数量超限');
        for (final item in items) {
          try {
            final source = RuleSourceDefinition.fromJson(
              Map<String, dynamic>.from(item['definition'] as Map),
            );
            // Keep the identity pin, but do not restore retired built-ins from
            // an older installation's saved registry. No books are deleted.
            _origins.putIfAbsent(source.id, () => source.baseUrl.origin);
            if (item['builtIn'] == true &&
                _retiredBuiltIns.contains(source.id)) {
              continue;
            }
            next[source.id] = InstalledRuleSource(
              source,
              enabled: item['enabled'] != false,
              builtIn: item['builtIn'] == true,
              updateTime: _positiveUpdateTime(item['updateTime']),
            );
          } catch (_) {
            warning = '部分书源配置无法读取，其余书源仍可使用。';
          }
        }
        // A removed built-in stays removed on subsequent launches.
        for (final id in (saved['removedBuiltIns'] as List? ?? const [])) {
          if (id is String) {
            next.remove(id);
            _removedBuiltIns.add(id);
          }
        }
      } catch (_) {
        warning = '已保存的书源配置无法读取，保留原数据。请重新导入可用规则。';
      }
    }
    _entries.addAll(next);
    for (final entry in next.values) {
      _origins.putIfAbsent(
        entry.definition.id,
        () => entry.definition.baseUrl.origin,
      );
    }
    _loaded = true;
    _notify();
  }

  final _removedBuiltIns = <String>{};
  Future<void> _change(
    void Function(Map<String, InstalledRuleSource>, Set<String>) change,
  ) {
    final next = _writes.then((_) async {
      final entries = Map<String, InstalledRuleSource>.from(_entries);
      final removed = Set<String>.from(_removedBuiltIns);
      change(entries, removed);
      final origins = Map<String, String>.from(_origins);
      for (final entry in entries.values) {
        final definition = entry.definition;
        final pinned = origins[definition.id];
        if (pinned != null && pinned != definition.baseUrl.origin) {
          throw StateError('此书源 ID 已用于其他站点，请另存为新书源。');
        }
        origins[definition.id] = definition.baseUrl.origin;
      }
      if (origins.length > 1000) throw StateError('书源身份数量已达上限');
      await _write(
        jsonEncode({
          'version': 1,
          'entries':
              entries.values
                  .map(
                    (e) => {
                      'definition': e.definition.toJson(),
                      'enabled': e.enabled,
                      'builtIn': e.builtIn,
                      if (e.updateTime != null) 'updateTime': e.updateTime,
                    },
                  )
                  .toList(),
          'removedBuiltIns': removed.toList(),
          'origins': origins,
        }),
      );
      for (final id in {..._entries.keys, ...entries.keys}) {
        if (!identical(_entries[id], entries[id])) {
          _revisions[id] = revision(id) + 1;
        }
      }
      _entries
        ..clear()
        ..addAll(entries);
      _origins
        ..clear()
        ..addAll(origins);
      _removedBuiltIns
        ..clear()
        ..addAll(removed);
      _notify();
    });
    _writes = next.catchError((Object _) {});
    return next;
  }

  Future<void> install(
    List<RuleSourceDefinition> definitions, {
    bool replace = false,
    Map<String, int> updateTimes = const {},
    Map<String, InstalledRuleSource?> previewedSources = const {},
  }) => _change((entries, removed) {
    for (final expected in previewedSources.entries) {
      if (!identical(entries[expected.key], expected.value)) {
        throw StateError('书源在预览后已变更，请返回后重新导入。');
      }
    }
    if (definitions.map((d) => d.id).toSet().length != definitions.length) {
      throw const FormatException('此次导入包含重复书源 ID');
    }
    if (entries.length +
            definitions.where((d) => !entries.containsKey(d.id)).length >
        100) {
      throw const FormatException('最多保存 100 个规则书源');
    }
    for (final definition in definitions) {
      final existing = entries[definition.id];
      if (existing != null && !replace) {
        throw StateError('书源 ${definition.name} 已存在，请选择替换或另存');
      }
      if (existing != null &&
          existing.definition.baseUrl.origin != definition.baseUrl.origin) {
        throw StateError('域名已改变，请另存为新书源，避免混用原书籍数据');
      }
      entries[definition.id] = InstalledRuleSource(
        existing == null
            ? definition
            : definition.withIdentity(name: existing.definition.name),
        enabled: existing?.enabled ?? true,
        builtIn: existing?.builtIn ?? false,
        updateTime: updateTimes[definition.id],
      );
      removed.remove(definition.id);
    }
  });
  Future<void> setEnabled(String id, bool enabled) => _change((entries, _) {
    final value = entries[id];
    if (value != null) entries[id] = value.copyWith(enabled: enabled);
  });
  Future<void> rename(String id, String name) => _change((entries, _) {
    final entry = entries[id];
    if (entry == null || name.trim().isEmpty) return;
    entries[id] = entry.copyWith(
      definition: entry.definition.withIdentity(name: name),
    );
  });
  Future<void> remove(String id) => _change((entries, removed) {
    if (entries.remove(id)?.builtIn == true) removed.add(id);
  });
}
