import 'dart:async';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/read_diagnostics.dart';
import 'package:wild/services/source_access.dart';
import 'dart:io';
import 'dart:typed_data';

import 'rule_source_engine.dart';

/// An imported iOS source owns its public website session. Cookies never leave
/// this origin or share storage with a built-in source/account. Replacing the
/// adapter discards this small, memory-only session and any pending results.
class ScopedRuleSourceTransport implements RuleSourceTransport {
  ScopedRuleSourceTransport({
    required this.origin,
    this.userAgent,
    this.cookiesEnabled = false,
    this.diagnosticSource = 'rule',
    String? sourceId,
    SourceSessionAuthority? sessionAuthority,
    this.sourceRevision = 0,
  }) : sourceId = sourceId ?? diagnosticSource,
       sessionAuthority = sessionAuthority ?? SourceSessionAuthority.instance;
  final Uri origin;
  final String? userAgent;
  final bool cookiesEnabled;
  final String diagnosticSource;
  final String sourceId;
  final int sourceRevision;
  final SourceSessionAuthority sessionAuthority;
  final _cookies = <(String, String), _SessionCookie>{};
  DateTime? _cooldown;

  SourceSessionScope get _sessionScope => SourceSessionScope(
    sourceId: sourceId,
    sourceRevision: sourceRevision,
    accountGeneration: 0,
  );

  @override
  Future<RuleSourceHttpResponse> get(
    Uri uri, {
    required Duration timeout,
    required int maxBytes,
  }) async {
    if (uri.origin != origin.origin || uri.userInfo.isNotEmpty) {
      throw const FormatException('书源请求必须与来源站点同源');
    }
    final cooldown = _cooldown;
    if (cooldown != null && cooldown.isAfter(DateTime.now())) {
      throw StateError('原站请求过于频繁，请稍后重试');
    }
    final scope = ReadRequest.current;
    scope?.check();
    final client = HttpClient()..connectionTimeout = timeout;
    StreamIterator<List<int>>? iterator;
    final removeCancel = scope?.onCancel((_) => client.close(force: true));
    Future<RuleSourceHttpResponse> read() async {
      final request = await ReadDiagnostics.measure(
        diagnosticSource,
        'open_url',
        () => client.getUrl(uri),
      );
      scope?.check();
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.acceptHeader,
        'text/html,application/json;q=0.9,*/*;q=0.5',
      );
      final verified = sessionAuthority.headersFor(_sessionScope, uri);
      if (verified != null) {
        request.headers.set(HttpHeaders.userAgentHeader, verified.userAgent);
        final cookies = <String, String>{
          for (final cookie in verified.cookies) cookie.name: cookie.value,
        };
        if (cookiesEnabled) {
          // Verified values win. Local matches are ordered longest path first.
          for (final cookie in _matchingCookies(uri)) {
            cookies.putIfAbsent(cookie.name, () => cookie.value);
          }
        }
        if (cookies.isNotEmpty) {
          request.headers.set(
            HttpHeaders.cookieHeader,
            cookies.entries
                .map((entry) => '${entry.key}=${entry.value}')
                .join('; '),
          );
        }
      } else {
        if (userAgent != null) {
          request.headers.set(HttpHeaders.userAgentHeader, userAgent!);
        }
        if (cookiesEnabled) {
          request.cookies.addAll(
            _matchingCookies(uri).map((c) => Cookie(c.name, c.value)),
          );
        }
      }
      final response = await ReadDiagnostics.measure(
        diagnosticSource,
        'headers_wait',
        request.close,
      );
      if (cookiesEnabled) _remember(response.cookies, uri);
      final headers = <String, String>{};
      response.headers.forEach(
        (key, values) => headers[key.toLowerCase()] = values.join(', '),
      );
      if (response.statusCode == 429) {
        final retry = headers[HttpHeaders.retryAfterHeader];
        final seconds = int.tryParse(retry ?? '');
        DateTime? until;
        if (seconds != null) {
          until = DateTime.now().add(
            Duration(seconds: seconds.clamp(1, 604800)),
          );
        } else if (retry != null) {
          try {
            until = HttpDate.parse(retry);
          } on HttpException {
            /* default below */
          }
        }
        final now = DateTime.now();
        final latest = now.add(const Duration(days: 7));
        _cooldown =
            until == null || !until.isAfter(now)
                ? now.add(const Duration(seconds: 30))
                : until.isAfter(latest)
                ? latest
                : until;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        // Authentication, challenge and rate-limit responses need their
        // bounded body for classification. A redirect must not consume the
        // body because the engine validates Location itself.
        if (response.statusCode >= 400 && response.statusCode != 429) {
          final builder = BytesBuilder(copy: false);
          var size = 0;
          await for (final chunk in response) {
            scope?.check();
            if (size >= SourceAccessClassifier.maxProbeBytes) break;
            final remaining = SourceAccessClassifier.maxProbeBytes - size;
            builder.add(
              chunk.length <= remaining
                  ? chunk
                  : Uint8List.sublistView(
                    Uint8List.fromList(chunk),
                    0,
                    remaining,
                  ),
            );
            size += chunk.length;
          }
          return RuleSourceHttpResponse(
            statusCode: response.statusCode,
            headers: headers,
            bytes: builder.takeBytes(),
          );
        }
        await response.listen(null).cancel();
        return RuleSourceHttpResponse(
          statusCode: response.statusCode,
          headers: headers,
          bytes: Uint8List(0),
        );
      }
      scope?.check();
      final body = BytesBuilder(copy: false);
      var size = 0;
      final chunks = iterator = StreamIterator(response);
      await ReadDiagnostics.measure(diagnosticSource, 'body_read', () async {
        while (await chunks.moveNext()) {
          scope?.check();
          final chunk = chunks.current;
          size += chunk.length;
          if (size > maxBytes) throw const FormatException('书源响应超过大小上限');
          body.add(chunk);
        }
      });
      return RuleSourceHttpResponse(
        statusCode: response.statusCode,
        headers: headers,
        bytes: body.takeBytes(),
      );
    }

