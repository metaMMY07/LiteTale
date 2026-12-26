import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wild/pages/update_cubit.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/utils/app_info.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/ios_solid_surface.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/update_checker.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await canLaunchUrl(uri)) {
      throw Exception('Could not launch $url');
    }
    await launchUrl(uri);
  }

  Future<void> _checkUpdate(BuildContext context) async {
    final channel = settingsPreferencesOf(context, listen: false).updateChannel;
    final info = await context.read<UpdateCubit>().checkUpdate(
      force: true,
      channel: channel,
    );
    if (info != null &&
        context.mounted &&
        ModalRoute.isCurrentOf(context) != false) {
      await showUpdatePrompt(context, info);
    }
  }

  Widget _iosCheckUpdateButton(
    BuildContext context, {
    required bool checking,
  }) => IosAccentPillButton(
    buttonKey: const ValueKey('about-check-update-button'),
    label: checking ? context.ui('正在检查更新…') : context.ui('检查更新'),
    icon: CupertinoIcons.refresh,
    busy: checking,
    fullWidth: true,
    minHeight: 50,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
    onPressed: checking ? null : () => _checkUpdate(context),
  );

  Widget _aboutSections(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final headingStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      color: colors.onSurface,
    );
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      height: 1.55,
      color: colors.onSurface.withValues(alpha: 0.88),
    );
    final apple = usesAppleGlass;
    final externalTrailing = Icon(
      apple ? CupertinoIcons.arrow_up_right : Icons.open_in_new_rounded,
      size: 16,
      color: colors.onSurfaceVariant,
    );
    Widget group(Key key, Widget child) =>
        apple
            ? IosGroupedCardSurface(
              key: key,
              color: colors.surface,
              clipBehavior: Clip.antiAlias,
              child: child,
            )
            : SettingsCard(
              key: key,
              margin: EdgeInsets.zero,
              filled: true,
              child: child,
            );
    Widget divider(double indent) =>
        apple
            ? iosGroupedDivider(
              context,
              indent: EdgeInsetsDirectional.only(start: indent),
            )
            : Divider(
              height: 1,
              thickness: .5,
              indent: indent,
              color: colors.outlineVariant,
            );
    Widget row({
      required IconData iosIcon,
      required IconData materialIcon,
      required String title,
      required VoidCallback onTap,
      Widget? trailing,
    }) =>
        apple
            ? IosSettingsRow(
              icon: iosIcon,
              title: title,
              onTap: onTap,
              trailing: trailing ?? const CupertinoListTileChevron(),
            )
            : MaterialSettingsRow(
              icon: materialIcon,
              title: title,
              onTap: onTap,
              trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
            );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        group(
          const ValueKey('about-project-card'),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        context.ui('关于 LiteTale'),
                        style: headingStyle,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.ui(
                        'LiteTale 是一个使用 Flutter 开发的轻小说文库客户端，提供流畅的阅读体验和丰富的功能。',
                      ),
                      style: bodyStyle,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.ui('本版本基于开源项目 Wild 开发，感谢原作者和所有贡献者。'),
                      style: bodyStyle,
                    ),
                  ],
                ),
              ),
              divider(18),
              row(
                iosIcon: CupertinoIcons.chevron_left_slash_chevron_right,
                materialIcon: Icons.code_rounded,
                title: context.ui('查看 LiteTale 源代码'),
                trailing: externalTrailing,
                onTap:
                    () => _launchUrl('https://github.com/metaMMY07/LiteTale'),
              ),
              divider(IosSettingsSection.titleStartIndent),
              row(
                iosIcon: CupertinoIcons.arrow_branch,
                materialIcon: Icons.account_tree_outlined,
                title: context.ui('查看上游 Wild 项目'),
                trailing: externalTrailing,
                onTap: () => _launchUrl('https://github.com/niuhuan/wild'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        group(
          const ValueKey('about-license-card'),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(context.ui('开源协议'), style: headingStyle),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.ui(
                        'Wild 衍生代码采用 GNU GPL v3；应用图标来自 Novella，并按 GNU AGPL v3 许可使用。',
                      ),
                      style: bodyStyle,
                    ),
                  ],
                ),
              ),
              divider(18),
              row(
                iosIcon: CupertinoIcons.doc_text,
                materialIcon: Icons.description_outlined,
                title: context.ui('查看开源许可'),
                onTap: () => showLicensePage(context: context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<UpdateCubit, UpdateState>(
      builder: (context, state) {
        final checking = state.phase == UpdatePhase.checking;
        final apple = usesAppleGlass;
        final mobile = apple || usesMaterialYou;
        return IosTopBarScaffold(
          appBar: settingsAppBar(context, context.ui('关于')),
          body: LeftAlignedScrollView(
            topInset: 16,
            bottomInset: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: mobile ? 12 : 24),
                Center(
                  child: Icon(
                    apple ? CupertinoIcons.book_fill : Icons.book,
                    size: mobile ? 72 : 80,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    AppInfo.appName,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    context.uiFormat('版本 {0}', [AppInfo.version]),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w400,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                SizedBox(height: mobile ? 24 : 32),
                if (state.updateInfo case final info?) ...[
                  if (apple)
                    IosSolidPillButton(
                      minHeight: 50,
                      onPressed: () => showUpdatePrompt(context, info),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            CupertinoIcons.arrow_down_circle,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              context.uiFormat('发现新版本 {0}', [info.version]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: AppButton.filledIcon(
                        onPressed: () => showUpdatePrompt(context, info),
                        icon: const Icon(Icons.system_update),
                        label: Text(context.uiFormat('发现新版本 {0}', [info.version])),
                      ),
                    ),
                  const SizedBox(height: 10),
                ],
                if (apple)
                  _iosCheckUpdateButton(context, checking: checking)
                else if (usesMaterialYou)
                  AppButton.filledIcon(
                    key: const ValueKey('about-check-update-button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: checking ? null : () => _checkUpdate(context),
                    icon:
                        checking
                            ? Builder(
                              builder:
                                  (context) => AppLoadingIndicator(
                                    size: 18,
                                    color: IconTheme.of(context).color,
                                  ),
                            )
                            : const Icon(Icons.refresh),
                    label: Text(
                      checking ? context.ui('正在检查更新…') : context.ui('检查更新'),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: AppButton.outlinedIcon(
                      onPressed: checking ? null : () => _checkUpdate(context),
                      icon:
                          checking
                              ? Builder(
                                builder:
                                    (context) => AppLoadingIndicator(
                                      size: 18,
                                      color: IconTheme.of(context).color,
                                    ),
                              )
                              : const Icon(Icons.refresh),
                      label: Text(
                        checking ? context.ui('正在检查更新…') : context.ui('检查更新'),
                      ),
                    ),
                  ),
                if (!checking &&
                    state.updateInfo == null &&
                    state.message.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      state.message,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w400,
                        color:
                            apple
                                ? Theme.of(context).colorScheme.onSurfaceVariant
                                : null,
                      ),
                    ),
                  ),
                ],
                SizedBox(height: mobile ? 24 : 32),
                if (mobile)
                  _aboutSections(context)
                else
                  SettingsCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.ui('关于 LiteTale'),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.ui(
                              'LiteTale 是一个使用 Flutter 开发的轻小说文库客户端，提供流畅的阅读体验和丰富的功能。',
                            ),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.ui('本版本基于开源项目 Wild 开发，感谢原作者和所有贡献者。'),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 8),
                          AppButton.textIcon(
                            onPressed:
                                () => _launchUrl(
                                  'https://github.com/metaMMY07/LiteTale',
                                ),
                            icon: const Icon(Icons.code),
                            label: Text(context.ui('查看 LiteTale 源代码')),
                          ),
                          AppButton.textIcon(
                            onPressed:
                                () => _launchUrl(
                                  'https://github.com/niuhuan/wild',
                                ),
                            icon: const Icon(Icons.account_tree_outlined),
                            label: Text(context.ui('查看上游 Wild 项目')),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            context.ui('开源协议'),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.ui(
                              'Wild 衍生代码采用 GNU GPL v3；应用图标来自 Novella，并按 GNU AGPL v3 许可使用。',
                            ),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          AppButton.textIcon(
                            onPressed: () => showLicensePage(context: context),
                            icon: const Icon(Icons.description_outlined),
                            label: Text(context.ui('查看开源许可')),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
