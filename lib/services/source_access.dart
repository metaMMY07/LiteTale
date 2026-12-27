import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// What a post-verification read must look like. The probe never treats a
/// generic 200 or a closed WebView as success.
enum SourceExpectedContent { any, json, html, image }

/// The resource that failed, so a visible verification UI can present the
/// right action instead of a generic "open website" button.
enum SourceAccessResource {
  discovery,
  search,
  detail,
  chapters,
  chapter,
  image,
  account,
  other,
}

enum SourceAccessKind {
  verificationRequired,
  loginRequired,
  rateLimited,
  hardDenied,
  unexpectedContent,
  network,
}

/// A typed, non-secret description of an access failure.
///
/// `target` is the request that failed. `verificationUri` is the visible page
/// the user may open in the app. Neither contains account tokens or cookies.
class SourceAccessIssue {
  const SourceAccessIssue({
    required this.kind,
    required this.sourceId,
    required this.resource,
    required this.target,
    required this.verificationUri,
    this.sourceRevision = 0,
    this.accountGeneration = 0,
    this.statusCode,
    this.retryAfter,
    this.headers = const {},
    this.message = '',
    this.allowedOrigins = const [],
    this.expectedContent = SourceExpectedContent.any,
    this.probeTimeout,
    this.probeMaxBytes,
    this.requestHeaders = const {},
    this.requestMethod = 'GET',
  });

  final SourceAccessKind kind;
  final String sourceId;
  final int sourceRevision;
  final int accountGeneration;
  final SourceAccessResource resource;
  final Uri target;
  final Uri verificationUri;
  final int? statusCode;
  final Duration? retryAfter;
  final Map<String, String> headers;
  final String message;

  /// Exact origins that a browser session may be read for. Empty means the
  /// target/verification origins only. Never a wildcard or root-domain suffix.
  final List<Uri> allowedOrigins;
  final SourceExpectedContent expectedContent;

  /// Optional source-specific probe budget; null uses the shared defaults.
  final Duration? probeTimeout;
  final int? probeMaxBytes;

  /// Non-secret content-negotiation headers from the failed GET. Cookies and
  /// account credentials are supplied only by the scoped browser grant.
  final Map<String, String> requestHeaders;
  final String requestMethod;

  bool get isRecoverable =>
      kind == SourceAccessKind.verificationRequired ||
      kind == SourceAccessKind.loginRequired;

  SourceSessionScope get sessionScope => SourceSessionScope(
    sourceId: sourceId,
    sourceRevision: sourceRevision,
    accountGeneration: accountGeneration,
  );

  List<Uri> get trustedOrigins {
    final values =
        allowedOrigins.isEmpty
            ? <Uri>[target, verificationUri]
            : allowedOrigins;
    final result = <String, Uri>{};
    for (final value in values) {
      if (!{'http', 'https'}.contains(value.scheme) ||
          value.host.isEmpty ||
          value.userInfo.isNotEmpty) {
        continue;
      }
      final origin = Uri(
        scheme: value.scheme.toLowerCase(),
        host: value.host.toLowerCase(),
        port: value.hasPort ? value.port : null,
      );
      result[origin.origin] = origin;
    }
    return List<Uri>.unmodifiable(result.values);
  }

  String get dedupeKey =>
      '$sourceId|$sourceRevision|$accountGeneration|'
      '${kind.name}|${resource.name}|$target|$verificationUri';

  SourceAccessIssue copyWith({
    SourceAccessKind? kind,
    String? sourceId,
    int? sourceRevision,
    int? accountGeneration,
    Uri? target,
    Uri? verificationUri,
    int? statusCode,
    Duration? retryAfter,
    String? message,
    List<Uri>? allowedOrigins,
    SourceExpectedContent? expectedContent,
    Duration? probeTimeout,
    int? probeMaxBytes,
    Map<String, String>? requestHeaders,
    String? requestMethod,
  }) => SourceAccessIssue(
    kind: kind ?? this.kind,
    sourceId: sourceId ?? this.sourceId,
    sourceRevision: sourceRevision ?? this.sourceRevision,
    accountGeneration: accountGeneration ?? this.accountGeneration,
    resource: resource,
    target: target ?? this.target,
    verificationUri: verificationUri ?? this.verificationUri,
    statusCode: statusCode ?? this.statusCode,
    retryAfter: retryAfter ?? this.retryAfter,
    headers: headers,
    message: message ?? this.message,
    allowedOrigins: allowedOrigins ?? this.allowedOrigins,
    expectedContent: expectedContent ?? this.expectedContent,
    probeTimeout: probeTimeout ?? this.probeTimeout,
    probeMaxBytes: probeMaxBytes ?? this.probeMaxBytes,
    requestHeaders: requestHeaders ?? this.requestHeaders,
    requestMethod: requestMethod ?? this.requestMethod,
  );

