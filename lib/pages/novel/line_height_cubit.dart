import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/api/database.dart';

class LineHeightCubit extends Cubit<double> {
  static const double defaultLineHeight = 1.3;
  static const double minLineHeight = 0.8;
  static const double maxLineHeight = 4.0;
  static const String _key = 'line_height';

  LineHeightCubit({
    Future<String> Function({required String key})? read,
    Future<void> Function({required String key, required String value})? write,
  }) : _read = read ?? loadProperty,
       _write = write ?? saveProperty,
       super(defaultLineHeight);

  final Future<String> Function({required String key}) _read;
  final Future<void> Function({required String key, required String value})
  _write;

  static bool _isValid(double value) =>
      value.isFinite && value >= minLineHeight && value <= maxLineHeight;

  Future<void> loadLineHeight() async {
    try {
      final savedValue = await _read(key: _key);
      if (isClosed) return;
      if (savedValue.isNotEmpty) {
        final parsed = double.tryParse(savedValue);
        emit(
          parsed != null && _isValid(parsed) ? parsed : defaultLineHeight,
        );
      }
    } catch (_) {
      if (!isClosed) emit(defaultLineHeight);
    }
  }

  Future<void> updateLineHeight(double height) async {
    if (!_isValid(height)) return;
    try {
      await _write(key: _key, value: height.toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (!isClosed) emit(height);
  }
}
