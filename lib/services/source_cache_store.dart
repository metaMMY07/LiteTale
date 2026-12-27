import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/src/rust/wenku8/models.dart';

class SourceCacheStats {
  const SourceCacheStats({
    required this.detailBytes,
    required this.detailCount,
    required this.chapterBytes,
    required this.chapterCount,
    required this.imageBytes,
    required this.imageCount,
    required this.maxImageBytes,
    required this.pinnedBookCount,
  });

  final int detailBytes;
  final int detailCount;
  final int chapterBytes;
  final int chapterCount;
  final int imageBytes;
  final int imageCount;
  final int maxImageBytes;
  final int pinnedBookCount;

  int get totalBytes => detailBytes + chapterBytes + imageBytes;
}

/// Persistent, bounded disk cache for online book details, sliding reading
/// window chapters, and illustrations/covers across non-Wenku8 online sources.
class SourceCacheStore extends ChangeNotifier {
  SourceCacheStore({
    DateTime Function()? now,
    this.maxDetailBytes = 40 * 1024 * 1024,
    this.maxDetailEntries = 500,
    this.maxChapterBytes = 100 * 1024 * 1024,
    int defaultMaxImageBytes = 200 * 1024 * 1024,
    this.maxRecentBooks = 10,
    this.unpinnedDetailTtl = const Duration(days: 7),
    this.unpinnedChapterTtl = const Duration(days: 7),
    this.unpinnedImageTtl = const Duration(days: 14),
    this.pinnedInactiveTtl = const Duration(days: 30),
  }) : _now = now ?? DateTime.now,
       _defaultMaxImageBytes = defaultMaxImageBytes,
       _maxImageBytes = defaultMaxImageBytes;

  static final instance = SourceCacheStore();

  static final RegExp _imageMarkerPattern = RegExp(
    r'<!--image-->(.*?)<!--image-->',
    dotAll: true,
  );

  final DateTime Function() _now;
  final int maxDetailBytes;
  final int maxDetailEntries;
  final int maxChapterBytes;
  final int _defaultMaxImageBytes;
  final int maxRecentBooks;
  final Duration unpinnedDetailTtl;
  final Duration unpinnedChapterTtl;
  final Duration unpinnedImageTtl;
  final Duration pinnedInactiveTtl;

  String? _baseDir;
  String? _detailsDir;
  String? _chaptersDir;
  String? _imagesDir;
  File? _indexFile;

  int _maxImageBytes;
  final _pinnedShelfBooks = <String>{};
  final _recentBooks = <String>[];
  final _windows = <String, List<String>>{};
  final _details = <String, _DetailMeta>{};
  final _chapters = <String, _ChapterMeta>{};
  final _images = <String, _ImageMeta>{};

  Future<void> _tail = Future<void>.value();
  Timer? _touchSaveTimer;
  bool _dirty = false;
  bool _disposed = false;
  int _detailsClearEpoch = 0;
  int _chaptersClearEpoch = 0;
  int _imagesClearEpoch = 0;
  int _writeSeq = 0;
  String Function(SourceId source) scopeFor = defaultScopeFor;

  int get detailsClearEpoch => _detailsClearEpoch;
  int get chaptersClearEpoch => _chaptersClearEpoch;
  int get imagesClearEpoch => _imagesClearEpoch;

  static String comicSourceKey(String siteId) => 'comic:$siteId';
  static String comicBookKey(String siteId, String comicId) =>
      'comic:$siteId:$comicId';
  static String comicPageImageKey(
    String comicId,
    String chapterId,
    int pageIndex,
  ) => 'page:$comicId|$chapterId|$pageIndex';

  static String defaultScopeFor(SourceId source) =>
      source == SourceId.lightNovelShelf
          ? 'shelf'
          : source.isRule
          ? source.ruleId
          : 'public';

  bool get isInitialized => _baseDir != null;
  int get maxImageBytes => _maxImageBytes;
  List<String> get recentBooks => List.unmodifiable(_recentBooks);
  Set<String> get pinnedShelfBooks => Set.unmodifiable(_pinnedShelfBooks);

  bool isBookPinned(String bookId) =>
      _pinnedShelfBooks.contains(bookId) || _recentBooks.contains(bookId);

  SourceCacheStats stats() {
    var detailBytes = 0;
    for (final entry in _details.values) {
      detailBytes += entry.bytes;
    }
    var chapterBytes = 0;
    for (final entry in _chapters.values) {
      chapterBytes += entry.bytes;
    }
    var imageBytes = 0;
    for (final entry in _images.values) {
      imageBytes += entry.bytes;
    }
    final pinned = {..._pinnedShelfBooks, ..._recentBooks};
    return SourceCacheStats(
      detailBytes: detailBytes,
      detailCount: _details.length,
      chapterBytes: chapterBytes,
      chapterCount: _chapters.length,
      imageBytes: imageBytes,
      imageCount: _images.length,
      maxImageBytes: _maxImageBytes,
      pinnedBookCount: pinned.length,
    );
  }

  Future<void> flush() async {
    _touchSaveTimer?.cancel();
    _touchSaveTimer = null;
    if (_dirty) {
      await _serial(() async {
        if (_dirty) await _writeIndexNow();
      });
    }
    await _tail;
  }

  Future<void> initialize(String root) => _serial(() async {
    final parent = Directory(root).absolute;
    await parent.create(recursive: true);
    final canonical = await parent.resolveSymbolicLinks();
    final sep = Platform.pathSeparator;
    final base = '$canonical${sep}source_cache';
    final details = '$base${sep}details';
    final chapters = '$base${sep}chapters';
    final images = '$base${sep}images';
    await Directory(details).create(recursive: true);
    await Directory(chapters).create(recursive: true);
    await Directory(images).create(recursive: true);

    _touchSaveTimer?.cancel();
    _touchSaveTimer = null;
    _dirty = false;
    _baseDir = base;
    _detailsDir = details;
    _chaptersDir = chapters;
    _imagesDir = images;
    _indexFile = File('$base${sep}index.json');

    _clearMemoryIndex();
    await _loadIndex();
    await _reconcileAndEvictLocked();
    await _cleanupOrphanFilesLocked();
    await _writeIndexNow();
    _notify();
  });

  @override
  void dispose() {
    _disposed = true;
    _touchSaveTimer?.cancel();
    _touchSaveTimer = null;
    super.dispose();
  }

  @visibleForTesting
  void debugReset() {
    _touchSaveTimer?.cancel();
    _touchSaveTimer = null;
    _tail = Future<void>.value();
    _disposed = false;
    _dirty = false;
    _detailsClearEpoch = 0;
    _chaptersClearEpoch = 0;
    _imagesClearEpoch = 0;
    _baseDir = null;
    _detailsDir = null;
    _chaptersDir = null;
    _imagesDir = null;
    _indexFile = null;
    scopeFor = defaultScopeFor;
    _clearMemoryIndex();
  }

