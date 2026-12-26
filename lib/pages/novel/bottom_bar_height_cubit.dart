import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/api/database.dart';

class BottomBarHeightCubit extends Cubit<double> {
  static const double defaultHeight = 56.0;
  static const double minHeight = 0.0;
  static const double maxHeight = 200.0;
  static const String _key = 'bottom_bar_height';

  BottomBarHeightCubit({
    Future<String> Function({required String key})? read,
    Future<void> Function({required String key, required String value})? write,
  }) : _read = read ?? loadProperty,
       _write = write ?? saveProperty,
       super(defaultHeight);

  final Future<String> Function({required String key}) _read;
  final Future<void> Function({required String key, required String value})
  _write;

  static bool _isValid(double value) =>
      value.isFinite && value >= minHeight && value <= maxHeight;

  Future<void> loadHeight() async {
    try {
      final savedValue = await _read(key: _key);
      if (isClosed) return;
      if (savedValue.isNotEmpty) {
        final parsed = double.tryParse(savedValue);
        emit(parsed != null && _isValid(parsed) ? parsed : defaultHeight);
      }
    } catch (_) {
      if (!isClosed) emit(defaultHeight);
    }
  }

  Future<void> updateHeight(double height) async {
    if (!_isValid(height)) return;
    try {
      await _write(key: _key, value: height.toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (!isClosed) emit(height);
  }
} 