    var failed = false;
    try {
      final reading = read();
      return await (scope?.wait(reading) ?? reading).timeout(
        timeout,
        onTimeout: () {
          client.close(force: true);
          throw TimeoutException('书源请求超时', timeout);
        },
      );
    } catch (_) {
      failed = true;
      scope?.check();
      rethrow;
    } finally {
      removeCancel?.call();
      try {
        client.close(force: true);
        await iterator?.cancel();
      } catch (_) {
        // Closing a cancelled socket may fail the iterator as well. Preserve
        // the primary cancellation/timeout instead of presenting a network error.
        if (!failed) rethrow;
      }
    }
  }

  List<_SessionCookie> _matchingCookies(Uri uri) {
    final now = DateTime.now();
    _cookies.removeWhere((_, value) => value.expires?.isBefore(now) == true);
    return _cookies.values.where((c) => c.matches(uri)).toList()
      ..sort((a, b) => b.path.length.compareTo(a.path.length));
  }

  void _remember(List<Cookie> cookies, Uri uri) {
    final requestHost = uri.host.toLowerCase();
    final lastSlash = uri.path.lastIndexOf('/');
    final defaultPath =
        lastSlash < 0 ? '/' : uri.path.substring(0, lastSlash + 1);
    for (final cookie in cookies.take(64)) {
      final domain = cookie.domain?.toLowerCase().replaceFirst(
        RegExp(r'^\.'),
        '',
      );
      if (domain != null &&
          domain.isNotEmpty &&
          requestHost != domain &&
          !requestHost.endsWith('.$domain')) {
        continue;
      }
      final specifiedPath = cookie.path;
      final path =
          specifiedPath != null && specifiedPath.startsWith('/')
              ? specifiedPath
              : defaultPath;
      final key = (cookie.name, path);
      final expires =
          cookie.maxAge != null
              ? DateTime.now().add(
                Duration(seconds: cookie.maxAge!.clamp(0, 604800)),
              )
              : cookie.expires;
      if (cookie.name.length + cookie.value.length > 4096 ||
          expires?.isAfter(DateTime.now()) == false) {
        _cookies.remove(key);
        continue;
      }
      _cookies.remove(key);
      _cookies[key] = _SessionCookie(
        cookie.name,
        cookie.value,
        path,
        cookie.secure,
        expires,
      );
      while (_cookies.length > 64) {
        _cookies.remove(_cookies.keys.first);
      }
    }
  }
}

class _SessionCookie {
  const _SessionCookie(
    this.name,
    this.value,
    this.path,
    this.secure,
    this.expires,
  );
  final String name, value, path;
  final bool secure;
  final DateTime? expires;
  bool matches(Uri uri) {
    final targetPath = uri.path.isEmpty ? '/' : uri.path;
    return (!secure || uri.scheme == 'https') &&
        (targetPath == path ||
            (targetPath.startsWith(path) &&
                (path.endsWith('/') ||
                    targetPath.substring(path.length).startsWith('/'))));
  }
}
