import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/comics/comic_reader_menus.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/reader_settings_binding.dart';
import 'package:wild/widgets/reader_settings_panel.dart';

class ReaderSettingsPage extends StatelessWidget {
  const ReaderSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (!usesAppleGlass) {
      return Scaffold(
        appBar: settingsAppBar(context, context.ui('阅读显示')),
        body: LeftAlignedScrollView(
          phoneInset: usesMaterialYou ? 20 : 16,
          tabletInset: 32,
          bottomInset: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MaterialSettingsSection(
                key: const ValueKey('reader-settings-section'),
                rows: [
                  for (final item in const [
                    (
                      key: ValueKey('reader-settings-card-typography'),
                      icon: Icons.text_fields_rounded,
                      section: ReaderSettingsSection.typography,
                    ),
                    (
                      key: ValueKey('reader-settings-card-mode'),
                      icon: Icons.menu_book_outlined,
                      section: ReaderSettingsSection.readingMode,
                    ),
                    (
                      key: ValueKey('reader-settings-card-appearance'),
                      icon: Icons.palette_outlined,
                      section: ReaderSettingsSection.appearance,
                    ),
                  ])
                    MaterialSettingsRow(
                      key: item.key,
                      icon: item.icon,
                      title: context.ui(item.section.title),
                      onTap:
                          () => openSettingsPage(
                            context,
                            ReaderSettingsSectionPage(section: item.section),
                          ),
                    ),
                ],
              ),
              MaterialSettingsSection(
                key: const ValueKey('comic-reader-settings-section'),
                title: context.ui('漫画'),
                rows: [
                  MaterialSettingsRow(
                    key: const ValueKey('reader-settings-card-comics'),
                    icon: Icons.collections_bookmark_outlined,
                    title: context.ui('漫画阅读'),
                    onTap:
                        () => openSettingsPage(
                          context,
                          const ComicReaderSettingsPage(),
                        ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return IosTopBarScaffold(
      appBar: settingsAppBar(context, context.ui('阅读显示')),
      body: LeftAlignedScrollView(
        bottomInset: 28,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IosSettingsSection(
              key: const ValueKey('reader-settings-section'),
              title: '',
              rows: [
                for (final item in const [
                  (
                    key: ValueKey('reader-settings-card-typography'),
                    icon: CupertinoIcons.textformat_size,
                    section: ReaderSettingsSection.typography,
                  ),
                  (
                    key: ValueKey('reader-settings-card-mode'),
                    icon: CupertinoIcons.book,
                    section: ReaderSettingsSection.readingMode,
                  ),
                  (
                    key: ValueKey('reader-settings-card-appearance'),
                    icon: CupertinoIcons.paintbrush,
                    section: ReaderSettingsSection.appearance,
                  ),
                ])
                  IosSettingsRow(
                    key: item.key,
                    icon: item.icon,
                    title: context.ui(item.section.title),
                    onTap:
                        () => openSettingsPage(
                          context,
                          ReaderSettingsSectionPage(section: item.section),
                        ),
                  ),
              ],
            ),
            IosSettingsSection(
              key: const ValueKey('comic-reader-settings-section'),
              title: context.ui('漫画'),
              rows: [
                IosSettingsRow(
                  key: const ValueKey('reader-settings-card-comics'),
                  icon: CupertinoIcons.photo_on_rectangle,
                  title: context.ui('漫画阅读'),
                  onTap:
                      () => openSettingsPage(
                        context,
                        const ComicReaderSettingsPage(),
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ReaderSettingsSectionPage extends StatelessWidget {
  const ReaderSettingsSectionPage({super.key, required this.section});

  final ReaderSettingsSection section;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: settingsAppBar(context, context.ui(section.title)),
    body: ReaderSettingsPanel(section: section),
  );
}
