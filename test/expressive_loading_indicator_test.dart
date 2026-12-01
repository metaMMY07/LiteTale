import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/app_loading_indicator.dart';

Future<Uint8List> indicatorPixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.descendant(
      of: find.byType(AppLoadingIndicator),
      matching: find.byType(RepaintBoundary),
    ),
  );
  final image = await boundary.toImage(pixelRatio: 2);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data!.buffer.asUint8List();
}

Future<void> saveIndicatorPreview(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.descendant(
      of: find.byType(AppLoadingIndicator),
      matching: find.byType(RepaintBoundary),
    ),
  );
  final image = await boundary.toImage(pixelRatio: 6);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final directory = Directory('build/material-loading');
  await directory.create(recursive: true);
  await File(
    '${directory.path}/$name.png',
  ).writeAsBytes(data!.buffer.asUint8List());
}

void main() {
  testWidgets(
    'iOS uses system neutral CupertinoActivityIndicator at explicit sizes without ring stroke',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: const Scaffold(
            body: Column(
              children: [AppLoadingIndicator(), AppLoadingIndicator(size: 24)],
            ),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final indicators =
          tester
              .widgetList<CupertinoActivityIndicator>(
                find.byType(CupertinoActivityIndicator),
              )
              .toList();
      expect(indicators.map((indicator) => indicator.radius), [12.0, 12.0]);
      expect(indicators.map((indicator) => indicator.color), [null, null]);
      expect(indicators.every((indicator) => indicator.animating), isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'iOS CupertinoActivityIndicator stops animating under reduced motion',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Builder(
            builder:
                (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(disableAnimations: true),
                  child: const Scaffold(
                    body: AppLoadingIndicator(size: 18),
                  ),
                ),
          ),
        ),
      );
      final indicator = tester.widget<CupertinoActivityIndicator>(
        find.byType(CupertinoActivityIndicator),
      );
      expect(indicator.radius, 9.0);
      expect(indicator.animating, isFalse);
      expect(indicator.color, isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('ordinary spinner rotates inside its own paint boundary', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CenteredLoadingIndicator())),
    );
    final initial = (await tester.runAsync(() => indicatorPixels(tester)))!;
    if (Platform.environment['LITETALE_LOADING_CAPTURE'] == '1') {
      await tester.runAsync(
        () => saveIndicatorPreview(tester, 'spinner-first'),
      );
    }
    await tester.pump(const Duration(milliseconds: 1100));
    final later = (await tester.runAsync(() => indicatorPixels(tester)))!;
    if (Platform.environment['LITETALE_LOADING_CAPTURE'] == '1') {
      await tester.runAsync(
        () => saveIndicatorPreview(tester, 'spinner-rotated'),
      );
    }
    expect(listEquals(initial, later), isFalse);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '正在加载',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('system reduced motion keeps a stable loading ring', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: const Scaffold(body: CenteredLoadingIndicator()),
              ),
        ),
      ),
    );
    final initial = (await tester.runAsync(() => indicatorPixels(tester)))!;
    await tester.pump(const Duration(seconds: 2));
    final later = (await tester.runAsync(() => indicatorPixels(tester)))!;
    expect(listEquals(initial, later), isTrue);
  });
}
