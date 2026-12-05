import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:wild/services/epub/epub_parser.dart';

// Research only: calls the unchanged production parser. Does not import books,
// change app state, remove safety checks, or export publication prose.
void main() {
  final root = Directory('build/research/epub-latency-2026-10');
  final index = jsonDecode(File('build/research/epub-css-engine-runtime/index.json').readAsStringSync()) as List;
  final inputs = <String>[
    'C:/Users/30622/Downloads/创约 某魔法的禁书目录8 (1).epub',
    'C:/Users/30622/Downloads/浴缸生活(1).epub',
    'C:/Users/30622/Downloads/末日时在做什么？能不能再见一面？ 08 (枯野瑛) (z-library.sk, 1lib.sk, z-lib.sk).epub',
    'C:/Users/30622/Downloads/末日时在做什么？能不能再见一面？.11(1).epub',
    'C:/Users/30622/Downloads/css_test.epub',
  ];
  final cases = <(int, int)>[(0, 0), (0, 36), (1, 11), (2, 15), (3, 22), (4, 1)];
  final rows = <Map<String, Object?>>[];
  final bytesCache = <int, Uint8List>{};
  final readTimes = <int, double>{};
  for (final c in cases) {
    final bi = c.$1, ci = c.$2;
    if (!bytesCache.containsKey(bi)) {
      final timer = Stopwatch()..start();
      bytesCache[bi] = File(inputs[bi]).readAsBytesSync();
      readTimes[bi] = timer.elapsedMicroseconds / 1000;
    }
    final bytes = bytesCache[bi]!;
    final b = index[bi] as Map, chapters = b['chapters'] as List;
    final chapter = chapters[ci] as Map;
    final identity = sha256.convert(bytes).toString();
    if (identity != b['digest']) throw StateError('book identity mismatch');
    final hashTimes = <double>[], parseTimes = <double>[];
    var htmlBytes = 0, resourceBytes = 0, resourceCount = 0;
    double? firstCallMs;
    // First call is recorded separately; four subsequent warmups precede seven
    // samples. Timings are desktop Dart VM, not Flutter isolate/MethodChannel.
    for (var iteration = 0; iteration < 12; iteration++) {
      final hashTimer = Stopwatch()..start();
      sha256.convert(bytes);
      hashTimer.stop();
      final timer = Stopwatch()..start();
      final doc = readEpubPublication(bytes, chapter['href'] as String,
          fixedLayout: chapter['fixed'] as bool,
          endHref: ci + 1 < chapters.length ? chapters[ci + 1]['href'] as String : '');
      timer.stop();
      firstCallMs ??= timer.elapsedMicroseconds / 1000;
      if (iteration >= 5) {
        parseTimes.add(timer.elapsedMicroseconds / 1000);
        hashTimes.add(hashTimer.elapsedMicroseconds / 1000);
      }
      htmlBytes = utf8.encode(doc.html).length;
      resourceBytes = doc.resources.values.fold(0, (n, x) => n + x.length);
      resourceCount = doc.resources.length;
    }
    final row = <String, Object?>{
      'book': bi, 'chapter': ci, 'book_sha256': identity,
      'archive_bytes': bytes.length, 'read_once_ms_os_cache_unspecified': readTimes[bi],
      'first_parser_call_in_case_ms': firstCallMs,
      'prepare_doc_ms': parseTimes, 'hash_only_ms': hashTimes,
      'html_bytes': htmlBytes, 'resources': resourceCount, 'resource_bytes': resourceBytes,
    };
    rows.add(row);
    stdout.writeln(jsonEncode(row));
  }
  File('${root.path}/parser-report.json').writeAsStringSync(jsonEncode({
    'runtime': Platform.version, 'os': Platform.operatingSystemVersion,
    'limits': 'Desktop Dart VM; OS file cache unspecified; no isolate transfer, native WebView, or first Flutter frame measured. First call of later cases may reuse JIT code.',
    'samples_per_case': 7, 'cases': rows,
  }));
}
