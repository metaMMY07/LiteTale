import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';

void main() {
  for (final sourceStyle in [false, true]) {
    testWidgets(
      '${sourceStyle ? "glass" : "solid"} shelf menu uses UIKit choices and updates the selected source in place',
      (tester) async {
        final previous = appleGlassPlatformViews;
        appleGlassPlatformViews = true;
        final messenger = tester.binding.defaultBinaryMessenger;
        final ids = <int>[];
        final updates = <Map<Object?, Object?>>[];
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
          call,
        ) async {
          if (call.method == 'create') {
            final id = (call.arguments as Map)['id'] as int;
            ids.add(id);
            messenger.setMockMethodCallHandler(
              MethodChannel('litetale/apple_glass/$id'),
              (call) async {
                if (call.method == 'update') {
                  updates.add(
                    Map<Object?, Object?>.from(call.arguments as Map),
                  );
                }
                return null;
              },
            );
          }
          return null;
        });
        addTearDown(() {
          appleGlassPlatformViews = previous;
          messenger.setMockMethodCallHandler(
            SystemChannels.platform_views,
            null,
          );
          for (final id in ids) {
            messenger.setMockMethodCallHandler(
              MethodChannel('litetale/apple_glass/$id'),
              null,
            );
          }
        });
        var selection = 'all';
        await tester.pumpWidget(
          MaterialApp(
            theme: iosGlassTheme(Brightness.dark),
            home: Scaffold(
              body: StatefulBuilder(
                builder:
                    (context, setState) => AppleGlassMenu(
                      label: selection == 'all' ? '全部书源' : '文库8',
                      filled: !sourceStyle,
                      sourceStyle: sourceStyle,
                      width: AppleGlassSourceGeometry.widthFor(390),
                      symbol: sourceStyle ? 'books.vertical' : 'chevron.down',
                      selected: selection,
                      semanticsLabel: '书架筛选',
                      items: const [
                        {'value': 'all', 'label': '全部书源'},
                        {'value': 'wenku8', 'label': '文库8'},
                      ],
                      onSelect: (value) => setState(() => selection = value),
                    ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final native = find.byType(UiKitView);
        expect(native, findsOneWidget);
        final retained = tester.element(native);
        final parameters =
            tester.widget<UiKitView>(native).creationParams as Map;
        expect(parameters['kind'], 'menu');
        expect(parameters['filled'], sourceStyle ? isNull : isTrue);
        expect(parameters['sourceStyle'], sourceStyle ? isTrue : isNull);
        expect(
          tester.getSize(native),
          Size(AppleGlassSourceGeometry.widthFor(390), 44),
        );
        expect(parameters['dark'], true);
        expect(parameters['selected'], 'all');
        expect(parameters['semanticsLabel'], '书架筛选');
        await messenger.handlePlatformMessage(
          'litetale/apple_glass/${ids.single}',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('action', {'action': 'select', 'value': 'wenku8'}),
          ),
          (_) {},
        );
        await tester.pumpAndSettle();
        expect(selection, 'wenku8');
        expect(tester.element(native), same(retained));
        expect(updates.last['selected'], 'wenku8');
        expect(find.byType(AlertDialog), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
