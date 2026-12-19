import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/pages/home/font_settings_page.dart';
import 'package:wild/settings/reader_settings_page.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/settings/theme_paper_page.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/theme/material_you.dart';

/// The former settings entry now opens display preferences directly.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.appearanceOnly = false});

  final bool appearanceOnly;

  @override
  Widget build(BuildContext context) {
    final preferences = context.watch<SettingsPreferencesCubit>();
    final prefs = preferences.state;
    Future<void> chooseLanguage() async {
      final v = await chooseSetting(
        context,
        context.ui('界面语言'),
        appLanguageNames.map((key, value) => MapEntry(key, context.ui(value))),
        prefs.appLanguage,
      );
      if (v != null && context.mounted) {
        await settingsAction(
          context,
          () => preferences.update((s) => s.copyWith(appLanguage: v)),
        );
      }
    }

    Future<void> chooseVariant() async {
      final v = await chooseSetting(
        context,
        context.ui('汉字变体'),
        hanVariantNames.map((key, value) => MapEntry(key, context.ui(value))),
        prefs.hanVariant,
      );
      if (v != null && context.mounted) {
        await settingsAction(
          context,
          () => preferences.update((s) => s.copyWith(hanVariant: v)),
        );
      }
    }

    if (appearanceOnly) {
      if (usesAppleGlass) {
        return IosTopBarScaffold(
          appBar: settingsAppBar(context, context.ui('外观')),
          body: LeftAlignedScrollView(
            bottomInset: 28,
            child: IosSettingsSection(
              title: context.ui('显示'),
              rows: [
                IosSettingsRow(
                  icon: CupertinoIcons.paintbrush,
                  title: context.ui('主题与纸张'),
                  onTap:
                      () => openSettingsPage(context, const ThemePaperPage()),
                ),
                IosSettingsRow(
                  icon: CupertinoIcons.textformat_size,
                  title: context.ui('字体设置'),
                  onTap:
                      () => openSettingsPage(context, const FontSettingsPage()),
                ),
                IosSettingsRow(
                  icon: CupertinoIcons.globe,
                  title: context.ui('界面语言'),
                  value: context.ui(appLanguageNames[prefs.appLanguage]!),
                  onTap: chooseLanguage,
                ),
                IosSettingsRow(
                  icon: CupertinoIcons.textformat,
                  title: context.ui('汉字变体'),
                  value: context.ui(hanVariantNames[prefs.hanVariant]!),
                  onTap: chooseVariant,
                ),
              ],
            ),
          ),
        );
      }
      return Scaffold(
        appBar: AppBar(title: Text(context.ui('外观'))),
        body: LeftAlignedScrollView(
          phoneInset: usesMaterialYou ? 20 : 16,
          tabletInset: 32,
          bottomInset: 28,
          child: MaterialSettingsSection(
            key: const ValueKey('appearance-settings-section'),
            title: context.ui('显示'),
            rows: [
              MaterialSettingsRow(
                icon: Icons.format_paint_outlined,
                title: context.ui('主题与纸张'),
                onTap: () => openSettingsPage(context, const ThemePaperPage()),
              ),
              MaterialSettingsRow(
                icon: Icons.text_fields_rounded,
                title: context.ui('字体设置'),
                onTap:
                    () => openSettingsPage(context, const FontSettingsPage()),
              ),
              MaterialSettingsRow(
                icon: Icons.language_rounded,
                title: context.ui('界面语言'),
                value: context.ui(appLanguageNames[prefs.appLanguage]!),
                onTap: chooseLanguage,
              ),
              MaterialSettingsRow(
                icon: Icons.translate_rounded,
                title: context.ui('汉字变体'),
                value: context.ui(hanVariantNames[prefs.hanVariant]!),
                onTap: chooseVariant,
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.ui('显示'))),
      body: LeftAlignedScrollView(
        phoneInset: usesMaterialYou ? 20 : 16,
        tabletInset: 32,
        bottomInset: 28,
        child: MaterialSettingsSection(
          groupKey: const ValueKey('display-navigation-card'),
          rows: [
            MaterialSettingsRow(
              icon: Icons.format_paint_outlined,
              title: context.ui('主题与纸张'),
              onTap: () => openSettingsPage(context, const ThemePaperPage()),
            ),
            MaterialSettingsRow(
              icon: Icons.text_fields_rounded,
              title: context.ui('字体设置'),
              onTap: () => openSettingsPage(context, const FontSettingsPage()),
            ),
            MaterialSettingsRow(
              icon: Icons.chrome_reader_mode_outlined,
              title: context.ui('阅读显示'),
              onTap:
                  () => openSettingsPage(context, const ReaderSettingsPage()),
            ),
            MaterialSettingsRow(
              icon: Icons.language_rounded,
              title: context.ui('界面语言'),
              value: context.ui(appLanguageNames[prefs.appLanguage]!),
              onTap: chooseLanguage,
            ),
            MaterialSettingsRow(
              icon: Icons.translate_rounded,
              title: context.ui('汉字变体'),
              value: context.ui(hanVariantNames[prefs.hanVariant]!),
              onTap: chooseVariant,
            ),
          ],
        ),
      ),
    );
  }
}

const logLevelNames = {'off': '关闭', 'error': '错误', 'info': '信息', 'debug': '调试'};