  @override
  String toString() =>
      'SourceAccessIssue(${kind.name}, ${resource.name}, '
      '${statusCode ?? 'no-status'}, $target)';
}

class SourceAccessException implements Exception {
  const SourceAccessException(this.issue);

  final SourceAccessIssue issue;

  @override
  String toString() =>
      issue.message.isEmpty ? '来源访问需要处理：${issue.kind.name}' : issue.message;
}

/// Scope identity for a browser session grant. A source id alone is not enough:
/// rule sources sharing a domain still differ here, and account generation
/// prevents a logged-out account from consuming a previous grant.
class SourceSessionScope {
  const SourceSessionScope({
    required this.sourceId,
    required this.sourceRevision,
    required this.accountGeneration,
  });

  factory SourceSessionScope.fromIssue(SourceAccessIssue issue) =>
      issue.sessionScope;

  final String sourceId;
  final int sourceRevision;
  final int accountGeneration;

  String get key => '$sourceId|$sourceRevision|$accountGeneration';

  @override
  bool operator ==(Object other) =>
      other is SourceSessionScope && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'SourceSessionScope($key)';
}

/// A platform cookie snapshot. Values are never logged or included in errors.
class SourceBrowserCookie {
  const SourceBrowserCookie({
    required this.name,
    required this.value,
    required this.domain,
    this.path = '/',
    this.secure = true,
    this.httpOnly = false,
    this.expiresAt,
  });

  final String name;
  final String value;
  final String domain;
  final String path;
  final bool secure;
  final bool httpOnly;
  final DateTime? expiresAt;

  bool matches(Uri target, {DateTime? now}) {
    if (name.isEmpty || !{'http', 'https'}.contains(target.scheme)) {
      return false;
    }
    // The caller has already authorized this exact origin. The suffix check is
    // standard cookie-domain matching only; it must never authorize a source or
    // expand a verification origin to sibling subdomains.
    if (secure && target.scheme != 'https') return false;
    final current = now ?? DateTime.now();
    if (expiresAt != null && !expiresAt!.isAfter(current)) return false;
    final host = target.host.toLowerCase();
    final normalized = domain.toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    if (normalized.isEmpty) return false;
    if (host != normalized && !host.endsWith('.$normalized')) return false;
    final cookiePath = path.isEmpty ? '/' : path;
    final targetPath = target.path.isEmpty ? '/' : target.path;
    if (!(targetPath == cookiePath ||
        targetPath.startsWith(
          cookiePath.endsWith('/') ? cookiePath : '$cookiePath/',
        ))) {
      return false;
    }
    return true;
  }

  static SourceBrowserCookie? fromChannel(Object? raw, {required Uri origin}) {
    if (raw is! Map) return null;
    final map = Map<Object?, Object?>.from(raw);
    final name = map['name']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    final value = map['value']?.toString() ?? '';
    final domain =
        (map['domain']?.toString().trim().isNotEmpty == true
                ? map['domain'].toString().trim()
                : origin.host)
            .toLowerCase();
    final path = map['path']?.toString().trim() ?? '/';
    final rawExpiry = map['expiresAt'];
    DateTime? expiresAt;
    if (rawExpiry is num && rawExpiry.isFinite && rawExpiry > 0) {
      const maxEpochMs = 8640000000000000;
      final scaled = rawExpiry < 1000000000000 ? rawExpiry * 1000 : rawExpiry;
      final millis =
          scaled >= maxEpochMs
              ? maxEpochMs
              : scaled.truncate().clamp(1, maxEpochMs);
      expiresAt = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
    }
    return SourceBrowserCookie(
      name: name,
      value: value,
      domain: domain,
      path: path.isEmpty ? '/' : path,
      secure: map['secure'] == true || origin.scheme == 'https',
      httpOnly: map['httpOnly'] == true,
      expiresAt: expiresAt,
    );
  }
}

