import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/sources/rules/scoped_rule_transport.dart';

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

  test('keeps a bounded 401 body for access classification', () async {
    respond = (request) async {
      request.response.statusCode = 401;
      request.response.headers.contentType = ContentType.html;
      request.response.write('<html><form name="password"></form></html>');
      await request.response.close();
    };
    final transport = ScopedRuleSourceTransport(origin: base);
    final response = await transport.get(
      base.resolve('/protected'),
      timeout: const Duration(seconds: 2),
      maxBytes: 1024,
    );
    expect(response.statusCode, 401);
    expect(response.bytes, isNotEmpty);
    expect(String.fromCharCodes(response.bytes), contains('password'));
  });

  test('429 still returns empty body and retains retry headers', () async {
    respond = (request) async {
      request.response.statusCode = 429;
      request.response.headers.set(HttpHeaders.retryAfterHeader, '30');
      request.response.write('ignored');
      await request.response.close();
    };
    final transport = ScopedRuleSourceTransport(origin: base);
    final response = await transport.get(
      base.resolve('/limited'),
      timeout: const Duration(seconds: 2),
      maxBytes: 1024,
    );
    expect(response.statusCode, 429);
    expect(response.bytes, isEmpty);
    expect(response.headers['retry-after'], '30');
  });
}
