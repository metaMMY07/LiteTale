import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/api/database.dart';

class ParagraphSpacingCubit extends Cubit<double> {
  static const double defaultSpacing = 24.0;
  static const double minSpacing = 0.0;
  static const double maxSpacing = 200.0;
  static const String _key = 'paragraph_spacing';

  ParagraphSpacingCubit({
    Future<String> Function({required String key})? read,
    Future<void> Function({required String key, required String value})? write,
  }) : _read = read ?? loadProperty,
       _write = write ?? saveProperty,
       super(defaultSpacing);

  final Future<String> Function({required String key}) _read;
  final Future<void> Function({required String key, required String value})
  _write;

  static bool _isValid(double value) =>
      value.isFinite && value >= minSpacing && value <= maxSpacing;

  Future<void> loadSpacing() async {
    try {
      final savedValue = await _read(key: _key);
      if (isClosed) return;
      if (savedValue.isNotEmpty) {
        final parsed = double.tryParse(savedValue);
        emit(parsed != null && _isValid(parsed) ? parsed : defaultSpacing);
      }
    } catch (_) {
      if (!isClosed) emit(defaultSpacing);
    }
  }

  Future<void> updateSpacing(double spacing) async {
    if (!_isValid(spacing)) return;
    try {
      await _write(key: _key, value: spacing.toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (!isClosed) emit(spacing);
  }
} 