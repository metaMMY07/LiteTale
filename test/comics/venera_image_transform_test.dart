import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:wild/comics/venera/venera_image_transform.dart';
import 'package:wild/services/read_request.dart';

int reverseStrips(VeneraImagePlan plan) {
  final w = plan.record({'function': 'getWidth', 'key': 0}) as int;
  final h = plan.record({'function': 'getHeight', 'key': 0}) as int;
  final output =
      plan.record({'function': 'emptyImage', 'width': w, 'height': h}) as int;
  final block = h ~/ 10;
  var y = 0;
  for (var i = 9; i >= 0; i--) {
    final count = block + (i == 9 ? h % 10 : 0);
    plan.record({
      'function': 'fillImageRangeAt',
      'key': output,
      'image': 0,
      'x': 0,
      'y': y,
      'srcX': 0,
      'srcY': i * block,
      'width': w,
      'height': count,
    });
    y += count;
  }
  return output;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'asynchronous image conversion keeps all JM strip pixels, including remainder',
    () async {
      final source = img.Image(width: 17, height: 33, numChannels: 4);
      for (final p in source) {
        p.setRgba(p.y * 6, p.x * 10, 81, 255);
      }
      final bytes = img.encodePng(source);
      final result = await VeneraImageTransformer().transform(
        bytes,
        reverseStrips,
      );
      final decoded = img.decodePng(result)!;
      expect(decoded.width, 17);
      expect(decoded.height, 33);
      final rows = [
        for (var i = 9; i >= 0; i--)
          for (var y = i * 3; y < (i == 9 ? 33 : (i + 1) * 3); y++) y,
      ];
      for (final p in decoded) {
        expect(p.r, rows[p.y] * 6);
        expect(p.g, p.x * 10);
        expect(p.b, 81);
        expect(p.a, 255);
      }
    },
  );
  test('unchanged pages retain their original compressed buffer', () async {
    final bytes = img.encodePng(img.Image(width: 8, height: 10));
    final result = await VeneraImageTransformer().transform(bytes, (plan) {
      expect(plan.record({'function': 'getWidth', 'key': 0}), 8);
      return 0;
    });
    expect(identical(result, bytes), isTrue);
  });
  test(
    'crop, rotation and partial fill preserve image handle semantics',
    () async {
      final plan = VeneraImagePlan(3, 2);
      final crop = plan.record({
        'function': 'copyRange',
        'key': 0,
        'x': 1,
        'y': 0,
        'width': 2,
        'height': 1,
      });
      final rotated = plan.record({'function': 'copyAndRotate90', 'key': crop});
      expect(plan.record({'function': 'getHeight', 'key': rotated}), 2);
      final out =
          plan.record({'function': 'emptyImage', 'width': 3, 'height': 2})
              as int;
      plan.record({
        'function': 'fillImageAt',
        'key': out,
        'image': rotated,
        'x': 1,
        'y': 0,
      });
      final source = Uint8List.fromList([
        for (var i = 1; i <= 6; i++) ...[i, 0, 0, 255],
      ]);
      final result = img.decodePng(await plan.render(source, out))!;
      expect(result.getPixel(1, 0).r, 2);
      expect(result.getPixel(1, 1).r, 3);
      expect(result.getPixel(0, 0).a, 0);
    },
  );
  test(
    'cancelled queued pages skip work and failures do not block later pages',
    () async {
      final t = VeneraImageTransformer();
      final bytes = img.encodePng(img.Image(width: 10, height: 12));
      final request = ReadRequest();
      final first = expectLater(
        t.transform(bytes, (_) => throw const FormatException('invalid')),
        throwsFormatException,
      );
      final skipped = ReadRequest.run(
        request,
        () => t.transform(bytes, (_) => fail('cancelled page reached JS')),
      );
      request.cancel();
      final cancelled = expectLater(skipped, throwsA(isA<ReadCancelled>()));
      final last = t.transform(bytes, reverseStrips);
      await Future.wait([first, cancelled]);
      expect(img.decodePng(await last)!.height, 12);
    },
  );

  test('invalid image handles throw FormatException instead of RangeError', () {
    final plan = VeneraImagePlan(4, 4);
    expect(
      () => plan.record({'function': 'getWidth', 'key': -1}),
      throwsFormatException,
    );
    expect(
      () => plan.record({'function': 'getHeight', 'key': 5}),
      throwsFormatException,
    );
    expect(
      () => plan.record({
        'function': 'fillImageAt',
        'key': 0,
        'image': -1,
        'x': 0,
        'y': 0,
      }),
      throwsFormatException,
    );
    expect(
      () => plan.record({
        'function': 'fillImageRangeAt',
        'key': 0,
        'image': 2,
        'x': 0,
        'y': 0,
        'srcX': 0,
        'srcY': 0,
        'width': 1,
        'height': 1,
      }),
      throwsFormatException,
    );
  });
}
