import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_qjs/flutter_qjs.dart';
import 'package:uuid/uuid.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/services/read_request.dart';

import 'venera_host_primitives.dart';
import 'venera_image_transform.dart';

typedef VeneraUiHandler =
    FutureOr<Object?> Function(Map<String, dynamic> message);

/// Each installed script owns an independent QuickJS runtime, data and cookie
/// jar. No filesystem, process, Dart object or other source is exposed to JS.
class VeneraRuntime {
  VeneraRuntime({
    required this.transport,
    Map<String, dynamic>? data,
    this.onSave,
    this.onUi,
    this.sourceRevision = 0,
    this.sourceId,
    this.inspectionOnly = false,
  }) : data = data ?? {} {
    final stored = this.data['__cookies'];
    if (stored is Map) {
      for (final entry in stored.entries) {
        final uri = Uri.tryParse('${entry.key}');
        if (uri == null || !{'http', 'https'}.contains(uri.scheme)) continue;
        for (final raw in entry.value is List ? entry.value : const []) {
          try {
            (_cookies[uri.origin] ??= []).add(
              Cookie.fromSetCookieValue('$raw'),
            );
          } on FormatException {
            /* Ignore only a malformed saved cookie. */
          }
        }
      }
    }
  }

  final ComicHttpTransport transport;
  final Map<String, dynamic> data;
  final Future<void> Function(Map<String, dynamic>)? onSave;
  final VeneraUiHandler? onUi;
  final int sourceRevision;
  final String? sourceId;
  final bool inspectionOnly;
  int Function()? accountGeneration;
  final _accessIssues = <String, SourceAccessIssue>{};
  int _issueSequence = 0;
  static int _runtimeSequence = 0;
  late final int instanceId = ++_runtimeSequence;
  int settingsRevision = 0;
  void Function()? onSettingsChanged;
  final _host = VeneraHostPrimitives();
  final _random = Random();
  final _cookies = <String, List<Cookie>>{};
  final _transformer = VeneraImageTransformer();
  VeneraImagePlan? _activeImagePlan;
  final _httpClients = <HttpClient>{};
  final _pendingCalls = <Future<dynamic>>{};
  final _loadingDialogs = <int>{};
  Future<void>? _closing;
  FlutterQjs? _engine;
  Future<void> _saving = Future.value();
  String key = '';
  String name = '';
  String baseUrl = '';
  bool _closed = false;
  int earlyPromiseRejections = 0;
  static String? _initScript;

  dynamic evaluate(String code) {
    if (_closed || _engine == null) throw StateError('漫画脚本已关闭');
    return _engine!.evaluate(code, name: key.isEmpty ? '<import>' : key);
  }

  Future<Map<String, dynamic>> load(String script) async {
    if (utf8.encode(script).length > 2 * 1024 * 1024) {
      throw const FormatException('漫画源脚本超过 2 MiB');
    }
    final declaration = RegExp(
      r'\bclass\s+([A-Za-z_$][\w$]*)\s+extends\s+ComicSource\b',
    ).firstMatch(script);
    if (declaration == null) {
      throw const FormatException('不是 Venera ComicSource 脚本');
    }
    _engine = FlutterQjs(
      stackSize: 1024 * 1024,
      memoryLimit: 96 * 1024 * 1024,
      timeout: 5000,
      // QuickJS reports a rejection synchronously, before an enclosing async
      // call can attach its await handler. The bridge otherwise prints even
      // handled errors (including their potentially private request details).
      // Awaited errors still propagate through call() and its access-issue map.
      hostPromiseRejectionHandler: (_) {
        earlyPromiseRejections++;
      },
    )..dispatch();
    final setter =
        evaluate('(value) => { globalThis.sendMessage = value; }')
            as JSInvokable;
    try {
      setter([_receive]);
    } finally {
      setter.free();
    }
    evaluate("globalThis.appVersion = '3.0.3'");
    _initScript ??= await rootBundle.loadString('lib/assets/venera_init.js');
    evaluate(_initScript!);
    evaluate('''
globalThis.__plain = value => value === undefined ? null : JSON.parse(JSON.stringify(value,
  (k, v) => v instanceof Map ? Object.fromEntries(v) :
    typeof v === 'function' ? undefined : v));
globalThis.__source = (() => { $script
  return new ${declaration[1]}();
})(); void 0;
''');
    final meta = await describe();
    key = '${meta['key'] ?? ''}';
    name = '${meta['name'] ?? ''}';
    if (!RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(key) ||
        name.trim().isEmpty) {
      throw const FormatException('漫画源名称或标识无效');
    }
    baseUrl = '${meta['baseUrl'] ?? ''}';
    return meta;
  }

