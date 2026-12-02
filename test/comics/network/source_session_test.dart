import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/data/comic_image_repository.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/rules/rule_source_engine.dart';
import 'package:wild/sources/rules/scoped_rule_transport.dart';

const _ua = 'LiteTale-Verified-WebView-UA';

SourceAccessIssue _issue(
  Uri target, {
  String sourceId = 'copy',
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
      if (request.uri.path == '/redirect' && redirectTarget != null) {
        request.response.statusCode = 302;
        request.response.headers.set(
          HttpHeaders.locationHeader,
          redirectTarget.toString(),
        );
        await request.response.close();
        return;
      }
      if (cookie.contains('cf=ok') && ua == _ua) {
        request.response.statusCode = 200;
        if (request.uri.path == '/html') {
          request.response.headers.contentType = ContentType.html;
          request.response.write('<html><body>catalog</body></html>');
        } else if (request.uri.path == '/login') {
          request.response.headers.contentType = ContentType.html;
          request.response.write(
            '<html><form><input name="password" type="password"></form></html>',
          );
        } else if (request.uri.path == '/challenge') {
          request.response.headers.contentType = ContentType.html;
          request.response.write(
            '<html><title>Just a moment...</title>'
            '<div id="cf_chl_opt"></div></html>',
          );
        } else if (request.uri.path == '/image') {
          request.response.headers.contentType = ContentType('image', 'png');
          request.response.add([
            0x89,
            0x50,
            0x4e,
            0x47,
            0x0d,
            0x0a,
            0x1a,
            0x0a,
          ]);
        } else {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode({'code': 200, 'results': {}}));
        }
      } else {
        request.response.statusCode = 403;
        if (request.uri.path == '/image') {
          request.response.headers.contentType = ContentType.html;
          request.response.write(
            '<html><title>Just a moment...</title>'
            '<div id="cf_chl_opt"></div></html>',
          );
        } else {
          request.response.write('forbidden');
        }
      }
      await request.response.close();
    });
  }

  final HttpServer server;
  String? lastCookie;
  String? lastUa;
  Uri? redirectTarget;
  Uri get origin => Uri.parse('http://127.0.0.1:${server.port}');
  Future<void> close() => server.close(force: true);
}

