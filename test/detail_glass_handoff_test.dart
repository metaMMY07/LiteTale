import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/novel/novel_info_cubit.dart';
import 'package:wild/pages/novel/novel_info_page.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/src/rust/api/wenku8.dart' show ReadingHistory;
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/reader_controls.dart';

NovelInfo _sampleInfo() => const NovelInfo(
  title: '无职转生',
  author: '理不尽な孫の手',
  status: '完结',
  finUpdate: '2026-04-09',
  imgUrl: '',
  introduce: '一段用于验证详情玻璃交接的简介。',
  tags: ['校园'],
  heat: '',
  trending: '',
  isAnimated: false,
);

List<Volume> _sampleVolumes() => const [
  Volume(
    id: '1',
    title: '第1卷',
    chapters: [
      Chapter(title: '序章', url: '', aid: '3057', cid: 'c-1'),
      Chapter(title: '第一话', url: '', aid: '3057', cid: 'c-2'),
    ],
  ),
];

void main() {
  testWidgets(
    'detail actions and bookmark show complete glyphs before UIKit replies',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      final messenger = tester.binding.defaultBinaryMessenger;
      final createGate = Completer<void>();
      addTearDown(() {
        if (!createGate.isCompleted) createGate.complete();
        appleGlassPlatformViews = previous;
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') await createGate.future;
        return null;
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.light),
          home: Scaffold(
            appBar: AppBar(
              actions: [
                AppleGlassActions(
                  actions: [
                    AppleGlassAction(
                      id: 'tags',
                      label: '书籍标签',
                      symbol: 'tag',
                      fallbackIcon: CupertinoIcons.tag,
                      onPressed: () {},
                    ),
                    AppleGlassAction(
                      id: 'comments',
                      label: '书评',
                      symbol: 'bubble.left',
                      fallbackIcon: CupertinoIcons.chat_bubble,
                      onPressed: () {},
                    ),
                  ],
                ),
              ],
            ),
            body: Center(
              child: ReaderRoundAction(
                label: '移出书架',
                symbol: 'bookmark.fill',
                icon: CupertinoIcons.bookmark_fill,
                selected: true,
                tint: Colors.blue,
                preserveTint: true,
                color: Colors.white,
                onPressed: () {},
                size: 56,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final actionPreview = find.descendant(
        of: find.byType(AppleGlassActions),
        matching: find.byKey(const ValueKey('glass-preview')),
      );
      expect(actionPreview, findsOneWidget);
      expect(
        find.descendant(of: actionPreview, matching: find.byType(Icon)),
        findsNWidgets(2),
      );
      expect(
        tester
            .widgetList<Icon>(
              find.descendant(of: actionPreview, matching: find.byType(Icon)),
            )
            .every((icon) => icon.size == AppleGlassActions.defaultIconSize),
        isTrue,
      );

      final bookmarkPreview = find.descendant(
        of: find.byType(AppleGlassButton),
        matching: find.byType(Visibility),
      );
      expect(bookmarkPreview, findsOneWidget);
      expect(tester.widget<Visibility>(bookmarkPreview).visible, isTrue);
      expect(
        find.descendant(
          of: bookmarkPreview,
          matching: find.byIcon(CupertinoIcons.bookmark_fill),
        ),
        findsOneWidget,
      );
      expect(
        IconTheme.of(
          tester.element(
            find.descendant(
              of: bookmarkPreview,
              matching: find.byIcon(CupertinoIcons.bookmark_fill),
            ),
          ),
        ).color,
        Colors.white,
      );

      createGate.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(UiKitView), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'NovelInfoPage cached detail with late history hands off a complete action bar',
    (tester) async {
      final previous = appleGlassPlatformViews;
      appleGlassPlatformViews = true;
      final messenger = tester.binding.defaultBinaryMessenger;
      final createGate = Completer<void>();
      final history = Completer<ReadingHistory?>();
      final shelf = BookshelfCubit();
      addTearDown(() {
        if (!createGate.isCompleted) createGate.complete();
        if (!history.isCompleted) history.complete(null);
        appleGlassPlatformViews = previous;
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
        shelf.close();
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        if (call.method == 'create') await createGate.future;
        return null;
      });

      await tester.pumpWidget(
        BlocProvider.value(
          value: shelf,
          child: MaterialApp(
            theme: iosGlassTheme(Brightness.light),
            home: NovelInfoPage(
              novelId: '3057',
              createCubit:
                  (id) => NovelInfoCubit(
                    id,
                    loadDetail:
                        ({required aid}) async =>
                            SourceBookDetail(_sampleInfo(), _sampleVolumes()),
                    loadHistory: ({required novelId}) => history.future,
                  ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));

      // The optional history read still owns the transition into Loaded. The
      // detail must not present an empty glass base while that is pending.
      expect(find.byType(AppleGlassActions), findsNothing);
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);

      history.complete(null);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      final actions = find.byType(AppleGlassActions);
      expect(actions, findsOneWidget);
      final actionPreview = find.descendant(
        of: actions,
        matching: find.byKey(const ValueKey('glass-preview')),
      );
      expect(actionPreview, findsOneWidget);
      expect(
        find.descendant(of: actionPreview, matching: find.byType(Icon)),
        findsWidgets,
      );

      final bookmarkPreview = find.descendant(
        of: find.byType(AppleGlassButton),
        matching: find.byType(Visibility),
      );
      expect(bookmarkPreview, findsOneWidget);
      expect(tester.widget<Visibility>(bookmarkPreview).visible, isTrue);
      expect(
        find.descendant(
          of: bookmarkPreview,
          matching: find.byIcon(CupertinoIcons.bookmark),
        ),
        findsOneWidget,
      );

      createGate.complete();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('glass-preview')), findsNothing);
      expect(find.byType(UiKitView), findsWidgets);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
