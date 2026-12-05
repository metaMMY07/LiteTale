import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/widgets/apple_reader_panel.dart';
import 'package:wild/widgets/comics/comic_reading_directory.dart';

void main() {
  testWidgets(
    'iOS native directory returns chapter and exact saved page',
    (tester) async {
      AppleReaderPanel.debugAvailableOverride = true;
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AppleReaderPanel.channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      addTearDown(() {
        AppleReaderPanel.debugAvailableOverride = null;
        messenger.setMockMethodCallHandler(AppleReaderPanel.channel, null);
      });
      ComicReadingLocation? target;
      await tester.pumpWidget(
        MaterialApp(
          theme: iosGlassTheme(Brightness.dark),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: TextButton(
                    onPressed: () async {
                      target = await showComicReadingDirectory(
                        context,
                        chapters: const [],
                        currentChapterId: 'other-chapter',
                        currentPageIndex: 0,
                        reverseOrder: false,
                        bookmarks: [
                          ComicPageBookmark(
                            createdAt: DateTime.utc(2026),
                            location: ComicProgress(
                              site: ComicSite.copy,
                              comicId: 'book',
                              comicTitle: 'comic',
                              coverUrl: '',
                              chapterId: 'saved-chapter',
                              chapterName: '第9话',
                              groupId: 'default',
                              pageIndex: 7,
                              pageCount: 21,
                              updatedAt: DateTime.utc(2026),
                            ),
                          ),
                        ],
                      );
                    },
                    child: const Text('目录'),
                  ),
                ),
          ),
        ),
      );
      await tester.tap(find.text('目录'));
      await tester.pumpAndSettle();
      final present =
          calls.lastWhere((c) => c.method == 'present').arguments as Map;
      final config = present['configuration'] as Map;
      expect(config['dark'], true);
      final sections = config['sections'] as List;
      expect((sections.first as Map)['title'], '页书签');
      expect(
        (((sections.first as Map)['rows'] as List).single as Map)['title'],
        '第9话 · 第 8 页',
      );
      await messenger.handlePlatformMessage(
        AppleReaderPanel.channel.name,
        AppleReaderPanel.channel.codec.encodeMethodCall(
          MethodCall('dismissed', {
            'session': present['session'],
            'selection': {'id': 'page-bookmark:0'},
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(target?.chapterId, 'saved-chapter');
      expect(target?.pageIndex, 7);
      expect(target?.isPageBookmark, true);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
