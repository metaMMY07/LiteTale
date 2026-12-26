import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/venera/venera_runtime.dart';

void main() {
  test('VeneraRuntime.isCookieDomainAllowed matches case-insensitively on label boundaries', () {
    expect(VeneraRuntime.isCookieDomainAllowed(null, 'example.com'), isTrue);
    expect(VeneraRuntime.isCookieDomainAllowed('', 'example.com'), isTrue);
    expect(
      VeneraRuntime.isCookieDomainAllowed('.EXAMPLE.COM', 'sub.example.com'),
      isTrue,
    );
    expect(
      VeneraRuntime.isCookieDomainAllowed('Example.Com', 'example.com'),
      isTrue,
    );
    expect(
      VeneraRuntime.isCookieDomainAllowed('example.com', 'notexample.com'),
      isFalse,
    );
    expect(
      VeneraRuntime.isCookieDomainAllowed('other.com', 'example.com'),
      isFalse,
    );
  });

  test('VeneraRuntime.randomInRange guards inverted ranges and keeps types', () {
    final rng = Random(42);
    expect(
      VeneraRuntime.randomInRange(5, 5, isDouble: false, rng: rng),
      5,
    );
    expect(
      VeneraRuntime.randomInRange(10, 2, isDouble: true, rng: rng),
      10.0,
    );
    final intValue = VeneraRuntime.randomInRange(3, 8, isDouble: false, rng: rng);
    expect(intValue, isA<int>());
    expect(intValue, inInclusiveRange(3, 7));
    final doubleValue = VeneraRuntime.randomInRange(1, 2, isDouble: true, rng: rng);
    expect(doubleValue, isA<double>());
    expect(doubleValue, inInclusiveRange(1.0, 2.0));
  });
}
