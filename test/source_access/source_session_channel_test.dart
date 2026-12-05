import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/services/source_access.dart';

SourceAccessIssue _issue() => SourceAccessIssue(
  kind: SourceAccessKind.verificationRequired,
  sourceId: 'huanmeng',
  resource: SourceAccessResource.detail,
  target: Uri.parse(
    'https://www.huanmengacg.com/index.php/bookapi/detail?id=1',
  ),
  verificationUri: Uri.parse('https://www.huanmengacg.com/'),
  allowedOrigins: [Uri.parse('https://www.huanmengacg.com/')],
  expectedContent: SourceExpectedContent.json,
  probeTimeout: const Duration(seconds: 9),
  probeMaxBytes: 2 * 1024 * 1024,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'captureScopedSession passes exact origins and parses HttpOnly/UA',
    () async {
      final channel = const MethodChannel('litetale/web_session');
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return <String, Object?>{
          'userAgent': 'Channel-UA',
          'cookiesByOrigin': <String, Object?>{
            'https://www.huanmengacg.com': [
              <String, Object?>{
                'name': 'cf_clearance',
                'value': 'placeholder-not-real',
                'domain': '.huanmengacg.com',
                'path': '/',
                'secure': true,
                'httpOnly': true,
              },
            ],
            'https://evil.example': [
              <String, Object?>{
                'name': 'leak',
                'value': 'no',
                'domain': 'evil.example',
              },
            ],
          },
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final session = await MethodChannelSourceBrowserSessionReader(
        channel: channel,
      ).read(_issue());
      expect(calls.single.method, 'captureScopedSession');
      final args = calls.single.arguments as Map<Object?, Object?>;
      expect(args['scopeId'], 'huanmeng');
      expect(args['origins'], ['https://www.huanmengacg.com']);
      expect(args['expectedContent'], 'json');
      expect(session, isNotNull);
      expect(session!.userAgent, 'Channel-UA');
      expect(session.cookiesByOrigin.keys, ['https://www.huanmengacg.com']);
      expect(session.cookiesByOrigin.values.single.single.httpOnly, isTrue);
    },
  );
}
