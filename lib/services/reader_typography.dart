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

/// Explicit metrics keep a paper page independent of the surrounding app's
/// DefaultTextStyle. Both pagination and the rendered paragraphs use this.
TextStyle readerBodyStyle({
  required double fontSize,
  required double lineHeight,
  String? fontFamily,
  int fontWeight = 400,
  bool boldText = false,
  Color? color,
}) => TextStyle(
  inherit: false,
  locale: readerHanLocale,
  fontFamily: fontFamily ?? appFontFamily,
  fontFamilyFallback: const [appFontFamily],
  fontSize: fontSize,
  height: lineHeight,
  letterSpacing: 0.5,
  fontWeight: readerFontWeight(fontWeight, systemBold: boldText),
  color: color,
);
