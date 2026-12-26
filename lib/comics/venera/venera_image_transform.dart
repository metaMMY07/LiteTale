import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:wild/services/read_request.dart';

/// QuickJS only needs image handles and dimensions. Record its synchronous
/// commands here, then replay them without transferring the JS runtime.
class VeneraImagePlan {
  VeneraImagePlan(int width, int height) : _sizes = [(width, height)];

  final List<(int, int)> _sizes;
  final _commands = <void Function(List<img.Image>)>[];

  int _add(int w, int h, img.Image Function(List<img.Image>) create) {
    if (w <= 0 || h <= 0 || w > 32000000 ~/ h || _sizes.length > 64) {
      throw const FormatException('漫画源图片尺寸超限');
    }
    _commands.add((images) => images.add(create(images)));
    _sizes.add((w, h));
    return _sizes.length - 1;
  }

  Object? record(Map<String, dynamic> m) {
    int n(String k) => (m[k] as num?)?.toInt() ?? 0;
    final id = n('key'),
        x = n('x'),
        y = n('y'),
        w = n('width'),
        h = n('height');
    if (id < 0 || id >= _sizes.length) {
      throw const FormatException('漫画源图片引用无效');
    }
    final (width, height) = _sizes[id];
    if (_commands.length >= 4096) throw const FormatException('漫画源图片操作过多');
    switch (m['function']) {
      case 'getWidth':
        return width;
      case 'getHeight':
        return height;
      case 'emptyImage':
        return _add(
          w,
          h,
          (_) => img.Image(width: w, height: h, numChannels: 4),
        );
      case 'copyRange':
        final left = x.clamp(0, width - 1), top = y.clamp(0, height - 1);
        final cw = math.min(w, width - left), ch = math.min(h, height - top);
        return _add(
          cw,
          ch,
          (images) =>
              img.copyCrop(images[id], x: left, y: top, width: cw, height: ch),
        );
      case 'copyAndRotate90':
        return _add(
          height,
          width,
          (images) => img.copyRotate(images[id], angle: 90),
        );
      case 'fillImageAt':
      case 'fillImageRangeAt':
        final src = n('image'), sx = n('srcX'), sy = n('srcY');
        if (src < 0 || src >= _sizes.length) {
          throw const FormatException('漫画源图片引用无效');
        }
        final (sw, sh) = _sizes[src];
        final rw = m['width'] == null ? null : w,
            rh = m['height'] == null ? null : h;
        final rows = rh ?? sh;
        final columns = rw ?? sw;
        if (columns == 0 || rows == 0) return null;
        if (columns < 0 || rows < 0 || columns > 32000000 ~/ rows) {
          throw const FormatException('漫画源图片尺寸超限');
        }
        // JM uses whole-width strips. A single contiguous copy per strip
        // avoids millions of getPixel/setPixel calls, including the remainder.
        if (src != id &&
            sw == width &&
            sx == 0 &&
            x == 0 &&
            columns == width &&
            sy >= 0 &&
            y >= 0 &&
            sy + rows <= sh &&
            y + rows <= height) {
          final stride = width * 4;
          _commands.add(
            (images) => images[id].toUint8List().setRange(
              y * stride,
              (y + rows) * stride,
              images[src].toUint8List(),
              sy * stride,
            ),
          );
        } else {
          _commands.add(
            (images) => img.compositeImage(
              images[id],
              images[src],
              dstX: x,
              dstY: y,
              srcX: sx,
              srcY: sy,
              srcW: rw,
              srcH: rh,
              dstW: rw,
              dstH: rh,
              blend: img.BlendMode.direct,
            ),
          );
        }
        return null;
    }
    throw UnsupportedError('无效的 Image API');
  }

  Uint8List _render(Uint8List rgba, int output) {
    final (w, h) = _sizes.first;
    final images = [
      img.Image.fromBytes(
        width: w,
        height: h,
        bytes: rgba.buffer,
        bytesOffset: rgba.offsetInBytes,
        numChannels: 4,
      ),
    ];
    for (final command in _commands) {
      command(images);
    }
    return img.PngEncoder(
      filter: img.PngFilter.sub,
      level: 1,
    ).encode(images[output]);
  }

  Future<Uint8List> render(Uint8List rgba, int output) {
    if (output < 0 || output >= _sizes.length) {
      throw const FormatException('漫画源图片处理未返回图像');
    }
    return Isolate.run(() => _render(rgba, output), debugName: 'Venera image');
  }
}

/// Serialize large page buffers per source. Queued requests retain only the
/// compressed input and check the reader's cancellation scope before decoding.
class VeneraImageTransformer {
  Future<void> _tail = Future.value();

  Future<Uint8List> transform(
    Uint8List bytes,
    int Function(VeneraImagePlan) configure,
  ) async {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    try {
      await previous;
      final request = ReadRequest.current;
      request?.check();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      ui.ImageDescriptor? descriptor;
      ui.Codec? codec;
      ui.Image? frame;
      late final VeneraImagePlan plan;
      late final int output;
      late final ByteData data;
      try {
        descriptor = await ui.ImageDescriptor.encoded(buffer);
        final w = descriptor.width, h = descriptor.height;
        if (w <= 0 || h <= 0 || w > 32000000 ~/ h) {
          throw const FormatException('漫画图片无法解码或尺寸过大');
        }
        request?.check();
        plan = VeneraImagePlan(w, h);
        output = configure(plan);
        // Some chapters pass through the input (including animated images).
        if (output == 0 && plan._commands.isEmpty) return bytes;
        codec = await descriptor.instantiateCodec();
        frame = (await codec.getNextFrame()).image;
        request?.check();
        data =
            await frame.toByteData(
              format: ui.ImageByteFormat.rawStraightRgba,
            ) ??
            (throw const FormatException('漫画图片无法解码或尺寸过大'));
      } finally {
        frame?.dispose();
        codec?.dispose();
        descriptor?.dispose();
        buffer.dispose();
      }
      request?.check();
      final result = await plan.render(Uint8List.sublistView(data), output);
      request?.check();
      return result;
    } finally {
      done.complete();
    }
  }
}