  Future<Map<String, dynamic>> describe() async => Map<String, dynamic>.from(
    evaluate('''__plain({key:__source.key,name:__source.name,
version:__source.version,minAppVersion:__source.minAppVersion,
url:__source.url,baseUrl:__source.baseUrl,settings:__source.settings,
category:__source.category,searchOptions:__source.search?.optionList,
categoryOptions:__source.categoryComics?.optionList,
categoryOptionLoader:typeof __source.categoryComics?.optionLoader==='function',
explore:(__source.explore??[]).map((e,i)=>({title:e.title,type:e.type,index:i})),
account:!!__source.account,favorites:!!__source.favorites,
comments:typeof __source.comic?.loadComments==='function',
chapterComments:typeof __source.comic?.loadChapterComments==='function'})''')
        as Map,
  );

  Future<dynamic> call(String path, [List<dynamic> args = const []]) async {
    final pieces = path.split('.');
    final result = evaluate('''(async () => {
let owner=__source; const parts=${jsonEncode(pieces)};
for(let i=0;i<parts.length-1;i++) owner=owner?.[parts[i]];
const f=owner?.[parts[parts.length-1]];
if(typeof f!=='function') throw new Error('此漫画源未提供 '+${jsonEncode(path)});
return __plain(await f.apply(owner,${jsonEncode(args)}));
})()''');
    final pending = Future<dynamic>.value(result);
    _pendingCalls.add(pending);
    try {
      final value = await pending.timeout(const Duration(seconds: 90));
      if (path.startsWith('settings.') && path.endsWith('.callback')) {
        _settingsChanged();
        await flush();
      }
      return value;
    } catch (error) {
      final tag = RegExp(
        r'LITETALE_ACCESS:(\d+)',
      ).firstMatch('$error')?.group(1);
      final issue = tag == null ? null : _accessIssues.remove(tag);
      if (issue != null) throw SourceAccessException(issue);
      rethrow;
    } finally {
      _pendingCalls.remove(pending);
    }
  }

  Future<void> initializeSource() async {
    await call('init');
    baseUrl = '${evaluate('__source.baseUrl ?? ""')}';
  }

