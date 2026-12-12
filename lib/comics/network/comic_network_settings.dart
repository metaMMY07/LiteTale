import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/io_client.dart';
import 'package:socks_socket/socks_connection.dart';

import '../domain/comic_models.dart';
import 'comic_headers.dart';
import 'comic_http.dart';
import 'kira_reader_protocol.dart';

enum ComicProxyMode { system, manual, direct }

enum ComicProxyType { http, socks5 }

class ComicProxyEndpoint {
  const ComicProxyEndpoint(
    this.host,
    this.port, [
    this.type = ComicProxyType.http,
  ]);

  final String host;
  final int port;
  final ComicProxyType type;

  static ComicProxyEndpoint? parse(
    String host,
    String port,
    ComicProxyType type,
  ) {
    final value = host.trim();
    final number = int.tryParse(port.trim());
    final address = InternetAddress.tryParse(value);
    if ((address == null &&
            !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9.-]*$').hasMatch(value)) ||
        number == null ||
        number < 1 ||
        number > 65535) {
      return null;
    }
    return ComicProxyEndpoint(value, number, type);
  }

  String get label => '${type.name.toUpperCase()} $_authority';
  String get _authority => Uri(host: host, port: port).authority;
}

/// COPY network preferences. Route groups and average-latency selection are
/// adapted from Kira v1.7.8 (MIT, see LICENSES/Kira-MIT.txt).
class ComicNetworkSettings extends ChangeNotifier with WidgetsBindingObserver {
  ComicNetworkSettings._();
  static final instance = ComicNetworkSettings._();
  static const routes = [kiraReaderRouteOne, kiraReaderRouteTwo];
  static const intervals = [1, 3, 6, 24];
  static const _storageKey = 'litetale.copy.network.v1';
  static const _probeTimeout = Duration(seconds: 4);
  static const _store = FlutterSecureStorage();

  Future<void>? _loaded;
  Timer? _timer;
  bool _foreground = true;
  int _networkRevision = 0;
  Future<void> _write = Future.value();
  ComicProxyMode _proxyMode = ComicProxyMode.system;
  ComicProxyEndpoint? _manualProxy;
  ComicProxyEndpoint? _systemProxy;
  int _route = 0;
  String? _fixedNode;
  bool _auto = false;
  int _interval = 1;
  DateTime? _lastTest;
  bool _testing = false;
  Map<String, int?> _latencies = const {};

  ComicProxyMode get proxyMode => _proxyMode;
  ComicProxyEndpoint? get manualProxy => _manualProxy;
  ComicProxyEndpoint? get systemProxy => _systemProxy;
  int get route => _route;
  String? get fixedNode => _fixedNode;
  bool get auto => _auto;
  int get interval => _interval;
  DateTime? get lastTest => _lastTest;
  bool get testing => _testing;
  Map<String, int?> get latencies => _latencies;
  int get networkRevision => _networkRevision;

  List<String> get readerBases {
    final fixed = _fixedNode;
    if (fixed != null) return [fixed];
    List<String> ordered(List<String> group) => [...group]..sort((a, b) {
      final difference = (_latencies[a] ?? 99999).compareTo(
        _latencies[b] ?? 99999,
      );
      return difference == 0
          ? group.indexOf(a).compareTo(group.indexOf(b))
          : difference;
    });
    return [...ordered(routes[_route]), ...ordered(routes[1 - _route])];
  }

  Future<void> ensureLoaded() => _loaded ??= _restore();