void main() {
  test(
    'verified session changes the same GET from 403 to valid JSON',
    () async {
      final server = _Server(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      );
      addTearDown(server.close);
      final issue = _issue(server.origin.resolve('/api'));
      final reader = _Reader((issue) => _session(issue));
      final authority = SourceSessionAuthority(
        reader: reader,
        probe: HttpSourceSessionProbe(),
      );
      final transport = ComicHttpTransport(
        sessionAuthority: authority,
        sessionScope: () => issue.sessionScope,
      );

      final before = await transport.get(issue.target);
      expect(before.statusCode, 403);
      expect(server.lastCookie, isEmpty);

      expect(await authority.confirm(issue), isTrue);
      expect(reader.reads, 1);
      expect(authority.activeGrantCount, 1);

      final after = await transport.get(issue.target);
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
    final reader = _Reader((issue) => _session(issue, cookieValue: 'expired'));
    final authority = SourceSessionAuthority(
      reader: reader,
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
    final transport = ComicHttpTransport(
      sessionAuthority: authority,
      sessionScope: () => issue.sessionScope,
    );

    final response = await transport.get(issue.target);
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

  test('cross-origin request never receives the first origin cookie', () async {
    final first = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    final second = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(first.close);
    addTearDown(second.close);
    final firstIssue = _issue(first.origin.resolve('/api'));
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    expect(await authority.confirm(firstIssue), isTrue);
    final transport = ComicHttpTransport(
      sessionAuthority: authority,
      sessionScope: () => firstIssue.sessionScope,
    );
    final cross = await transport.get(second.origin.resolve('/api'));
    expect(cross.statusCode, 403);
    expect(second.lastCookie, isEmpty);
  });

  test('exact origin does not trust sibling subdomains', () async {
    final issue = _issue(Uri.parse('https://api.copy.example/api'));
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    expect(await authority.confirm(issue), isTrue);
    expect(
      authority.headersFor(
        issue.sessionScope,
        Uri.parse('https://sub.api.copy.example/api'),
      ),
      isNull,
    );
  });

  test('session snapshot with an unapproved origin is rejected', () async {
    final issue = _issue(Uri.parse('https://api.copy.example/api'));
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

  test('session headers are not followed across an HTTP redirect', () async {
    final first = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    final second = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(first.close);
    addTearDown(second.close);
    final issue = _issue(first.origin.resolve('/redirect'));
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    expect(await authority.confirm(issue), isTrue);
    first.redirectTarget = second.origin.resolve('/api');
    final transport = ComicHttpTransport(
      sessionAuthority: authority,
      sessionScope: () => issue.sessionScope,
    );
    final response = await transport.get(issue.target);
    expect(response.statusCode, 302);
    expect(second.lastCookie ?? '', isEmpty);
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

  test(
    'post-verification HTML probes reject login and challenge pages',
    () async {
      final server = _Server(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      );
      addTearDown(server.close);
      Future<bool> confirmPath(String path) {
        final issue = _issue(
          server.origin.resolve(path),
          expected: SourceExpectedContent.html,
        );
        final authority = SourceSessionAuthority(
          reader: _Reader((issue) => _session(issue)),
          probe: HttpSourceSessionProbe(),
        );
        return authority.confirm(issue);
      }

      expect(await confirmPath('/html'), isTrue);
      expect(await confirmPath('/login'), isFalse);
      expect(await confirmPath('/challenge'), isFalse);
    },
  );

  test('verified session makes an image 403 load real image bytes', () async {
    final server = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.close);
    final page = ComicImage(
      site: ComicSite.copy,
      comicId: 'book',
      chapterId: 'chapter',
      index: 0,
      url: server.origin.resolve('/image').toString(),
      headers: const {},
    );
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: HttpSourceSessionProbe(),
    );
    final transport = ComicHttpTransport(
      sessionAuthority: authority,
      sessionScope:
          () => SourceSessionScope(
            sourceId: 'copy',
            sourceRevision: 0,
            accountGeneration: 0,
          ),
    );
    final images = ComicImageRepository(
      config: ComicSourceConfig.copy,
      transport: transport,
    );
    final error = await images
        .load(page)
        .then<Object?>((_) => null, onError: (Object error) => error);
    expect(error, isA<ComicImageException>());
    final issue = (error! as ComicImageException).issue;
    expect(issue, isNotNull);
    expect(issue!.expectedContent, SourceExpectedContent.image);
    expect(
      issue.allowedOrigins.map((uri) => uri.origin),
      contains(server.origin.origin),
    );

    expect(await authority.confirm(issue), isTrue);
    final loaded = await images.load(page);
    expect(loaded.mimeType, 'image/png');
    expect(loaded.bytes, isNotEmpty);
    expect(server.lastCookie, contains('cf=ok'));
    expect(server.lastUa, _ua);
  });

  test('same-domain rule sources are isolated by sourceId', () async {
    final server = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.close);
    final issue = _issue(
      server.origin.resolve('/html'),
      sourceId: 'rule-a',
      expected: SourceExpectedContent.html,
    );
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

  test('IoRuleSourceTransport consumes the same verified scope', () async {
    final server = _Server(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server.close);
    final issue = _issue(
      server.origin.resolve('/html'),
      sourceId: 'rule-io',
      expected: SourceExpectedContent.html,
    );
    final authority = SourceSessionAuthority(
      reader: _Reader((issue) => _session(issue)),
      probe: _Probe(true),
    );
    expect(await authority.confirm(issue), isTrue);
    final transport = IoRuleSourceTransport(
      sourceId: 'rule-io',
      sessionAuthority: authority,
    );
    final response = await transport.get(
      issue.target,
      timeout: const Duration(seconds: 2),
      maxBytes: 1024,
    );
    expect(response.statusCode, 200);
    expect(server.lastCookie, contains('cf=ok'));
    expect(server.lastUa, _ua);
  });

  test('broker does not trust a presenter that only returned true', () async {
    final issue = _issue(Uri.parse('https://copy.example/api'));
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
    final issue = _issue(Uri.parse('https://copy.example/api'));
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
      final issue = _issue(Uri.parse('https://copy.example/api'));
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
}