  Object? _receive(dynamic raw) {
    if (_closed) throw StateError('漫画脚本已关闭');
    final m = Map<String, dynamic>.from(raw as Map);
    switch (m['method']) {
      case 'html':
        return _host.handleHtmlCallback(m);
      case 'convert':
        return _host.convert(m);
      case 'http':
        if (inspectionOnly) throw StateError('导入检查期间不可发起网络请求');
        return _http(m).catchError((Object error) {
          if (error is SourceAccessException) {
            final token = '${++_issueSequence}';
            _accessIssues[token] = error.issue;
            if (_accessIssues.length > 64) {
              _accessIssues.remove(_accessIssues.keys.first);
            }
            throw StateError('LITETALE_ACCESS:$token');
          }
          throw error;
        });
      case 'load_data':
        return data['${m['data_key']}'];
      case 'save_data':
        if (m['data_key'] == 'settings') {
          throw const FormatException('请通过设置修改选项');
        }
        data['${m['data_key']}'] = m['data'];
        _persist();
        return null;
      case 'delete_data':
        data.remove('${m['data_key']}');
        _persist();
        return null;
      case 'load_setting':
        final saved = data['settings'];
        if (saved is Map && saved.containsKey(m['setting_key'])) {
          return saved[m['setting_key']];
        }
        return evaluate(
          '__plain(__source.settings?.[${jsonEncode(m['setting_key'])}]?.default ?? null)',
        );
      case 'cookie':
        return _cookie(m);
      case 'isLogged':
        return data['__logged'] == true;
      case 'uuid':
        return const Uuid().v4();
      case 'getLocale':
        return 'zh_CN';
      case 'getPlatform':
        return Platform.operatingSystem;
      case 'delay':
        final rawTime = m['time'];
        final ms =
            rawTime is num && rawTime.isFinite
                ? rawTime.toInt().clamp(0, 60000)
                : 0;
        return Future<void>.delayed(Duration(milliseconds: ms));
      case 'random':
        final min = (m['min'] as num?) ?? 0, max = (m['max'] as num?) ?? 1;
        return randomInRange(min, max, isDouble: m['type'] == 'double', rng: _random);
      case 'image':
        final plan = _activeImagePlan;
        if (plan == null) throw StateError('图片操作仅在处理图片时可用');
        return plan.record(m);
      case 'compute':
        return _compute(m);
      case 'UI':
        if (inspectionOnly) {
          void release(dynamic value) {
            if (value is JSInvokable) {
              value.free();
            } else if (value is Map) {
              for (final child in value.values) {
                release(child);
              }
            } else if (value is List) {
              for (final child in value) {
                release(child);
              }
            }
          }

          release(m);
          throw StateError('导入检查期间不可显示脚本界面');
        }
        if (onUi == null) throw StateError('此操作需要在源设置中打开');
        if (m['function'] == 'showLoading') {
          final id = onUi!(m);
          if (id is! int) throw StateError('加载对话框必须同步返回标识');
          _loadingDialogs.add(id);
          return id;
        }
        if (m['function'] == 'cancelLoading') {
          _loadingDialogs.remove(m['id']);
          return onUi!(m);
        }
        return Future<Object?>.value(onUi!(m)).then((result) {
          if (m['function'] == 'showDialog' && !_closed) _settingsChanged();
          return result;
        });
      case 'setClipboard':
        if (inspectionOnly) throw StateError('导入检查期间不可访问剪贴板');
        return Clipboard.setData(ClipboardData(text: '${m['text']}'));
      case 'getClipboard':
        if (inspectionOnly) throw StateError('导入检查期间不可访问剪贴板');
        return Clipboard.getData(
          Clipboard.kTextPlain,
        ).then((v) => v?.text ?? '');
      // Source console messages may contain credentials or full request bodies.
      // They are not copied to the app log. Errors from API calls still surface.
      case 'log':
        return null;
      default:
        throw UnsupportedError('未识别的 Venera API: ${m['method']}');
    }
  }

  Future<dynamic> _compute(Map<String, dynamic> m) async {
    final fn = evaluate('(${m['function']})') as JSInvokable;
    try {
      return await Future<dynamic>.value(fn(m['args'] as List));
    } finally {
      fn.free();
    }
  }

  Future<void> updateSetting(String setting, dynamic value) async {
    final settings = Map<String, dynamic>.from(
      (data['settings'] as Map?) ?? {},
    );
    settings[setting] = value;
    data['settings'] = settings;
    await _persist();
    _settingsChanged();
  }

  void _settingsChanged() {
    baseUrl = '${evaluate('__source.baseUrl ?? ""')}';
    settingsRevision++;
    onSettingsChanged?.call();
  }

  Future<void> _persist() {
    final save = onSave;
    if (save == null) return Future.value();
    final snapshot = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
    final next = _saving.catchError((Object _) {}).then((_) => save(snapshot));
    _saving = next;
    // A source may call saveData without awaiting. Keep its failure observed;
    // explicit account/settings operations also await flush().
    unawaited(next.catchError((Object _) {}));
    return next;
  }

  Future<void> flush() => _saving;

