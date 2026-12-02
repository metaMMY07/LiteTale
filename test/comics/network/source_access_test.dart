import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/services/source_access.dart';

void main() {
  final target = Uri.parse('https://api.copy4000.com/api/v3/comic2/x');
  final verify = Uri.parse('https://www.copy4000.com/h5/details/comic/x');

  test('classifies login, challenge, rate limit and HTML responses', () {
    final unauthorized =
        SourceAccessClassifier.classify(
          statusCode: 401,
          headers: const {},
          resource: SourceAccessResource.detail,
          target: target,
          verificationUri: verify,
        )!;
    expect(unauthorized.kind, SourceAccessKind.loginRequired);

    final challenged =
        SourceAccessClassifier.classify(
          statusCode: 403,
          headers: const {'cf-mitigated': 'challenge'},
          resource: SourceAccessResource.detail,
          target: target,
          verificationUri: verify,
        )!;
    expect(challenged.kind, SourceAccessKind.verificationRequired);

    final denied =
        SourceAccessClassifier.classify(
          statusCode: 403,
          headers: const {},
          resource: SourceAccessResource.detail,
          target: target,
          verificationUri: verify,
        )!;
    expect(denied.kind, SourceAccessKind.hardDenied);

    final limited =
        SourceAccessClassifier.classify(
          statusCode: 429,
          headers: const {'retry-after': '90'},
          resource: SourceAccessResource.search,
          target: target,
          verificationUri: verify,
        )!;
    expect(limited.kind, SourceAccessKind.rateLimited);
    expect(limited.retryAfter, const Duration(seconds: 90));

    final html =
        SourceAccessClassifier.classify(
          statusCode: 200,
          headers: const {'content-type': 'text/html'},
          resource: SourceAccessResource.detail,
          target: target,
          verificationUri: verify,
          body: Uint8List.fromList(
            '<html><title>Just a moment...</title></html>'.codeUnits,
          ),
          expectJson: true,
        )!;
    expect(html.kind, SourceAccessKind.verificationRequired);

    final loginHtml =
        SourceAccessClassifier.classify(
          statusCode: 200,
          headers: const {'content-type': 'text/html'},
          resource: SourceAccessResource.detail,
          target: target,
          verificationUri: verify,
          body: Uint8List.fromList(
            '<form><input name="password"></form>'.codeUnits,
          ),
          expectJson: true,
        )!;
    expect(loginHtml.kind, SourceAccessKind.loginRequired);

    final unexpected =
        SourceAccessClassifier.classify(
          statusCode: 200,
          headers: const {'content-type': 'text/html'},
          resource: SourceAccessResource.image,
          target: target,
          verificationUri: verify,
          body: Uint8List.fromList('<html>maintenance</html>'.codeUnits),
          expectImage: true,
        )!;
    expect(unexpected.kind, SourceAccessKind.unexpectedContent);
  });

  test('broker deduplicates and cancels stale verification results', () async {
    final presenter = _Presenter();
    final broker = SourceVerificationBroker(presenter: presenter);
    final issue = SourceAccessIssue(
      kind: SourceAccessKind.verificationRequired,
      sourceId: 'copy',
      resource: SourceAccessResource.detail,
      target: target,
      verificationUri: verify,
    );

    final first = broker.verify(issue);
    final second = broker.verify(issue);
    expect(identical(first, second), isTrue);
    expect(presenter.calls, 1);

    broker.cancelAll();
    presenter.complete(true);
    expect(await first, isFalse);
    expect(broker.activeCount, 0);
  });
}

class _Presenter implements SourceVerificationPresenter {
  Completer<bool>? _pending;
  int calls = 0;

  @override
  Future<bool> present(SourceVerificationRequest request) {
    calls++;
    return (_pending = Completer<bool>()).future;
  }

  void complete(bool value) => _pending!.complete(value);
}
