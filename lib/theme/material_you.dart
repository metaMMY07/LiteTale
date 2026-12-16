import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';

bool get usesMaterialYou => defaultTargetPlatform == TargetPlatform.android;

const materialCardRadius = 28.0;
const materialPanelRadius = 32.0;
const materialControlRadius = 22.0;
const materialInnerRadius = 16.0;
const materialCompactRadius = 12.0;

Color materialRaisedSurface(ColorScheme colors) =>
    colors.brightness == Brightness.dark
        ? colors.surfaceContainerHigh
        : colors.surfaceContainerLowest;

Color materialTonalOutline(ColorScheme colors) => colors.outlineVariant
    .withValues(alpha: colors.brightness == Brightness.dark ? 0.44 : 0.56);

/// Android follows wallpaper colors when available, with a violet fallback or a chosen accent.
ThemeData materialYouTheme(
  Brightness brightness, {
  ColorScheme? dynamicScheme,
  Color? seedColor,
}) {
  // Preserve Android's actual wallpaper palette when system color is chosen.
  // Re-seeding from only its primary color loses the platform's tonal roles.
  final colors =
      seedColor == null && dynamicScheme != null
          ? _withSurfaceTones(dynamicScheme)
          : ColorScheme.fromSeed(
            seedColor: seedColor ?? const Color(0xFF6750A4),
            brightness: brightness,
          );
  final raised = materialRaisedSurface(colors);
  final subtleOutline = materialTonalOutline(colors);
  final fieldRadius = BorderRadius.circular(24);
  const rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(materialCardRadius)),
  );
  const pill = StadiumBorder();
  return ThemeData(
    useMaterial3: true,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: horizontalPageTransitionsTheme,
    brightness: brightness,
    colorScheme: colors,
    textTheme: const TextTheme(
      displayLarge: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.5),
      displayMedium: TextStyle(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
      ),
      displaySmall: TextStyle(fontWeight: FontWeight.w700),
      headlineLarge: TextStyle(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
      ),
      headlineMedium: TextStyle(fontWeight: FontWeight.w700),
      headlineSmall: TextStyle(fontWeight: FontWeight.w700),
      titleLarge: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.1),
      titleMedium: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.1),
      titleSmall: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.1),
      labelLarge: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.1),
      labelMedium: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.2),
      labelSmall: TextStyle(fontWeight: FontWeight.w500, letterSpacing: 0.2),
    ),
    dividerTheme: DividerThemeData(
      color: subtleOutline,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      // Flutter 3.29 still needs this switch for the gapped indicators.
      // ignore: deprecated_member_use
      year2023: false,
      linearTrackColor: colors.secondaryContainer,
      linearMinHeight: 4,
    ),
    sliderTheme: const SliderThemeData(
      // Use Flutter's gapped track and narrow handle on standard sliders.
      // ignore: deprecated_member_use
      year2023: false,
      trackHeight: 8,
    ),
    scaffoldBackgroundColor: colors.surfaceContainerLow,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      backgroundColor: colors.surfaceContainerLow,
      foregroundColor: colors.onSurface,
      iconTheme: IconThemeData(color: colors.onSurface, size: 24),
      actionsIconTheme: IconThemeData(color: colors.onSurfaceVariant, size: 24),
      titleTextStyle: TextStyle(
        color: colors.onSurface,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: colors.surfaceContainerLow,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            brightness == Brightness.dark ? Brightness.light : Brightness.dark,
      ),
    ),
    cardTheme: CardTheme(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      color: raised,
      margin: EdgeInsets.zero,
      shape: rounded,
    ),
    navigationBarTheme: NavigationBarThemeData(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      backgroundColor: raised,
      indicatorColor: colors.secondaryContainer,
      indicatorShape: pill,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: colors.onSurfaceVariant,
      textColor: colors.onSurface,
      selectedColor: colors.onSecondaryContainer,
      selectedTileColor: colors.secondaryContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(colors.secondaryContainer),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          color: colors.onSecondaryContainer,
          fontWeight: FontWeight.w500,
        ),
      ),
      hintStyle: WidgetStatePropertyAll(
        TextStyle(color: colors.onSecondaryContainer.withValues(alpha: 0.78)),
      ),
      shape: const WidgetStatePropertyAll(pill),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: raised,
      labelStyle: TextStyle(color: colors.onSurfaceVariant),
      hintStyle: TextStyle(color: colors.onSurfaceVariant),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide(
          color: colors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide(color: colors.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: fieldRadius,
        borderSide: BorderSide(color: colors.error, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: pill,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        side: BorderSide(color: colors.outlineVariant),
        shape: pill,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: raised,
        foregroundColor: colors.primary,
        surfaceTintColor: Colors.transparent,
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: pill,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: pill,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: pill,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: pill,
        selectedBackgroundColor: colors.secondaryContainer,
        selectedForegroundColor: colors.onSecondaryContainer,
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 2,
      highlightElevation: 4,
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onPrimaryContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(materialControlRadius)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Icon(
            Icons.check_rounded,
            size: 16,
            color:
                states.contains(WidgetState.disabled)
                    ? colors.onSurface.withValues(alpha: 0.38)
                    : colors.onPrimaryContainer,
          );
        }
        return null;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return colors.outline;
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(6)),
      ),
      side: BorderSide(color: colors.outline, width: 1.8),
    ),
    chipTheme: ChipThemeData(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
      ),
      side: BorderSide.none,
      backgroundColor: colors.surfaceContainerHigh,
      selectedColor: colors.secondaryContainer,
      checkmarkColor: colors.onSecondaryContainer,
      labelStyle: TextStyle(
        color: colors.onSurface,
        fontWeight: FontWeight.w500,
      ),
      secondaryLabelStyle: TextStyle(
        color: colors.onSecondaryContainer,
        fontWeight: FontWeight.w600,
      ),
    ),
    tabBarTheme: TabBarTheme(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.label,
      labelColor: colors.primary,
      unselectedLabelColor: colors.onSurfaceVariant,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      showDragHandle: true,
      dragHandleColor: colors.onSurfaceVariant.withValues(alpha: 0.45),
      dragHandleSize: const Size(36, 4),
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(materialPanelRadius),
        ),
      ),
      backgroundColor: colors.surfaceContainer,
      modalBackgroundColor: colors.surfaceContainer,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: raised,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(
          Radius.circular(materialControlRadius),
        ),
        side: BorderSide(color: subtleOutline),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(raised),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(3),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(
              Radius.circular(materialControlRadius),
            ),
            side: BorderSide(color: subtleOutline),
          ),
        ),
      ),
    ),
    dialogTheme: DialogTheme(
      backgroundColor: colors.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: rounded,
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
    ),
    bannerTheme: MaterialBannerThemeData(
      backgroundColor: colors.secondaryContainer.withValues(alpha: 0.65),
      surfaceTintColor: Colors.transparent,
      dividerColor: Colors.transparent,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 2,
      backgroundColor: colors.inverseSurface,
      contentTextStyle: TextStyle(
        color: colors.onInverseSurface,
        fontWeight: FontWeight.w500,
      ),
      actionTextColor: colors.inversePrimary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: colors.inverseSurface,
        borderRadius: BorderRadius.circular(materialCompactRadius),
      ),
      textStyle: TextStyle(
        color: colors.onInverseSurface,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: colors.error,
      textColor: colors.onError,
    ),
  );
}

ColorScheme _withSurfaceTones(ColorScheme colors) {
  if (colors.surfaceContainerLowest != colors.surface ||
      colors.surfaceContainerLow != colors.surface ||
      colors.surfaceContainer != colors.surface ||
      colors.surfaceContainerHigh != colors.surface ||
      colors.surfaceContainerHighest != colors.surface) {
    return colors;
  }
  // dynamic_color also supplies older core palettes without container roles.
  // Fill in just those missing neutrals using the wallpaper's surface inks.
  final dark = colors.brightness == Brightness.dark;
  Color towardInk(double fraction) =>
      Color.lerp(colors.surface, colors.onSurface, fraction)!;
  return colors.copyWith(
    surfaceContainerLowest: Color.lerp(
      colors.surface,
      dark ? Colors.black : Colors.white,
      dark ? .42 : .8,
    ),
    surfaceContainerLow: towardInk(.025),
    surfaceContainer: towardInk(.05),
    surfaceContainerHigh: towardInk(.08),
    surfaceContainerHighest: towardInk(.12),
  );
}
