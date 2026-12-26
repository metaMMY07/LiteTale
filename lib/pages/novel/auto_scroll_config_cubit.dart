import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/api/database.dart';

class AutoScrollConfigCubit extends Cubit<AutoScrollConfig> {
  static const double defaultScrollSpeed = 1.0;
  static const int defaultScrollInterval = 16;
  static const String _scrollSpeedKey = 'auto_scroll_speed';
  static const String _scrollIntervalKey = 'auto_scroll_interval';

  AutoScrollConfigCubit({
    Future<String> Function({required String key})? read,
    Future<void> Function({required String key, required String value})? write,
  }) : _read = read ?? loadProperty,
       _write = write ?? saveProperty,
       super(const AutoScrollConfig(
         scrollSpeed: defaultScrollSpeed,
         scrollInterval: defaultScrollInterval,
       ));

  final Future<String> Function({required String key}) _read;
  final Future<void> Function({required String key, required String value})
  _write;

  static bool _isValidSpeed(double v) => v.isFinite && v > 0.0 && v <= 100.0;
  static bool _isValidInterval(int v) => v >= 1 && v <= 10000;

  Future<void> loadConfig() async {
    try {
      final savedSpeed = await _read(key: _scrollSpeedKey);
      final savedInterval = await _read(key: _scrollIntervalKey);
      if (isClosed) return;

      final parsedSpeed =
          savedSpeed.isNotEmpty ? double.tryParse(savedSpeed) : null;
      final parsedInterval =
          savedInterval.isNotEmpty ? int.tryParse(savedInterval) : null;

      final scrollSpeed =
          parsedSpeed != null && _isValidSpeed(parsedSpeed)
              ? parsedSpeed
              : defaultScrollSpeed;
      final scrollInterval =
          parsedInterval != null && _isValidInterval(parsedInterval)
              ? parsedInterval
              : defaultScrollInterval;

      emit(AutoScrollConfig(
        scrollSpeed: scrollSpeed,
        scrollInterval: scrollInterval,
      ));
    } catch (_) {
      // 如果加载失败，使用默认值
      if (!isClosed) {
        emit(const AutoScrollConfig(
          scrollSpeed: defaultScrollSpeed,
          scrollInterval: defaultScrollInterval,
        ));
      }
    }
  }

  Future<void> updateScrollSpeed(double speed) async {
    if (!_isValidSpeed(speed)) return;
    try {
      await _write(key: _scrollSpeedKey, value: speed.toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (!isClosed) emit(state.copyWith(scrollSpeed: speed));
  }

  Future<void> updateScrollInterval(int interval) async {
    if (!_isValidInterval(interval)) return;
    try {
      await _write(key: _scrollIntervalKey, value: interval.toString());
    } catch (_) {
      // 如果保存失败，仍然更新状态
    }
    if (!isClosed) emit(state.copyWith(scrollInterval: interval));
  }
}

class AutoScrollConfig {
  final double scrollSpeed;
  final int scrollInterval;

  const AutoScrollConfig({
    required this.scrollSpeed,
    required this.scrollInterval,
  });

  AutoScrollConfig copyWith({
    double? scrollSpeed,
    int? scrollInterval,
  }) {
    return AutoScrollConfig(
      scrollSpeed: scrollSpeed ?? this.scrollSpeed,
      scrollInterval: scrollInterval ?? this.scrollInterval,
    );
  }
} 