  Future<void> _restore() async {
    try {
      final raw = await _store
          .read(key: _storageKey)
          .timeout(const Duration(seconds: 2));
      final data = raw == null ? null : jsonDecode(raw);
      if (data is Map) {
        _route = data['route'] == 1 ? 1 : 0;
        final node = data['fixed'];
        if (node is String && routes.any((r) => r.contains(node))) {
          _fixedNode = node;
        }
        final mode = data['mode'];
        _proxyMode = ComicProxyMode.values.firstWhere(
          (v) => v.name == mode,
          orElse: () => ComicProxyMode.system,
        );
        _manualProxy = ComicProxyEndpoint.parse(
          '${data['host'] ?? ''}',
          '${data['port'] ?? ''}',
          data['type'] == 'socks5'
              ? ComicProxyType.socks5
              : ComicProxyType.http,
        );
        if (_proxyMode == ComicProxyMode.manual && _manualProxy == null) {
          _proxyMode = ComicProxyMode.system;
        }
        _auto = data['auto'] == true;
        final hours = data['interval'];
        _interval = intervals.contains(hours) ? hours as int : 1;
        final date = data['lastTest'];
        _lastTest = date is String ? DateTime.tryParse(date) : null;
      }
    } on Object {
      // Use defaults when the device preference store is unavailable.
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    await refreshSystemProxy();
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _schedule();
    if (_foreground) unawaited(refreshSystemProxy());
  }

  Future<void> refreshSystemProxy() async {
    ComicProxyEndpoint? next;
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final raw = await const MethodChannel('methods')
            .invokeMapMethod<String, dynamic>('copySystemProxy')
            .timeout(const Duration(seconds: 2));
        if (raw != null) {
          next = ComicProxyEndpoint.parse(
            '${raw['host'] ?? ''}',
            '${raw['port'] ?? ''}',
            ComicProxyType.http,
          );
        }
      } on Object {
        // The IO client can still apply the process proxy environment.
      }
    }
    if (_systemProxy?.label != next?.label) {
      _systemProxy = next;
      _invalidateMeasurements();
      notifyListeners();
    }
  }

  IOClient createClient() => IOClient(_httpClient(const Duration(seconds: 8)));

  HttpClient _httpClient(Duration timeout) {
    final client = HttpClient()..connectionTimeout = timeout;
    final endpoint =
        _proxyMode == ComicProxyMode.manual ? _manualProxy : _systemProxy;
    if (_proxyMode == ComicProxyMode.direct) {
      client.findProxy = (_) => 'DIRECT';
    } else if (endpoint != null && endpoint.type == ComicProxyType.socks5) {
      client.findProxy = (_) => 'DIRECT';
      client.connectionFactory = (uri, _, __) async {
        final ip =
            InternetAddress.tryParse(endpoint.host) ??
            (await InternetAddress.lookup(
              endpoint.host,
            ).timeout(timeout)).first;
        return SocksConnection.start(
          proxyHost: ip,
          proxyPort: endpoint.port,
          targetHost: uri.host,
          targetPort: uri.port,
          tlsHost: uri.scheme == 'https' ? uri.host : null,
          timeout: timeout,
        );
      };
    } else if (endpoint != null) {
      client.findProxy = (_) => 'PROXY ${endpoint._authority}';
    }
    return client;
  }

  Future<void> setProxy(ComicProxyMode value, {ComicProxyEndpoint? endpoint}) {
    if (value == ComicProxyMode.manual &&
        endpoint == null &&
        _manualProxy == null) {
      throw ArgumentError('手动代理需要服务器地址和端口');
    }
    _proxyMode = value;
    _manualProxy = endpoint ?? _manualProxy;
    _invalidateMeasurements();
    return _save();
  }

  void _invalidateMeasurements() {
    _latencies = const {};
    _networkRevision++;
  }

  Future<void> selectRoute(int value) {
    _route = RangeError.checkValidIndex(value, routes);
    _fixedNode = null;
    _networkRevision++;
    return _save();
  }

  Future<void> selectNode(String value) {
    final index = routes.indexWhere((r) => r.contains(value));
    if (index < 0) throw ArgumentError('未知的漫画节点');
    _route = index;
    _fixedNode = value;
    _networkRevision++;
    return _save();
  }

  Future<void> setAuto(bool value, {int? interval}) {
    _auto = value;
    if (intervals.contains(interval)) _interval = interval!;
    _networkRevision++;
    return _save();
  }

  Future<void> _save() {
    final data = jsonEncode({
      'mode': _proxyMode.name,
      'host': _manualProxy?.host,
      'port': _manualProxy?.port,
      'type': _manualProxy?.type.name,
      'route': _route,
      'fixed': _fixedNode,
      'auto': _auto,
      'interval': _interval,
      'lastTest': _lastTest?.toIso8601String(),
    });
    _schedule();
    notifyListeners();
    return _write = _write
        .catchError((Object _) {})
        .then((_) => _store.write(key: _storageKey, value: data));
  }

  void _schedule() {
    _timer?.cancel();
    if (!_auto || !_foreground || _testing) return;
    final due = _lastTest?.add(Duration(hours: _interval));
    final delay = due?.difference(DateTime.now()) ?? const Duration(seconds: 5);
    _timer = Timer(delay.isNegative ? const Duration(seconds: 5) : delay, () {
      unawaited(_runScheduledTest());
    });
  }

  Future<void> _runScheduledTest() async {
    try {
      await testConnections(switchToFastest: true);
    } on Object {
      // The results remain visible even if persistence fails.
    }
  }

  static final copyApi =
      Uri.parse(ComicSourceConfig.copy.discoveryApiBase!).origin;
  static final copyWeb = ComicSourceConfig.copy.webUri.origin;

  Future<void> testConnections({bool switchToFastest = false}) async {
    if (_testing) return;
    _testing = true;
    final revision = _networkRevision;
    notifyListeners();
    try {
      final results = await Future.wait([
        for (final route in routes)
          for (final base in route) _measure(base, reader: true),
        _measure(copyApi),
        _measure(copyWeb),
      ]);
      if (revision != _networkRevision) return;
      _latencies = Map.unmodifiable(Map.fromEntries(results));
      _lastTest = DateTime.now();
      if (switchToFastest && _auto && _foreground) {
        final previousRoute = _route;
        final previousNode = _fixedNode;
        if (_fixedNode == null) {
          var best = averageLatency(_route) ?? double.infinity;
          for (var i = 0; i < routes.length; i++) {
            final average = averageLatency(i);
            if (average != null && average < best) {
              _route = i;
              best = average;
            }
          }
        } else {
          var best = _latencies[_fixedNode] ?? 99999;
          for (final entry in results) {
            if (!routes.any((r) => r.contains(entry.key))) continue;
            final latency = entry.value;
            if (latency != null && latency < best) {
              _fixedNode = entry.key;
              _route = routes.indexWhere((r) => r.contains(entry.key));
              best = latency;
            }
          }
        }
        if (previousRoute != _route || previousNode != _fixedNode) {
          _networkRevision++;
        }
      }
      await _save();
    } finally {
      _testing = false;
      _schedule();
      notifyListeners();
    }
  }

  double? averageLatency(int index) {
    final values =
        routes[index].map((base) => _latencies[base]).whereType<int>();
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a + b) / values.length;
  }

  Future<MapEntry<String, int?>> _measure(
    String base, {
    bool reader = false,
  }) async {
    final watch = Stopwatch()..start();
    try {
      if (reader || base == copyApi) {
        // A TLS connection alone also succeeds against parked or error pages.
        final isReader = reader;
        final uri = Uri.parse(
          '$base${isReader ? '/api/v3/h5/discoverIndex/freeComic' : '/api/v3/h5/homeIndex2'}',
        ).replace(queryParameters: const {'platform': '3'});
        final response = await ComicHttpTransport(
          clientFactory: createClient,
        ).get(
          uri,
          requestTimeout: _probeTimeout,
          requestMaxBytes: 2 * 1024 * 1024,
          headers:
              isReader
                  ? kiraReaderHeaders
                  : comicPublicHeaders(ComicSourceConfig.copy),
        );
        final body = jsonDecode(response.text);
        if (response.statusCode != 200 ||
            body is! Map ||
            '${body['code']}' != '200' ||
            body['results'] is! Map) {
          return MapEntry(base, null);
        }
      } else {
        final client = _httpClient(_probeTimeout);
        try {
          final request = await client
              .openUrl('HEAD', Uri.parse(base))
              .timeout(_probeTimeout);
          request.abort();
        } finally {
          client.close(force: true);
        }
      }
      return MapEntry(base, watch.elapsedMilliseconds);
    } on Object {
      return MapEntry(base, null);
    }
  }
}
