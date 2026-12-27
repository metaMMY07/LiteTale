import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/rules/scoped_rule_transport.dart';

const _ua = 'LiteTale-Verified-WebView-UA';

SourceAccessIssue _issue(
  Uri target, {
  String sourceId = 'rule-a',
  int revision = 0,
  int generation = 0,
  SourceExpectedContent expected = SourceExpectedContent.json,
  SourceAccessKind kind = SourceAccessKind.verificationRequired,
}) => SourceAccessIssue(
  kind: kind,
  sourceId: sourceId,
  sourceRevision: revision,
  accountGeneration: generation,
  resource: SourceAccessResource.other,
  target: target,
  verificationUri: Uri.parse(target.origin),
  allowedOrigins: [Uri.parse(target.origin)],
  expectedContent: expected,
);

SourceBrowserSession _session(
  SourceAccessIssue issue, {
  String userAgent = _ua,
  String cookieName = 'cf',
  String cookieValue = 'ok',
}) => SourceBrowserSession(
  scope: issue.sessionScope,
  userAgent: userAgent,
  cookiesByOrigin: {
    issue.target.origin: [
      SourceBrowserCookie(
        name: cookieName,
        value: cookieValue,
        domain: issue.target.host,
        secure: issue.target.scheme == 'https',
        httpOnly: true,
      ),
    ],
  },
  capturedAt: DateTime.utc(2026, 12, 3),
);

class _Reader implements SourceBrowserSessionReader {
  _Reader(this.build);
  final SourceBrowserSession Function(SourceAccessIssue issue) build;
  int reads = 0;

