import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/services/huanmeng_http_transport.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/huanmeng_source.dart';
import 'package:wild/sources/rules/rule_source_engine.dart';

const _ua = 'Huanmeng-Verified-UA';

class _Reader implements SourceBrowserSessionReader {
  _Reader(this.issue);
  final SourceAccessIssue issue;
  int reads = 0;

  @override
  Future<SourceBrowserSession?> read(SourceAccessIssue issue) async {
    reads++;
    return SourceBrowserSession(
      scope: issue.sessionScope,
      userAgent: _ua,
      cookiesByOrigin: {
        HuanmengSource.origin.origin: [
          SourceBrowserCookie(
            name: 'cf',
            value: 'ok',
            domain: 'www.huanmengacg.com',
            secure: true,
            httpOnly: true,
          ),
        ],
      },
      capturedAt: DateTime.utc(2026, 12, 3),
    );
  }
}

class _Probe implements SourceSessionProbe {
  _Probe(this.accepted);
  final bool accepted;
  int calls = 0;

  @override
  Future<bool> verify(SourceAccessIssue issue, SourceSessionGrant grant) async {
    calls++;
    return accepted;
  }
}

class _ApplyingTransport implements RuleSourceTransport {
  _ApplyingTransport(this.authority, this.server);
  final SourceSessionAuthority authority;
  final Uri server;
  String? lastCookie;
  String? lastUa;

  @override
  Future<RuleSourceHttpResponse> get(
    Uri uri, {
    required Duration timeout,
    required int maxBytes,
  }) async {
    final scope = SourceSessionScope(
      sourceId: 'huanmeng',
      sourceRevision: 0,
      accountGeneration: 0,
    );
    final session = authority.headersFor(scope, uri);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(
        server.resolve('/index.php/bookapi/detail'),
      );
      if (session != null) {
        request.headers.set(HttpHeaders.userAgentHeader, session.userAgent);
        if (session.cookieHeader.isNotEmpty) {
          request.headers.set(HttpHeaders.cookieHeader, session.cookieHeader);
        }
      }
      lastCookie = request.headers.value(HttpHeaders.cookieHeader);
      lastUa = request.headers.value(HttpHeaders.userAgentHeader);
      final response = await request.close();
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      final headers = <String, String>{};
      response.headers.forEach(
        (key, values) => headers[key.toLowerCase()] = values.join(', '),
      );
      return RuleSourceHttpResponse(
        statusCode: response.statusCode,
        headers: headers,
        bytes: builder.takeBytes(),
      );
    } finally {
      client.close(force: true);
    }
  }
}

class _Server {
  _Server(this.server) {
    server.listen((request) async {
      lastCookie = request.headers.value(HttpHeaders.cookieHeader) ?? '';
      lastUa = request.headers.value(HttpHeaders.userAgentHeader) ?? '';
      if (lastCookie == 'cf=ok' && lastUa == _ua) {
        request.response.statusCode = 200;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'code': 1,
            'data': {'ok': true},
          }),
        );
      } else {
        request.response.statusCode = 403;
        request.response.headers.contentType = ContentType.html;
        request.response.write(
          '<html><title>Just a moment...</title><div id="cf_chl_opt"></div></html>',
        );
      }
      await request.response.close();
    });
  }
  final HttpServer server;
  String? lastCookie;
  String? lastUa;
  Uri get origin => Uri.parse('http://127.0.0.1:${server.port}');
  Future<void> close() => server.close(force: true);
}

void main() {
  test(
    'verified Huanmeng request uses the same UA/Cookie and retries once',
    () async {
      final server = _Server(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      );
      addTearDown(server.close);
      final target = HuanmengSource.origin
          .resolve('/index.php/bookapi/detail')
          .replace(queryParameters: {'id': '1'});
      final authority = SourceSessionAuthority(
        reader: _Reader(
          SourceAccessIssue(
            kind: SourceAccessKind.verificationRequired,
            sourceId: 'huanmeng',
            resource: SourceAccessResource.detail,
            target: target,
            verificationUri: HuanmengSource.origin,
          ),
        ),
        probe: _Probe(true),
      );
      final transport = _ApplyingTransport(authority, server.origin);
      final huanmeng = HuanmengHttpTransport(
        transport: transport,
        sessionAuthority: authority,
        spacing: Duration.zero,
        requestBudget: const Duration(seconds: 2),
      );

      final issue = await captureIssue(huanmeng.read(target));
      expect(issue.kind, SourceAccessKind.verificationRequired);
      expect(issue.target, target);
      expect(issue.probeTimeout, const Duration(seconds: 2));
      expect(transport.lastCookie, isNull);
      expect(await authority.confirm(issue), isTrue);
      expect(authority.activeGrantCount, 1);

      final result = await huanmeng.read(target);
      expect(result['data'], {'ok': true});
      expect(server.lastCookie, 'cf=ok');
      expect(server.lastUa, _ua);
      expect(transport.lastCookie, contains('cf=ok'));
    },
  );

  test(
    'homepage/session success is not enough when the API remains 403',
    () async {
      final server = _Server(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      );
      addTearDown(server.close);
      final target = HuanmengSource.origin
          .resolve('/index.php/bookapi/detail')
          .replace(queryParameters: {'id': '1'});
      final authority = SourceSessionAuthority(
        reader: _Reader(
          SourceAccessIssue(
            kind: SourceAccessKind.verificationRequired,
            sourceId: 'huanmeng',
            resource: SourceAccessResource.detail,
            target: target,
            verificationUri: HuanmengSource.origin,
          ),
        ),
        probe: _Probe(false),
      );
      final transport = _ApplyingTransport(authority, server.origin);
      final huanmeng = HuanmengHttpTransport(
        transport: transport,
        sessionAuthority: authority,
        spacing: Duration.zero,
        requestBudget: const Duration(seconds: 2),
      );
      final issue = await captureIssue(huanmeng.read(target));
      expect(await authority.confirm(issue), isFalse);
      expect(authority.activeGrantCount, 0);
      final second = await captureIssue(huanmeng.read(target));
      expect(second.kind, SourceAccessKind.verificationRequired);
      expect(server.lastCookie ?? '', isEmpty);
    },
  );
}

Future<SourceAccessIssue> captureIssue(Future<Object?> future) async {
  try {
    await future;
  } on HuanmengAccessException catch (error) {
    return error.issue;
  }
  fail('expected HuanmengAccessException');
}
