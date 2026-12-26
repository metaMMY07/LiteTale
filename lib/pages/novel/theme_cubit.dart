import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../src/rust/api/database.dart';

enum ReaderThemeMode { auto, light, dark }

ReaderThemeMode readerThemeModeFromString(String mode) {
  for (final value in ReaderThemeMode.values) {
    if (value.toString() == mode) {
      return value;
    }
  }
  return ReaderThemeMode.auto;
}

class ThemeCubit extends Cubit<ReaderTheme> {
  static const String _keyThemeMode = 'reader_theme_mode';
  static const String _keyLightBackgroundColor =
      'reader_light_background_color';
  static const String _keyLightTextColor = 'reader_light_text_color';
  static const String _keyDarkBackgroundColor = 'reader_dark_background_color';
  static const String _keyDarkTextColor = 'reader_dark_text_color';

  ThemeCubit({
    Future<String> Function({required String key})? read,
    Future<void> Function({required String key, required String value})? write,
  }) : _read = read ?? loadProperty,
       _write = write ?? saveProperty,
       super(ReaderTheme.defaultTheme());

  final Future<String> Function({required String key}) _read;
  final Future<void> Function({required String key, required String value})
  _write;

  Color _parseColor(String raw, Color fallback) =>
      Color(int.tryParse(raw) ?? fallback.toARGB32());

  Future<void> loadTheme() async {
    try {
      final themeModeStr = await _read(key: _keyThemeMode);
      final ReaderThemeMode themeMode =
          themeModeStr.isEmpty
              ? ReaderThemeMode.auto
              : readerThemeModeFromString(themeModeStr);

      final lightBackgroundColor = await _read(key: _keyLightBackgroundColor);
      final lightTextColor = await _read(key: _keyLightTextColor);
      final darkBackgroundColor = await _read(key: _keyDarkBackgroundColor);
      final darkTextColor = await _read(key: _keyDarkTextColor);
      if (isClosed) return;

      emit(
        ReaderTheme(
          themeMode: themeMode,
          lightBackgroundColor: _parseColor(
            lightBackgroundColor,
            Colors.white,
          ),
          lightTextColor: _parseColor(lightTextColor, Colors.black87),
          darkBackgroundColor: _parseColor(
            darkBackgroundColor,
            const Color(0xFF1A1A1A),
          ),
          darkTextColor: _parseColor(darkTextColor, const Color(0xFFE0E0E0)),
        ),
      );
    } catch (_) {
      if (!isClosed) emit(ReaderTheme.defaultTheme());
    }
  }

  Future<void> updateLightBackgroundColor(Color color) async {
    try {
      await _write(
        key: _keyLightBackgroundColor,
        value: color.toARGB32().toString(),
      );
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (isClosed) return;
    emit(ReaderTheme(
      themeMode: state.themeMode,
      lightBackgroundColor: color,
      lightTextColor: state.lightTextColor,
      darkBackgroundColor: state.darkBackgroundColor,
      darkTextColor: state.darkTextColor,
    ));
  }

  Future<void> updateLightTextColor(Color color) async {
    try {
      await _write(key: _keyLightTextColor, value: color.toARGB32().toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (isClosed) return;
    emit(ReaderTheme(
      themeMode: state.themeMode,
      lightBackgroundColor: state.lightBackgroundColor,
      lightTextColor: color,
      darkBackgroundColor: state.darkBackgroundColor,
      darkTextColor: state.darkTextColor,
    ));
  }

  Future<void> updateDarkBackgroundColor(Color color) async {
    try {
      await _write(
        key: _keyDarkBackgroundColor,
        value: color.toARGB32().toString(),
      );
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (isClosed) return;
    emit(ReaderTheme(
      themeMode: state.themeMode,
      lightBackgroundColor: state.lightBackgroundColor,
      lightTextColor: state.lightTextColor,
      darkBackgroundColor: color,
      darkTextColor: state.darkTextColor,
    ));
  }

  Future<void> updateDarkTextColor(Color color) async {
    try {
      await _write(key: _keyDarkTextColor, value: color.toARGB32().toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (isClosed) return;
    emit(ReaderTheme(
      themeMode: state.themeMode,
      lightBackgroundColor: state.lightBackgroundColor,
      lightTextColor: state.lightTextColor,
      darkBackgroundColor: state.darkBackgroundColor,
      darkTextColor: color,
    ));
  }

  Future<void> setThemeMode(ReaderThemeMode mode) async {
    if (isClosed) return;
    // Update the visible theme before waiting for storage I/O.
    emit(ReaderTheme(
      themeMode: mode,
      lightBackgroundColor: state.lightBackgroundColor,
      lightTextColor: state.lightTextColor,
      darkBackgroundColor: state.darkBackgroundColor,
      darkTextColor: state.darkTextColor,
    ));
    try {
      await _write(key: _keyThemeMode, value: mode.toString());
    } catch (_) {
      // Keep the visible choice if persistence is temporarily unavailable.
    }
  }

  Future<void> resetToDefault() async {
    try {
      await _write(key: _keyThemeMode, value: ReaderThemeMode.auto.toString());
      await _write(key: _keyLightBackgroundColor, value: Colors.white.toARGB32().toString());
      await _write(key: _keyLightTextColor, value: Colors.black87.toARGB32().toString());
      await _write(key: _keyDarkBackgroundColor, value: const Color(0xFF1A1A1A).toARGB32().toString());
      await _write(key: _keyDarkTextColor, value: const Color(0xFFE0E0E0).toARGB32().toString());
    } catch (_) {
      // 如果保存失败，仍然重置状态
    }
    if (isClosed) return;
    emit(ReaderTheme.defaultTheme());
  }
}

class ReaderTheme {
  final ReaderThemeMode themeMode;
  final Color lightBackgroundColor;
  final Color lightTextColor;
  final Color darkBackgroundColor;
  final Color darkTextColor;

  ReaderTheme({
    required this.themeMode,
    required this.lightBackgroundColor,
    required this.lightTextColor,
    required this.darkBackgroundColor,
    required this.darkTextColor,
  });

  static ReaderTheme defaultTheme() {
    return ReaderTheme(
      themeMode: ReaderThemeMode.auto,
      lightBackgroundColor: Colors.white,
      lightTextColor: Colors.black87,
      darkBackgroundColor: const Color(0xFF1A1A1A),
      darkTextColor: const Color(0xFFE0E0E0),
    );
  }
}