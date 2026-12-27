part of 'epub_parser.dart';

const localDocumentExtensions = [
  'txt',
  'md',
  'markdown',
  'htm',
  'html',
  'xhtml',
  'fb2',
  'docx',
];
const comicArchiveExtensions = ['cbz', 'zip'];

ParsedEpubBook parseLocalDocument(Uint8List bytes, String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0 || dot == fileName.length - 1) {
    throw const EpubImportException('不支持此文件格式');
  }
  final format = fileName.substring(dot + 1).toLowerCase();
  final digest = sha256.convert(bytes).toString();
  final name = fileName.substring(0, dot).trim();
  final title = name.isEmpty ? '本地书籍' : name;
  if (comicArchiveExtensions.contains(format)) {
    final archive = _EpubZip(bytes);
    final extensions = RegExp(
      r'\.(jpe?g|png|gif|webp|bmp|avif)$',
      caseSensitive: false,
    );
    final paths =
        archive.entries.keys
            .where(
              (path) =>
                  !path
                      .split('/')
                      .any((s) => s.startsWith('.') || s == '__MACOSX') &&
                  extensions.hasMatch(path),
            )
            .toList()
          ..sort(_pageOrder);
    final assets = <String, Uint8List>{};
    final pages = StringBuffer();
    var total = 0;
    for (final path in paths) {
      final data = archive.read(path, maxBytes: _maxImageBytes);
      final ext = _rasterExtension(data);
      if (ext == null || !_reasonableImageDimensions(data, ext)) {
        throw EpubImportException('漫画图片无效或尺寸过大：$path');
      }
      final key = '${sha256.convert(data)}.$ext';
      if (!assets.containsKey(key)) {
        total += data.length;
        if (total > _maxAssetBytes) {
          throw const EpubImportException('解压后的漫画图片超过 128 MB');
        }
        assets[key] = data;
      }
      pages.writeln('$_imageMarker${epubAssetUrl(digest, key)}$_imageMarker');
    }
    if (assets.isEmpty) throw const EpubImportException('压缩包内没有可读的漫画图片');
    return ParsedEpubBook(
      digest: digest,
      title: title,
      author: '',
      description: '',
      language: '',
      subjects: const [],
      format: format,
      assets: assets,
      coverAssetName: assets.keys.first,
      chapters: [
        EpubChapterData(title: title, href: 'pages', content: pages.toString()),
      ],
    );
  }
  if (!localDocumentExtensions.contains(format)) {
    throw const EpubImportException('不支持此文件格式');
  }
  final structured = ['fb2', 'docx', 'html', 'htm', 'xhtml'].contains(format);
  final raw =
      format == 'docx'
          ? _EpubZip(
            bytes,
          ).read('word/document.xml', maxBytes: _maxChapterBytes)
          : bytes;
  if (raw.length > (structured ? _maxChapterBytes : _maxTextCharacters)) {
    throw const EpubImportException('文档正文过大，请拆分后再导入');
  }
  final text = _decodeLocalText(raw);
  final chapters = <EpubChapterData>[];
  final body = StringBuffer();
  var heading = title;
  void flush() {
    final content = body.toString().trim();
    body.clear();
    if (content.isEmpty) return;
    if (chapters.length >= 10000) throw const EpubImportException('章节过多');
    chapters.add(
      EpubChapterData(
        title: heading,
        href: 'section-${chapters.length}',
        content: content,
      ),
    );
  }

  final chapter = RegExp(
    r'^(?:第[零〇一二三四五六七八九十百千万两\d０-９]+[章节卷回部篇话]|chapter\s+\d+\b|序章|楔子|后记|尾声)',
    caseSensitive: false,
  );
  void line(String input, {bool header = false}) {
    final value = input.trimRight().replaceAll(_imageMarker, '＜!--image--＞');
    if (value.trim().isEmpty) return;
    if (value.length <= 120 && (header || chapter.hasMatch(value.trimLeft()))) {
      flush();
      heading = value.trim();
    }
    if (body.length > 256 * 1024) flush();
    if (value.length > 1024 * 1024) throw const EpubImportException('单行文字过长');
    body.writeln(value);
  }

  if (format == 'docx' || format == 'fb2') {
    if (RegExp(r'<!DOCTYPE|<!ENTITY', caseSensitive: false).hasMatch(text)) {
      throw const EpubImportException('不支持含自定义实体的 XML');
    }
    final XmlDocument xml;
    try {
      xml = XmlDocument.parse(text);
    } on XmlException {
      throw const EpubImportException('文档格式无效');
    }
    final root = xml.rootElement;
    if (root.name.local != (format == 'docx' ? 'document' : 'FictionBook')) {
      throw const EpubImportException('文档格式无效');
    }
    for (final p in root.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'p',
    )) {
      if (format == 'fb2' &&
          !p.ancestors.whereType<XmlElement>().any(
            (e) => e.name.local == 'body',
          )) {
        continue;
      }
      final header =
          p.parentElement?.name.local == 'title' ||
          p.descendants.whereType<XmlElement>().any(
            (e) =>
                e.name.local == 'pStyle' &&
                e.attributes.any(
                  (a) => a.value.toLowerCase().startsWith('heading'),
                ),
          );
      line(
        format == 'docx'
            ? p.descendants
                .whereType<XmlElement>()
                .where((e) => e.name.local == 't')
                .map((e) => e.innerText)
                .join()
            : p.innerText,
        header: header,
      );
    }
  } else if (structured) {
    final doc = html.parse(text);
    for (final node in doc.querySelectorAll(
      'script,style,noscript,template,iframe,object',
    )) {
      node.remove();
    }
    final buffer = StringBuffer();
    void emit() {
      line(buffer.toString().trim());
      buffer.clear();
    }

    void visit(dom.Node node, int depth) {
      if (depth > 128) throw const EpubImportException('网页嵌套层级过深');
      if (node is dom.Text) buffer.write(node.data);
      if (node is! dom.Element) return;
      final tag = node.localName;
      final block = const {
        'p',
        'div',
        'li',
        'section',
        'article',
        'br',
        'tr',
        'pre',
        'blockquote',
      }.contains(tag);
      if (block) emit();
      if (const {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(tag)) {
        emit();
        line(node.text, header: true);
        return;
      }
      for (final child in node.nodes) {
        visit(child, depth + 1);
      }
      if (block) emit();
    }

    if (doc.body != null) visit(doc.body!, 0);
    emit();
  } else {
    final md = format != 'txt';
    final prefix = RegExp(r'^#{1,6}\s+');
    for (var row in LineSplitter.split(text)) {
      final header = md && prefix.hasMatch(row);
      if (md) {
        row = row
            .replaceFirst(prefix, '')
            .replaceAllMapped(
              RegExp(r'!?\[([^\]]{0,500})\]\([^)]{0,2000}\)'),
              (m) => m[1]!,
            )
            .replaceAll('**', '')
            .replaceAll('__', '');
      }
      line(row, header: header);
    }
  }
  flush();
  if (chapters.isEmpty) throw const EpubImportException('没有找到可读正文');
  return ParsedEpubBook(
    digest: digest,
    title: title,
    author: '',
    description: '',
    language: '',
    subjects: const [],
    format: format,
    assets: const {},
    chapters: chapters,
  );
}

