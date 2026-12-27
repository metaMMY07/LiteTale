import 'dart:async';
import 'dart:convert';
import 'dart:collection';
import 'dart:io';

import 'package:wild/sources/huanmeng_source.dart';
import 'package:wild/sources/rules/rule_source_engine.dart';
import 'package:wild/sources/rules/scoped_rule_transport.dart';
import 'package:wild/services/read_diagnostics.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/settings/app_logs.dart';

/// Fixed-origin public API. Anonymous by default; after an explicitly
/// completed visible verification the same transport consumes the authorized
/// browser session. No account tokens, automatic retries or alternate hosts.
/// Queue time counts towards the caller's request budget.
class HuanmengHttpTransport implements HuanmengTransport {
  HuanmengHttpTransport({
    RuleSourceTransport? transport,
    String? userAgent,
    this.requestBudget = const Duration(seconds: 9),
    this.spacing = const Duration(milliseconds: 350),
    this.sourceId = 'huanmeng',
    this.sourceRevision = 0,
    SourceSessionAuthority? sessionAuthority,
  }) : sessionAuthority = sessionAuthority ?? SourceSessionAuthority.instance,
       _transport =
           transport ??
           ScopedRuleSourceTransport(
             origin: HuanmengSource.origin,
             userAgent: userAgent ?? androidUserAgent,
             diagnosticSource: 'huanmeng',
             sourceId: sourceId,
             sourceRevision: sourceRevision,
             sessionAuthority:
                 sessionAuthority ?? SourceSessionAuthority.instance,
           );

  static const androidUserAgent =
      'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';
  static const iosUserAgent = 'LiteTale/1.1.0 (iOS; Huanmeng public API)';

  final RuleSourceTransport _transport;
  final Duration requestBudget, spacing;
  final String sourceId;
  final int sourceRevision;
  final SourceSessionAuthority sessionAuthority;
  final _pending = SharedReadPool<Uri, Map<String, dynamic>>();
  final _queue = Queue<_HuanmengRead>();
  final _clock = Stopwatch()..start();
  Duration _next = Duration.zero;
  Duration _retryAt = Duration.zero;
  bool _draining = false;

  @override
  Future<Map<String, dynamic>> read(Uri uri) {
    if (uri.origin != HuanmengSource.origin.origin ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        !const {
          'search',
          'detail',
          'chapters',
          'content',
        }.any((operation) => uri.path == '/index.php/bookapi/$operation')) {
      return Future.error(const FormatException('幻梦只能请求原站公开接口'));
    }
    if (!_pending.contains(uri) && _pending.length >= 16) {
      return Future.error(const HuanmengSourceException('幻梦请求排队已满，请稍后重试'));
    }
    return _pending.run(uri, () => _enqueue(uri));
  }

  Future<Map<String, dynamic>> _enqueue(Uri uri) {
    final scope = ReadRequest.current ?? ReadRequest();
    scope.check();
    final work = _HuanmengRead(uri, scope);
    work.timer = Timer(requestBudget, () {
      scope.cancel(TimeoutException('幻梦请求超时', requestBudget));
    });
    work.removeCancel = scope.onCancel((error) {
      _queue.remove(work);
      if (!work.result.isCompleted) work.result.completeError(error);
      work.timer?.cancel();
    });
    _queue.add(work);
    if (!_draining) unawaited(_drain());
    return work.result.future;
  }

  SourceAccessResource _resource(Uri uri) {
    final path = uri.path;
    if (path.endsWith('/bookapi/search')) return SourceAccessResource.search;
    if (path.endsWith('/bookapi/detail')) return SourceAccessResource.detail;
    if (path.endsWith('/bookapi/chapters')) {
      return SourceAccessResource.chapters;
    }
    if (path.endsWith('/bookapi/content')) return SourceAccessResource.chapter;
    return SourceAccessResource.other;
  }

