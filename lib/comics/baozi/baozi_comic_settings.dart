import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class BaoziComicSettings extends ChangeNotifier {
  BaoziComicSettings({File? file}) : _file = file;

  static final BaoziComicSettings instance = BaoziComicSettings();

  static const supportedLanguages = <({String id, String label})>[
    (id: 'cn', label: '简体中文'),
    (id: 'tw', label: '繁體中文'),
  ];

  static const supportedDomains = <String>[
    'webmota.com',
    'kukuc.co',
    'twmanga.com',
    'dinnerku.com',
    'baozimh.com',
  ];

  static const supportedCdnDomains = <({String id, String label})>[
    (id: '', label: '自动（按原站节点）'),
    (id: 's2.baozicdn.com', label: 's2.baozicdn.com'),
    (id: 's1.baozicdn.com', label: 's1.baozicdn.com'),
    (id: 'static-tw.baozimh.com', label: 'static-tw.baozimh.com'),
    (id: 'static-tw.baozicdn.com', label: 'static-tw.baozicdn.com'),
  ];

  static const supportedImageQualities = <({String id, String label})>[
    (id: '', label: '原图'),
    (id: '/w640', label: '640p 省流'),
  ];

  final File? _file;
  bool _loaded = false;
  Future<void>? _loading;
  Future<void> _writes = Future<void>.value();

  String _language = 'cn';
  String _domain = 'webmota.com';
  String _cdnDomain = '';
  String _imageQuality = '';
  int _revision = 1;

  String get language => _language;
  String get domain => _domain;
  String get cdnDomain => _cdnDomain;
  String get imageQuality => _imageQuality;
  int get revision => _revision;

  String get baseUrl => 'https://$_language.$_domain';

  static String? sanitizeHost(String raw) {
    var trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
        return null;
      }
      trimmed = uri.host.toLowerCase();
    }
    if (trimmed.contains('/') ||
        trimmed.contains('?') ||
        trimmed.contains('#') ||
        trimmed.contains('@') ||
        trimmed.contains(':') ||
        !trimmed.contains('.')) {
      return null;
    }
    if (!RegExp(r'^[a-z0-9.-]+$').hasMatch(trimmed)) {
      return null;
    }
    return trimmed;
  }

  Future<File?> _resolveFile() async {
    if (_file != null) return _file;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}/litetale_comics/baozi_settings.json');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    if (_loading != null) return _loading;
    _loading = _loadOnce();
    try {
      await _loading;
    } finally {
      _loading = null;
    }
  }

  Future<void> _loadOnce() async {
    try {
      final file = await _resolveFile();
      if (file != null && await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final lang = decoded['language']?.toString();
          if (lang == 'cn' || lang == 'tw') {
            _language = lang!;
          }
          final domain = sanitizeHost(decoded['domain']?.toString() ?? '');
          if (domain != null) {
            _domain = _stripLocalePrefix(domain);
          }
          final cdn = decoded['cdnDomain']?.toString() ?? '';
          if (cdn.isEmpty) {
            _cdnDomain = '';
          } else {
            final cleanCdn = sanitizeHost(cdn);
            if (cleanCdn != null) _cdnDomain = cleanCdn;
          }
          final quality = decoded['imageQuality']?.toString() ?? '';
          if (quality == '' || quality == '/w640') {
            _imageQuality = quality;
          }
        }
      }
    } catch (_) {
      // Keep default Baozi settings if persisted JSON is corrupt or unreadable.
    } finally {
      _loaded = true;
    }
  }

  static String _stripLocalePrefix(String host) {
    if (host.startsWith('cn.') || host.startsWith('tw.')) {
      return host.substring(3);
    }
    return host;
  }

  Future<void> update({
    String? language,
    String? domain,
    String? cdnDomain,
    String? imageQuality,
  }) async {
    await ensureLoaded();
    var changed = false;
    if (language != null &&
        (language == 'cn' || language == 'tw') &&
        language != _language) {
      _language = language;
      changed = true;
    }
    if (domain != null) {
      final clean = sanitizeHost(domain);
      if (clean != null) {
        final normalized = _stripLocalePrefix(clean);
        if (normalized != _domain) {
          _domain = normalized;
          changed = true;
        }
      }
    }
    if (cdnDomain != null) {
      final normalized =
          cdnDomain.trim().isEmpty ? '' : (sanitizeHost(cdnDomain) ?? _cdnDomain);
      if (normalized != _cdnDomain) {
        _cdnDomain = normalized;
        changed = true;
      }
    }
    if (imageQuality != null &&
        (imageQuality == '' || imageQuality == '/w640') &&
        imageQuality != _imageQuality) {
      _imageQuality = imageQuality;
      changed = true;
    }
    if (!changed) return;
    _revision++;
    await _persist();
    notifyListeners();
  }

  Future<void> resetToDefaults() => update(
    language: 'cn',
    domain: 'webmota.com',
    cdnDomain: '',
    imageQuality: '',
  );

  Future<void> _persist() {
    final snapshot = jsonEncode({
      'language': _language,
      'domain': _domain,
      'cdnDomain': _cdnDomain,
      'imageQuality': _imageQuality,
    });
    _writes = _writes
        .catchError((Object _) {})
        .then((_) async {
          final file = await _resolveFile();
          if (file == null) return;
          await file.parent.create(recursive: true);
          final tmp = File(
            '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
          );
          await tmp.writeAsString(snapshot, flush: true);
          try {
            await tmp.rename(file.path);
          } on FileSystemException {
            if (await file.exists()) await file.delete();
            await tmp.rename(file.path);
          }
        })
        .catchError((Object _) {});
    return _writes;
  }

  String normalizeImageUrl(
    String raw, {
    bool isListCoverPath = false,
    bool applyQuality = false,
  }) {
    var value = raw.trim();
    if (value.isEmpty) return '';
    if (value.startsWith('//')) {
      value = 'https:$value';
    } else if (value.startsWith('/')) {
      value = '$baseUrl$value';
    } else if (!value.contains('://')) {
      if (isListCoverPath) {
        final cdn = _cdnDomain.isNotEmpty ? _cdnDomain : 'static-tw.baozimh.com';
        final cleanPath = value.startsWith('cover/') ? value : 'cover/$value';
        value = 'https://$cdn/$cleanPath';
      } else {
        value = '$baseUrl/$value';
      }
    }

    var uri = Uri.tryParse(value);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) {
      return '';
    }
    if (_cdnDomain.isNotEmpty && _isBaoziCdnHost(uri.host)) {
      uri = uri.replace(scheme: 'https', host: _cdnDomain);
    }
    var result = uri.toString();
    if (applyQuality) {
      if (_imageQuality == '/w640') {
        if (!result.endsWith('/w640') && !result.contains('/w640?')) {
          final qIndex = result.indexOf('?');
          result =
              qIndex >= 0
                  ? '${result.substring(0, qIndex)}/w640${result.substring(qIndex)}'
                  : '$result/w640';
        }
      } else if (result.endsWith('/w640')) {
        result = result.substring(0, result.length - 5);
      } else {
        result = result.replaceFirst('/w640?', '?');
      }
    }
    return result;
  }

  static bool _isBaoziCdnHost(String host) {
    final lower = host.toLowerCase();
    return lower.contains('baozicdn') || lower.contains('baozimh');
  }
}
