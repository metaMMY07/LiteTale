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

/// A saved reading location. This is separate from whole-comic shelf favorites.
class ComicPageBookmark {
  const ComicPageBookmark({required this.location, required this.createdAt});

  final ComicProgress location;
  final DateTime createdAt;

  String get key => pageKey(
    location.site,
    location.comicId,
    location.chapterId,
    location.pageIndex,
  );

  static String pageKey(
    ComicSite site,
    String comicId,
    String chapterId,
    int page,
  ) => jsonEncode([site.name, comicId, chapterId, page]);

  Map<String, dynamic> toJson() => {
    'location': location.toJson(),
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  factory ComicPageBookmark.fromJson(Map<String, dynamic> json) =>
      ComicPageBookmark(
        location: ComicProgress.fromJson(
          Map<String, dynamic>.from(json['location'] as Map),
        ),
        createdAt:
            DateTime.tryParse(json['created_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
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
  static int _tempSeq = 0;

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
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.${_tempSeq++}.tmp',
    );
    var deletedExisting = false;
    try {
      await temporary.writeAsString(value, flush: true);
      try {
        await temporary.rename(file.path);
      } on FileSystemException {
        if (await file.exists()) {
          await file.delete();
          deletedExisting = true;
        }
        await temporary.rename(file.path);
      }
    } catch (_) {
      if (!deletedExisting) {
        try {
          if (await temporary.exists()) await temporary.delete();
        } catch (_) {}
      }
      rethrow;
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
  final _pageBookmarks = <String, ComicPageBookmark>{};
  Future<void>? _queue;
  Future<void>? _loading;
  bool _loaded = false;
  Object? _loadError;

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

  ComicPageBookmark? pageBookmarkFor(
    ComicSite site,
    String comicId,
    String chapterId,
    int pageIndex,
  ) =>
      _pageBookmarks[ComicPageBookmark.pageKey(
        site,
        comicId,
        chapterId,
        pageIndex,
      )];

  List<ComicPageBookmark> pageBookmarksFor(ComicSite site, String comicId) =>
      List.unmodifiable(
        _pageBookmarks.values
            .where(
              (mark) =>
                  mark.location.site == site &&
                  mark.location.comicId == comicId,
            )
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    if (_loadError != null) return Future<void>.error(_loadError!);
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final raw = await _store.read();
      if (raw != null && raw.trim().isNotEmpty) {
        try {
          final data = jsonDecode(raw);
          if (data is! Map) {
            throw const FormatException('library root is not an object');
          }
          final parsedBookmarks = <String, ComicBookmark>{};
          final bookmarks = data['bookmarks'];
          if (bookmarks is Map) {
            for (final entry in bookmarks.entries) {
              final value = entry.value;
              if (value is Map) {
                final bookmark = ComicBookmark.fromJson(
                  Map<String, dynamic>.from(value),
                );
                parsedBookmarks[entry.key.toString()] = bookmark;
              }
            }
          }
          final parsedHistory = <String, ComicProgress>{};
          final history = data['history'];
          if (history is Map) {
            for (final entry in history.entries) {
              final value = entry.value;
              if (value is Map) {
                final progress = ComicProgress.fromJson(
                  Map<String, dynamic>.from(value),
                );
                if (progress.comicId.isNotEmpty) {
                  parsedHistory[progress.comicId] = progress;
                }
              }
            }
          }
          final parsedPageBookmarks = <String, ComicPageBookmark>{};
          final pageBookmarks = data['page_bookmarks'];
          if (pageBookmarks is Map) {
            for (final value in pageBookmarks.values) {
              if (value is! Map || value['location'] is! Map) continue;
              final bookmark = ComicPageBookmark.fromJson(
                Map<String, dynamic>.from(value),
              );
              final loc = bookmark.location;
              if (loc.comicId.isEmpty ||
                  loc.chapterId.isEmpty ||
                  loc.pageIndex < 0 ||
                  (loc.pageCount > 0 && loc.pageIndex >= loc.pageCount)) {
                continue;
              }
              parsedPageBookmarks[bookmark.key] = bookmark;
            }
          }
          _bookmarks
            ..clear()
            ..addAll(parsedBookmarks);
          _history
            ..clear()
            ..addAll(parsedHistory);
          _pageBookmarks
            ..clear()
            ..addAll(parsedPageBookmarks);
        } catch (error) {
          throw ComicException(
            '本机漫画书架数据无法读取，未覆盖原文件。',
            kind: ComicFailureKind.storage,
            cause: error,
          );
        }
      }
      _loaded = true;
    } catch (error) {
      _loadError = error;
      rethrow;
    } finally {
      _loading = null;
    }
  }

  Future<void> _mutate(Future<void> Function() action) {
    final previous = _queue;
    final next =
        previous == null
            ? Future<void>.sync(() async {
              await ensureLoaded();
              await action();
            })
            : previous.then((_) => ensureLoaded()).then((_) => action());
    late final Future<void> tail;
    tail = next.catchError((Object _) {}).whenComplete(() {
      if (identical(_queue, tail)) _queue = null;
    });
    _queue = tail;
    return next;
  }

  Future<void> _persist() => _store.write(
    jsonEncode({
      'version': 2,
      'bookmarks': {
        for (final entry in _bookmarks.entries) entry.key: entry.value.toJson(),
      },
      'history': {
        for (final entry in _history.entries) entry.key: entry.value.toJson(),
      },
      'page_bookmarks': {
        for (final entry in _pageBookmarks.entries)
          entry.key: entry.value.toJson(),
      },
    }),
  );

  Future<bool> toggleBookmark(ComicSummary comic) async {
    var saved = false;
    await _mutate(() async {
      final previous = _bookmarks[comic.pathWord];
      if (_bookmarks.remove(comic.pathWord) != null) {
        saved = false;
      } else {
        _bookmarks[comic.pathWord] = ComicBookmark(
          comic: comic,
          createdAt: _now(),
        );
        saved = true;
      }
      try {
        await _persist();
      } catch (_) {
        if (previous == null) {
          _bookmarks.remove(comic.pathWord);
        } else {
          _bookmarks[comic.pathWord] = previous;
        }
        rethrow;
      }
    });
    return saved;
  }

  Future<void> saveBookmark(ComicSummary comic) => _mutate(() async {
    final previous = _bookmarks[comic.pathWord];
    _bookmarks[comic.pathWord] = ComicBookmark(comic: comic, createdAt: _now());
    try {
      await _persist();
    } catch (_) {
      if (previous == null) {
        _bookmarks.remove(comic.pathWord);
      } else {
        _bookmarks[comic.pathWord] = previous;
      }
      rethrow;
    }
  });

  Future<void> removeBookmark(String comicId) => _mutate(() async {
    final previous = _bookmarks.remove(comicId);
    if (previous == null) return;
    try {
      await _persist();
    } catch (_) {
      _bookmarks[comicId] = previous;
      rethrow;
    }
  });

  Future<bool> togglePageBookmark(ComicProgress location) async {
    if (location.comicId.isEmpty ||
        location.chapterId.isEmpty ||
        location.pageIndex < 0 ||
        location.pageCount <= location.pageIndex) {
      throw ArgumentError('书签需要有效章节和页码');
    }
    final key = ComicPageBookmark.pageKey(
      location.site,
      location.comicId,
      location.chapterId,
      location.pageIndex,
    );
    var saved = false;
    await _mutate(() async {
      final previous = _pageBookmarks[key];
      if (previous == null) {
        _pageBookmarks[key] = ComicPageBookmark(
          location: location,
          createdAt: _now(),
        );
        saved = true;
      } else {
        _pageBookmarks.remove(key);
      }
      try {
        await _persist();
      } catch (_) {
        if (previous == null) {
          _pageBookmarks.remove(key);
        } else {
          _pageBookmarks[key] = previous;
        }
        rethrow;
      }
    });
    return saved;
  }

  Future<void> recordProgress(ComicProgress progress) => _mutate(() async {
    if (progress.comicId.isEmpty) return;
    final previous = Map<String, ComicProgress>.from(_history);
    _history[progress.comicId] = progress;
    while (_history.length > 200) {
      final oldest = _history.values.reduce(
        (a, b) => a.updatedAt.isBefore(b.updatedAt) ? a : b,
      );
      _history.remove(oldest.comicId);
    }
    try {
      await _persist();
    } catch (_) {
      _history
        ..clear()
        ..addAll(previous);
      rethrow;
    }
  });

  Future<void> removeHistory(String comicId) => _mutate(() async {
    final previous = _history.remove(comicId);
    if (previous == null) return;
    try {
      await _persist();
    } catch (_) {
      _history[comicId] = previous;
      rethrow;
    }
  });

  Future<void> clearHistory() => _mutate(() async {
    final previous = Map<String, ComicProgress>.from(_history);
    _history.clear();
    try {
      await _persist();
    } catch (_) {
      _history.addAll(previous);
      rethrow;
    }
  });

  Future<void> close() async {
    try {
      final pending = _queue;
      if (pending != null) await pending;
      final loading = _loading;
      if (loading != null) await loading;
    } catch (_) {
      // The caller still owns the object; a failed load must not hang teardown.
    }
  }
}

ComicSite _site(Object? value) {
  final raw = value?.toString();
  return ComicSite.fromName(raw ?? 'copy');
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num && value.isFinite) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