  SourceAccessIssue _typedIssue(
    RuleSourceHttpResponse response,
    Uri uri, {
    SourceAccessKind? fallbackKind,
  }) {
    final issue = SourceAccessClassifier.classify(
      statusCode: response.statusCode,
      headers: response.headers,
      resource: _resource(uri),
      target: uri,
      verificationUri: HuanmengSource.origin,
      body: response.bytes,
      sourceId: sourceId,
      sourceRevision: sourceRevision,
      accountGeneration: 0,
      expectJson: true,
    );
    final typed =
        issue ??
        SourceAccessIssue(
          kind: fallbackKind ?? SourceAccessKind.hardDenied,
          sourceId: sourceId,
          sourceRevision: sourceRevision,
          accountGeneration: 0,
          resource: _resource(uri),
          target: uri,
          verificationUri: HuanmengSource.origin,
          statusCode: response.statusCode,
          message: '幻梦原站返回 HTTP ${response.statusCode}。',
        );
    return typed.copyWith(
      allowedOrigins: [HuanmengSource.origin],
      expectedContent: SourceExpectedContent.json,
      probeTimeout: requestBudget,
      probeMaxBytes: 2 * 1024 * 1024,
    );
  }

  HuanmengAccessException _access(
    RuleSourceHttpResponse response,
    Uri uri, {
    SourceAccessKind? fallbackKind,
  }) => HuanmengAccessException(
    _typedIssue(response, uri, fallbackKind: fallbackKind),
  );

  HuanmengAccessException _cooldown(Uri uri, Duration retryAfter) =>
      HuanmengAccessException(
        SourceAccessIssue(
          kind: SourceAccessKind.rateLimited,
          sourceId: sourceId,
          sourceRevision: sourceRevision,
          accountGeneration: 0,
          resource: _resource(uri),
          target: uri,
          verificationUri: HuanmengSource.origin,
          statusCode: 429,
          retryAfter: retryAfter,
          allowedOrigins: [HuanmengSource.origin],
          expectedContent: SourceExpectedContent.json,
          probeTimeout: requestBudget,
          probeMaxBytes: 2 * 1024 * 1024,
          message: '幻梦原站正在限流，请稍后重试。',
        ),
      );

  HuanmengAccessException? _businessAccess(
    Map<String, dynamic> result,
    Uri uri,
  ) {
    final rawCode = result['code'];
    final code =
        rawCode is num && rawCode.isFinite
            ? rawCode.toInt()
            : rawCode is String
            ? int.tryParse(rawCode)
            : null;
    if (code != 401 && code != 403 && code != 429) return null;
    final kind = switch (code) {
      401 => SourceAccessKind.loginRequired,
      429 => SourceAccessKind.rateLimited,
      _ =>
        RegExp(
              r'cloudflare|challenge|just a moment|verify you are human|'
              r'人机|验证|登录',
              caseSensitive: false,
            ).hasMatch(result.toString())
            ? SourceAccessKind.verificationRequired
            : SourceAccessKind.hardDenied,
    };
    final issue = SourceAccessIssue(
      kind: kind,
      sourceId: sourceId,
      sourceRevision: sourceRevision,
      accountGeneration: 0,
      resource: _resource(uri),
      target: uri,
      verificationUri: HuanmengSource.origin,
      statusCode: 200,
      retryAfter: code == 429 ? const Duration(seconds: 30) : null,
      allowedOrigins: [HuanmengSource.origin],
      expectedContent: SourceExpectedContent.json,
      probeTimeout: requestBudget,
      probeMaxBytes: 2 * 1024 * 1024,
      message:
          result['message']?.toString().trim().isNotEmpty == true
              ? result['message'].toString()
              : '幻梦 API 返回访问限制（code $code）。',
    );
    if (code == 429) _rememberCooldown(null);
    return HuanmengAccessException(issue);
  }

