import 'dart:convert';
import 'package:crypto/crypto.dart';

/// A narrowly scoped repair for the exact Baozi 1.1.7 attachment. The site
/// changed its heading from div to h2; both share catalog-title. Unknown source
/// versions are never rewritten. The stored/imported original stays intact.
String compatibleVeneraScript(String original) {
  final normalized = original.replaceAll('\r\n', '\n');
  if (sha256.convert(utf8.encode(normalized)).toString() ==
      'bc11e2ef445ab79ec64e80a2d002cb63f8eba234363eba4f16563c2a67980c1c') {
    return normalized
        .replaceFirst(
          'querySelector("div.catalog-title")',
          'querySelector(".catalog-title")',
        )
        .replaceFirst(
          'querySelector("h2.comics-detail__author")',
          'querySelector(".comics-detail__author")',
        );
  }
  return original;
}