  @override
  Future<SourceBrowserSession?> read(SourceAccessIssue issue) async {
    reads++;
    return build(issue);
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

class _GateProbe implements SourceSessionProbe {
  final started = Completer<void>();
  final gate = Completer<bool>();

  @override
  Future<bool> verify(SourceAccessIssue issue, SourceSessionGrant grant) {
    if (!started.isCompleted) started.complete();
    return gate.future;
  }
}

class _Presenter implements SourceVerificationPresenter {
  _Presenter(this.result);
  final Future<bool> Function() result;
  int calls = 0;

  @override
  Future<bool> present(SourceVerificationRequest request) async {
    calls++;
    return result();
  }
}

class _Server {
  _Server(this.server) {
    server.listen((request) async {
      final cookie = request.headers.value(HttpHeaders.cookieHeader) ?? '';
      final ua = request.headers.value(HttpHeaders.userAgentHeader) ?? '';
      lastCookie = cookie;
      lastUa = ua;
      if (cookie.contains('cf=ok') && ua == _ua) {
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
    'manual hard-denial review requires explicit opt-in and a successful original probe; 429 never grants',
    () async {
      final issue = _issue(
        Uri.parse('https://example.org/api/book/1'),
        kind: SourceAccessKind.hardDenied,
      );
      final yes = _Probe(true);
      final authority = SourceSessionAuthority(probe: yes);
      expect(await authority.confirmSession(issue, _session(issue)), isFalse);
      expect(yes.calls, 0);
      final denied = SourceSessionAuthority(probe: _Probe(false));
      expect(
        await denied.confirmSession(
          issue,
          _session(issue),
          allowManualVerification: true,
        ),
        isFalse,
      );
      expect(denied.hasGrant(issue), isFalse);
      expect(
        await authority.confirmSession(
          issue,
          _session(issue),
          allowManualVerification: true,
        ),
        isTrue,
      );
      expect(authority.hasGrant(issue), isTrue);
      final limited = issue.copyWith(kind: SourceAccessKind.rateLimited);
      expect(
        await authority.confirmSession(
          limited,
          _session(limited),
          allowManualVerification: true,
        ),
        isFalse,
      );
      expect(yes.calls, 1);
    },
  );

  test(
    'verification budget includes a response body that never finishes',
    () async {
      final issue = _issue(
        Uri.parse('https://example.org/api/book/1'),
      ).copyWith(probeTimeout: const Duration(milliseconds: 30));
      final bytes = StreamController<List<int>>();
      final client = MockClient.streaming(
        (request, _) async => http.StreamedResponse(
          bytes.stream,
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      final authority = SourceSessionAuthority(
        probe: HttpSourceSessionProbe(clientFactory: () => client),
      );
      try {
        expect(
          await authority
              .confirmSession(issue, _session(issue))
              .timeout(const Duration(seconds: 1)),
          isFalse,
        );
        expect(authority.hasGrant(issue), isFalse);
      } finally {
        bytes.add(utf8.encode('{"code":1,"data":{}}'));
        await bytes.close();
      }
    },
  );

  test(
    'verified browser session turns the same rule GET from 403 to 200',
    () async {
      final server = _Server(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      );
      addTearDown(server.close);
      final issue = _issue(server.origin.resolve('/api'));
      final authority = SourceSessionAuthority(
        reader: _Reader((issue) => _session(issue)),
        probe: HttpSourceSessionProbe(),
      );
      final transport = ScopedRuleSourceTransport(
        origin: server.origin,
        sourceId: 'rule-a',
        sessionAuthority: authority,
      );

      final before = await transport.get(
        issue.target,
        timeout: const Duration(seconds: 2),
        maxBytes: 1024,
      );
      expect(before.statusCode, 403);
      expect(server.lastCookie, isEmpty);

      expect(await authority.confirm(issue), isTrue);
      final after = await transport.get(
        issue.target,
        timeout: const Duration(seconds: 2),
        maxBytes: 1024,
      );
      expect(after.statusCode, 200);
      expect(server.lastCookie, contains('cf=ok'));
      expect(server.lastUa, _ua);
      expect(
        authority
            .headersFor(issue.sessionScope, issue.target)
            ?.cookies
            .single
            .httpOnly,
        isTrue,
      );
    },
  );

  test('failed recheck never publishes a grant', () async {
    final server = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.close);
    final issue = _issue(server.origin.resolve('/api'));
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue, cookieValue: 'expired')),
      probe: HttpSourceSessionProbe(),
    );
    expect(await authority.confirm(issue), isFalse);
    expect(authority.activeGrantCount, 0);
    expect(authority.headersFor(issue.sessionScope, issue.target), isNull);
  });

  test('unauthorized scope does not read cookies or consume a grant', () async {
    final server = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.close);
    final issue = _issue(server.origin.resolve('/api'));
    final reader = _Reader((issue) => _session(issue));
    final authority = SourceSessionAuthority(
      reader: reader,
      probe: _Probe(true),
    );
    final transport = ScopedRuleSourceTransport(
      origin: server.origin,
      sourceId: 'rule-a',
      sessionAuthority: authority,
    );
    final response = await transport.get(
      issue.target,
      timeout: const Duration(seconds: 2),
      maxBytes: 1024,
    );
    expect(response.statusCode, 403);
    expect(server.lastCookie, isEmpty);
    expect(reader.reads, 0);
    expect(
      await authority.confirm(
        issue.copyWith(kind: SourceAccessKind.rateLimited),
      ),
      isFalse,
    );
    expect(reader.reads, 0);
  });

  test('429 keeps an existing grant and does not read a new session', () async {
    final server = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.close);
    final issue = _issue(server.origin.resolve('/api'));
    final reader = _Reader((issue) => _session(issue));
    final authority = SourceSessionAuthority(
      reader: reader,
      probe: _Probe(true),
    );
    expect(await authority.confirm(issue), isTrue);
    final limited = issue.copyWith(kind: SourceAccessKind.rateLimited);
    expect(await authority.confirm(limited), isFalse);
    expect(reader.reads, 1);
    expect(authority.activeGrantCount, 1);
    expect(authority.headersFor(issue.sessionScope, issue.target), isNotNull);
  });

  test('exact origin, sibling subdomain and redirects do not leak', () async {
    final issue = _issue(Uri.parse('https://novel.example/api'));
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    expect(await authority.confirm(issue), isTrue);
    expect(
      authority.headersFor(
        issue.sessionScope,
        Uri.parse('https://sub.novel.example/api'),
      ),
      isNull,
    );
    expect(
      authority.headersFor(
        issue.sessionScope,
        Uri.parse('https://novel.example.evil/api'),
      ),
      isNull,
    );
  });

  test('session snapshot with an unapproved origin is rejected', () async {
    final issue = _issue(Uri.parse('https://novel.example/api'));
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    final session = _session(issue);
    final withLeak = SourceBrowserSession(
      scope: session.scope,
      userAgent: session.userAgent,
      cookiesByOrigin: {
        ...session.cookiesByOrigin,
        'https://evil.example': [
          SourceBrowserCookie(
            name: 'leak',
            value: 'no',
            domain: 'evil.example',
            secure: true,
          ),
        ],
      },
      capturedAt: session.capturedAt,
    );
    expect(await authority.confirmSession(issue, withLeak), isFalse);
    expect(authority.activeGrantCount, 0);
  });

  test('switching account generation or source invalidates lookup', () async {
    final server = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.close);
    final issue = _issue(server.origin.resolve('/api'));
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    expect(await authority.confirm(issue), isTrue);
    final nextAccount = issue.copyWith(accountGeneration: 1);
    expect(authority.hasGrant(nextAccount), isFalse);
    expect(
      authority.headersFor(nextAccount.sessionScope, issue.target),
      isNull,
    );
    authority.invalidateScope(issue.sessionScope);
    expect(authority.headersFor(issue.sessionScope, issue.target), isNull);
  });

