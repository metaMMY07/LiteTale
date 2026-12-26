import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:wild/theme/app_fonts.dart';
import 'package:wild/settings/settings_preferences.dart' show readerHanLocale;

/// Numeric weight used by pagination, painting and the EPUB CSS renderer.
///
/// Accessibility bold is additive rather than a replacement: a thin user
/// choice still becomes readable, while an already-heavy choice stays heavy.
int readerEffectiveWeight(int weight, {required bool systemBold}) {
  final base = weight >= 100 && weight <= 900 ? (weight ~/ 100) * 100 : 400;
  if (!systemBold) return base;
  return (base + 300).clamp(400, 900);
}

FontWeight readerFontWeight(int weight, {required bool systemBold}) =>
    FontWeight.values[(readerEffectiveWeight(weight, systemBold: systemBold) ~/
            100) -
        1];

// Sample a bounded amount of prose. Image URLs would otherwise turn an
// illustrated chapter into an English one. Never change the underlying text.
String readerLanguage(String content, {String? language}) {
  final tag =
      language?.trim().toLowerCase().replaceAll('_', '-').split('-').first;
  final sample = (content.length > 4096 ? content.substring(0, 4096) : content)
      .replaceAll(
        RegExp(r'<!--image-->.*?(?:<!--image-->|$)', dotAll: true),
        '',
      );
  if (tag == 'ja' || tag == 'jpn') return 'ja';
  if (const ['zh', 'zho', 'chi'].contains(tag)) return 'zh';
  if (tag == 'en' || tag == 'eng') return 'en';
  final kana =
      RegExp(
        r'[\u3041-\u3096\u30a1-\u30fa\uff66-\uff9f]',
      ).allMatches(sample).length;
  final latin = RegExp('[A-Za-z]').allMatches(sample).length;
  final han = RegExp(r'[\u3400-\u9fff]').allMatches(sample).length;
  if (kana > 0 && (han == 0 || kana * 5 >= han)) return 'ja';
  return latin > han * 3 && latin > 0 ? 'en' : 'zh';
}

const _jpFonts = [
  'Hiragino Mincho ProN',
  'Noto Serif CJK JP',
  'Hiragino Sans',
  'Yu Mincho',
];
const _latinFonts = ['Georgia', 'Times New Roman', 'Noto Serif', 'serif'];

String readerFamilyForText(String family, String content, {String? language}) {
  // Preserve downloaded source fonts and the reader's explicit font choice.
  if (family != appFontFamily) return family;
  final apple =
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;
  return switch (readerLanguage(content, language: language)) {
    'ja' => apple ? _jpFonts.first : _jpFonts[1],
    'en' => apple ? _latinFonts.first : 'serif',
    _ => family,
  };
}

/// Explicit metrics keep a paper page independent of the surrounding app's
/// DefaultTextStyle. Both pagination and the rendered paragraphs use this.
TextStyle readerBodyStyle({
  required double fontSize,
  required double lineHeight,
  String? fontFamily,
  int fontWeight = 400,
  bool boldText = false,
  Color? color,
}) {
  final ja = _jpFonts.contains(fontFamily);
  final en = _latinFonts.contains(fontFamily);
  return TextStyle(
    inherit: false,
    locale:
        readerHanLocale ??
        (ja
            ? const Locale('ja')
            : en
            ? const Locale('en')
            : const Locale('zh')),
    fontFamily: fontFamily ?? appFontFamily,
    fontFamilyFallback: [
      if (ja) ..._jpFonts,
      if (en) ..._latinFonts,
      if (ja || en) 'sans-serif',
      appFontFamily,
      'PingFang SC',
      'Noto Sans CJK SC',
      'Arial Unicode MS',
      'Apple Color Emoji',
      'Noto Color Emoji',
    ]..removeWhere((family) => family == fontFamily),
    fontSize: fontSize,
    height: lineHeight,
    letterSpacing: en || ja ? 0 : 0.5,
    fontWeight: readerFontWeight(fontWeight, systemBold: boldText),
    color: color,
  );
}
