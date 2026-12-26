import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'messages.dart';

/// Only look up app-owned labels. Book text, source names and IDs are data.
class AppStrings {
  const AppStrings(this.locale);
  final Locale locale;
  static const simplified = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hans',
    countryCode: 'CN',
  );
  static const traditional = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hant',
    countryCode: 'TW',
  );
  static const english = Locale('en');
  static const locales = [simplified, traditional, english];
  static const delegate = _AppDelegate();

  static Locale? preference(String code) => switch (code) {
    'en' => english,
    'zh-Hant' => traditional,
    'zh-Hans' => simplified,
    _ => null,
  };

  static Locale resolve(List<Locale>? requested, Iterable<Locale> supported) {
    for (final locale in requested ?? const <Locale>[]) {
      if (locale.languageCode == 'en') return english;
      if (locale.languageCode == 'zh') {
        final hant =
            locale.scriptCode == 'Hant' ||
            (locale.scriptCode == null &&
                const ['TW', 'HK', 'MO'].contains(locale.countryCode));
        return hant ? traditional : simplified;
      }
    }
    return simplified;
  }

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ??
      const AppStrings(simplified);

  String text(String key) {
    final pair = messages[key];
    if (pair == null) return key;
    return locale == english
        ? pair.$1
        : locale == traditional
        ? pair.$2
        : key;
  }
}

class _AppDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppDelegate();
  @override
  bool isSupported(Locale locale) =>
      const ['zh', 'en'].contains(locale.languageCode);
  @override
  Future<AppStrings> load(Locale locale) => SynchronousFuture(
    AppStrings(AppStrings.resolve([locale], AppStrings.locales)),
  );
  @override
  bool shouldReload(_AppDelegate old) => false;
}

extension InterfaceLanguage on BuildContext {
  String uiField(String label, Object? value) {
    final strings = AppStrings.of(this);
    final separator = strings.locale == AppStrings.english ? ': ' : '：';
    return '${strings.text(label)}$separator$value';
  }

  // Substitute in a single pass: a title containing "{0}" is literal data.
  String uiFormat(String key, List<Object?> values) => ui(key).replaceAllMapped(
    RegExp(r'\{(\d+)\}'),
    (match) {
      final index = int.parse(match[1]!);
      return index >= 0 && index < values.length
          ? values[index].toString()
          : match[0]!;
    },
  );

  String ui(String key) => AppStrings.of(this).text(key);
}
