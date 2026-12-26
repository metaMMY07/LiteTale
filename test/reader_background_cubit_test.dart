import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/reader_background_cubit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, String> memoryProps([Map<String, String>? initial]) => {
    ...?initial,
  };

  test('init creates paper texture, sanitizes unsafe filenames, and handles empty paths', () async {
    final dir = Directory.systemTemp.createTempSync('reader-bg-test-');
    addTearDown(() => dir.deleteSync(recursive: true));

    final validSnapshot = 'snapshot_${'a' * 64}.png';
    final props = memoryProps({
      'reader_background_v1': jsonEncode({
        'version': 1,
        'enabled': true,
        'builtin': false,
        'opacity': 0.5,
        'lightFile': '../escape.png',
        'darkFile': validSnapshot,
      }),
    });

    final cubit = ReaderBackgroundCubit(
      loadProp: ({required key}) async => props[key] ?? '',
      saveProp: ({required key, required value}) async {
        props[key] = value;
      },
    );
    addTearDown(cubit.close);

    await cubit.init(dir.path);
    expect(File('${dir.path}/reader_paper_texture.png').existsSync(), isTrue);
    expect(cubit.state.lightFile, 'light_reader_background.png');
    expect(cubit.state.darkFile, validSnapshot);
    expect(cubit.state.lightBackgroundExists, isFalse);
    expect(cubit.state.darkBackgroundExists, isFalse);
    expect(cubit.getLightBackgroundPath(), isNull);
    expect(cubit.getDarkBackgroundPath(), isNull);

    // Post-delete empty lightFile/darkFile must stay empty and never match the directory.
    final emptyProps = memoryProps({
      'reader_background_v1': jsonEncode({
        'version': 1,
        'enabled': true,
        'builtin': false,
        'opacity': 0.25,
        'lightFile': '',
        'darkFile': '',
      }),
    });
    final emptyCubit = ReaderBackgroundCubit(
      loadProp: ({required key}) async => emptyProps[key] ?? '',
      saveProp: ({required key, required value}) async {
        emptyProps[key] = value;
      },
    );
    addTearDown(emptyCubit.close);
    await emptyCubit.init(dir.path);
    expect(emptyCubit.state.lightFile, '');
    expect(emptyCubit.state.darkFile, '');
    expect(emptyCubit.state.lightBackgroundExists, isFalse);
    expect(emptyCubit.state.darkBackgroundExists, isFalse);
    expect(emptyCubit.getLightBackgroundPath(), isNull);
    expect(emptyCubit.getDarkBackgroundPath(), isNull);
  });

  test('import, delete, idempotent double delete, opacity clamp, and builtin toggle', () async {
    final dir = Directory.systemTemp.createTempSync('reader-bg-io-');
    addTearDown(() => dir.deleteSync(recursive: true));

    final props = memoryProps();
    final cubit = ReaderBackgroundCubit(
      loadProp: ({required key}) async => props[key] ?? '',
      saveProp: ({required key, required value}) async {
        props[key] = value;
      },
    );
    addTearDown(cubit.close);
    await cubit.init(dir.path);

    await expectLater(
      cubit.importBackgroundImage(Uint8List(0), dark: false),
      throwsA(isA<FormatException>()),
    );

    final bytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
    await cubit.importBackgroundImage(bytes, dark: false);
    expect(cubit.state.lightBackgroundExists, isTrue);
    expect(cubit.state.enabled, isTrue);
    expect(cubit.state.builtin, isFalse);
    expect(
      cubit.getLightBackgroundPath(),
      '${dir.path}/light_reader_background.png',
    );

    await cubit.importBackgroundImage(bytes, dark: true);
    expect(cubit.state.darkBackgroundExists, isTrue);
    expect(
      cubit.getDarkBackgroundPath(),
      '${dir.path}/dark_reader_background.png',
    );

    final saved = jsonDecode(props['reader_background_v1']!) as Map;
    expect(saved['lightFile'], 'light_reader_background.png');
    expect(saved['darkFile'], 'dark_reader_background.png');

    await cubit.updateOpacity(1.5);
    expect(cubit.state.opacity, 1.0);
    await cubit.updateOpacity(-0.2);
    expect(cubit.state.opacity, 0.0);

    await cubit.setBuiltin(true);
    expect(
      cubit.getLightBackgroundPath(),
      '${dir.path}/reader_paper_texture.png',
    );
    await cubit.setEnabled(false);
    expect(cubit.getLightBackgroundPath(), isNull);
    await cubit.setEnabled(true);
    await cubit.setBuiltin(false);

    await cubit.deleteLightBackground();
    await cubit.deleteLightBackground();
    await cubit.deleteDarkBackground();
    await cubit.deleteDarkBackground();
    expect(cubit.state.lightFile, '');
    expect(cubit.state.darkFile, '');
    expect(cubit.getLightBackgroundPath(), isNull);
    expect(cubit.getDarkBackgroundPath(), isNull);
  });

  test('closing cubit while init is suspended completes without StateError', () async {
    final dir = Directory.systemTemp.createTempSync('reader-bg-close-');
    addTearDown(() => dir.deleteSync(recursive: true));

    final pending = Completer<String>();
    final cubit = ReaderBackgroundCubit(
      loadProp: ({required key}) => pending.future,
      saveProp: ({required key, required value}) async {},
    );

    final initFuture = cubit.init(dir.path);
    await cubit.close();
    pending.complete(
      jsonEncode({
        'version': 1,
        'enabled': false,
        'builtin': true,
        'opacity': 0.8,
        'lightFile': '',
        'darkFile': '',
      }),
    );
    await expectLater(initFuture, completes);
  });
}
