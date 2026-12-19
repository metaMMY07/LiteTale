import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/widgets/bookshelf_search_field.dart';
import 'package:wild/widgets/platform_controls.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'outside touch dismisses search without clearing or consuming taps ($platform)',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        var submitted = false;
        var otherTaps = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  StatefulBuilder(
                    builder:
                        (context, setState) => BookshelfSearchField(
                          controller: controller,
                          onChanged: (_) => setState(() {}),
                        ),
                  ),
                  AppTextField(
                    autofocus: false,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => submitted = true,
                  ),
                  TextButton(
                    onPressed: () => otherTaps++,
                    child: const Text('other'),
                  ),
                  const Expanded(child: SizedBox.expand()),
                ],
              ),
            ),
          ),
        );
        final shelf = find.byType(EditableText).first;
        await tester.enterText(shelf, '小説 English');
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.tapAt(const Offset(150, 450));
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        expect(controller.text, '小説 English');
        await tester.tap(shelf);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is AppIconButton && w.tooltip == '清除搜索',
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.text, isEmpty);
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.enterText(find.byType(EditableText).last, '漫画');
        await tester.pumpAndSettle();
        await tester.tap(find.text('other'));
        await tester.pumpAndSettle();
        expect(otherTaps, 1);
        expect(submitted, isFalse);
        expect(tester.testTextInput.isVisible, isFalse);
        expect(find.text('漫画'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