  test('same-domain rule sources are isolated by sourceId', () async {
    final server = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.close);
    final issue = _issue(server.origin.resolve('/api'), sourceId: 'rule-a');
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    expect(await authority.confirm(issue), isTrue);
    final a = ScopedRuleSourceTransport(
      origin: server.origin,
      sourceId: 'rule-a',
      sessionAuthority: authority,
    );
    final b = ScopedRuleSourceTransport(
      origin: server.origin,
      sourceId: 'rule-b',
      sessionAuthority: authority,
    );
    final responseA = await a.get(
      issue.target,
      timeout: const Duration(seconds: 2),
      maxBytes: 1024,
    );
    expect(responseA.statusCode, 200);
    expect(server.lastCookie, contains('cf=ok'));
    final responseB = await b.get(
      issue.target,
      timeout: const Duration(seconds: 2),
      maxBytes: 1024,
    );
    expect(responseB.statusCode, 403);
    expect(server.lastCookie, isEmpty);
  });

  test('broker does not trust a presenter that only returned true', () async {
    final issue = _issue(Uri.parse('https://novel.example/api'));
    final accepted = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    final broker = SourceVerificationBroker(
      presenter: _Presenter(() async => true),
      sessionAuthority: accepted,
    );
    expect(await broker.verify(issue), isTrue);
    expect(accepted.activeGrantCount, 1);

    final rejected = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(false),
    );
    final rejectedBroker = SourceVerificationBroker(
      presenter: _Presenter(() async => true),
      sessionAuthority: rejected,
    );
    expect(await rejectedBroker.verify(issue), isFalse);
    expect(rejected.activeGrantCount, 0);
  });

  test('late presenter success after scope cancellation is rejected', () async {
    final issue = _issue(Uri.parse('https://novel.example/api'));
    final gate = Completer<bool>();
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    final broker = SourceVerificationBroker(
      presenter: _Presenter(() => gate.future),
      sessionAuthority: authority,
    );
    final pending = broker.verify(issue);
    broker.cancelAll();
    gate.complete(true);
    expect(await pending, isFalse);
    expect(authority.activeGrantCount, 0);
  });

  test(
    'cancellation during the real recheck discards the late grant',
    () async {
      final issue = _issue(Uri.parse('https://novel.example/api'));
      final authority = SourceSessionAuthority(
        reader: _Reader((issue) => _session(issue)),
        probe: _GateProbe(),
      );
      final probe = authority.probe as _GateProbe;
      final broker = SourceVerificationBroker(
        presenter: _Presenter(() async => true),
        sessionAuthority: authority,
      );
      final pending = broker.verify(issue);
      await probe.started.future;
      broker.cancelAll();
      probe.gate.complete(true);
      expect(await pending, isFalse);
      expect(authority.activeGrantCount, 0);
    },
  );

  test('cookie path matching normalizes empty URI path to root', () {
    const rootCookie = SourceBrowserCookie(
      name: 'cf',
      value: '1',
      domain: 'example.com',
      path: '/',
    );
    expect(rootCookie.matches(Uri.parse('https://example.com')), isTrue);
    expect(rootCookie.matches(Uri.parse('https://example.com/')), isTrue);
    expect(rootCookie.matches(Uri.parse('https://example.com/book')), isTrue);

    const bookCookie = SourceBrowserCookie(
      name: 's',
      value: '1',
      domain: 'example.com',
      path: '/book',
    );
    expect(bookCookie.matches(Uri.parse('https://example.com/book')), isTrue);
    expect(bookCookie.matches(Uri.parse('https://example.com/book/1')), isTrue);
    expect(bookCookie.matches(Uri.parse('https://example.com/books')), isFalse);
    expect(bookCookie.matches(Uri.parse('https://example.com')), isFalse);
  });

  test('cookie fromChannel guards non-finite and far-future expiresAt values', () {
    final origin = Uri.parse('https://example.com');
    for (final bad in [double.infinity, double.nan, -10, 0]) {
      final cookie = SourceBrowserCookie.fromChannel(
        {'name': 'cf', 'value': '1', 'expiresAt': bad},
        origin: origin,
      );
      expect(cookie, isNotNull);
      expect(cookie!.expiresAt, isNull);
    }
    final farFuture = SourceBrowserCookie.fromChannel(
      {'name': 'cf', 'value': '1', 'expiresAt': 1e20},
      origin: origin,
    );
    expect(
      farFuture!.expiresAt,
      DateTime.fromMillisecondsSinceEpoch(8640000000000000, isUtc: true),
    );
  });

  test('SourceSessionAuthority honors injected now clock in hasGrant and headersFor', () async {
    var clock = DateTime.utc(2026, 12, 1, 12, 0);
    final issue = _issue(Uri.parse('https://novel.example/api'));
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
      lifetime: const Duration(minutes: 5),
      now: () => clock,
    );
    expect(await authority.confirm(issue), isTrue);
    expect(authority.hasGrant(issue), isTrue);
    expect(authority.headersFor(issue.sessionScope, issue.target), isNotNull);

    clock = clock.add(const Duration(minutes: 6));
    expect(authority.hasGrant(issue), isFalse);
    expect(authority.headersFor(issue.sessionScope, issue.target), isNull);
  });
}