class SourceBrowserSession {
  const SourceBrowserSession({
    required this.scope,
    required this.userAgent,
    required this.cookiesByOrigin,
    required this.capturedAt,
  });

  final SourceSessionScope scope;
  final String userAgent;

  /// Keys are exact origins (scheme + host + port). No wildcard is accepted.
  final Map<String, List<SourceBrowserCookie>> cookiesByOrigin;
  final DateTime capturedAt;
}

class SourceSessionRequestHeaders {
  const SourceSessionRequestHeaders({
    required this.userAgent,
    required this.cookies,
    required this.cookieHeader,
  });

  final String userAgent;
  final List<SourceBrowserCookie> cookies;
  final String cookieHeader;
}

class SourceSessionGrant {
  const SourceSessionGrant({
    required this.scope,
    required this.userAgent,
    required this.cookiesByOrigin,
    required this.allowedOrigins,
    required this.issuedAt,
    required this.expiresAt,
  });

  final SourceSessionScope scope;
  final String userAgent;
  final Map<String, List<SourceBrowserCookie>> cookiesByOrigin;
  final Set<String> allowedOrigins;
  final DateTime issuedAt;
  final DateTime expiresAt;

  bool get isExpired => !expiresAt.isAfter(DateTime.now());

  bool allows(Uri target) => allowedOrigins.contains(target.origin);

  SourceSessionRequestHeaders? headersFor(Uri target, {DateTime? now}) {
    final current = now ?? DateTime.now();
    if (!expiresAt.isAfter(current) || !allows(target)) return null;
    final cookies = <SourceBrowserCookie>[
      for (final cookie in cookiesByOrigin[target.origin] ?? const [])
        if (cookie.matches(target, now: current)) cookie,
    ]..sort((a, b) => b.path.length.compareTo(a.path.length));
    final selected = <String, SourceBrowserCookie>{};
    for (final cookie in cookies) {
      selected.putIfAbsent(cookie.name, () => cookie);
    }
    final header = selected.values
        .map((cookie) => '${cookie.name}=${cookie.value}')
        .join('; ');
    return SourceSessionRequestHeaders(
      userAgent: userAgent,
      cookies: List<SourceBrowserCookie>.unmodifiable(selected.values),
      cookieHeader: header,
    );
  }
}

abstract interface class SourceBrowserSessionReader {
  Future<SourceBrowserSession?> read(SourceAccessIssue issue);
}

/// New method on the existing `litetale/web_session` channel. Neon implements
/// the native side; the method must read the platform cookie store for the
/// exact supplied origins and the visible WebView's `navigator.userAgent`, not
/// `document.cookie` and not every cookie in the app.
class MethodChannelSourceBrowserSessionReader
    implements SourceBrowserSessionReader {
  const MethodChannelSourceBrowserSessionReader({
    this.channel = const MethodChannel('litetale/web_session'),
  });

  static const method = 'captureScopedSession';
  final MethodChannel channel;

  @override
  Future<SourceBrowserSession?> read(SourceAccessIssue issue) async {
    final origins = issue.trustedOrigins;
    if (origins.isEmpty) return null;
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        method,
        <String, Object?>{
          'scopeId': issue.sourceId,
          'sourceRevision': issue.sourceRevision,
          'accountGeneration': issue.accountGeneration,
          'origins': [for (final origin in origins) origin.toString()],
          'target': issue.target.toString(),
          'expectedContent': issue.expectedContent.name,
        },
      );
      if (raw == null) return null;
      final userAgent = raw['userAgent']?.toString().trim() ?? '';
      if (userAgent.isEmpty) return null;
      final rawCookies = raw['cookiesByOrigin'];
      if (rawCookies is! Map) return null;
      final allowed = {for (final origin in origins) origin.origin};
      final cookiesByOrigin = <String, List<SourceBrowserCookie>>{};
      for (final entry in rawCookies.entries) {
        final originText = entry.key.toString();
        final origin = Uri.tryParse(originText);
        if (origin == null || !allowed.contains(origin.origin)) continue;
        final values = entry.value;
        if (values is! List) continue;
        final cookies = <SourceBrowserCookie>[];
        for (final value in values) {
          final cookie = SourceBrowserCookie.fromChannel(value, origin: origin);
          if (cookie != null) cookies.add(cookie);
        }
        cookiesByOrigin[origin.origin] = List.unmodifiable(cookies);
      }
      return SourceBrowserSession(
        scope: issue.sessionScope,
        userAgent: userAgent,
        cookiesByOrigin: cookiesByOrigin,
        capturedAt: DateTime.now(),
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } on FormatException {
      return null;
    }
  }
}

