import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/l10n/app_strings.dart';
import 'package:wild/l10n/messages.dart';
import 'package:wild/settings/settings_page.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/services/epub/epub_parser.dart';
import 'package:wild/services/reader_paginator.dart';
import 'package:wild/services/reader_typography.dart';
import 'package:wild/theme/app_fonts.dart';

import 'support/epub_fixture.dart';

void main() {
  test('script, region, system preferences and older settings', () {
    Locale resolve(List<Locale> locales) =>
        AppStrings.resolve(locales, AppStrings.locales);
    for (final region in ['TW', 'MO', 'HK']) {
      expect(resolve([Locale('zh', region)]), AppStrings.traditional);
    }
    expect(
      resolve([
        const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hans',
          countryCode: 'HK',
        ),
      ]),
      AppStrings.simplified,
    );
    expect(
      resolve([const Locale('ja'), const Locale('en', 'CA')]),
      AppStrings.english,
    );
    expect(resolve([const Locale('ja')]), AppStrings.simplified);
    expect(
      SettingsPreferences.fromJson({
        'version': 1,
        'hanVariant': 'ja-JP',
      }).appLanguage,
      'system',
    );
    expect(const AppStrings(AppStrings.english).text('夜明け'), '夜明け');
  });

  test('messages table keeps placeholder parity, non-empty values, and clean English', () {
    final placeholder = RegExp(r'\{\d+\}');
    final cjk = RegExp(r'[\u4e00-\u9fff]');
    expect(messages, isNotEmpty);
    for (final entry in messages.entries) {
      final key = entry.key;
      final (en, hant) = entry.value;
      expect(en.trim(), isNotEmpty, reason: 'Empty en for "$key"');
      expect(hant.trim(), isNotEmpty, reason: 'Empty zh-Hant for "$key"');
      expect(cjk.hasMatch(en), isFalse, reason: 'CJK leaked into en for "$key": "$en"');
      final keyPh = placeholder.allMatches(key).map((m) => m[0]).toList()..sort();
      final enPh = placeholder.allMatches(en).map((m) => m[0]).toList()..sort();
      final hantPh = placeholder.allMatches(hant).map((m) => m[0]).toList()..sort();
      expect(enPh, keyPh, reason: 'en placeholders mismatch for "$key"');
      expect(hantPh, keyPh, reason: 'zh-Hant placeholders mismatch for "$key"');
    }
  });

  testWidgets('uiFormat handles out-of-range placeholders and literal braces safely', (tester) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppStrings.locales,
        locale: AppStrings.english,
        localizationsDelegates: const [
          AppStrings.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(captured.uiFormat('{0} 章', ['{0}']), 'Chapters {0}');
    expect(captured.uiFormat('prefix {0} {5}', ['A']), 'prefix A {5}');
  });

  testWidgets(
    'Appearance switches interface without changing the Han preference',
    (tester) async {
      var saved = '';
      final prefs = SettingsPreferencesCubit(
        read: () async => saved,
        write: (s) async {
          saved = s;
        },
      );
      addTearDown(prefs.close);
      await prefs.initialize();
      await prefs.update(
        (s) => s.copyWith(hanVariant: 'ja-JP', appLanguage: 'zh-Hans'),
      );
      addTearDown(() => readerHanLocale = null);
      await tester.pumpWidget(
        BlocProvider.value(
          value: prefs,
          child: BlocBuilder<SettingsPreferencesCubit, SettingsPreferences>(
            builder:
                (context, state) => MaterialApp(
                  supportedLocales: AppStrings.locales,
                  locale: AppStrings.preference(state.appLanguage),
                  localizationsDelegates: const [
                    AppStrings.delegate,
                    ...GlobalMaterialLocalizations.delegates,
                  ],
                  home: const SettingsPage(appearanceOnly: true),
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final (label, choice, result) in [
        ('界面语言', 'English', 'Language'),
        ('Language', '繁體中文', '介面語言'),
        ('介面語言', '简体中文', '界面语言'),
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(choice));
        await tester.pumpAndSettle();
        expect(find.text(result), findsOneWidget);
        expect(readerHanLocale?.languageCode, 'ja');
        expect(tester.takeException(), isNull);
      }
      await prefs.initialize();
      expect(prefs.state.appLanguage, 'zh-Hans');
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  test('EPUB inline runs retain English spaces, Japanese and Han glyphs', () {
    final chapter =
        parseEpubBook(
          buildEpubFixture(
            chapters: [
              EpubFixtureChapter(
                path: 'mixed.xhtml',
                title: 'Mixed',
                body:
                    '<p>“Hello <i>world</i>!”&nbsp;<b>Chapter</b> 1</p><p>𠮷野さん、你好。繁體漢字</p>',
              ),
            ],
          ),
        ).chapters.single;
    expect(chapter.content, contains('“Hello world!”\u00a0Chapter 1'));
    expect(chapter.content, contains('𠮷野さん、你好。繁體漢字'));
    expect(chapter.document!.content, chapter.content);
  });

  test('EPUB metadata, mixed scripts and image markup guide typography', () {
    expect(readerLanguage('漢字', language: 'ja-JP'), 'ja');
    expect(readerLanguage('小説です。漢字 𠮷', language: 'und'), 'ja');
    expect(
      readerLanguage('<!--image-->https://example.net/abc.png<!--image-->中文繁體'),
      'zh',
    );
    expect(readerLanguage('某科学の超电磁炮'), 'zh');
    expect(readerLanguage('这是一段很长的中文轻小说正文，中间偶尔出现一个「の」字。'), 'zh');
    expect(readerLanguage('「こんにちは」', language: 'zh-CN'), 'zh');
    expect(readerLanguage('いろは'), 'ja');
    expect(readerLanguage('“It’s fine.”', language: 'en_US'), 'en');
    expect(readerFamilyForText('source-coded', 'いろは'), 'source-coded');
    expect(readerFamilyForText('my-font', 'hello'), 'my-font');
    expect(readerFamilyForText(appFontFamily, '简体中文和繁體中文'), appFontFamily);
    for (final (text, lang) in [
      ('A long English paragraph… ', 'en'),
      ('𠮷野さん、「漢字」とかな。', 'ja'),
    ]) {
      final family = readerFamilyForText(appFontFamily, text);
      final style = readerBodyStyle(
        fontFamily: family,
        fontSize: 18,
        lineHeight: 1.4,
      );
      expect(style.locale?.languageCode, lang);
      expect(style.letterSpacing, 0);
      expect(style.fontFamilyFallback, contains(appFontFamily));
      final pages = paginateReaderContent(
        content: text * 40,
        canvasWidth: 240,
        canvasHeight: 320,
        fontSize: 18,
        paragraphSpacing: 4,
        lineHeight: 1.4,
        fontFamily: family,
      );
      expect(pages.length, greaterThan(1));
    }
  });
}
