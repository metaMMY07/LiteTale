import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/widgets/expressive_loading_indicator.dart';

void main() {
  testWidgets('shape settles before next cycle while rotation continues', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: ExpressiveLoadingIndicator())),
    );
    dynamic painter() =>
        tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .firstWhere(
              (p) => p.painter.runtimeType.toString() == '_MorphPainter',
            )
            .painter;
    await tester.pump(const Duration(milliseconds: 350));
    final settled = painter().progress as double;
    final shape = painter().morph;
    await tester.pump(const Duration(milliseconds: 250));
    expect(settled, closeTo(1, 0.01));
    expect(painter().progress, closeTo(1, 0.01));
    expect(painter().morph, same(shape));
    await tester.pump(const Duration(milliseconds: 51));
    expect(painter().morph, isNot(same(shape)));
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('reduced motion does not keep a morph timer alive', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: ExpressiveLoadingIndicator(),
        ),
      ),
    );
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
