import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/novel/bottom_bar_height_cubit.dart';
import 'package:wild/pages/novel/font_size_cubit.dart';
import 'package:wild/pages/novel/left_padding_cubit.dart';
import 'package:wild/pages/novel/line_height_cubit.dart';
import 'package:wild/pages/novel/paragraph_spacing_cubit.dart';
import 'package:wild/pages/novel/right_padding_cubit.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/pages/novel/top_bar_height_cubit.dart';

void main() {
  test('ThemeCubit falls back on corrupt color values and guards close', () async {
    final theme = ThemeCubit(
      read: ({required key}) async =>
          key == 'reader_theme_mode' ? 'ReaderThemeMode.dark' : 'not-a-color',
      write: ({required key, required value}) async {},
    );
    await theme.loadTheme();
    expect(theme.state.themeMode, ReaderThemeMode.dark);
    expect(theme.state.lightBackgroundColor, Colors.white);
    expect(theme.state.darkTextColor, const Color(0xFFE0E0E0));
    await theme.close();

    final pending = Completer<String>();
    final closing = ThemeCubit(read: ({required key}) => pending.future);
    final future = closing.loadTheme();
    await closing.close();
    pending.complete('ReaderThemeMode.light');
    await future;
    expect(closing.isClosed, isTrue);
  });

  test('numeric reader setting cubits reject non-finite/out-of-range values and guard close', () async {
    var writes = 0;
    Future<void> noopWrite({required String key, required String value}) async {
      writes++;
    }

    for (final raw in ['NaN', 'Infinity', '-Infinity', '-5', '999']) {
      final fontSize = FontSizeCubit(read: ({required key}) async => raw, write: noopWrite);
      await fontSize.loadFontSize();
      expect(fontSize.state, FontSizeCubit.defaultFontSize);
      await fontSize.close();

      final lineHeight = LineHeightCubit(read: ({required key}) async => raw, write: noopWrite);
      await lineHeight.loadLineHeight();
      expect(lineHeight.state, LineHeightCubit.defaultLineHeight);
      await lineHeight.close();

      final spacing = ParagraphSpacingCubit(read: ({required key}) async => raw, write: noopWrite);
      await spacing.loadSpacing();
      expect(spacing.state, ParagraphSpacingCubit.defaultSpacing);
      await spacing.close();

      final left = LeftPaddingCubit(read: ({required key}) async => raw, write: noopWrite);
      await left.loadPadding();
      expect(left.state, LeftPaddingCubit.defaultPadding);
      await left.close();

      final right = RightPaddingCubit(read: ({required key}) async => raw, write: noopWrite);
      await right.loadPadding();
      expect(right.state, RightPaddingCubit.defaultPadding);
      await right.close();

      final topBar = TopBarHeightCubit(read: ({required key}) async => raw, write: noopWrite);
      await topBar.loadHeight();
      expect(topBar.state, TopBarHeightCubit.defaultHeight);
      await topBar.close();

      final bottomBar = BottomBarHeightCubit(read: ({required key}) async => raw, write: noopWrite);
      await bottomBar.loadHeight();
      expect(bottomBar.state, BottomBarHeightCubit.defaultHeight);
      await bottomBar.close();
    }

    final fontSize = FontSizeCubit(read: ({required key}) async => '20', write: noopWrite);
    await fontSize.loadFontSize();
    expect(fontSize.state, 20.0);
    await fontSize.updateFontSize(double.nan);
    await fontSize.updateFontSize(double.infinity);
    await fontSize.updateFontSize(4.0);
    await fontSize.updateFontSize(250.0);
    expect(fontSize.state, 20.0);
    expect(writes, 0);
    await fontSize.close();

    final lineHeight = LineHeightCubit(write: noopWrite);
    await lineHeight.updateLineHeight(0.5);
    await lineHeight.updateLineHeight(5.0);
    expect(lineHeight.state, LineHeightCubit.defaultLineHeight);
    expect(writes, 0);
    await lineHeight.close();

    final pending = Completer<String>();
    final closing = FontSizeCubit(read: ({required key}) => pending.future);
    final loading = closing.loadFontSize();
    await closing.close();
    pending.complete('22');
    await loading;
    expect(closing.isClosed, isTrue);
  });
}
