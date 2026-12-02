import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'comic_models.dart';

class ComicProgress {
  const ComicProgress({
    required this.site,
    required this.comicId,
    required this.comicTitle,
    required this.coverUrl,
    required this.chapterId,
    required this.chapterName,
    required this.groupId,
    required this.pageIndex,
    required this.pageCount,
    required this.updatedAt,
    this.isLong = false,
  });

  final ComicSite site;
  final String comicId;
  final String comicTitle;
  final String coverUrl;
  final String chapterId;
  final String chapterName;
  final String groupId;
  final int pageIndex;
  final int pageCount;
  final DateTime updatedAt;
  final bool isLong;

  int get safePageIndex =>
      pageCount <= 0
          ? pageIndex.clamp(0, 999999)
          : pageIndex.clamp(0, pageCount - 1);

  double get fraction =>
      pageCount <= 0 ? 0 : ((safePageIndex + 1) / pageCount).clamp(0.0, 1.0);

  ComicProgress copyWith({
    String? chapterId,
    String? chapterName,
    String? groupId,
    int? pageIndex,
    int? pageCount,
    DateTime? updatedAt,
    bool? isLong,
  }) => ComicProgress(
    site: site,
    comicId: comicId,
    comicTitle: comicTitle,
    coverUrl: coverUrl,
    chapterId: chapterId ?? this.chapterId,
    chapterName: chapterName ?? this.chapterName,
    groupId: groupId ?? this.groupId,
    pageIndex: pageIndex ?? this.pageIndex,
    pageCount: pageCount ?? this.pageCount,
    updatedAt: updatedAt ?? this.updatedAt,
    isLong: isLong ?? this.isLong,
  );

  Map<String, dynamic> toJson() => {
    'site': site.name,
    'comic_id': comicId,
    'comic_title': comicTitle,
    'cover_url': coverUrl,
    'chapter_id': chapterId,
    'chapter_name': chapterName,
    'group_id': groupId,
    'page_index': pageIndex,
    'page_count': pageCount,
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_long': isLong,
  };

  factory ComicProgress.fromJson(Map<String, dynamic> json) => ComicProgress(
    site: _site(json['site']),
    comicId: json['comic_id']?.toString() ?? '',
    comicTitle: json['comic_title']?.toString() ?? '',
    coverUrl: json['cover_url']?.toString() ?? '',
    chapterId: json['chapter_id']?.toString() ?? '',
    chapterName: json['chapter_name']?.toString() ?? '',
    groupId: json['group_id']?.toString() ?? 'default',
    pageIndex: _int(json['page_index']),
    pageCount: _int(json['page_count']),
    updatedAt:
        DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    isLong: json['is_long'] == true,
  );
}

class ComicBookmark {
  const ComicBookmark({required this.comic, required this.createdAt});

  final ComicSummary comic;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'comic': comic.toJson(),
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  factory ComicBookmark.fromJson(Map<String, dynamic> json) => ComicBookmark(
    comic: ComicSummary.fromJson(
      Map<String, dynamic>.from(json['comic'] as Map? ?? const {}),
      site: _site((json['comic'] as Map?)?['site']),
    ),
    createdAt:
        DateTime.tryParse(json['created_at']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );
}

class ComicRemoteShelfPage {
  const ComicRemoteShelfPage({required this.items, required this.total});

  final List<ComicSummary> items;
  final int total;
}

/// The library document is deliberately independent from novels and from the
/// server account. A corrupt document is reported instead of silently erased.
abstract interface class ComicLibraryStore {
  Future<String?> read();
  Future<void> write(String value);
}

class MemoryComicLibraryStore implements ComicLibraryStore {
  MemoryComicLibraryStore([this.value]);
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String next) async => value = next;
}

class FileComicLibraryStore implements ComicLibraryStore {
  FileComicLibraryStore(this.file);

  final File file;

  static Future<FileComicLibraryStore> open() async {
    final directory = await getApplicationSupportDirectory();
    final folder = Directory('${directory.path}/litetale_comics');
    await folder.create(recursive: true);
    return FileComicLibraryStore(File('${folder.path}/library.json'));
  }