  Future<void> setLoggedIn(bool loggedIn, {String? username}) async {
    data['__logged'] = loggedIn;
    if (username != null) data['__username'] = username;
    await _persist();
  }

  Uri _uri(dynamic value) {
    final uri = Uri.tryParse('$value');
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('漫画源请求地址无效');
    }
    return uri;
  }

  Object? _cookie(Map<String, dynamic> m) {
    final uri = _uri(m['url']);
    switch (m['function']) {
      case 'get':
        return [
          for (final c in _readableCookies(uri).values)
            {
              'name': c.name,
              'value': c.value,
              'domain': c.domain,
              'path': c.path,
              'secure': c.secure,
              'httpOnly': c.httpOnly,
            },
        ];
      case 'delete':
        for (final jar in _cookies.entries) {
          jar.value.removeWhere((c) {
            final domain =
                c.domain?.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
            return domain == null
                ? Uri.parse(jar.key).host == uri.host
                : uri.host == domain || uri.host.endsWith('.$domain');
          });
        }
        _cookies.removeWhere((_, jar) => jar.isEmpty);
        _persistCookies();
        return null;
      case 'set':
        final rawCookies = m['cookies'];
        if (rawCookies is! List) return null;
        _remember(uri, [
          for (final c in rawCookies.whereType<Map>())
            if (c['name'] != null && '${c['name']}'.trim().isNotEmpty)
              Cookie('${c['name']}', '${c['value']}')
                ..domain = c['domain']?.toString()
                ..path = c['path']?.toString() ?? '/'
                ..secure = c['secure'] == true
                ..httpOnly = c['httpOnly'] == true
                ..expires =
                    c['expires'] is String
                        ? DateTime.tryParse(c['expires'])
                        : null
                ..maxAge =
                    c['max-age'] is num && (c['max-age'] as num).isFinite
                        ? (c['max-age'] as num).toInt()
                        : null,
        ]);
        return null;
    }
    throw const FormatException('无效的 cookie 操作');
  }

  Map<String, Cookie> _readableCookies(Uri uri) {
    final result = {for (final cookie in _cookiesFor(uri)) cookie.name: cookie};
    final scoped = transport.sessionAuthority?.headersFor(
      SourceSessionScope(
        sourceId: sourceId ?? key,
        sourceRevision: sourceRevision,
        accountGeneration: accountGeneration?.call() ?? 0,
      ),
      uri,
    );
    for (final c in scoped?.cookies ?? <SourceBrowserCookie>[]) {
      result[c.name] =
          Cookie(c.name, c.value)
            ..domain = c.domain
            ..path = c.path
            ..secure = c.secure
            ..httpOnly = c.httpOnly
            ..expires = c.expiresAt;
    }
    return result;
  }

  Iterable<Cookie> _cookiesFor(Uri uri) sync* {
    for (final jar in _cookies.entries) {
      final host = Uri.parse(jar.key).host;
      for (final c in jar.value) {
        final domain = c.domain?.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
        final matchesHost =
            domain == null
                ? host == uri.host
                : uri.host == domain || uri.host.endsWith('.$domain');
        final path = c.path ?? '/';
        final target = uri.path.isEmpty ? '/' : uri.path;
        final matchesPath =
            target == path ||
            (target.startsWith(path) &&
                (path.endsWith('/') ||
                    target.substring(path.length).startsWith('/')));
        if (matchesHost &&
            matchesPath &&
            (c.expires == null || c.expires!.isAfter(DateTime.now())) &&
            (!c.secure || uri.scheme == 'https')) {
          yield c;
        }
      }
    }
  }

  static bool isCookieDomainAllowed(String? rawDomain, String host) {
    final domain = rawDomain?.replaceFirst(RegExp(r'^\.'), '').toLowerCase();
    if (domain == null || domain.isEmpty) return true;
    final lowerHost = host.toLowerCase();
    return lowerHost == domain || lowerHost.endsWith('.$domain');
  }

  static num randomInRange(
    num min,
    num max, {
    required bool isDouble,
    Random? rng,
  }) {
    if (!min.isFinite || !max.isFinite) return isDouble ? 0.0 : 0;
    if (max <= min) return isDouble ? min.toDouble() : min.toInt();
    final n = min + (rng ?? Random()).nextDouble() * (max - min);
    return isDouble ? n : n.toInt();
  }

  void _remember(Uri uri, Iterable<Cookie> cookies) {
    if (cookies.isEmpty) return;
    final jar = _cookies.putIfAbsent(uri.origin, () => []);
    for (final c in cookies) {
      if (!isCookieDomainAllowed(c.domain, uri.host)) {
        continue;
      }
      if (c.domain != null) {
        c.domain = c.domain!.toLowerCase();
      }
      if (c.path == null || !c.path!.startsWith('/')) {
        final slash = uri.path.lastIndexOf('/');
        c.path = slash <= 0 ? '/' : uri.path.substring(0, slash);
      }
      jar.removeWhere((old) => old.name == c.name && old.path == c.path);
      if (c.maxAge != null && c.maxAge! > 0) {
        c.expires = DateTime.now().add(Duration(seconds: c.maxAge!));
      }
      if ((c.maxAge == null || c.maxAge! > 0) &&
          (c.expires == null || c.expires!.isAfter(DateTime.now()))) {
        jar.add(c);
      }
    }
    _persistCookies();
  }

  void _persistCookies() {
    data['__cookies'] = {
      for (final e in _cookies.entries)
        e.key: e.value.map((c) => c.toString()).toList(),
    };
    _persist();
  }

  Future<Map<String, dynamic>> _http(Map<String, dynamic> m) async {
    var uri = _uri(m['url']);
    final initial = uri;
    final method = '${m['http_method'] ?? 'GET'}'.toUpperCase();
    final h = <String, String>{
      for (final e in ((m['headers'] as Map?) ?? {}).entries)
        '${e.key}'.toLowerCase(): '${e.value}',
    };
    h.removeWhere(
      (k, v) => const {
        'host',
        'content-length',
        'connection',
        'accept-encoding',
        'http_client',
      }.contains(k.toLowerCase()),
    );
    h.putIfAbsent('user-agent', () => 'Mozilla/5.0');
    final client =
        HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final readScope = ReadRequest.current;
    readScope?.check();
    final removeCancel = readScope?.onCancel((_) => client.close(force: true));
    _httpClients.add(client);
    Future<Map<String, dynamic>> read() async {
      var retriedServerError = false;
      for (var redirects = 0; redirects <= 5; redirects++) {
        readScope?.check();
        final request = await client.openUrl(method, uri);
        request.followRedirects = false;
        final scoped = transport.sessionAuthority?.headersFor(
          SourceSessionScope(
            sourceId: sourceId ?? key,
            sourceRevision: sourceRevision,
            accountGeneration: accountGeneration?.call() ?? 0,
          ),
          uri,
        );
        request.headers.set(
          'User-Agent',
          scoped?.userAgent ??
              h['User-Agent'] ??
              h['user-agent'] ??
              'Mozilla/5.0',
        );
        for (final e in h.entries) {
          if (e.key.toLowerCase() != 'user-agent' &&
              e.key.toLowerCase() != 'cookie' &&
              (uri.origin == initial.origin ||
                  !const {
                    'cookie',
                    'authorization',
                  }.contains(e.key.toLowerCase()))) {
            request.headers.set(e.key, e.value);
          }
        }
        final mergedCookies = <String, String>{
          for (final c in _cookiesFor(uri)) c.name: c.value,
        };
        if (uri.origin == initial.origin) {
          for (final value in (h['cookie'] ?? '').split(';')) {
            final split = value.indexOf('=');
            if (split > 0) {
              mergedCookies[value.substring(0, split).trim()] =
                  value.substring(split + 1).trim();
            }
          }
        }
        if (scoped != null) {
          request.headers.set('User-Agent', scoped.userAgent);
          for (final c in scoped.cookies) {
            mergedCookies[c.name] = c.value;
          }
        }
        if (mergedCookies.isNotEmpty) {
          request.headers.set(
            'Cookie',
            mergedCookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
          );
        }
        final body = m['data'];
        if (body != null) {
          if (body is String) {
            request.write(body);
          } else if (body is Uint8List) {
            request.add(body);
          } else if (body is Map &&
              (h['content-type'] ?? '').contains('x-www-form-urlencoded')) {
            request.write(
              Uri(
                queryParameters: {
                  for (final e in body.entries)
                    '${e.key}': '${e.value}',
                },
              ).query,
            );
          } else {
            request.write(jsonEncode(body));
          }
        }
        final response = await request.close();
        _remember(uri, response.cookies);
        if (const {301, 302, 303, 307, 308}.contains(response.statusCode) &&
            method == 'GET') {
          final location = response.headers.value('location');
          await response.listen(null).cancel().catchError((Object _) {});
          final parsedLocation =
              location == null ? null : Uri.tryParse(location.trim());
          if (parsedLocation == null || redirects == 5) {
            throw const HttpException('漫画源重定向无效或次数过多');
          }
          uri = _uri(uri.resolveUri(parsedLocation));
          continue;
        }
        if (response.headers.contentLength > 24 * 1024 * 1024) {
          await response.listen(null).cancel().catchError((Object _) {});
          throw const FormatException('漫画源响应超过大小上限');
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response) {
          readScope?.check();
          if (bytes.length + chunk.length > 24 * 1024 * 1024) {
            throw const FormatException('漫画源响应超过大小上限');
          }
          bytes.add(chunk);
        }
        final value = bytes.takeBytes();
        // A bounded retry for transient origin/proxy failures on reads. Never
        // replay a login, comment, favorite or other POST mutation.
        if (method == 'GET' &&
            !retriedServerError &&
            response.statusCode >= 500 &&
            response.statusCode <= 504) {
          retriedServerError = true;
          final delay = Future<void>.delayed(const Duration(milliseconds: 200));
          if (readScope == null) {
            await delay;
          } else {
            await readScope.wait(delay);
          }
          continue;
        }
        final headers = <String, String>{};
        response.headers.forEach((k, v) => headers[k] = v.join(','));
        final expectImage = m['expectImage'] == true;
        final expectJson =
            key == 'jm' ||
            (h['accept'] ?? '').contains('application/json') ||
            uri.path.startsWith('/ajax/');
        final issue = SourceAccessClassifier.classify(
          statusCode: response.statusCode,
          headers: headers,
          resource:
              expectImage
                  ? SourceAccessResource.image
                  : SourceAccessResource.other,
          target: uri,
          verificationUri:
              Uri.tryParse(baseUrl)?.hasScheme == true
                  ? Uri.parse(baseUrl)
                  : Uri.parse(uri.origin),
          body: value,
          sourceId: sourceId ?? key,
          expectImage: expectImage,
          expectJson: expectJson,
        );
        if (issue != null) {
          final decorated = issue.copyWith(
            sourceRevision: sourceRevision,
            accountGeneration: accountGeneration?.call() ?? 0,
            allowedOrigins: [
              uri,
              if (Uri.tryParse(baseUrl)?.hasScheme == true) Uri.parse(baseUrl),
            ],
            requestHeaders: sourceProbeRequestHeaders(
              h,
              sourceId: sourceId ?? key,
            ),
            requestMethod: method,
            expectedContent:
                expectImage
                    ? SourceExpectedContent.image
                    : expectJson
                    ? SourceExpectedContent.json
                    : SourceExpectedContent.html,
          );
          throw SourceAccessException(decorated);
        }
        return {
          'status': response.statusCode,
          'headers': headers,
          'body':
              m['bytes'] == true
                  ? value
                  : utf8.decode(value, allowMalformed: true),
          'error': null,
        };
      }
      throw const HttpException('漫画源重定向过多');
    }

    try {
      return await read().timeout(const Duration(seconds: 35));
    } finally {
      removeCancel?.call();
      _httpClients.remove(client);
      client.close(force: true);
    }
  }

  /// Execute the source's image configuration, including JM's strip reorder.
  Future<Uint8List> transformImage(
    Uint8List bytes,
    Map<String, dynamic> config,
  ) async {
    var result = bytes;
    final onResponse = config['onResponse'];
    if (onResponse is JSInvokable) {
      final out = await Future<dynamic>.value(onResponse([result]));
      if (out is! Uint8List) {
        throw const FormatException('漫画图片处理返回了无效数据');
      }
      result = out;
    }
    final code = config['modifyImage'];
    if (code is! String || code.trim().isEmpty) return result;
    return _transformer.transform(result, (plan) {
      _activeImagePlan = plan;
      try {
        return evaluate(
              '(()=>{$code\n return modifyImage(new Image(0)).key;})()',
            )
            as int;
      } finally {
        _activeImagePlan = null;
      }
    });
  }

  Future<Map<String, dynamic>> imageConfig(
    String url,
    String comicId,
    String chapterId, {
    bool thumbnail = false,
  }) async {
    final method = thumbnail ? 'onThumbnailLoad' : 'onImageLoad';
    final value = evaluate(
      'Promise.resolve(__source.comic?.$method?.(${jsonEncode(url)},${jsonEncode(comicId)},${jsonEncode(chapterId)}) ?? {})',
    );
    final resolved = await Future<dynamic>.value(value);
    return resolved is Map
        ? Map<String, dynamic>.from(resolved)
        : <String, dynamic>{};
  }

  void releaseConfig(Map<String, dynamic> config) {
    for (final value in config.values) {
      if (value is JSInvokable) value.free();
    }
  }

  Future<Uint8List> loadImage(
    String url,
    String comicId,
    String chapterId, {
    bool thumbnail = false,
  }) async {
    var config = await imageConfig(
      url,
      comicId,
      chapterId,
      thumbnail: thumbnail,
    );
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final response = await _http({
            'url': config['url'] ?? url,
            'http_method': config['method'] ?? 'GET',
            'data': config['data'],
            'headers': {
              if (Uri.tryParse(baseUrl)?.hasScheme == true)
                'Referer': '${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/',
              if (config['headers'] is Map)
                ...Map<String, dynamic>.from(config['headers'] as Map),
            },
            'bytes': true,
            'expectImage': true,
          });
          if (response['status'] == 200) {
            return await transformImage(response['body'] as Uint8List, config);
          }
          throw HttpException('漫画图片加载失败（HTTP ${response['status']}）');
        } catch (error) {
          ReadRequest.current?.check();
          final fallback = config['onLoadFailed'];
          if (error is! SourceAccessException &&
              attempt == 0 &&
              fallback is JSInvokable) {
            final replacement = await Future<dynamic>.value(fallback([]));
            if (replacement is! Map) rethrow;
            releaseConfig(config);
            config = Map<String, dynamic>.from(replacement);
            continue;
          }
          rethrow;
        }
      }
      throw const HttpException('漫画图片加载失败');
    } finally {
      releaseConfig(config);
    }
  }

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    if (_closed) return;
    _closed = true;
    for (final client in _httpClients.toList()) {
      client.close(force: true);
    }
    try {
      for (final id in _loadingDialogs.toList()) {
        try {
          await Future<Object?>.value(
            onUi?.call({'method': 'UI', 'function': 'cancelLoading', 'id': id}),
          );
        } catch (_) {}
      }
      _loadingDialogs.clear();
      await Future.wait(
        _pendingCalls.toList().map(
          (f) => f.then<void>((_) {}, onError: (Object _, StackTrace __) {}),
        ),
      ).timeout(const Duration(seconds: 2), onTimeout: () => []);
      try {
        await _saving;
      } catch (_) {}
    } finally {
      _host.clear();
      _activeImagePlan = null;
      _accessIssues.clear();
      final engine = _engine;
      _engine = null;
      engine?.port.close();
      engine?.close();
    }
  }
}
