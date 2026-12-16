import 'package:flutter/material.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/theme/material_you.dart';

ThemeData applySettingsTheme(ThemeData theme, SettingsPreferences settings) {
  final locale = hanLocale(settings.hanVariant);
  TextTheme regional(TextTheme t) => t.copyWith(
    displayLarge: t.displayLarge?.copyWith(locale: locale),
    displayMedium: t.displayMedium?.copyWith(locale: locale),
    displaySmall: t.displaySmall?.copyWith(locale: locale),
    headlineLarge: t.headlineLarge?.copyWith(locale: locale),
    headlineMedium: t.headlineMedium?.copyWith(locale: locale),
    headlineSmall: t.headlineSmall?.copyWith(locale: locale),
    titleLarge: t.titleLarge?.copyWith(locale: locale),
    titleMedium: t.titleMedium?.copyWith(locale: locale),
    titleSmall: t.titleSmall?.copyWith(locale: locale),
    bodyLarge: t.bodyLarge?.copyWith(locale: locale),
    bodyMedium: t.bodyMedium?.copyWith(locale: locale),
    bodySmall: t.bodySmall?.copyWith(locale: locale),
    labelLarge: t.labelLarge?.copyWith(locale: locale),
    labelMedium: t.labelMedium?.copyWith(locale: locale),
    labelSmall: t.labelSmall?.copyWith(locale: locale),
  );
  final black =
      theme.platform != TargetPlatform.iOS &&
      settings.blackTheme &&
      theme.brightness == Brightness.dark;
  final colors =
      black
          ? theme.colorScheme.copyWith(
            surface: Colors.black,
            surfaceContainerLowest: Colors.black,
            surfaceContainerLow: const Color(0xFF0A0A0C),
            surfaceContainer: const Color(0xFF121216),
            surfaceContainerHigh: const Color(0xFF1A1A20),
            surfaceContainerHighest: const Color(0xFF23232A),
          )
          : theme.colorScheme;
  final raised = materialRaisedSurface(colors);
  return theme.copyWith(
    textTheme: regional(theme.textTheme),
    primaryTextTheme: regional(theme.primaryTextTheme),
    colorScheme: colors,
    scaffoldBackgroundColor:
        black ? Colors.black : theme.scaffoldBackgroundColor,
    cardTheme:
        black ? theme.cardTheme.copyWith(color: raised) : theme.cardTheme,
    navigationBarTheme:
        black
            ? theme.navigationBarTheme.copyWith(backgroundColor: raised)
            : theme.navigationBarTheme,
    inputDecorationTheme:
        black
            ? theme.inputDecorationTheme.copyWith(fillColor: raised)
            : theme.inputDecorationTheme,
    bottomSheetTheme:
        black
            ? theme.bottomSheetTheme.copyWith(
              backgroundColor: colors.surfaceContainer,
              modalBackgroundColor: colors.surfaceContainer,
            )
            : theme.bottomSheetTheme,
    dialogTheme:
        black
            ? theme.dialogTheme.copyWith(
              backgroundColor: colors.surfaceContainer,
            )
            : theme.dialogTheme,
    popupMenuTheme:
        black
            ? theme.popupMenuTheme.copyWith(color: raised)
            : theme.popupMenuTheme,
    appBarTheme: theme.appBarTheme.copyWith(
      backgroundColor: black ? Colors.black : theme.appBarTheme.backgroundColor,
      systemOverlayStyle:
          black
              ? theme.appBarTheme.systemOverlayStyle?.copyWith(
                systemNavigationBarColor: Colors.black,
              )
              : theme.appBarTheme.systemOverlayStyle,
      titleTextStyle: theme.appBarTheme.titleTextStyle?.copyWith(
        locale: locale,
      ),
    ),
  );
}