  Future<void> _drain() async {
    _draining = true;
    try {
      while (_queue.isNotEmpty) {
        final work = _queue.removeFirst();
        try {
          work.scope.check();
          if (_retryAt > _clock.elapsed) {
            throw _cooldown(work.uri, _retryAt - _clock.elapsed);
          }
          ReadDiagnostics.record('huanmeng', 'queue', work.clock.elapsed);
          final wait = _next - _clock.elapsed;
          if (wait > Duration.zero) {
            if (wait >= requestBudget - work.clock.elapsed) {
              throw TimeoutException('幻梦请求排队超时');
            }
            await ReadDiagnostics.measure(
              'huanmeng',
              'spacing',
              () => work.scope.wait(Future<void>.delayed(wait)),
            );
          }
          work.scope.check();
          final remaining = requestBudget - work.clock.elapsed;
          if (remaining <= Duration.zero) throw TimeoutException('幻梦请求排队超时');
          _next = _clock.elapsed + spacing;
          final response = await ReadRequest.run(
            work.scope,
            () => _transport.get(
              work.uri,
              timeout: remaining,
              maxBytes: 2 * 1024 * 1024,
            ),
          ).timeout(
            remaining,
            onTimeout: () {
              final error = TimeoutException('幻梦请求超时', requestBudget);
              work.scope.cancel(error);
              throw error;
            },
          );
          // Retain a received Retry-After even if the caller just left.
          if (response.statusCode == 429) {
            _rememberCooldown(response.headers['retry-after']);
            throw _access(response, work.uri);
          }
          work.scope.check();
          final access = SourceAccessClassifier.classify(
            statusCode: response.statusCode,
            headers: response.headers,
            resource: _resource(work.uri),
            target: work.uri,
            verificationUri: HuanmengSource.origin,
            body: response.bytes,
            sourceId: sourceId,
            sourceRevision: sourceRevision,
            accountGeneration: 0,
            expectJson: true,
          );
          if (access != null) {
            throw _access(response, work.uri);
          }
          if (response.statusCode != 200) {
            throw _access(
              response,
              work.uri,
              fallbackKind:
                  response.statusCode >= 500
                      ? SourceAccessKind.unexpectedContent
                      : SourceAccessKind.hardDenied,
            );
          }
          if (response.bytes.length > 2 * 1024 * 1024) {
            throw const FormatException('幻梦响应超过大小上限');
          }
          Map<String, dynamic>? result;
          try {
            final text = ReadDiagnostics.measureSync(
              'huanmeng',
              'utf8_decode',
              () => utf8.decode(response.bytes),
            );
            final data = ReadDiagnostics.measureSync(
              'huanmeng',
              'json_decode',
              () => jsonDecode(text),
            );
            if (data is Map<String, dynamic>) result = data;
          } on FormatException {
            throw const HuanmengSourceException('幻梦返回了验证或非 JSON 页面，请稍后重试');
          }
          if (result == null) throw const HuanmengSourceException('幻梦接口返回格式异常');
          final businessAccess = _businessAccess(result, work.uri);
          if (businessAccess != null) throw businessAccess;
          if (!work.result.isCompleted) work.result.complete(result);
        } catch (error, stack) {
          if (error is HuanmengAccessException) {
            final reason = switch (error.issue.kind) {
              SourceAccessKind.verificationRequired => '检测到原站安全挑战',
              SourceAccessKind.loginRequired => '原站要求登录',
              SourceAccessKind.rateLimited => '原站限流，保持冷却',
              SourceAccessKind.hardDenied => '原站拒绝访问，未确认安全挑战',
              SourceAccessKind.unexpectedContent => '原站返回非预期内容',
              SourceAccessKind.network => '网络连接失败',
            };
            // Fixed diagnostic fields only: no URL/query, cookies or page text.
            unawaited(
              AppLogs.instance
                  .record(
                    'error',
                    '幻梦接口：HTTP ${error.issue.statusCode ?? '-'}；$reason。',
                  )
                  .catchError((_) {}),
            );
          }
          if (!work.result.isCompleted) work.result.completeError(error, stack);
        } finally {
          work.timer?.cancel();
          work.removeCancel();
        }
      }
    } finally {
      _draining = false;
    }
  }

  void _rememberCooldown(String? retry) {
    final seconds = int.tryParse(retry ?? '');
    var delay = const Duration(seconds: 30);
    if (seconds != null) {
      delay = Duration(seconds: seconds.clamp(1, 604800));
    } else if (retry != null) {
      try {
        final candidate = HttpDate.parse(retry).difference(DateTime.now());
        if (candidate > Duration.zero) {
          delay =
              candidate > const Duration(days: 7)
                  ? const Duration(days: 7)
                  : candidate;
        }
      } on HttpException {
        /* bounded default */
      }
    }
    final until = _clock.elapsed + delay;
    if (until > _retryAt) _retryAt = until;
  }
}

class _HuanmengRead {
  _HuanmengRead(this.uri, this.scope);
  final Uri uri;
  final ReadRequest scope;
  final clock = Stopwatch()..start();
  final result = Completer<Map<String, dynamic>>();
  Timer? timer;
  void Function() removeCancel = () {};
}
