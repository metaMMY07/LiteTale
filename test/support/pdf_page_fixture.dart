import 'dart:convert';
import 'dart:typed_data';

/// US Letter crop boxes offset from the media origin. The first two pages
/// contain the same off-centre scan, with and without PDF rotation.
Uint8List localPdfPageFixture() {
  const pages = [
    (0, '226 450 192 256 re f'),
    (90, '226 450 192 256 re f'),
    (0, '36 44 572 752 re f'),
    (0, ''),
    (0, '290 400 40 10 re f'),
  ];
  final children = [for (var i = 0; i < pages.length; i++) '${3 + i * 2} 0 R'];
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Count ${pages.length} /Kids [${children.join(" ")}] >>',
  ];
  for (final (rotation, drawing) in pages) {
    final stream = '$drawing\n';
    objects.add(
      '<< /Type /Page /Parent 2 0 R /Resources << >> '
      '/MediaBox [0 0 644 840] /CropBox [16 24 628 816] '
      '/Rotate $rotation /Contents ${objects.length + 2} 0 R >>',
    );
    objects.add('<< /Length ${stream.length} >>\nstream\n${stream}endstream');
  }
  final file = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (final object in objects) {
    offsets.add(file.length);
    file.writeln('${offsets.length} 0 obj\n$object\nendobj');
  }
  final xref = file.length;
  file.writeln('xref\n0 ${objects.length + 1}\n0000000000 65535 f ');
  for (final offset in offsets) {
    file.writeln('${offset.toString().padLeft(10, "0")} 00000 n ');
  }
  file.writeln('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>');
  file.writeln('startxref\n$xref\n%%EOF');
  return ascii.encode(file.toString());
}
