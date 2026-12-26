import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/api/database.dart';

/// User-selected body weight. The renderer composes this with the platform's
/// accessibility bold flag; it never replaces that signal.
class FontWeightCubit extends Cubit<int> {
  static const int defaultWeight = 400;
  static const String _key = 'font_weight';

  FontWeightCubit() : super(defaultWeight);

  static bool isValid(int value) =>
      value >= 100 && value <= 900 && value % 100 == 0;

  static int normalize(Object? value) {
    final parsed =
        value is int
            ? value
            : value is String
            ? int.tryParse(value)
            : null;
    return parsed != null && isValid(parsed) ? parsed : defaultWeight;
  }

  Future<void> loadWeight() async {
    try {
      final saved = await loadProperty(key: _key);
      if (isClosed) return;
      if (saved.isNotEmpty) {
        final parsed = int.tryParse(saved);
        if (parsed != null && isValid(parsed)) {
          emit(parsed);
          return;
        }
      }
      // Missing, malformed, or unsupported values fall back without writing
      // over an older preference.
      emit(defaultWeight);
    } catch (_) {
      if (!isClosed) emit(defaultWeight);
    }
  }

  Future<void> updateWeight(int weight) async {
    if (!isValid(weight)) return;
    try {
      await saveProperty(key: _key, value: weight.toString());
    } catch (_) {
      // Keep the in-session choice usable if persistence is temporarily down.
    }
    if (!isClosed) emit(weight);
  }
}
