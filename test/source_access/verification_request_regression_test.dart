import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/widgets/wenku_webview.dart';

void main() {
  test('only iOS superseded navigation errors are suppressed', () {
    expect(isSupersededWebNavigationError(102, isIOS: true), true);
    expect(isSupersededWebNavigationError(-999, isIOS: true), true);
    expect(isSupersededWebNavigationError(-1003, isIOS: true), false);
    expect(isSupersededWebNavigationError(102, isIOS: false), false);
  });
  test(
    'verification replays original public headers with scoped UA and no metadata credentials',
    () async {
      final target = Uri.parse(
        'https://api.copy.example/api/v3/comic/book/chapter/ch1',
      );
      final issue = SourceAccessIssue(
        kind: SourceAccessKind.verificationRequired,
        sourceId: 'copy',
        resource: SourceAccessResource.chapter,
        target: target,
        verificationUri: Uri.parse('https://copy.example/'),
        expectedContent: SourceExpectedContent.json,
        requestHeaders: const {
          'platform': '3',
          'version': '3.1.1',
          'Referer': 'com.copymanga.app-3.1.1',
          'Authorization': 'not-a-browser-credential',
          'Cookie': 'unscoped=no',
          'Host': 'other.example',
          'User-Agent': 'stale-UA',
        },
      );
      final now = DateTime.now();
      final grant = SourceSessionGrant(
        scope: issue.sessionScope,
        userAgent: 'Browser-UA',
        cookiesByOrigin: const {},
        allowedOrigins: {target.origin},
        issuedAt: now,
        expiresAt: now.add(const Duration(minutes: 1)),
      );
      var replayed = false;
      final probe = HttpSourceSessionProbe(
        clientFactory:
            () => MockClient((request) async {
              expect(request.url, target);
              expect(request.headers['platform'], '3');
              expect(request.headers['version'], '3.1.1');
              expect(request.headers['referer'], 'com.copymanga.app-3.1.1');
              expect(request.headers['user-agent'], 'Browser-UA');
              expect(request.headers.containsKey('authorization'), false);
              expect(request.headers.containsKey('cookie'), false);
              expect(request.headers.containsKey('host'), false);
              replayed = true;
              return http.Response(
                jsonEncode({
                  'code': 200,
                  'results': {
                    'chapter': {
                      'size': 1,
                      'contents': [
                        {'url': 'https://cdn.example/page.jpg'},
                      ],
                    },
                  },
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }),
      );
      expect(await probe.verify(issue, grant), true);
      expect(replayed, true);
    },
  );
  test(
    'COPY business 210 and null payload never grant a verified session',
    () async {
      final uri = Uri.parse('https://api.copy.example/api');
      final issue = SourceAccessIssue(
        kind: SourceAccessKind.verificationRequired,
        sourceId: 'copy',
        resource: SourceAccessResource.detail,
        target: uri,
        verificationUri: uri,
        expectedContent: SourceExpectedContent.json,
      );
      final now = DateTime.now();
      final grant = SourceSessionGrant(
        scope: issue.sessionScope,
        userAgent: 'UA',
        cookiesByOrigin: const {},
        allowedOrigins: {uri.origin},
        issuedAt: now,
        expiresAt: now.add(const Duration(minutes: 1)),
      );
      for (final body in [
        {
          'code': 210,
          'results': {'detail': '作品已下架'},
        },
        {'code': 200, 'results': null},
      ]) {
        final probe = HttpSourceSessionProbe(
          clientFactory:
              () => MockClient(
                (_) async => http.Response(
                  jsonEncode(body),
                  200,
                  headers: {'content-type': 'application/json'},
                ),
              ),
        );
        expect(await probe.verify(issue, grant), false);
      }
    },
  );
  test('a POST failure is never verified by substituting a GET', () async {
    final uri = Uri.parse('https://source.example/login');
    final issue = SourceAccessIssue(
      kind: SourceAccessKind.verificationRequired,
      sourceId: 'venera_test',
      resource: SourceAccessResource.other,
      target: uri,
      verificationUri: uri,
      requestMethod: 'POST',
    );
    final now = DateTime.now();
    final grant = SourceSessionGrant(
      scope: issue.sessionScope,
      userAgent: 'Browser',
      cookiesByOrigin: {},
      allowedOrigins: {uri.origin},
      issuedAt: now,
      expiresAt: now.add(const Duration(minutes: 1)),
    );
    var sent = false;
    final probe = HttpSourceSessionProbe(
      clientFactory:
          () => MockClient((r) async {
            sent = true;
            return http.Response('<html>ok</html>', 200);
          }),
    );
    expect(await probe.verify(issue, grant), false);
    expect(sent, false);
  });
}