String _decodeLocalText(Uint8List data) {
  if (data.length >= 2 &&
      ((data[0] == 255 && data[1] == 254) ||
          (data[0] == 254 && data[1] == 255))) {
    if (data.length.isOdd) throw const EpubImportException('UTF-16 文件不完整');
    final view = ByteData.sublistView(data);
    final order = data[0] == 255 ? Endian.little : Endian.big;
    return String.fromCharCodes(
      Iterable.generate(
        data.length ~/ 2 - 1,
        (i) => view.getUint16(2 * i + 2, order),
      ),
    );
  }
  if (data.contains(0)) throw const EpubImportException('请选择有效的文本文件');
  try {
    final decoded = utf8.decode(data);
    return decoded.startsWith('\uFEFF') ? decoded.substring(1) : decoded;
  } on FormatException {
    try {
      return const GbkCodec().decode(data);
    } on FormatException {
      throw const EpubImportException('文本编码无效或暂不支持');
    }
  }
}

int _pageOrder(String a, String b) {
  final tokens = RegExp(r'\d+|\D+');
  final left = tokens.allMatches(a.toLowerCase()).iterator;
  final right = tokens.allMatches(b.toLowerCase()).iterator;
  while (left.moveNext()) {
    if (!right.moveNext()) return 1;
    var x = left.current[0]!, y = right.current[0]!;
    if (x == y) continue;
    if (x.codeUnitAt(0) >= 48 &&
        x.codeUnitAt(0) <= 57 &&
        y.codeUnitAt(0) >= 48 &&
        y.codeUnitAt(0) <= 57) {
      x = x.replaceFirst(RegExp('^0+'), '');
      y = y.replaceFirst(RegExp('^0+'), '');
      if (x.length != y.length) return x.length.compareTo(y.length);
    }
    if (x != y) return x.compareTo(y);
  }
  return right.moveNext() ? -1 : a.compareTo(b);
}
