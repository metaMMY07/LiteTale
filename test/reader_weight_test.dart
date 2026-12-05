import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/novel/font_weight_cubit.dart';
import 'package:wild/services/reader_typography.dart';
import 'package:wild/src/rust/frb_generated.dart';

class _WeightApi implements RustLibApi {
  String value = '';

  @override
  Future<String> crateApiDatabaseLoadProperty({required String key}) async =>
      key == 'font_weight' ? value : '';

  @override
  Future<void> crateApiDatabaseSaveProperty({
    required String key,
    required String value,
  }) async {
    if (key == 'font_weight') this.value = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw StateError('Unexpected Rust API ${invocation.memberName}');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('font weight persists through the existing property store', () async {
    final api = _WeightApi()..value = '700';
    RustLib.initMock(api: api);
    final cubit = FontWeightCubit();
    addTearDown(cubit.close);
    await cubit.loadWeight();
    expect(cubit.state, 700);

    await cubit.updateWeight(800);
    expect(api.value, '800');
    expect(cubit.state, 800);

    final restored = FontWeightCubit();
    addTearDown(restored.close);
    await restored.loadWeight();
    expect(restored.state, 800);

    api.value = '450';
    final invalid = FontWeightCubit();
    addTearDown(invalid.close);
    await invalid.loadWeight();
    expect(invalid.state, FontWeightCubit.defaultWeight);
  });

  test(
    'accessibility bold composes with, and never undercuts, user weight',
    () {
      expect(readerEffectiveWeight(100, systemBold: false), 100);
      expect(readerEffectiveWeight(400, systemBold: false), 400);
      expect(readerEffectiveWeight(100, systemBold: true), 400);
      expect(readerEffectiveWeight(400, systemBold: true), 700);
      expect(readerEffectiveWeight(700, systemBold: true), 900);
      final style = readerBodyStyle(
        fontSize: 18,
        lineHeight: 1.5,
        fontWeight: 700,
        boldText: false,
      );
      expect(style.fontWeight, FontWeight.w700);
    },
  );
}
