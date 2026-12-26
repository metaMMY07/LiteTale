import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/api/database.dart';

class RightPaddingCubit extends Cubit<double> {
  static const double defaultPadding = 16.0;
  static const double minPadding = 0.0;
  static const double maxPadding = 200.0;
  static const String _key = 'right_padding';

  RightPaddingCubit({
    Future<String> Function({required String key})? read,
    Future<void> Function({required String key, required String value})? write,
  }) : _read = read ?? loadProperty,
       _write = write ?? saveProperty,
       super(defaultPadding);

  final Future<String> Function({required String key}) _read;
  final Future<void> Function({required String key, required String value})
  _write;

  static bool _isValid(double value) =>
      value.isFinite && value >= minPadding && value <= maxPadding;

  Future<void> loadPadding() async {
    try {
      final savedValue = await _read(key: _key);
      if (isClosed) return;
      if (savedValue.isNotEmpty) {
        final parsed = double.tryParse(savedValue);
        emit(parsed != null && _isValid(parsed) ? parsed : defaultPadding);
      }
    } catch (_) {
      if (!isClosed) emit(defaultPadding);
    }
  }

  Future<void> updatePadding(double padding) async {
    if (!_isValid(padding)) return;
    try {
      await _write(key: _key, value: padding.toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (!isClosed) emit(padding);
  }
}
