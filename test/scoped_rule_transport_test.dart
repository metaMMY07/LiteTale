import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/sources/rules/scoped_rule_transport.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/source_access.dart';

void main() {
  late HttpServer server;
  late Uri base;
  Future<void> Function(HttpRequest) respond = (_) async {};
  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}/');
    server.listen((request) async {
      await respond(request);
    });
  });
  tearDown(() async {
    await server.close(force: true);
  });
  Future<dynamic> get(
    ScopedRuleSourceTransport transport,
    String path, {
    int maxBytes = 8192,
    Duration timeout = const Duration(seconds: 2),
  }) => transport.get(base.resolve(path), timeout: timeout, maxBytes: maxBytes);

  test(
    'source sessions send only matching cookies and the declared static UA',
    () async {
      final received = <String, Map<String, String>>{};
      respond = (request) async {
        received[request.uri.path] = {
          for (final cookie in request.cookies) cookie.name: cookie.value,
        };
        expect(
          request.headers.value(HttpHeaders.userAgentHeader),
          'LiteTale fixture UA',
        );
        if (request.uri.path == '/seed') {
          request.response.cookies.addAll([
            Cookie('session', 'one')..path = '/',
            Cookie('chapter', 'two')..path = '/book',
            Cookie('other', 'no')..domain = 'elsewhere.example',
            Cookie('secret', 'no')..secure = true,
            Cookie('expired', 'no')..maxAge = 0,
          ]);
        }
        request.response.write('fixture');
        await request.response.close();
      };
      final session = ScopedRuleSourceTransport(
        origin: base,
        userAgent: 'LiteTale fixture UA',
        cookiesEnabled: true,
      );
      await get(session, '/seed');
      await get(session, '/book/one');
      expect(received['/book/one'], {'session': 'one', 'chapter': 'two'});
      await get(session, '/bookish');
      expect(received['/bookish'], {'session': 'one'});
      final isolated = ScopedRuleSourceTransport(
        origin: base,
        userAgent: 'LiteTale fixture UA',
        cookiesEnabled: true,
      );
      await get(isolated, '/new');
      expect(received['/new'], isEmpty);
      await expectLater(
        session.get(
          Uri.parse('https://elsewhere.example/book'),
          timeout: const Duration(seconds: 1),
          maxBytes: 10,
        ),
        throwsFormatException,
      );
    },
  );

  test('cookies are opt in and explicit deletions are honored', () async {
    var calls = 0;
    respond = (request) async {
      calls++;
      if (calls < 3) {
        request.response.cookies.add(Cookie('session', 'one')..path = '/');
      } else if (calls == 3) {
        expect(request.cookies.single.value, 'one');
        request.response.cookies.add(
          Cookie('session', '')
            ..path = '/'
            ..maxAge = 0,
        );
      } else {
        expect(request.cookies, isEmpty);
      }
      request.response.write('fixture');
      await request.response.close();
    };
    final disabled = ScopedRuleSourceTransport(origin: base);
    await get(disabled, '/');
    final enabled = ScopedRuleSourceTransport(
      origin: base,
      cookiesEnabled: true,
    );
    await get(enabled, '/');
    await get(enabled, '/');
    await get(enabled, '/');
  });

  test(
    'cancelling streamed body closes the request and leaves next read usable',
    () async {
      final body = Completer<void>(), finish = Completer<void>();
      respond = (request) async {
        request.response.bufferOutput = false;
        request.response.write('start');
        await request.response.flush();
        if (request.uri.path == '/slow') {
          if (!body.isCompleted) body.complete();
          await finish.future;
        }
        try {
          await request.response.close();
        } catch (_) {
          /* cancelled socket */
        }
      };
      final session = ScopedRuleSourceTransport(origin: base);
      final request = ReadRequest();
      final pending = ReadRequest.run(request, () => get(session, '/slow'));
      final checked = expectLater(pending, throwsA(isA<ReadCancelled>()));
      await body.future;
      request.cancel();
      await checked.timeout(const Duration(seconds: 1));
      expect((await get(session, '/next')).statusCode, 200);
      finish.complete();
    },
  );

  test('429 respects Retry-After without retries or redirects', () async {
    var requests = 0;
    respond = (request) async {
      requests++;
      request.response.statusCode = 429;
      request.response.headers.set(HttpHeaders.retryAfterHeader, '60');
      await request.response.close();
    };
    final session = ScopedRuleSourceTransport(origin: base);
    expect((await get(session, '/')).statusCode, 429);
    await expectLater(get(session, '/'), throwsStateError);
    expect(requests, 1);
  });

  test(
    'bounded responses fail and redirects are returned for engine validation',
    () async {
      var calls = 0;
      respond = (request) async {
        calls++;
        if (request.uri.path == '/redirect') {
          request.response.statusCode = 302;
          request.response.headers.set(HttpHeaders.locationHeader, '/target');
        } else {
          request.response.write('too many bytes for the limit');
        }
        await request.response.close();
      };
      final session = ScopedRuleSourceTransport(origin: base);
      await expectLater(
        get(session, '/large', maxBytes: 3),
        throwsFormatException,
      );
      expect((await get(session, '/redirect')).statusCode, 302);
      expect(calls, 2);
    },
  );

  test('deadline closes a server that never completes its response', () async {
    respond = (request) async {
      /* Deliberately no response. */
    };
    final session = ScopedRuleSourceTransport(origin: base);
    await expectLater(
      get(session, '/', timeout: const Duration(milliseconds: 60)),
      throwsA(isA<TimeoutException>()),
    );
  });

  test(
    'root cookie without trailing slash matches root and child paths and expired cookies are pruned under verified sessions',
    () async {
      final seen = <String, Map<String, String>>{};
      respond = (request) async {
        seen[request.uri.path] = {
          for (final c in request.cookies) c.name: c.value,
        };
        if (request.uri.path == '/' && seen.length == 1) {
          request.response.cookies.addAll([
            Cookie('root', 'ok'),
            Cookie('root', 'specific')..path = '/verified',
            Cookie('auth', 'local')..path = '/',
            Cookie('short', 'stale')
              ..path = '/'
              ..expires = DateTime.now().add(const Duration(milliseconds: 50)),
          ]);
        }
        request.response.write('ok');
        await request.response.close();
      };
      final rootNoSlash = Uri.parse('http://127.0.0.1:${server.port}');
      final authority = SourceSessionAuthority(probe: _AcceptProbe());
      final transport = ScopedRuleSourceTransport(
        origin: base,
        cookiesEnabled: true,
        sourceId: 'rule_cookie_test',
        sessionAuthority: authority,
      );
      await transport.get(
        rootNoSlash,
        timeout: const Duration(seconds: 2),
        maxBytes: 1024,
      );
      await transport.get(
        base.resolve('/next'),
        timeout: const Duration(seconds: 2),
        maxBytes: 1024,
      );
      expect(seen['/next']?['root'], 'ok');

      await Future<void>.delayed(const Duration(milliseconds: 80));
      const scope = SourceSessionScope(
        sourceId: 'rule_cookie_test',
        sourceRevision: 0,
        accountGeneration: 0,
      );
      final accepted = await authority.confirmSession(
        SourceAccessIssue(
          kind: SourceAccessKind.verificationRequired,
          sourceId: 'rule_cookie_test',
          resource: SourceAccessResource.chapter,
          target: base.resolve('/verified'),
          verificationUri: base.resolve('/verified'),
          allowedOrigins: [rootNoSlash],
          message: 'verify',
        ),
        SourceBrowserSession(
          scope: scope,
          userAgent: 'verified-ua',
          cookiesByOrigin: {
            rootNoSlash.origin: const [
              SourceBrowserCookie(
                name: 'auth',
                value: 'live',
                domain: '127.0.0.1',
                path: '/',
                secure: false,
              ),
            ],
          },
          capturedAt: DateTime.now(),
        ),
      );
      expect(accepted, isTrue);
      await transport.get(
        base.resolve('/verified'),
        timeout: const Duration(seconds: 2),
        maxBytes: 1024,
      );
      expect(seen['/verified'], {'root': 'specific', 'auth': 'live'});
    },
  );
}

class _AcceptProbe implements SourceSessionProbe {
  @override
  Future<bool> verify(SourceAccessIssue issue, SourceSessionGrant grant) async =>
      true;
}
