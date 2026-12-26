import 'dart:convert';

/// Venera's index contains metadata, not the scripts themselves. Keep every
/// download relative to the directory the user selected, including CDN paths.
class VeneraCatalogEntry {
  const VeneraCatalogEntry({
    required this.key,
    required this.name,
    required this.version,
    required this.url,
  });

  final String key, name, version;
  final Uri url;

  /// A direct script or a Pixiv rule bundle belongs to the normal importer.
  static List<VeneraCatalogEntry>? parse(Uri index, String raw) {
    final stripped = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;
    final text = stripped.trimLeft();
    if (!text.startsWith('[') && !text.startsWith('{')) return null;
    final json = jsonDecode(text);
    final records = json is List ? json : [json];
    if (records.isEmpty) throw const FormatException('漫画源列表为空');
    if (!records.any((v) => v is Map && v.containsKey('fileName'))) return null;
    if (records.length > 256) throw const FormatException('漫画源列表过长');
    final seen = <String>{};
    final entries = <VeneraCatalogEntry>[];
    for (final record in records) {
      if (record is! Map) throw const FormatException('漫画源列表格式错误');
      final key = record['key'];
      final name = record['name'];
      final file = record['fileName'];
      final version = record['version'] ?? '';
      if (key is! String ||
          !RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(key) ||
          !seen.add(key) ||
          name is! String ||
          name.trim().isEmpty ||
          name.length > 128 ||
          version is! String ||
          version.length > 64 ||
          file is! String ||
          file.length > 256 ||
          !RegExp(r'^(?:[\w-]+/)*[\w-][\w.-]*\.js$').hasMatch(file)) {
        throw const FormatException('漫画源列表格式错误');
      }
      entries.add(
        VeneraCatalogEntry(
          key: key,
          name: name.trim(),
          version: version,
          url: index.resolve(file),
        ),
      );
    }
    return entries;
  }
}
