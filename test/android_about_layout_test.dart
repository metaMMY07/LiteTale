import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/about_page.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/theme/material_you.dart';

void main() {
  testWidgets(
    'Android about separates project and license with a solid update action',
    (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final updates = UpdateCubit();
      addTearDown(updates.close);
      final theme = materialYouTheme(Brightness.light, seedColor: Colors.teal);
      await tester.pumpWidget(
        BlocProvider.value(
          value: updates,
          child: MaterialApp(theme: theme, home: const AboutPage()),
        ),
      );
      await tester.pumpAndSettle();
      final project = find.byKey(const ValueKey('about-project-card'));
      final license = find.byKey(const ValueKey('about-license-card'));
      expect(project, findsOneWidget);
      expect(license, findsOneWidget);
      expect(tester.getRect(project).left, tester.getRect(license).left);
      expect(tester.getRect(project).width, tester.getRect(license).width);
      final check = find.byKey(const ValueKey('about-check-update-button'));
      expect(
        find.descendant(
          of: check,
          matching: find.byWidgetPredicate((widget) => widget is FilledButton),
        ),
        findsOneWidget,
      );
      final prose = find.text('本版本基于开源项目 Wild 开发，感谢原作者和所有贡献者。');
      expect(tester.widget<Text>(prose).style!.fontWeight, FontWeight.w400);
      expect(find.text('查看 LiteTale 源代码'), findsOneWidget);
      expect(find.text('查看上游 Wild 项目'), findsOneWidget);
      final permissions = find.text('查看开源许可');
      await tester.ensureVisible(permissions);
      await tester.tap(permissions);
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
