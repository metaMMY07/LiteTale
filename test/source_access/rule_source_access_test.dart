import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/rules/rule_source_definition.dart';
import 'package:wild/sources/rules/rule_source_engine.dart';
import 'package:wild/sources/rules/rule_source_models.dart';

void main() {
  final source = RuleSourceDefinition.fromJson({
    'schema': 'litetale-rule-source',
    'schemaVersion': 1,
    'source': {
      'id': 'imported-demo',
      'name': '导入源',
      'baseUrl': 'https://fiction.example/',
      'version': '1.0.0',
    },
    'rules': {
      'search': {
        'url': '/api/search?q={{query}}',
        'items': {
          'selector': r'json:$.books[*]',
          'fields': {
            'title': {'selector': r'json:$.title', 'value': 'text'},
            'detailUrl': {'selector': r'json:$.url', 'value': 'text'},
          },
        },
      },
    },
  });

  test('401, challenge and bare 403 remain typed', () async {
    final unauthorized = _FakeTransport(
      (_) async => RuleSourceHttpResponse(
        statusCode: 401,
        headers: const {'content-type': 'application/json'},
        bytes: Uint8List.fromList(utf8.encode('{"code":401}')),
      ),
    );
    await expectLater(
      RuleSourceEngine(source, transport: unauthorized).search('x'),
      throwsA(
        isA<RuleSourceAccessException>().having(
          (error) => error.issue.kind,
          'kind',
          SourceAccessKind.loginRequired,
        ),
      ),
    );

    final challenge = _FakeTransport(
      (_) async => RuleSourceHttpResponse(
        statusCode: 403,
        headers: const {'cf-mitigated': 'challenge'},
        bytes: Uint8List.fromList(utf8.encode('<html>challenge</html>')),
      ),
    );
    await expectLater(
      RuleSourceEngine(source, transport: challenge).search('x'),
      throwsA(
        isA<RuleSourceAccessException>()
            .having(
              (error) => error.issue.kind,
              'kind',
              SourceAccessKind.verificationRequired,
            )
            .having(
              (error) => error.issue.expectedContent,
              'expectedContent',
              SourceExpectedContent.json,
            )
            .having(
              (error) => error.issue.allowedOrigins.single.origin,
              'allowedOrigins',
              source.baseUrl.origin,
            ),
      ),
    );

    final denied = _FakeTransport(
      (_) async => RuleSourceHttpResponse(
        statusCode: 403,
        headers: const {'content-type': 'application/json'},
        bytes: Uint8List.fromList(utf8.encode('{"error":"forbidden"}')),
      ),
    );
    await expectLater(
      RuleSourceEngine(source, transport: denied).search('x'),
      throwsA(
        isA<RuleSourceAccessException>()
            .having(
              (error) => error.issue.kind,
              'kind',
              SourceAccessKind.hardDenied,
            )
            .having(
              (error) => error.issue.isRecoverable,
              'isRecoverable',
              isFalse,
            ),
      ),
    );

    final login = _FakeTransport(
      (_) async => RuleSourceHttpResponse(
        statusCode: 200,
        headers: const {'content-type': 'text/html'},
        bytes: Uint8List.fromList(
          utf8.encode('<form><input name="password"></form>'),
        ),
      ),
    );
    final htmlSource = RuleSourceDefinition.fromJson({
      'schema': 'litetale-rule-source',
      'schemaVersion': 1,
      'source': {
        'id': 'imported-html',
        'name': 'HTML 导入源',
        'baseUrl': 'https://fiction.example/',
        'version': '1.0.0',
      },
      'rules': {
        'search': {
          'url': '/search?q={{query}}',
          'items': {
            'selector': 'css:.book',
            'fields': {
              'title': {'selector': 'css:.title', 'value': 'text'},
              'detailUrl': {
                'selector': 'css:a',
                'value': 'attr',
                'attribute': 'href',
              },
            },
          },
        },
      },
    });
    await expectLater(
      RuleSourceEngine(htmlSource, transport: login).search('x'),
      throwsA(
        isA<RuleSourceAccessException>()
            .having(
              (error) => error.issue.kind,
              'kind',
              SourceAccessKind.loginRequired,
            )
            .having(
              (error) => error.issue.expectedContent,
              'expectedContent',
              SourceExpectedContent.html,
            ),
      ),
    );
  });

  test(
    '429 carries Retry-After and 200 HTML is not parsed as a catalog',
    () async {
      final limited = _FakeTransport(
        (_) async => RuleSourceHttpResponse(
          statusCode: 429,
          headers: const {'retry-after': '45'},
          bytes: Uint8List(0),
        ),
      );
      await expectLater(
        RuleSourceEngine(source, transport: limited).search('x'),
        throwsA(
          isA<RuleSourceAccessException>()
              .having(
                (error) => error.issue.kind,
                'kind',
                SourceAccessKind.rateLimited,
              )
              .having(
                (error) => error.issue.retryAfter,
                'retryAfter',
                const Duration(seconds: 45),
              ),
        ),
      );

      final html = _FakeTransport(
        (_) async => RuleSourceHttpResponse(
          statusCode: 200,
          headers: const {'content-type': 'text/html'},
          bytes: Uint8List.fromList(
            utf8.encode('<html><title>Just a moment...</title></html>'),
          ),
        ),
      );
      // The JSON rule must not turn a 200 HTML challenge into a successful empty
      // catalog; it must surface the same recoverable access request.
      await expectLater(
        RuleSourceEngine(source, transport: html).search('x'),
        throwsA(
          isA<RuleSourceAccessException>().having(
            (error) => error.issue.kind,
            'kind',
            SourceAccessKind.verificationRequired,
          ),
        ),
      );
    },
  );
}

class _FakeTransport implements RuleSourceTransport {
  _FakeTransport(this.handler);
  final Future<RuleSourceHttpResponse> Function(Uri uri) handler;

  @override
  Future<RuleSourceHttpResponse> get(
    Uri uri, {
    required Duration timeout,
    required int maxBytes,
  }) => handler(uri);
}