abstract interface class SourceSessionProbe {
  Future<bool> verify(SourceAccessIssue issue, SourceSessionGrant grant);
}

/// One bounded GET with the candidate session. It never performs a write or a
/// retry. A successful status alone is insufficient: JSON must carry a 200
/// business result, images must be images and rule HTML must not still be a
/// challenge/login page.
class HttpSourceSessionProbe implements SourceSessionProbe {
  HttpSourceSessionProbe({
    http.Client Function()? clientFactory,
    this.timeout = const Duration(seconds: 18),
    this.maxBytes = 8 * 1024 * 1024,
    DateTime Function()? now,
  }) : _clientFactory = clientFactory ?? http.Client.new,
       _now = now ?? DateTime.now;

  final http.Client Function() _clientFactory;
  final Duration timeout;
  final int maxBytes;
  final DateTime Function() _now;

  @override
  Future<bool> verify(SourceAccessIssue issue, SourceSessionGrant grant) async {
    // A read-only GET must not stand in for a POST/login/favorite mutation.
    if (issue.requestMethod.toUpperCase() != 'GET') return false;
    final headers = grant.headersFor(issue.target, now: _now());
    if (headers == null) return false;
    final client = _clientFactory();
    Future<bool> read() async {
      final request =
          http.Request('GET', issue.target)
            ..followRedirects = false
            ..headers.addAll(
              sourceProbeRequestHeaders(
                issue.requestHeaders,
                sourceId: issue.sourceId,
              ),
            )
            ..headers['User-Agent'] = headers.userAgent
            ..headers['accept-encoding'] = 'gzip';
      request.headers.putIfAbsent(
        'accept',
        () => 'text/html,application/json;q=0.9,*/*;q=0.5',
      );
      if (headers.cookieHeader.isNotEmpty) {
        request.headers['Cookie'] = headers.cookieHeader;
      }
      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) return false;
      final limit = issue.probeMaxBytes ?? maxBytes;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        if (builder.length + chunk.length > limit) return false;
        builder.add(chunk);
      }
      final responseHeaders = <String, String>{
        for (final entry in response.headers.entries)
          entry.key.toLowerCase(): entry.value,
      };
      return _matchesExpected(issue, responseHeaders, builder.takeBytes());
    }

    try {
      // The deadline covers headers and the complete response body together.
      return await read().timeout(
        issue.probeTimeout ?? timeout,
        onTimeout: () {
          client.close();
          return false;
        },
      );
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  bool _matchesExpected(
    SourceAccessIssue issue,
    Map<String, String> headers,
    Uint8List bytes,
  ) {
    if (bytes.isEmpty) return false;
    final contentType = (headers['content-type'] ?? '').toLowerCase();
    final html =
        contentType.contains('text/html') ||
        utf8
            .decode(
              bytes.take(1024).toList(growable: false),
              allowMalformed: true,
            )
            .trimLeft()
            .startsWith('<');
    final challenge = SourceAccessClassifier.classify(
      statusCode: 200,
      headers: headers,
      resource: issue.resource,
      target: issue.target,
      verificationUri: issue.verificationUri,
      body: bytes,
      sourceId: issue.sourceId,
      expectJson: issue.expectedContent == SourceExpectedContent.json,
      expectImage: issue.expectedContent == SourceExpectedContent.image,
    );
    if (challenge != null) return false;
    switch (issue.expectedContent) {
      case SourceExpectedContent.json:
        return _validJson(bytes, issue: issue);
      case SourceExpectedContent.image:
        return _imageMime(bytes) != null;
      case SourceExpectedContent.html:
        return html && !SourceAccessClassifier.looksLikeLoginForm(bytes);
      case SourceExpectedContent.any:
        if (_validJson(bytes, issue: issue)) return true;
        if (_imageMime(bytes) != null) return true;
        return html && !SourceAccessClassifier.looksLikeLoginForm(bytes);
    }
  }

  bool _validJson(Uint8List bytes, {required SourceAccessIssue issue}) {
    try {
      final value = jsonDecode(utf8.decode(bytes));
      if (value is! Map) return false;
      final error = value['error'];
      if (error != null && error != false && error != 0 && error != '') {
        return false;
      }
      if (value['success'] == false) return false;
      if (issue.target.host == 'www.pixiv.net' &&
          issue.target.path.startsWith('/ajax/')) {
        final body = value['body'];
        if (value['error'] != false || body == null) return false;
        final path = issue.target.path;
        if (path.endsWith('/content_titles')) {
          return body is List &&
              body.isNotEmpty &&
              body.every((v) => v is Map && v['id'] != null);
        }
        if (path.endsWith('/pages')) {
          return body is List &&
              body.isNotEmpty &&
              body.every(
                (v) =>
                    v is Map &&
                    v['urls'] is Map &&
                    '${v['urls']['original'] ?? ''}'.startsWith('https://'),
              );
        }
        if (RegExp(r'^/ajax/novel/\d+$').hasMatch(path)) {
          return body is Map &&
              body['id'] != null &&
              (issue.resource != SourceAccessResource.chapter ||
                  (body['content'] is String &&
                      (body['content'] as String).trim().isNotEmpty));
        }
        if (RegExp(r'^/ajax/illust/\d+$').hasMatch(path)) {
          return body is Map && body['id'] != null && body['title'] is String;
        }
        if (path.startsWith('/ajax/search/')) {
          return body is Map &&
              [
                'novel',
                'manga',
                'illustManga',
                'illust',
              ].any((key) => body[key] is Map && body[key]['data'] is List);
        }
        return body is Map && body.isNotEmpty;
      }
      final code = value['code'];
      if (issue.sourceId == 'copy' &&
          (code?.toString() != '200' || value['results'] is! Map)) {
        return false;
      }
      if (issue.sourceId == 'copy') {
        final results = value['results'] as Map;
        if (issue.resource == SourceAccessResource.detail &&
            (results['comic'] is! Map ||
                '${results['comic']['name'] ?? ''}'.isEmpty)) {
          return false;
        }
        if (issue.resource == SourceAccessResource.chapters &&
            results['list'] is! List) {
          return false;
        }
        if (issue.resource == SourceAccessResource.chapter) {
          final chapter = results['chapter'];
          if (chapter is! Map ||
              chapter['contents'] is! List ||
              (chapter['contents'] as List).isEmpty) {
            return false;
          }
          final size = num.tryParse('${chapter['size'] ?? 0}') ?? 0;
          if ((chapter['contents'] as List).length < size) return false;
        }
      }
      if (const {'venera_jm', 'jm'}.contains(issue.sourceId) &&
          (code?.toString() != '200' ||
              value['data'] is! String ||
              (value['data'] as String).isEmpty)) {
        return false;
      }
      final numericCode =
          code is num
              ? code
              : code is String
              ? num.tryParse(code)
              : null;
      if (code == false ||
          (numericCode != null && (numericCode < 0 || numericCode >= 400))) {
        return false;
      }
      final hasPayload =
          value['data'] != null ||
          value['results'] != null ||
          value['body'] != null ||
          value['list'] != null;
      return hasPayload || numericCode == 200 || numericCode == 0;
    } on FormatException {
      return false;
    }
  }

  static String? _imageMime(Uint8List bytes) {
    bool starts(List<int> prefix, [int offset = 0]) {
      if (bytes.length < offset + prefix.length) return false;
      for (var i = 0; i < prefix.length; i++) {
        if (bytes[offset + i] != prefix[i]) return false;
      }
      return true;
    }

    if (starts([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return 'image/png';
    }
    if (starts([0xff, 0xd8, 0xff])) return 'image/jpeg';
    if (starts([0x47, 0x49, 0x46, 0x38])) return 'image/gif';
    if (starts([0x52, 0x49, 0x46, 0x46]) &&
        starts([0x57, 0x45, 0x42, 0x50], 8)) {
      return 'image/webp';
    }
    if (starts([0x42, 0x4d])) return 'image/bmp';
    if (starts([0x66, 0x74, 0x79, 0x70], 4) &&
        (starts([0x61, 0x76, 0x69, 0x66], 8) ||
            starts([0x61, 0x76, 0x69, 0x73], 8))) {
      return 'image/avif';
    }
    return null;
  }
}

class SourceSessionAuthority {
  SourceSessionAuthority({
    SourceBrowserSessionReader? reader,
    SourceSessionProbe? probe,
    this.lifetime = const Duration(minutes: 30),
    DateTime Function()? now,
  }) : reader = reader ?? const MethodChannelSourceBrowserSessionReader(),
       probe = probe ?? HttpSourceSessionProbe(),
       _now = now ?? DateTime.now;

  /// Shared authority for built-in and imported sources, and the visible
  /// recovery page. Callers may create an isolated authority explicitly.
  static final SourceSessionAuthority instance = SourceSessionAuthority();

  final SourceBrowserSessionReader reader;
  final SourceSessionProbe probe;
  final Duration lifetime;
  final DateTime Function() _now;
  final _grants = <String, SourceSessionGrant>{};

  Future<bool> confirm(SourceAccessIssue issue) async {
    if (!issue.isRecoverable || issue.kind == SourceAccessKind.rateLimited) {
      return false;
    }
    SourceBrowserSession? session;
    try {
      session = await reader.read(issue);
    } catch (_) {
      return false;
    }
    if (session == null) return false;
    return confirmSession(issue, session);
  }

  Future<bool> confirmSession(
    SourceAccessIssue issue,
    SourceBrowserSession session, {
    bool allowManualVerification = false,
  }) async {
    final canReview =
        issue.isRecoverable ||
        (allowManualVerification && issue.kind != SourceAccessKind.rateLimited);
    if (!canReview || issue.kind == SourceAccessKind.rateLimited) {
      return false;
    }
    if (session.scope != issue.sessionScope) return false;
    final allowedOrigins = issue.trustedOrigins;
    if (allowedOrigins.isEmpty || session.userAgent.trim().isEmpty) {
      return false;
    }
    final allowed = {for (final origin in allowedOrigins) origin.origin};
    for (final origin in session.cookiesByOrigin.keys) {
      if (!allowed.contains(origin)) return false;
    }
    final issuedAt = _now();
    final candidate = SourceSessionGrant(
      scope: issue.sessionScope,
      userAgent: session.userAgent.trim(),
      cookiesByOrigin: session.cookiesByOrigin,
      allowedOrigins: allowed,
      issuedAt: issuedAt,
      expiresAt: issuedAt.add(lifetime),
    );
    final key = issue.sessionScope.key;
    bool accepted;
    try {
      accepted = await probe.verify(issue, candidate);
    } catch (_) {
      _grants.remove(key);
      return false;
    }
    if (!accepted) {
      _grants.remove(key);
      return false;
    }
    _grants[key] = candidate;
    return true;
  }

  SourceSessionRequestHeaders? headersFor(
    SourceSessionScope scope,
    Uri target,
  ) => _grants[scope.key]?.headersFor(target, now: _now());

  bool hasGrant(SourceAccessIssue issue) {
    final grant = _grants[issue.sessionScope.key];
    if (grant == null || !grant.expiresAt.isAfter(_now())) return false;
    return grant.allows(issue.target);
  }

  void invalidateScope(SourceSessionScope scope) {
    _grants.remove(scope.key);
  }

  void invalidateSource(String sourceId) {
    _grants.removeWhere((key, _) => key.startsWith('$sourceId|'));
  }

  void clear() => _grants.clear();

  int get activeGrantCount => _grants.length;
}

/// Never accept cookie/auth/host overrides from failure metadata. Preserve the
/// public headers that COPY and other APIs use to select the response format.
Map<String, String> sourceProbeRequestHeaders(
  Map<String, String> headers, {
  String? sourceId,
}) => {
  for (final entry in headers.entries)
    if (const {
          'accept',
          'content-type',
          'accept-language',
          'origin',
          'referer',
          'platform',
          'version',
          'versioncode',
          'webp',
          'region',
          'source',
          'dt',
          'deviceinfo',
          'x-auth-timestamp',
          'x-auth-signature',
          'device',
          'pseudoid',
          'umstring',
          'sec-fetch-site',
          'sec-fetch-mode',
          'sec-fetch-dest',
          'x-requested-with',
        }.contains(entry.key.toLowerCase()) ||
        (sourceId == 'venera_jm' &&
            const {'token', 'tokenparam'}.contains(entry.key.toLowerCase())))
      entry.key.toLowerCase(): entry.value,
};

/// Response classification shared by built-in and imported sources.
///
/// Challenge detection deliberately reads only a capped prefix and never
/// treats a Cloudflare cookie or a generic 403 as proof that verification is
/// possible. A successful HTTP status is also checked before JSON/image
/// parsing, because a 200 HTML challenge otherwise surfaces as a decode error.
abstract final class SourceAccessClassifier {
  static const maxProbeBytes = 16 * 1024;

  static SourceAccessIssue? classify({
    required int statusCode,
    required Map<String, String> headers,
    required SourceAccessResource resource,
    required Uri target,
    required Uri verificationUri,
    Uint8List? body,
    String sourceId = 'unknown',
    int sourceRevision = 0,
    int accountGeneration = 0,
    bool expectJson = false,
    bool expectImage = false,
  }) {
    final lowerHeaders = <String, String>{
      for (final entry in headers.entries) entry.key.toLowerCase(): entry.value,
    };
    final safeHeaders =
        <String, String>{...lowerHeaders}
          ..remove('set-cookie')
          ..remove('cookie')
          ..remove('authorization');
    final contentType = (lowerHeaders['content-type'] ?? '').toLowerCase();
    final prefix = _probe(body);
    final challenge =
        lowerHeaders['cf-mitigated']?.toLowerCase().contains('challenge') ==
            true ||
        _containsChallenge(prefix);
    final html =
        contentType.contains('text/html') ||
        prefix.trimLeft().startsWith('<!doctype') ||
        prefix.trimLeft().startsWith('<html');
    SourceAccessIssue? issue(
      SourceAccessKind kind,
      String message, {
      Duration? retryAfter,
    }) => SourceAccessIssue(
      kind: kind,
      sourceId: sourceId,
      sourceRevision: sourceRevision,
      accountGeneration: accountGeneration,
      resource: resource,
      target: target,
      verificationUri: verificationUri,
      statusCode: statusCode,
      retryAfter: retryAfter,
      headers: safeHeaders,
      message: message,
    );

    if (statusCode == 401) {
      return issue(SourceAccessKind.loginRequired, '登录已失效，请重新登录。');
    }
    if (statusCode == 429) {
      return issue(
        SourceAccessKind.rateLimited,
        '原站请求过于频繁，请稍后重试。',
        retryAfter: _retryAfter(lowerHeaders),
      );
    }
    if (statusCode == 403) {
      return challenge
          ? issue(SourceAccessKind.verificationRequired, '原站要求完成浏览器验证。')
          : issue(SourceAccessKind.hardDenied, '原站拒绝访问，当前请求无法继续。');
    }
    if (statusCode < 200 || statusCode >= 300) {
      return null;
    }
    if (challenge) {
      return issue(SourceAccessKind.verificationRequired, '原站要求完成浏览器验证。');
    }
    if (expectJson && html) {
      return _loginMarker(prefix)
          ? issue(SourceAccessKind.loginRequired, '原站要求登录后继续。')
          : issue(SourceAccessKind.unexpectedContent, '原站返回了非 JSON 内容。');
    }
    if (expectImage && html) {
      return _loginMarker(prefix)
          ? issue(SourceAccessKind.loginRequired, '图片请求被登录页拦截。')
          : issue(SourceAccessKind.unexpectedContent, '图片请求返回了网页内容。');
    }
    return null;
  }

  static Duration? _retryAfter(Map<String, String> headers) {
    final raw = headers[HttpHeaders.retryAfterHeader]?.trim();
    if (raw == null || raw.isEmpty) return null;
    final seconds = int.tryParse(raw);
    if (seconds != null) {
      return Duration(seconds: seconds.clamp(1, 7 * 24 * 60 * 60));
    }
    try {
      final parsed = HttpDate.parse(raw);
      final remaining = parsed.difference(DateTime.now());
      if (remaining.inSeconds <= 0) {
        return const Duration(seconds: 1);
      }
      return remaining > const Duration(days: 7)
          ? const Duration(days: 7)
          : remaining;
    } on HttpException {
      return null;
    }
  }

  static String _probe(Uint8List? body) {
    if (body == null || body.isEmpty) return '';
    return utf8
        .decode(
          body.take(maxProbeBytes).toList(growable: false),
          allowMalformed: true,
        )
        .toLowerCase();
  }

  static bool _containsChallenge(String value) =>
      value.contains('cf_chl_opt') ||
      value.contains('cf-chl-') ||
      value.contains('challenge-platform') ||
      value.contains('just a moment') ||
      value.contains('attention required') ||
      value.contains('checking your browser');

  /// Stronger than the generic login marker: used only by HTML post-verification
  /// probes, where a normal page may legitimately contain a login link.
  static bool looksLikeLoginForm(Uint8List body) {
    final value = _probe(body);
    return value.contains('name="password"') ||
        value.contains("name='password'") ||
        value.contains('type="password"') ||
        value.contains("type='password'") ||
        value.contains('loginbyaccount');
  }

  static bool _loginMarker(String value) =>
      value.contains('/login') ||
      value.contains('loginbyaccount') ||
      value.contains('name="password"') ||
      value.contains('登录');
}

/// The UI implements this; the core never opens a hidden browser itself.
abstract interface class SourceVerificationPresenter {
  Future<bool> present(SourceVerificationRequest request);
}

class SourceVerificationRequest {
  const SourceVerificationRequest(this.issue);
  final SourceAccessIssue issue;
  String get dedupeKey => issue.dedupeKey;
}

/// Deduplicates concurrent failures from the same source/request and lets the
/// visible verification page resolve them after a real business recheck.
class SourceVerificationBroker {
  SourceVerificationBroker({this.presenter, this.sessionAuthority});

  SourceVerificationPresenter? presenter;

  /// When supplied, a presenter returning true is not enough: a verified
  /// session grant for this exact source/account/origin must already exist.
  SourceSessionAuthority? sessionAuthority;
  final _active = <String, Future<bool>>{};
  int _generation = 0;

  Future<bool> verify(SourceAccessIssue issue) {
    if (!issue.isRecoverable) {
      return Future<bool>.value(false);
    }
    final key = issue.dedupeKey;
    final existing = _active[key];
    if (existing != null) return existing;
    final presenter = this.presenter;
    if (presenter == null) return Future<bool>.value(false);
    final generation = _generation;
    late final Future<bool> pending;
    pending = presenter
        .present(SourceVerificationRequest(issue))
        .then((value) async {
          if (generation != _generation) return false;
          if (!value) return false;
          final authority = sessionAuthority;
          if (authority == null) return true;
          if (authority.hasGrant(issue)) {
            return generation == _generation;
          }
          // A presenter that only popped the page is not proof. If the visible
          // page did not already confirm a grant, capture the verified browser
          // scope and re-read the failed target before reporting success.
          final accepted = await authority.confirm(issue);
          if (generation != _generation) {
            authority.invalidateScope(issue.sessionScope);
            return false;
          }
          return accepted;
        })
        .catchError((Object _) => false)
        .whenComplete(() {
          if (identical(_active[key], pending)) _active.remove(key);
        });
    _active[key] = pending;
    return pending;
  }

  /// Invalidates the current verification page when the user switches source or
  /// account. Late success callbacks must not resume a stale request.
  void cancelAll() {
    _generation++;
    _active.clear();
  }

  int get activeCount => _active.length;
}