  @override
  Future<String?> read() async {
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  @override
  Future<void> write(String value) async {
    await file.parent.create(recursive: true);
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await temporary.writeAsString(value, flush: true);
    try {
      await temporary.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) await file.delete();
      await temporary.rename(file.path);
    }
  }
}

class ComicLibraryService {
  ComicLibraryService(this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final ComicLibraryStore _store;
  final DateTime Function() _now;
  final _bookmarks = <String, ComicBookmark>{};
  final _history = <String, ComicProgress>{};
  Future<void> _queue = Future<void>.value();
  Future<void>? _loading;

  List<ComicBookmark> get bookmarks {
    final result =
        _bookmarks.values.toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(result);
  }

  List<ComicProgress> get history {
    final result =
        _history.values.toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List.unmodifiable(result);
  }

  ComicProgress? get continueReading => history.isEmpty ? null : history.first;

  ComicBookmark? bookmarkFor(String comicId) => _bookmarks[comicId];

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    final raw = await _store.read();
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) {
        throw const FormatException('library root is not an object');
      }
      final bookmarks = data['bookmarks'];
      if (bookmarks is Map) {
        for (final entry in bookmarks.entries) {
          final value = entry.value;
          if (value is Map) {
            final bookmark = ComicBookmark.fromJson(
              Map<String, dynamic>.from(value),
            );
            _bookmarks[entry.key.toString()] = bookmark;
          }
        }
      }
      final history = data['history'];
      if (history is Map) {
        for (final entry in history.entries) {
          final value = entry.value;
          if (value is Map) {
            final progress = ComicProgress.fromJson(
              Map<String, dynamic>.from(value),
            );
            if (progress.comicId.isNotEmpty) {
              _history[progress.comicId] = progress;
            }
          }
        }
      }
    } catch (error) {
      throw ComicException(
        '本机漫画书架数据无法读取，未覆盖原文件。',
        kind: ComicFailureKind.storage,
        cause: error,
      );
    }
  }

  Future<void> _mutate(Future<void> Function() action) {
    final next = _queue.then((_) => ensureLoaded()).then((_) => action());
    _queue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _persist() => _store.write(
    jsonEncode({
      'version': 1,
      'bookmarks': {
        for (final entry in _bookmarks.entries) entry.key: entry.value.toJson(),
      },
      'history': {
        for (final entry in _history.entries) entry.key: entry.value.toJson(),
      },
    }),
  );

  Future<bool> toggleBookmark(ComicSummary comic) async {
    var saved = false;
    await _mutate(() async {
      if (_bookmarks.remove(comic.pathWord) != null) {
        saved = false;
      } else {
        _bookmarks[comic.pathWord] = ComicBookmark(
          comic: comic,
          createdAt: _now(),
        );
        saved = true;
      }
      await _persist();
    });
    return saved;
  }

  Future<void> saveBookmark(ComicSummary comic) => _mutate(() async {
    _bookmarks[comic.pathWord] = ComicBookmark(comic: comic, createdAt: _now());
    await _persist();
  });

  Future<void> removeBookmark(String comicId) => _mutate(() async {
    _bookmarks.remove(comicId);
    await _persist();
  });

  Future<void> recordProgress(ComicProgress progress) => _mutate(() async {
    if (progress.comicId.isEmpty) return;
    _history[progress.comicId] = progress;
    while (_history.length > 200) {
      final oldest = _history.values.reduce(
        (a, b) => a.updatedAt.isBefore(b.updatedAt) ? a : b,
      );
      _history.remove(oldest.comicId);
    }
    await _persist();
  });

  Future<void> removeHistory(String comicId) => _mutate(() async {
    _history.remove(comicId);
    await _persist();
  });

  Future<void> clearHistory() => _mutate(() async {
    _history.clear();
    await _persist();
  });

  Future<void> close() async {
    try {
      await _queue;
      await _loading;
    } catch (_) {
      // The caller still owns the object; a failed load must not hang teardown.
    }
  }
}

ComicSite _site(Object? value) {
  final raw = value?.toString();
  return ComicSite.values.firstWhere(
    (site) => site.name == raw,
    orElse: () => ComicSite.copy,
  );
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
