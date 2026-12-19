import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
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
      final v =
          await (usesAppleGlass
              ? _chooseLanguageSheet(context, prefs.appLanguage)
              : chooseSetting(
                context,
                context.ui('界面语言'),
                appLanguageNames.map(
                  (key, value) => MapEntry(key, context.ui(value)),
                ),
                prefs.appLanguage,
              ));
      if (v != null && context.mounted) {
        await settingsAction(
          context,
          () => preferences.update((s) => s.copyWith(appLanguage: v)),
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
          ],
        ),
      ),
    );
  }
}

Future<String?> _chooseLanguageSheet(BuildContext context, String current) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (sheet) {
        final colors = Theme.of(sheet).colorScheme;
        return SafeArea(
          top: false,
          minimum: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IosGroupedCardSurface(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Semantics(
                          header: true,
                          child: Text(
                            sheet.ui('界面语言'),
                            style: Theme.of(sheet).textTheme.titleMedium,
                          ),
                        ),
                      ),
                      for (final language in appLanguageNames.entries) ...[
                        iosGroupedDivider(
                          sheet,
                          indent: const EdgeInsets.symmetric(horizontal: 20),
                        ),
                        Semantics(
                          selected: current == language.key,
                          child: CupertinoButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 14,
                            ),
                            onPressed: () => Navigator.pop(sheet, language.key),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    sheet.ui(language.value),
                                    style: TextStyle(
                                      color: colors.onSurface,
                                      fontSize: 17,
                                    ),
                                  ),
                                ),
                                if (current == language.key)
                                  Icon(
                                    CupertinoIcons.check_mark,
                                    size: 21,
                                    color: colors.primary,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                IosGroupedCardSurface(
                  child: CupertinoButton(
                    onPressed: () => Navigator.pop(sheet),
                    child: Text(
                      sheet.ui('取消'),
                      style: TextStyle(color: colors.primary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

const logLevelNames = {'off': '关闭', 'error': '错误', 'info': '信息', 'debug': '调试'};
