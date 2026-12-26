import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/api/database.dart';

class FontSizeCubit extends Cubit<double> {
  static const double defaultFontSize = 18.0;
  static const double minFontSize = 8.0;
  static const double maxFontSize = 200.0;
  static const String _key = 'font_size';

  FontSizeCubit({
    Future<String> Function({required String key})? read,
    Future<void> Function({required String key, required String value})? write,
  }) : _read = read ?? loadProperty,
       _write = write ?? saveProperty,
       super(defaultFontSize);

  final Future<String> Function({required String key}) _read;
  final Future<void> Function({required String key, required String value})
  _write;

  static bool _isValid(double value) =>
      value.isFinite && value >= minFontSize && value <= maxFontSize;

  Future<void> loadFontSize() async {
    try {
      final savedValue = await _read(key: _key);
      if (isClosed) return;
      if (savedValue.isNotEmpty) {
        final parsed = double.tryParse(savedValue);
        emit(
          parsed != null && _isValid(parsed) ? parsed : defaultFontSize,
        );
      }
    } catch (_) {
      if (!isClosed) emit(defaultFontSize);
    }
  }

  Future<void> updateFontSize(double size) async {
    if (!_isValid(size)) return;
    try {
      await _write(key: _key, value: size.toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (!isClosed) emit(size);
  }
} 