  void _clearMemoryIndex() {
    _maxImageBytes = _defaultMaxImageBytes;
    _pinnedShelfBooks.clear();
    _recentBooks.clear();
    _windows.clear();
    _details.clear();
    _chapters.clear();
    _images.clear();
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _tail.then((_) => action(), onError: (_) => action());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<void> _bestEffortSerial(Future<void> Function() action) =>
      _serial(() async {
        try {
          await action();
        } catch (_) {
          // Best-effort cache maintenance must never fail online reads or
          // user actions when the cache directory is read-only or full.
        }
      });

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  int _nowMs() => _now().millisecondsSinceEpoch;

  static String _hashKey(String key) =>
      sha256.convert(utf8.encode(key)).toString();

  static String _rawDetailKey(String source, String scope, String bookId) =>
      '$source|$scope|$bookId';

  static String _rawChapterKey(
    String source,
    String scope,
    String bookId,
    String chapterId,
  ) => '$source|$scope|$bookId|$chapterId';

  static String _rawImageKey(String source, String scope, String url) =>
      '$source|$scope|$url';

  static String _detailKey(SourceId source, String scope, String bookId) =>
      _rawDetailKey(source.name, scope, bookId);

  static String _chapterKey(
    SourceId source,
    String scope,
    String bookId,
    String chapterId,
  ) => _rawChapterKey(source.name, scope, bookId, chapterId);

  static String _imageKey(SourceId source, String scope, String url) =>
      _rawImageKey(source.name, scope, url);

  bool _isDetailExpired(_DetailMeta meta, int nowMs) {
    if (isBookPinned(meta.bookId)) return false;
    return nowMs - meta.lastAccessedAtMs > unpinnedDetailTtl.inMilliseconds;
  }

  bool _isProtectedChapter(_ChapterMeta meta) =>
      isBookPinned(meta.bookId) &&
      (_windows[meta.bookId]?.contains(meta.chapterId) ?? false);

  bool _isChapterExpired(_ChapterMeta meta, int nowMs) {
    final age = nowMs - meta.lastAccessedAtMs;
    if (_isProtectedChapter(meta)) {
      return age > pinnedInactiveTtl.inMilliseconds;
    }
    return age > unpinnedChapterTtl.inMilliseconds;
  }

  Set<String> _protectedImageKeys() {
    final keys = <String>{};
    for (final entry in _details.values) {
      if (isBookPinned(entry.bookId) && entry.coverUrl.isNotEmpty) {
        keys.add('${entry.source}|${entry.scope}|${entry.coverUrl}');
      }
    }
    for (final entry in _chapters.values) {
      if (_isProtectedChapter(entry)) {
        for (final url in entry.imageUrls) {
          keys.add('${entry.source}|${entry.scope}|$url');
        }
      }
    }
    return keys;
  }

  bool _isImageExpired(
    _ImageMeta meta,
    Set<String> protectedKeys,
    int nowMs,
  ) {
    final age = nowMs - meta.lastAccessedAtMs;
    final key = '${meta.source}|${meta.scope}|${meta.url}';
    if (protectedKeys.contains(key)) {
      return age > pinnedInactiveTtl.inMilliseconds;
    }
    return age > unpinnedImageTtl.inMilliseconds;
  }

  bool hasChapterSync({
    required SourceId source,
    required String scope,
    required String bookId,
    required String chapterId,
  }) => _hasChapterSyncKey(_chapterKey(source, scope, bookId, chapterId));

  bool hasComicChapterSync({
    required String siteId,
    required String scope,
    required String comicId,
    required String chapterId,
  }) => _hasChapterSyncKey(
    _rawChapterKey(
      comicSourceKey(siteId),
      scope,
      comicBookKey(siteId, comicId),
      chapterId,
    ),
  );

  bool _hasChapterSyncKey(String key) {
    if (!isInitialized) return false;
    final meta = _chapters[key];
    if (meta == null) return false;
    return !_isChapterExpired(meta, _nowMs());
  }

  bool hasComicImageSync({
    required String siteId,
    required String scope,
    required String imageKey,
  }) {
    if (!isInitialized) return false;
    final key = _rawImageKey(comicSourceKey(siteId), scope, imageKey);
    final meta = _images[key];
    if (meta == null) return false;
    return !_isImageExpired(meta, _protectedImageKeys(), _nowMs());
  }

  Future<void> _purgeDetail(String key, {_DetailMeta? expected}) =>
      _bestEffortSerial(() async {
        if (expected != null && !identical(_details[key], expected)) return;
        if (await _removeDetailLocked(key)) {
          await _writeIndexNow();
          _notify();
        }
      });

  Future<void> _purgeChapter(String key, {_ChapterMeta? expected}) =>
      _bestEffortSerial(() async {
        if (expected != null && !identical(_chapters[key], expected)) return;
        if (await _removeChapterLocked(key)) {
          await _writeIndexNow();
          _notify();
        }
      });

  Future<void> _purgeImage(String key, {_ImageMeta? expected}) =>
      _bestEffortSerial(() async {
        if (expected != null && !identical(_images[key], expected)) return;
        if (await _removeImageLocked(key)) {
          await _writeIndexNow();
          _notify();
        }
      });

  List<int>? _readDetailBytesSync(String key, int maxSyncBytes) {
    if (!isInitialized || maxSyncBytes <= 0) return null;
    final meta = _details[key];
    if (meta == null || meta.bytes > maxSyncBytes) return null;
    final nowMs = _nowMs();
    if (_isDetailExpired(meta, nowMs)) {
      unawaited(_purgeDetail(key, expected: meta));
      return null;
    }
    final file = File('$_detailsDir${Platform.pathSeparator}${meta.file}');
    if (!file.existsSync()) {
      unawaited(_purgeDetail(key, expected: meta));
      return null;
    }
    RandomAccessFile? handle;
    try {
      handle = file.openSync(mode: FileMode.read);
      if (handle.lengthSync() > maxSyncBytes) return null;
      final chunk = handle.readSync(maxSyncBytes + 1);
      if (chunk.length > maxSyncBytes) return null;
      return chunk;
    } on FileSystemException {
      if (!file.existsSync()) {
        unawaited(_purgeDetail(key, expected: meta));
      }
      return null;
    } finally {
      try {
        handle?.closeSync();
      } catch (_) {}
    }
  }

  /// Synchronously reads a cached book detail when its index metadata and
  /// actual file contents are present on disk within [maxSyncBytes].
  /// Returns null without deleting valid oversized entries so the async path
  /// can still read them.
  SourceBookDetail? readDetailSync({
    required SourceId source,
    required String scope,
    required String bookId,
    int maxSyncBytes = 2 * 1024 * 1024,
  }) {
    final key = _detailKey(source, scope, bookId);
    final meta = _details[key];
    final bytes = _readDetailBytesSync(key, maxSyncBytes);
    if (bytes == null) return null;
    try {
      final raw = jsonDecode(utf8.decode(bytes));
      if (raw is! Map) throw const FormatException('invalid detail cache');
      final detail = _decodeDetail(Map<String, dynamic>.from(raw));
      _details[key]?.lastAccessedAtMs = _nowMs();
      _scheduleTouchSave();
      return detail;
    } catch (_) {
      unawaited(_purgeDetail(key, expected: meta));
      return null;
    }
  }

  ComicDetailCacheBundle? readComicDetailBundleSync({
    required String siteId,
    required String scope,
    required String comicId,
    required ComicSite site,
    int maxSyncBytes = 2 * 1024 * 1024,
  }) {
    final key = _rawDetailKey(
      comicSourceKey(siteId),
      scope,
      comicBookKey(siteId, comicId),
    );
    final meta = _details[key];
    final bytes = _readDetailBytesSync(key, maxSyncBytes);
    if (bytes == null) return null;
    try {
      final raw = jsonDecode(utf8.decode(bytes));
      if (raw is! Map) {
        throw const FormatException('invalid comic detail cache');
      }
      final bundle = ComicDetailCacheBundle.fromCacheJson(
        Map<String, dynamic>.from(raw),
        site: site,
      );
      _details[key]?.lastAccessedAtMs = _nowMs();
      _scheduleTouchSave();
      return bundle;
    } catch (_) {
      unawaited(_purgeDetail(key, expected: meta));
      return null;
    }
  }

  Future<SourceBookDetail?> readDetail({
    required SourceId source,
    required String scope,
    required String bookId,
  }) async {
    if (!isInitialized) return null;
    final key = _detailKey(source, scope, bookId);
    final meta = _details[key];
    if (meta == null) return null;
    final nowMs = _nowMs();
    if (_isDetailExpired(meta, nowMs)) {
      await _purgeDetail(key, expected: meta);
      return null;
    }
    final file = File('$_detailsDir${Platform.pathSeparator}${meta.file}');
    try {
      if (!await file.exists()) {
        await _purgeDetail(key, expected: meta);
        return null;
      }
      if (await file.length() > 16 * 1024 * 1024) {
        throw const FormatException('cache file too large');
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) throw const FormatException('invalid detail cache');
      final detail = _decodeDetail(Map<String, dynamic>.from(raw));
      meta.lastAccessedAtMs = nowMs;
      _scheduleTouchSave();
      return detail;
    } catch (_) {
      await _purgeDetail(key, expected: meta);
      return null;
    }
  }

  Future<void> writeDetail({
    required SourceId source,
    required String scope,
    required String bookId,
    required SourceBookDetail detail,
  }) async {
    if (!isInitialized) return;
    if (detail.info.title.trim().isEmpty) return;
    final encoded = jsonEncode(_encodeDetail(detail));
    final bytes = utf8.encode(encoded);
    if (bytes.length > 16 * 1024 * 1024) return;
    final key = _detailKey(source, scope, bookId);
    final fileName = '${_hashKey(key)}.json';

    await _bestEffortSerial(() async {
      if (!isInitialized) return;
      final file = File('$_detailsDir${Platform.pathSeparator}$fileName');
      await _writeFileAtomically(file, bytes);
      final nowMs = _nowMs();
      _details[key] = _DetailMeta(
        file: fileName,
        source: source.name,
        scope: scope,
        bookId: bookId,
        coverUrl: detail.info.imgUrl,
        bytes: bytes.length,
        cachedAtMs: nowMs,
        lastAccessedAtMs: nowMs,
      );
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<ComicDetailCacheBundle?> readComicDetailBundle({
    required String siteId,
    required String scope,
    required String comicId,
    required ComicSite site,
  }) async {
    if (!isInitialized) return null;
    final key = _rawDetailKey(
      comicSourceKey(siteId),
      scope,
      comicBookKey(siteId, comicId),
    );
    final meta = _details[key];
    if (meta == null) return null;
    final nowMs = _nowMs();
    if (_isDetailExpired(meta, nowMs)) {
      await _purgeDetail(key, expected: meta);
      return null;
    }
    final file = File('$_detailsDir${Platform.pathSeparator}${meta.file}');
    try {
      if (!await file.exists()) {
        await _purgeDetail(key, expected: meta);
        return null;
      }
      if (await file.length() > 16 * 1024 * 1024) {
        throw const FormatException('cache file too large');
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) {
        throw const FormatException('invalid comic detail cache');
      }
      final bundle = ComicDetailCacheBundle.fromCacheJson(
        Map<String, dynamic>.from(raw),
        site: site,
      );
      meta.lastAccessedAtMs = nowMs;
      _scheduleTouchSave();
      return bundle;
    } catch (_) {
      await _purgeDetail(key, expected: meta);
      return null;
    }
  }

  Future<void> writeComicDetail({
    required String siteId,
    required String scope,
    required String comicId,
    required ComicDetail detail,
  }) async {
    if (!isInitialized) return;
    if (detail.comic.pathWord.trim().isEmpty ||
        detail.comic.title.trim().isEmpty) {
      return;
    }
    final sourceKey = comicSourceKey(siteId);
    final bookKey = comicBookKey(siteId, comicId);
    final key = _rawDetailKey(sourceKey, scope, bookKey);
    final fileName = '${_hashKey(key)}.json';

    await _bestEffortSerial(() async {
      if (!isInitialized) return;
      final file = File('$_detailsDir${Platform.pathSeparator}$fileName');
      var existingPages = const <String, ComicChapterPage>{};
      final existingMeta = _details[key];
      if (existingMeta != null) {
        final existingFile = File(
          '$_detailsDir${Platform.pathSeparator}${existingMeta.file}',
        );
        try {
          if (await existingFile.exists()) {
            final raw = jsonDecode(await existingFile.readAsString());
            if (raw is Map) {
              existingPages =
                  ComicDetailCacheBundle.fromCacheJson(
                    Map<String, dynamic>.from(raw),
                    site: detail.comic.site,
                  ).chapterPages;
            }
          }
        } catch (_) {
          existingPages = const {};
        }
      }
      final bundle = ComicDetailCacheBundle(
        detail: detail,
        chapterPages: existingPages,
      );
      final bytes = utf8.encode(jsonEncode(bundle.toCacheJson()));
      if (bytes.length > 16 * 1024 * 1024) return;
      await _writeFileAtomically(file, bytes);
      final nowMs = _nowMs();
      _details[key] = _DetailMeta(
        file: fileName,
        source: sourceKey,
        scope: scope,
        bookId: bookKey,
        coverUrl: detail.comic.coverUrl,
        bytes: bytes.length,
        cachedAtMs: nowMs,
        lastAccessedAtMs: nowMs,
      );
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> writeComicChapterPage({
    required String siteId,
    required String scope,
    required String comicId,
    required ComicSite site,
    required String group,
    required int page,
    required int pageSize,
    required ComicChapterPage chapterPage,
    ComicDetail? fallbackDetail,
  }) async {
    if (!isInitialized) return;
    final sourceKey = comicSourceKey(siteId);
    final bookKey = comicBookKey(siteId, comicId);
    final key = _rawDetailKey(sourceKey, scope, bookKey);
    final fileName = '${_hashKey(key)}.json';

    await _bestEffortSerial(() async {
      if (!isInitialized) return;
      ComicDetailCacheBundle? existing;
      final existingMeta = _details[key];
      if (existingMeta != null) {
        final existingFile = File(
          '$_detailsDir${Platform.pathSeparator}${existingMeta.file}',
        );
        try {
          if (await existingFile.exists()) {
            final raw = jsonDecode(await existingFile.readAsString());
            if (raw is Map) {
              existing = ComicDetailCacheBundle.fromCacheJson(
                Map<String, dynamic>.from(raw),
                site: site,
              );
            }
          }
        } catch (_) {
          existing = null;
        }
      }
      final baseDetail = existing?.detail ?? fallbackDetail;
      if (baseDetail == null ||
          baseDetail.comic.pathWord.trim().isEmpty ||
          baseDetail.comic.title.trim().isEmpty) {
        return;
      }
      final nextPages = Map<String, ComicChapterPage>.from(
        existing?.chapterPages ?? const {},
      );
      nextPages[ComicDetailCacheBundle.pageKey(group, page, pageSize)] =
          chapterPage;
      final bundle = ComicDetailCacheBundle(
        detail: baseDetail,
        chapterPages: nextPages,
      );
      final bytes = utf8.encode(jsonEncode(bundle.toCacheJson()));
      if (bytes.length > 16 * 1024 * 1024) return;
      final file = File('$_detailsDir${Platform.pathSeparator}$fileName');
      await _writeFileAtomically(file, bytes);
      final nowMs = _nowMs();
      _details[key] = _DetailMeta(
        file: fileName,
        source: sourceKey,
        scope: scope,
        bookId: bookKey,
        coverUrl: baseDetail.comic.coverUrl,
        bytes: bytes.length,
        cachedAtMs: existingMeta?.cachedAtMs ?? nowMs,
        lastAccessedAtMs: nowMs,
      );
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> removeComicDetail({
    required String siteId,
    required String scope,
    required String comicId,
  }) async {
    if (!isInitialized) return;
    final key = _rawDetailKey(
      comicSourceKey(siteId),
      scope,
      comicBookKey(siteId, comicId),
    );
    final early = _details.remove(key);
    await _bestEffortSerial(() async {
      final removed = await _removeDetailLocked(key) || early != null;
      if (early != null) {
        await _deleteFile(
          File('$_detailsDir${Platform.pathSeparator}${early.file}'),
        );
      }
      if (removed) {
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<void> removeDetail({
    required SourceId source,
    required String scope,
    required String bookId,
  }) async {
    if (!isInitialized) return;
    final key = _detailKey(source, scope, bookId);
    final early = _details.remove(key);
    await _bestEffortSerial(() async {
      final removed = await _removeDetailLocked(key) || early != null;
      if (early != null) {
        await _deleteFile(File('$_detailsDir${Platform.pathSeparator}${early.file}'));
      }
      if (removed) {
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<SourceChapter?> readChapter({
    required SourceId source,
    required String scope,
    required String bookId,
    required String chapterId,
  }) async {
    if (!isInitialized) return null;
    final key = _chapterKey(source, scope, bookId, chapterId);
    final meta = _chapters[key];
    if (meta == null) return null;
    final nowMs = _nowMs();
    if (_isChapterExpired(meta, nowMs)) {
      await _purgeChapter(key, expected: meta);
      return null;
    }
    final file = File('$_chaptersDir${Platform.pathSeparator}${meta.file}');
    try {
      if (!await file.exists()) {
        await _purgeChapter(key, expected: meta);
        return null;
      }
      if (await file.length() > 16 * 1024 * 1024) {
        throw const FormatException('cache file too large');
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map || raw['v'] != 1 || raw['content'] is! String) {
        throw const FormatException('invalid chapter cache');
      }
      final content = raw['content'] as String;
      if (content.trim().isEmpty) throw const FormatException('empty chapter');
      meta.lastAccessedAtMs = nowMs;
      _scheduleTouchSave();
      return SourceChapter(content);
    } catch (_) {
      await _purgeChapter(key, expected: meta);
      return null;
    }
  }

  Future<void> writeChapter({
    required SourceId source,
    required String scope,
    required String bookId,
    required String chapterId,
    required SourceChapter chapter,
  }) async {
    if (!isInitialized) return;
    if (chapter.content.trim().isEmpty ||
        chapter.fontFamily != null ||
        chapter.document != null) {
      return;
    }
    final payload = jsonEncode({'v': 1, 'content': chapter.content});
    final bytes = utf8.encode(payload);
    if (bytes.length > 16 * 1024 * 1024) return;
    final key = _chapterKey(source, scope, bookId, chapterId);
    final fileName = '${_hashKey(key)}.json';
    final imageUrls = extractImageUrls(chapter.content);

    await _bestEffortSerial(() async {
      if (!isInitialized) return;
      final file = File('$_chaptersDir${Platform.pathSeparator}$fileName');
      await _writeFileAtomically(file, bytes);
      final nowMs = _nowMs();
      _chapters[key] = _ChapterMeta(
        file: fileName,
        source: source.name,
        scope: scope,
        bookId: bookId,
        chapterId: chapterId,
        bytes: bytes.length,
        cachedAtMs: nowMs,
        lastAccessedAtMs: nowMs,
        imageUrls: imageUrls,
      );
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<ComicChapterContent?> readComicChapter({
    required String siteId,
    required String scope,
    required String comicId,
    required String chapterId,
    required ComicSite site,
  }) async {
    if (!isInitialized) return null;
    final key = _rawChapterKey(
      comicSourceKey(siteId),
      scope,
      comicBookKey(siteId, comicId),
      chapterId,
    );
    final meta = _chapters[key];
    if (meta == null) return null;
    final nowMs = _nowMs();
    if (_isChapterExpired(meta, nowMs)) {
      await _purgeChapter(key, expected: meta);
      return null;
    }
    final file = File('$_chaptersDir${Platform.pathSeparator}${meta.file}');
    try {
      if (!await file.exists()) {
        await _purgeChapter(key, expected: meta);
        return null;
      }
      if (await file.length() > 16 * 1024 * 1024) {
        throw const FormatException('cache file too large');
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) {
        throw const FormatException('invalid comic chapter cache');
      }
      final content = ComicChapterContent.fromCacheJson(
        Map<String, dynamic>.from(raw),
        site: site,
      );
      if (!content.isComplete || content.pages.isEmpty) {
        throw const FormatException('incomplete comic chapter cache');
      }
      meta.lastAccessedAtMs = nowMs;
      _scheduleTouchSave();
      return content;
    } catch (_) {
      await _purgeChapter(key, expected: meta);
      return null;
    }
  }

  Future<void> writeComicChapter({
    required String siteId,
    required String scope,
    required String comicId,
    required String chapterId,
    required ComicChapterContent content,
  }) async {
    if (!isInitialized) return;
    if (!content.isComplete || content.pages.isEmpty) return;
    final bytes = utf8.encode(jsonEncode(content.toCacheJson()));
    if (bytes.length > 16 * 1024 * 1024) return;
    final sourceKey = comicSourceKey(siteId);
    final bookKey = comicBookKey(siteId, comicId);
    final key = _rawChapterKey(sourceKey, scope, bookKey, chapterId);
    final fileName = '${_hashKey(key)}.json';
    final imageKeys = List<String>.unmodifiable([
      for (final page in content.pages)
        comicPageImageKey(page.comicId, page.chapterId, page.index),
    ]);

    await _bestEffortSerial(() async {
      if (!isInitialized) return;
      final file = File('$_chaptersDir${Platform.pathSeparator}$fileName');
      await _writeFileAtomically(file, bytes);
      final nowMs = _nowMs();
      _chapters[key] = _ChapterMeta(
        file: fileName,
        source: sourceKey,
        scope: scope,
        bookId: bookKey,
        chapterId: chapterId,
        bytes: bytes.length,
        cachedAtMs: nowMs,
        lastAccessedAtMs: nowMs,
        imageUrls: imageKeys,
      );
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> removeComicChapter({
    required String siteId,
    required String scope,
    required String comicId,
    required String chapterId,
  }) async {
    if (!isInitialized) return;
    final key = _rawChapterKey(
      comicSourceKey(siteId),
      scope,
      comicBookKey(siteId, comicId),
      chapterId,
    );
    final early = _chapters.remove(key);
    await _bestEffortSerial(() async {
      final removed = await _removeChapterLocked(key) || early != null;
      if (early != null) {
        await _deleteFile(
          File('$_chaptersDir${Platform.pathSeparator}${early.file}'),
        );
      }
      if (removed) {
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<void> removeChapter({
    required SourceId source,
    required String scope,
    required String bookId,
    required String chapterId,
  }) async {
    if (!isInitialized) return;
    final key = _chapterKey(source, scope, bookId, chapterId);
    final early = _chapters.remove(key);
    await _bestEffortSerial(() async {
      final removed = await _removeChapterLocked(key) || early != null;
      if (early != null) {
        await _deleteFile(
          File('$_chaptersDir${Platform.pathSeparator}${early.file}'),
        );
      }
      if (removed) {
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<Uint8List?> readImage({
    required SourceId source,
    required String scope,
    required String url,
  }) => _readImageByKey(_imageKey(source, scope, url));

  Future<Uint8List?> readComicImage({
    required String siteId,
    required String scope,
    required String imageKey,
  }) => _readImageByKey(_rawImageKey(comicSourceKey(siteId), scope, imageKey));

  Future<Uint8List?> _readImageByKey(String key) async {
    if (!isInitialized) return null;
    final meta = _images[key];
    if (meta == null) return null;
    final nowMs = _nowMs();
    final protectedKeys = _protectedImageKeys();
    if (_isImageExpired(meta, protectedKeys, nowMs)) {
      await _purgeImage(key, expected: meta);
      return null;
    }
    final file = File('$_imagesDir${Platform.pathSeparator}${meta.file}');
    try {
      if (!await file.exists()) {
        await _purgeImage(key, expected: meta);
        return null;
      }
      final fileLength = await file.length();
      if (fileLength <= 0 || fileLength > 20 * 1024 * 1024) {
        throw const FormatException('invalid cached image size');
      }
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
        throw const FormatException('invalid cached image size');
      }
      meta.lastAccessedAtMs = nowMs;
      _scheduleTouchSave();
      return bytes.asUnmodifiableView();
    } catch (_) {
      await _purgeImage(key, expected: meta);
      return null;
    }
  }

  Future<void> writeImage({
    required SourceId source,
    required String scope,
    required String url,
    required Uint8List bytes,
  }) => _writeImageByKey(
    key: _imageKey(source, scope, url),
    source: source.name,
    scope: scope,
    url: url,
    bytes: bytes,
  );

  Future<void> writeComicImage({
    required String siteId,
    required String scope,
    required String imageKey,
    required Uint8List bytes,
  }) {
    final sourceKey = comicSourceKey(siteId);
    return _writeImageByKey(
      key: _rawImageKey(sourceKey, scope, imageKey),
      source: sourceKey,
      scope: scope,
      url: imageKey,
      bytes: bytes,
    );
  }

  Future<void> _writeImageByKey({
    required String key,
    required String source,
    required String scope,
    required String url,
    required Uint8List bytes,
  }) async {
    if (!isInitialized) return;
    if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) return;
    if (bytes.length > _maxImageBytes) return;
    final fileName = '${_hashKey(key)}.bin';

    await _bestEffortSerial(() async {
      if (!isInitialized) return;
      final file = File('$_imagesDir${Platform.pathSeparator}$fileName');
      await _writeFileAtomically(file, bytes);
      final nowMs = _nowMs();
      _images[key] = _ImageMeta(
        file: fileName,
        source: source,
        scope: scope,
        url: url,
        bytes: bytes.length,
        cachedAtMs: nowMs,
        lastAccessedAtMs: nowMs,
      );
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> removeImage({
    required SourceId source,
    required String scope,
    required String url,
  }) => _removeImageByKey(_imageKey(source, scope, url));

  Future<void> removeComicImage({
    required String siteId,
    required String scope,
    required String imageKey,
  }) => _removeImageByKey(_rawImageKey(comicSourceKey(siteId), scope, imageKey));

  Future<void> _removeImageByKey(String key) async {
    if (!isInitialized) return;
    final early = _images.remove(key);
    await _bestEffortSerial(() async {
      final removed = await _removeImageLocked(key) || early != null;
      if (early != null) {
        await _deleteFile(File('$_imagesDir${Platform.pathSeparator}${early.file}'));
      }
      if (removed) {
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<void> removeComicChapterImages({
    required String siteId,
    required String scope,
    required String comicId,
    required String chapterId,
  }) async {
    if (!isInitialized) return;
    final sourceKey = comicSourceKey(siteId);
    final prefix = 'page:$comicId|$chapterId|';
    final earlyFiles = <String>[];
    final keys =
        _images.entries
            .where(
              (e) =>
                  e.value.source == sourceKey &&
                  e.value.scope == scope &&
                  e.value.url.startsWith(prefix),
            )
            .map((e) => e.key)
            .toList();
    for (final key in keys) {
      final removed = _images.remove(key);
      if (removed != null) earlyFiles.add(removed.file);
    }
    await _bestEffortSerial(() async {
      var changed = earlyFiles.isNotEmpty;
      for (final file in earlyFiles) {
        await _deleteFile(File('$_imagesDir${Platform.pathSeparator}$file'));
      }
      for (final key in _images.entries
          .where(
            (e) =>
                e.value.source == sourceKey &&
                e.value.scope == scope &&
                e.value.url.startsWith(prefix),
          )
          .map((e) => e.key)
          .toList()) {
        if (await _removeImageLocked(key)) changed = true;
      }
      if (changed) {
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<void> pinShelfBook(String bookId) async {
    if (!isInitialized) return;
    await _bestEffortSerial(() async {
      final changed = _pinnedShelfBooks.add(bookId);
      if (changed) {
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<void> unpinShelfBook(String bookId) async {
    if (!isInitialized) return;
    await _bestEffortSerial(() async {
      final changed = _pinnedShelfBooks.remove(bookId);
      if (changed) {
        await _reconcileAndEvictLocked();
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<void> syncShelfBooks(SourceId source, Iterable<String> bookIds) async {
    if (!isInitialized) return;
    final incoming = bookIds.toSet();
    await _bestEffortSerial(() async {
      final before = _pinnedShelfBooks.where((id) {
        try {
          return sourceOf(id) == source;
        } catch (_) {
          return false;
        }
      }).toSet();
      if (setEquals(before, incoming)) return;
      _pinnedShelfBooks.removeAll(before);
      _pinnedShelfBooks.addAll(incoming);
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> syncComicShelfBooks(
    String siteId,
    Iterable<String> comicIds,
  ) async {
    if (!isInitialized) return;
    final prefix = 'comic:$siteId:';
    final incoming = {for (final id in comicIds) comicBookKey(siteId, id)};
    await _bestEffortSerial(() async {
      final before =
          _pinnedShelfBooks.where((id) => id.startsWith(prefix)).toSet();
      if (setEquals(before, incoming)) return;
      _pinnedShelfBooks.removeAll(before);
      _pinnedShelfBooks.addAll(incoming);
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> touchRecentBook(String bookId) async {
    if (!isInitialized) return;
    await _bestEffortSerial(() async {
      if (_recentBooks.isNotEmpty && _recentBooks.first == bookId) return;
      _recentBooks.remove(bookId);
      _recentBooks.insert(0, bookId);
      while (_recentBooks.length > maxRecentBooks) {
        _recentBooks.removeLast();
      }
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> updateReadingWindow(
    String bookId,
    List<String> windowChapterIds,
  ) async {
    if (!isInitialized) return;
    final normalized = List<String>.unmodifiable(
      windowChapterIds.where((id) => id.isNotEmpty).take(12),
    );
    await _bestEffortSerial(() async {
      final existing = _windows[bookId];
      if (existing != null && listEquals(existing, normalized)) return;
      if (normalized.isEmpty) {
        _windows.remove(bookId);
      } else {
        _windows[bookId] = normalized;
      }
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
    });
  }

  /// Drops recent status for [bookId]. If not on the shelf, also purges its
  /// cached chapters immediately.
  Future<void> forgetRecentBook(String bookId) async {
    if (!isInitialized) return;
    await _bestEffortSerial(() async {
      var changed = _recentBooks.remove(bookId);
      changed = (_windows.remove(bookId) != null) || changed;
      if (!_pinnedShelfBooks.contains(bookId)) {
        final chapterKeys = _chapters.entries
            .where((e) => e.value.bookId == bookId)
            .map((e) => e.key)
            .toList();
        for (final key in chapterKeys) {
          if (await _removeChapterLocked(key)) changed = true;
        }
      }
      if (changed) {
        await _reconcileAndEvictLocked();
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<void> clearSource(SourceId source) =>
      _clearSourceByKey(source.name);

  Future<void> clearComicSource(String siteId) =>
      _clearSourceByKey(comicSourceKey(siteId));

  Future<void> clearAllComics() => _clearSourceMatching((s) => s.startsWith('comic:'));

  Future<void> _clearSourceByKey(String sourceKey) =>
      _clearSourceMatching((s) => s == sourceKey);

  Future<void> _clearSourceMatching(bool Function(String source) matches) async {
    if (!isInitialized) return;
    final earlyDetailFiles = <String>[];
    for (final key in _details.entries
        .where((e) => matches(e.value.source))
        .map((e) => e.key)
        .toList()) {
      final removed = _details.remove(key);
      if (removed != null) earlyDetailFiles.add(removed.file);
    }
    final earlyChapterFiles = <String>[];
    for (final key in _chapters.entries
        .where((e) => matches(e.value.source))
        .map((e) => e.key)
        .toList()) {
      final removed = _chapters.remove(key);
      if (removed != null) earlyChapterFiles.add(removed.file);
    }
    final earlyImageFiles = <String>[];
    for (final key in _images.entries
        .where((e) => matches(e.value.source))
        .map((e) => e.key)
        .toList()) {
      final removed = _images.remove(key);
      if (removed != null) earlyImageFiles.add(removed.file);
    }
    await _bestEffortSerial(() async {
      var changed =
          earlyDetailFiles.isNotEmpty ||
          earlyChapterFiles.isNotEmpty ||
          earlyImageFiles.isNotEmpty;
      for (final file in earlyDetailFiles) {
        await _deleteFile(File('$_detailsDir${Platform.pathSeparator}$file'));
      }
      for (final file in earlyChapterFiles) {
        await _deleteFile(File('$_chaptersDir${Platform.pathSeparator}$file'));
      }
      for (final file in earlyImageFiles) {
        await _deleteFile(File('$_imagesDir${Platform.pathSeparator}$file'));
      }
      for (final key in _details.entries
          .where((e) => matches(e.value.source))
          .map((e) => e.key)
          .toList()) {
        if (await _removeDetailLocked(key)) changed = true;
      }
      for (final key in _chapters.entries
          .where((e) => matches(e.value.source))
          .map((e) => e.key)
          .toList()) {
        if (await _removeChapterLocked(key)) changed = true;
      }
      for (final key in _images.entries
          .where((e) => matches(e.value.source))
          .map((e) => e.key)
          .toList()) {
        if (await _removeImageLocked(key)) changed = true;
      }
      if (changed) {
        await _writeIndexNow();
        _notify();
      }
    });
  }

  Future<void> setMaxImageBytes(int maxBytes) async {
    if (maxBytes <= 0) throw ArgumentError.value(maxBytes, 'maxBytes');
    if (!isInitialized) {
      _maxImageBytes = maxBytes;
      return;
    }
    await _serial(() async {
      if (_maxImageBytes == maxBytes) return;
      _maxImageBytes = maxBytes;
      await _reconcileAndEvictLocked();
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> clearDetails() async {
    _detailsClearEpoch++;
    if (!isInitialized) return;
    await _serial(() async {
      for (final key in _details.keys.toList()) {
        await _removeDetailLocked(key);
      }
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> clearChapters() async {
    _chaptersClearEpoch++;
    if (!isInitialized) return;
    await _serial(() async {
      for (final key in _chapters.keys.toList()) {
        await _removeChapterLocked(key);
      }
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> clearImages() async {
    _imagesClearEpoch++;
    if (!isInitialized) return;
    await _serial(() async {
      for (final key in _images.keys.toList()) {
        await _removeImageLocked(key);
      }
      await _writeIndexNow();
      _notify();
    });
  }

  Future<void> clearAll() async {
    _detailsClearEpoch++;
    _chaptersClearEpoch++;
    _imagesClearEpoch++;
    if (!isInitialized) return;
    await _serial(() async {
      for (final key in _details.keys.toList()) {
        await _removeDetailLocked(key);
      }
      for (final key in _chapters.keys.toList()) {
        await _removeChapterLocked(key);
      }
      for (final key in _images.keys.toList()) {
        await _removeImageLocked(key);
      }
      await _writeIndexNow();
      _notify();
    });
  }

  static List<String> extractImageUrls(String content) {
    final urls = <String>[];
    final seen = <String>{};
    for (final match in _imageMarkerPattern.allMatches(content)) {
      final url = match.group(1)?.trim() ?? '';
      if (url.isNotEmpty && seen.add(url)) {
        urls.add(url);
      }
    }
    return List.unmodifiable(urls);
  }

  void _scheduleTouchSave() {
    if (_disposed) return;
    _dirty = true;
    _touchSaveTimer ??= Timer(const Duration(milliseconds: 800), () {
      _touchSaveTimer = null;
      if (_dirty) {
        unawaited(
          _bestEffortSerial(() async {
            if (_dirty) await _writeIndexNow();
          }),
        );
      }
    });
  }

  Future<void> _reconcileAndEvictLocked() async {
    final nowMs = _nowMs();

    // 1. Details: expire unpinned > TTL, then enforce maxDetailEntries & maxDetailBytes.
    for (final entry in _details.entries.toList()) {
      if (_isDetailExpired(entry.value, nowMs)) {
        await _removeDetailLocked(entry.key);
      }
    }
    var detailTotal = _details.values.fold<int>(0, (s, e) => s + e.bytes);
    if (_details.length > maxDetailEntries || detailTotal > maxDetailBytes) {
      final candidates = _details.entries.toList()
        ..sort((a, b) {
          final pinA = isBookPinned(a.value.bookId) ? 1 : 0;
          final pinB = isBookPinned(b.value.bookId) ? 1 : 0;
          if (pinA != pinB) return pinA.compareTo(pinB);
          return a.value.lastAccessedAtMs.compareTo(b.value.lastAccessedAtMs);
        });
      for (final candidate in candidates) {
        if (_details.length <= maxDetailEntries &&
            detailTotal <= maxDetailBytes) {
          break;
        }
        detailTotal -= candidate.value.bytes;
        await _removeDetailLocked(candidate.key);
      }
    }

    // 2. Chapters: expire TTL, then enforce maxChapterBytes (unpinned/out-of-window first).
    for (final entry in _chapters.entries.toList()) {
      if (_isChapterExpired(entry.value, nowMs)) {
        await _removeChapterLocked(entry.key);
      }
    }
    var chapterTotal = _chapters.values.fold<int>(0, (s, e) => s + e.bytes);
    if (chapterTotal > maxChapterBytes) {
      final candidates = _chapters.entries.toList()
        ..sort((a, b) {
          final protA = _isProtectedChapter(a.value) ? 1 : 0;
          final protB = _isProtectedChapter(b.value) ? 1 : 0;
          if (protA != protB) return protA.compareTo(protB);
          return a.value.lastAccessedAtMs.compareTo(b.value.lastAccessedAtMs);
        });
      for (final candidate in candidates) {
        if (chapterTotal <= maxChapterBytes) break;
        chapterTotal -= candidate.value.bytes;
        await _removeChapterLocked(candidate.key);
      }
    }

    // 3. Images: expire TTL, then enforce _maxImageBytes (unprotected first).
    final protectedImages = _protectedImageKeys();
    for (final entry in _images.entries.toList()) {
      if (_isImageExpired(entry.value, protectedImages, nowMs)) {
        await _removeImageLocked(entry.key);
      }
    }
    var imageTotal = _images.values.fold<int>(0, (s, e) => s + e.bytes);
    if (imageTotal > _maxImageBytes) {
      final candidates = _images.entries.toList()
        ..sort((a, b) {
          final protA =
              protectedImages.contains(
                    '${a.value.source}|${a.value.scope}|${a.value.url}',
                  )
                  ? 1
                  : 0;
          final protB =
              protectedImages.contains(
                    '${b.value.source}|${b.value.scope}|${b.value.url}',
                  )
                  ? 1
                  : 0;
          if (protA != protB) return protA.compareTo(protB);
          return a.value.lastAccessedAtMs.compareTo(b.value.lastAccessedAtMs);
        });
      for (final candidate in candidates) {
        if (imageTotal <= _maxImageBytes) break;
        imageTotal -= candidate.value.bytes;
        await _removeImageLocked(candidate.key);
      }
    }
  }

  Future<void> _cleanupOrphanFilesLocked() async {
    await _cleanupDirOrphans(
      _detailsDir!,
      _details.values.map((e) => e.file).toSet(),
    );
    await _cleanupDirOrphans(
      _chaptersDir!,
      _chapters.values.map((e) => e.file).toSet(),
    );
    await _cleanupDirOrphans(
      _imagesDir!,
      _images.values.map((e) => e.file).toSet(),
    );
  }

  Future<void> _cleanupDirOrphans(String dirPath, Set<String> activeNames) async {
    try {
      final dir = Directory(dirPath);
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.lastWhere(
          (segment) => segment.isNotEmpty,
          orElse: () => '',
        );
        if (name.endsWith('.tmp') || !activeNames.contains(name)) {
          await _deleteFile(entity);
        }
      }
    } catch (_) {
      // Optional orphan cleanup never fails startup.
    }
  }

  Future<bool> _removeDetailLocked(String key) async {
    final removed = _details.remove(key);
    if (removed == null) return false;
    await _deleteFile(File('$_detailsDir${Platform.pathSeparator}${removed.file}'));
    return true;
  }

  Future<bool> _removeChapterLocked(String key) async {
    final removed = _chapters.remove(key);
    if (removed == null) return false;
    await _deleteFile(
      File('$_chaptersDir${Platform.pathSeparator}${removed.file}'),
    );
    return true;
  }

  Future<bool> _removeImageLocked(String key) async {
    final removed = _images.remove(key);
    if (removed == null) return false;
    await _deleteFile(File('$_imagesDir${Platform.pathSeparator}${removed.file}'));
    return true;
  }

  Future<void> _deleteFile(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<void> _writeFileAtomically(File target, List<int> bytes) async {
    final temp = File('${target.path}.${++_writeSeq}.tmp');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      try {
        await temp.rename(target.path);
      } catch (_) {
        await target.writeAsBytes(bytes, flush: true);
        await _deleteFile(temp);
      }
    } catch (_) {
      await _deleteFile(temp);
      rethrow;
    }
  }

  Future<void> _loadIndex() async {
    final file = _indexFile;
    if (file == null || !await file.exists()) return;
    try {
      if (await file.length() > 16 * 1024 * 1024) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map || decoded['schema'] != 1) return;
      final maxImg = decoded['maxImageBytes'];
      if (maxImg is int && maxImg > 0) _maxImageBytes = maxImg;
      final pinned = decoded['pinnedShelfBooks'];
      if (pinned is List) {
        for (final item in pinned) {
          if (item is String && item.isNotEmpty) _pinnedShelfBooks.add(item);
        }
      }
      final recent = decoded['recentBooks'];
      if (recent is List) {
        for (final item in recent) {
          if (item is String &&
              item.isNotEmpty &&
              !_recentBooks.contains(item) &&
              _recentBooks.length < maxRecentBooks) {
            _recentBooks.add(item);
          }
        }
      }
      final windows = decoded['windows'];
      if (windows is Map) {
        for (final entry in windows.entries) {
          if (entry.key is String && entry.value is List) {
            _windows[entry.key as String] = [
              for (final cid in entry.value as List)
                if (cid is String && cid.isNotEmpty) cid,
            ].take(12).toList();
          }
        }
      }
      final details = decoded['details'];
      if (details is Map) {
        for (final entry in details.entries) {
          if (entry.key is String && entry.value is Map) {
            final meta = _DetailMeta.fromJson(
              Map<String, dynamic>.from(entry.value as Map),
            );
            if (meta != null) _details[entry.key as String] = meta;
          }
        }
      }
      final chapters = decoded['chapters'];
      if (chapters is Map) {
        for (final entry in chapters.entries) {
          if (entry.key is String && entry.value is Map) {
            final meta = _ChapterMeta.fromJson(
              Map<String, dynamic>.from(entry.value as Map),
            );
            if (meta != null) _chapters[entry.key as String] = meta;
          }
        }
      }
      final images = decoded['images'];
      if (images is Map) {
        for (final entry in images.entries) {
          if (entry.key is String && entry.value is Map) {
            final meta = _ImageMeta.fromJson(
              Map<String, dynamic>.from(entry.value as Map),
            );
            if (meta != null) _images[entry.key as String] = meta;
          }
        }
      }
    } catch (_) {
      _clearMemoryIndex();
    }
  }

  static List<int> _encodeIndex(Map<String, Object> index) =>
      JsonUtf8Encoder().convert(index);

  Future<void> _writeIndexNow() async {
    final file = _indexFile;
    if (file == null) return;
    _dirty = false;
    // The encoder invokes each metadata object's toJson. Send only index
    // metadata, never the store, its listeners, or the image buffers.
    final index = <String, Object>{
      'schema': 1,
      'maxImageBytes': _maxImageBytes,
      'pinnedShelfBooks': _pinnedShelfBooks.toList(),
      'recentBooks': _recentBooks,
      'windows': _windows,
      'details': _details,
      'chapters': _chapters,
      'images': _images,
    };
    // Small indices cost less to write inline than to start an isolate.
    final count = _details.length + _chapters.length + _images.length;
    final bytes =
        count < 256
            ? _encodeIndex(index)
            : await compute(
              _encodeIndex,
              index,
              debugLabel: 'Source cache index',
            );
    await _writeFileAtomically(file, bytes);
  }

  static Map<String, Object?> _encodeDetail(SourceBookDetail detail) {
    final info = detail.info;
    return {
      'v': 1,
      'info': {
        'title': info.title,
        'author': info.author,
        'status': info.status,
        'finUpdate': info.finUpdate,
        'imgUrl': info.imgUrl,
        'introduce': info.introduce,
        'tags': info.tags,
        'heat': info.heat,
        'trending': info.trending,
        'isAnimated': info.isAnimated,
      },
      'volumes': [
        for (final volume in detail.volumes)
          {
            'id': volume.id,
            'title': volume.title,
            'chapters': [
              for (final chapter in volume.chapters)
                {
                  'title': chapter.title,
                  'url': chapter.url,
                  'cid': chapter.cid,
                  'aid': chapter.aid,
                },
            ],
          },
      ],
    };
  }

  static SourceBookDetail _decodeDetail(Map<String, dynamic> map) {
    if (map['v'] != 1 || map['info'] is! Map || map['volumes'] is! List) {
      throw const FormatException('invalid detail json');
    }
    final infoMap = Map<String, dynamic>.from(map['info'] as Map);
    final info = NovelInfo(
      title: infoMap['title'] as String,
      author: infoMap['author'] as String? ?? '',
      status: infoMap['status'] as String? ?? '',
      finUpdate: infoMap['finUpdate'] as String? ?? '',
      imgUrl: infoMap['imgUrl'] as String? ?? '',
      introduce: infoMap['introduce'] as String? ?? '',
      tags: [
        for (final tag in (infoMap['tags'] as List? ?? const []))
          if (tag is String) tag,
      ],
      heat: infoMap['heat'] as String? ?? '',
      trending: infoMap['trending'] as String? ?? '',
      isAnimated: infoMap['isAnimated'] as bool? ?? false,
    );
    final volumes = <Volume>[];
    for (final rawVolume in map['volumes'] as List) {
      final vMap = Map<String, dynamic>.from(rawVolume as Map);
      final chapters = <Chapter>[];
      for (final rawChapter in (vMap['chapters'] as List? ?? const [])) {
        final cMap = Map<String, dynamic>.from(rawChapter as Map);
        chapters.add(
          Chapter(
            title: cMap['title'] as String? ?? '',
            url: cMap['url'] as String? ?? '',
            cid: cMap['cid'] as String,
            aid: cMap['aid'] as String,
          ),
        );
      }
      volumes.add(
        Volume(
          id: vMap['id'] as String? ?? '',
          title: vMap['title'] as String? ?? '',
          chapters: chapters,
        ),
      );
    }
    return SourceBookDetail(info, volumes);
  }
}

bool _isSafeCacheFileName(String name) =>
    name.isNotEmpty &&
    name != '.' &&
    name != '..' &&
    !name.contains('/') &&
    !name.contains('\\') &&
    !name.contains(':') &&
    !name.contains('..') &&
    !RegExp(r'[\x00-\x1f\x7f]').hasMatch(name);

class _DetailMeta {
  _DetailMeta({
    required this.file,
    required this.source,
    required this.scope,
    required this.bookId,
    required this.coverUrl,
    required this.bytes,
    required this.cachedAtMs,
    required this.lastAccessedAtMs,
  });

  final String file;
  final String source;
  final String scope;
  final String bookId;
  final String coverUrl;
  final int bytes;
  final int cachedAtMs;
  int lastAccessedAtMs;

  Map<String, Object?> toJson() => {
    'file': file,
    'source': source,
    'scope': scope,
    'bookId': bookId,
    'coverUrl': coverUrl,
    'bytes': bytes,
    'cachedAtMs': cachedAtMs,
    'lastAccessedAtMs': lastAccessedAtMs,
  };

  static _DetailMeta? fromJson(Map<String, dynamic> map) {
    final file = map['file'];
    final source = map['source'];
    final scope = map['scope'];
    final bookId = map['bookId'];
    final bytes = map['bytes'];
    final cachedAtMs = map['cachedAtMs'];
    final lastAccessedAtMs = map['lastAccessedAtMs'];
    if (file is! String ||
        !_isSafeCacheFileName(file) ||
        source is! String ||
        scope is! String ||
        bookId is! String ||
        bytes is! int ||
        bytes < 0 ||
        cachedAtMs is! int ||
        lastAccessedAtMs is! int) {
      return null;
    }
    return _DetailMeta(
      file: file,
      source: source,
      scope: scope,
      bookId: bookId,
      coverUrl: map['coverUrl'] is String ? map['coverUrl'] as String : '',
      bytes: bytes,
      cachedAtMs: cachedAtMs,
      lastAccessedAtMs: lastAccessedAtMs,
    );
  }
}

class _ChapterMeta {
  _ChapterMeta({
    required this.file,
    required this.source,
    required this.scope,
    required this.bookId,
    required this.chapterId,
    required this.bytes,
    required this.cachedAtMs,
    required this.lastAccessedAtMs,
    required this.imageUrls,
  });

  final String file;
  final String source;
  final String scope;
  final String bookId;
  final String chapterId;
  final int bytes;
  final int cachedAtMs;
  int lastAccessedAtMs;
  final List<String> imageUrls;

  Map<String, Object?> toJson() => {
    'file': file,
    'source': source,
    'scope': scope,
    'bookId': bookId,
    'chapterId': chapterId,
    'bytes': bytes,
    'cachedAtMs': cachedAtMs,
    'lastAccessedAtMs': lastAccessedAtMs,
    'imageUrls': imageUrls,
  };

  static _ChapterMeta? fromJson(Map<String, dynamic> map) {
    final file = map['file'];
    final source = map['source'];
    final scope = map['scope'];
    final bookId = map['bookId'];
    final chapterId = map['chapterId'];
    final bytes = map['bytes'];
    final cachedAtMs = map['cachedAtMs'];
    final lastAccessedAtMs = map['lastAccessedAtMs'];
    if (file is! String ||
        !_isSafeCacheFileName(file) ||
        source is! String ||
        scope is! String ||
        bookId is! String ||
        chapterId is! String ||
        bytes is! int ||
        bytes < 0 ||
        cachedAtMs is! int ||
        lastAccessedAtMs is! int) {
      return null;
    }
    return _ChapterMeta(
      file: file,
      source: source,
      scope: scope,
      bookId: bookId,
      chapterId: chapterId,
      bytes: bytes,
      cachedAtMs: cachedAtMs,
      lastAccessedAtMs: lastAccessedAtMs,
      imageUrls: [
        if (map['imageUrls'] is List)
          for (final url in map['imageUrls'] as List)
            if (url is String && url.isNotEmpty) url,
      ],
    );
  }
}

class _ImageMeta {
  _ImageMeta({
    required this.file,
    required this.source,
    required this.scope,
    required this.url,
    required this.bytes,
    required this.cachedAtMs,
    required this.lastAccessedAtMs,
  });

  final String file;
  final String source;
  final String scope;
  final String url;
  final int bytes;
  final int cachedAtMs;
  int lastAccessedAtMs;

  Map<String, Object?> toJson() => {
    'file': file,
    'source': source,
    'scope': scope,
    'url': url,
    'bytes': bytes,
    'cachedAtMs': cachedAtMs,
    'lastAccessedAtMs': lastAccessedAtMs,
  };

  static _ImageMeta? fromJson(Map<String, dynamic> map) {
    final file = map['file'];
    final source = map['source'];
    final scope = map['scope'];
    final url = map['url'];
    final bytes = map['bytes'];
    final cachedAtMs = map['cachedAtMs'];
    final lastAccessedAtMs = map['lastAccessedAtMs'];
    if (file is! String ||
        !_isSafeCacheFileName(file) ||
        source is! String ||
        scope is! String ||
        url is! String ||
        bytes is! int ||
        bytes < 0 ||
        cachedAtMs is! int ||
        lastAccessedAtMs is! int) {
      return null;
    }
    return _ImageMeta(
      file: file,
      source: source,
      scope: scope,
      url: url,
      bytes: bytes,
      cachedAtMs: cachedAtMs,
      lastAccessedAtMs: lastAccessedAtMs,
    );
  }
}
