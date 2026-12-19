import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/cubits/volume_control_cubit.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';

/// The same preference is available before entering a book and in its menu.
class ReaderVolumeTurnSetting extends StatelessWidget {
  const ReaderVolumeTurnSetting({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<VolumeControlCubit, bool>(
    builder: (context, enabled) {
      final volume = context.read<VolumeControlCubit>();
      if (usesAppleGlass) return const SizedBox.shrink();
      return SettingsSwitch(
        key: const ValueKey('reader-volume-turn-setting'),
        icon: Icons.volume_up_outlined,
        title: context.ui('音量键翻页'),
        description:
            volume.isSupported
                ? '上键上一页，下键下一页，离开阅读器后恢复系统音量'
                : context.ui('仅支持 Android'),
        value: enabled,
        onChanged:
            volume.isSupported
                ? (value) => settingsAction(
                  context,
                  () => volume.updateVolumeControl(value),
                )
                : null,
      );
    },
  );
}
