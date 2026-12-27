import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/network/comic_http.dart';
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

  test(
    'cancellation closes the request and leaves the transport usable',
    () async {
      final started = Completer<void>();
      final finish = Completer<void>();
      respond = (request) async {
        if (request.uri.path == '/slow') {
          request.response.bufferOutput = false;
          request.response.write('start');
          await request.response.flush();
          started.complete();
          await finish.future;
          try {
            await request.response.close();
          } catch (_) {
            // Client closed the socket after cancellation.
          }
          return;
        }
        request.response.write('ok');
        await request.response.close();
      };
      final transport = ComicHttpTransport();
      final request = ReadRequest();
      final pending = ReadRequest.run(
        request,
        () => transport.get(base.resolve('/slow')),
      );
      final checked = expectLater(pending, throwsA(isA<ReadCancelled>()));
      await started.future;
      request.cancel();
      await checked.timeout(const Duration(seconds: 2));
      expect((await transport.get(base.resolve('/ok'))).text, 'ok');
      finish.complete();
    },
  );

  test('returns rate-limit headers and enforces bounded responses', () async {
    respond = (request) async {
      if (request.uri.path == '/limited') {
        request.response.statusCode = 429;
        request.response.headers.set(HttpHeaders.retryAfterHeader, '60');
      } else {
        request.response.write('x' * 100);
      }
      await request.response.close();
    };
    final transport = ComicHttpTransport();
    final limited = await transport.get(base.resolve('/limited'));
    expect(limited.statusCode, 429);
    expect(limited.headers['retry-after'], '60');
    await expectLater(
      transport.get(base.resolve('/large'), requestMaxBytes: 10),
      throwsA(isA<ComicHttpException>()),
    );
    await expectLater(
      transport.get(Uri.parse('file:///etc/passwd')),
      throwsA(isA<ComicHttpException>()),
    );
  });

  test(
    'a stalled body times out after headers and remains retryable',
    () async {
      final finish = Completer<void>();
      respond = (request) async {
        if (request.uri.path == '/stalled') {
          request.response.bufferOutput = false;
          request.response.write('partial');
          await request.response.flush();
          await finish.future;
        } else {
          request.response.write('complete');
        }
        try {
          await request.response.close();
        } catch (_) {
          // The timed-out client has already closed this socket.
        }
      };
      final transport = ComicHttpTransport();
      await expectLater(
        transport.get(
          base.resolve('/stalled'),
          requestTimeout: const Duration(milliseconds: 150),
        ),
        throwsA(isA<TimeoutException>()),
      ).timeout(const Duration(seconds: 3));
      expect((await transport.get(base.resolve('/retry'))).text, 'complete');
      finish.complete();
    },
  );

  test(
    'session headers replace lowercase User-Agent/Cookie and non-positive limit fails',
    () async {
      final authority = _StaticSessionAuthority();
      const scope = SourceSessionScope(
        sourceId: 'copy',
        sourceRevision: 1,
        accountGeneration: 0,
      );

      final seenAgents = <String>[];
      final seenCookies = <String>[];
      respond = (request) async {
        seenAgents.addAll(request.headers['user-agent'] ?? const []);
        seenCookies.addAll(request.headers['cookie'] ?? const []);
        request.response.write('ok');
        await request.response.close();
      };

      final transport = ComicHttpTransport(
        sessionAuthority: authority,
        sessionScope: () => scope,
      );
      await expectLater(
        transport.get(base.resolve('/zero'), requestMaxBytes: 0),
        throwsA(isA<ComicHttpException>()),
      );
      final resp = await transport.get(
        base.resolve('/headers'),
        headers: const {'user-agent': 'StaleUA/0.1', 'cookie': 'sid=old'},
      );
      expect(resp.text, 'ok');
      expect(seenAgents, ['SessionUA/1.0']);
      expect(seenCookies, ['sid=fresh']);
    },
  );
}

class _StaticSessionAuthority extends SourceSessionAuthority {
  @override
  SourceSessionRequestHeaders? headersFor(
    SourceSessionScope scope,
    Uri target,
  ) => const SourceSessionRequestHeaders(
    userAgent: 'SessionUA/1.0',
    cookieHeader: 'sid=fresh',
    cookies: [
      SourceBrowserCookie(
        name: 'sid',
        value: 'fresh',
        domain: '127.0.0.1',
        path: '/',
      ),
    ],
  );
}
