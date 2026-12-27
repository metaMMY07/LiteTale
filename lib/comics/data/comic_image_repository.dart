import 'dart:typed_data';
import 'dart:async';

import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/read_result_cache.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/services/source_cache_store.dart';
import 'package:wild/services/read_request.dart';

class ComicImageException implements Exception {
  const ComicImageException(this.message, {this.issue, this.cause});
  final String message;
  final SourceAccessIssue? issue;
  final Object? cause;
  @override
  String toString() => message;
}

class ComicImageRepository {
  ComicImageRepository({
    required this.config,
    required this.transport,
    this.refreshPage,
    this.maxBytes = 20 * 1024 * 1024,
    this.accountGeneration,
    this.transform,
    this.loader,
    this.diskCache,
    this.diskScope,
  }) : _lastAccountGeneration = accountGeneration?.call() ?? 0,
       _lastImagesClearEpoch = diskCache?.imagesClearEpoch ?? 0,
       _cache = ReadResultCache<String, ComicImageBytes>(
         maxEntries: 48,
         maxWeight: 48 * 1024 * 1024,
         ttl: const Duration(hours: 2),
         weightOf: (bytes) => bytes.bytes.length,
       );

  final ComicSourceConfig config;
  final ComicHttpTransport transport;

  /// A chapter reload can mint a new signed image URL. It is called only after
  /// the first URL failed, never for every page view.
  final Future<ComicImage> Function(ComicImage page)? refreshPage;
  final int Function()? accountGeneration;
  final int maxBytes;
  final Future<ComicImageBytes> Function(ComicImageBytes value)? transform;
  final Future<ComicImageBytes> Function(ComicImage page)? loader;
  final SourceCacheStore? diskCache;
  final String Function()? diskScope;
  final ReadResultCache<String, ComicImageBytes> _cache;
  final _loads = SharedReadPool<(String, int), ComicImageBytes>();
  final _keyEpochs = <String, int>{};
  final _chapterEpochs = <String, int>{};
  int _cacheEpoch = 0;
  int _refreshSequence = 0;
  int _lastAccountGeneration;
  int _lastImagesClearEpoch;

  int get _accountGeneration => accountGeneration?.call() ?? 0;
  String _cacheKey(ComicImage page) =>
      '${config.revision}|$_accountGeneration|${page.cacheKey}';
  String _chapterKey(String comicId, String chapterId) => '$comicId|$chapterId';
  String get _resolvedDiskScope =>
      diskScope?.call() ?? '${config.sourceRevision}|${config.apiBase}|anon';
  String _diskImageKey(ComicImage page) => SourceCacheStore.comicPageImageKey(
    page.comicId,
    page.chapterId,
    page.index,
  );

  void _bumpEpoch(Map<String, int> epochs, String key, {int cap = 128}) {
    final next = (epochs.remove(key) ?? 0) + 1;
    epochs[key] = next;
    while (epochs.length > cap) {
      epochs.remove(epochs.keys.first);
    }
  }

  void _syncCacheState() {
    final gen = _accountGeneration;
    if (gen != _lastAccountGeneration) {
      _lastAccountGeneration = gen;
      clear();
    }
    final store = diskCache;
    if (store != null && store.imagesClearEpoch != _lastImagesClearEpoch) {
      _lastImagesClearEpoch = store.imagesClearEpoch;
      clear();
    }
  }

  ComicImageBytes? peek(ComicImage page) {
    _syncCacheState();
    final cached = _cache.peek(_cacheKey(page));
    if (cached == null) return null;
    return ComicImageBytes(
      page: cached.page,
      bytes: cached.bytes,
      mimeType: cached.mimeType,
      fromCache: true,
    );
  }

  bool hasCached(ComicImage page) {
    _syncCacheState();
    if (_cache.peek(_cacheKey(page)) != null) return true;
    final store = diskCache;
    if (store != null && store.isInitialized) {
      return store.hasComicImageSync(
        siteId: config.site.id,
        scope: _resolvedDiskScope,
        imageKey: _diskImageKey(page),
      );
    }
    return false;
  }

  Future<ComicImageBytes> load(ComicImage page, {bool forceRefresh = false}) {
    _syncCacheState();
    final key = _cacheKey(page);
    final gen = _accountGeneration;
    final scope = _resolvedDiskScope;
    final diskKey = _diskImageKey(page);
    final store = diskCache;
    if (forceRefresh) {
      _bumpEpoch(_keyEpochs, key);
      _cache.invalidate(key);
      if (store != null && store.isInitialized) {
        unawaited(
          store
              .removeComicImage(
                siteId: config.site.id,
                scope: scope,
                imageKey: diskKey,
              )
              .catchError((_) {}),
        );
      }
    }
    if (!forceRefresh) {
      final cached = _cache.peek(key);
      if (cached != null) {
        return Future<ComicImageBytes>.value(
          ComicImageBytes(
            page: cached.page,
            bytes: cached.bytes,
            mimeType: cached.mimeType,
            fromCache: true,
          ),
        );
      }
    }
    final epoch = _cacheEpoch;
    final keyEpoch = _keyEpochs[key] ?? 0;
    final chapterKey = _chapterKey(page.comicId, page.chapterId);
    final chapterEpoch = _chapterEpochs[chapterKey] ?? 0;
    bool isCacheStillValid() =>
        epoch == _cacheEpoch &&
        keyEpoch == (_keyEpochs[key] ?? 0) &&
        chapterEpoch == (_chapterEpochs[chapterKey] ?? 0);
    // Each physical load owns its cancellation scope. A departing reader must
    // not cancel another reader or a user-requested cache operation.
    return _loads.run((key, forceRefresh ? ++_refreshSequence : 0), () async {
      if (!forceRefresh && store != null && store.isInitialized) {
        final diskBytes = await store.readComicImage(
          siteId: config.site.id,
          scope: scope,
          imageKey: diskKey,
        );
        ReadRequest.current?.check();
        if (diskBytes != null) {
          final mime =
              diskBytes.length <= maxBytes ? imageMime(diskBytes) : null;
          if (mime != null) {
            final value = ComicImageBytes(
              page: page,
              bytes: diskBytes,
              mimeType: mime,
              fromCache: true,
            );
            if (_accountGeneration == gen && isCacheStillValid()) {
              _cache.put(key, value);
            }
            return value;
          }
          await store.removeComicImage(
            siteId: config.site.id,
            scope: scope,
            imageKey: diskKey,
          );
        }
      }
      final value =
          loader == null
              ? await _load(page, allowRefresh: true)
              : await _loadCustom(page);
      if (value.bytes.length > maxBytes || imageMime(value.bytes) == null) {
        throw const ComicImageException('漫画源未返回有效图像或图片过大');
      }
      final result = transform == null ? value : await transform!(value);
      if (result.bytes.length > maxBytes || imageMime(result.bytes) == null) {
        throw const ComicImageException('漫画源未返回有效图像或图片过大');
      }
      ReadRequest.current?.check();
      if (store != null &&
          store.isInitialized &&
          _accountGeneration == gen &&
          _resolvedDiskScope == scope &&
          isCacheStillValid()) {
        await store.writeComicImage(
          siteId: config.site.id,
          scope: scope,
          imageKey: diskKey,
          bytes: result.bytes,
        );
      }
      if (_accountGeneration == gen && isCacheStillValid()) {
        _cache.put(key, result);
      }
      return result;
    });
  }

  Future<ComicImageBytes> _loadCustom(ComicImage page) async {
    Future<ComicImageBytes> fetch(ComicImage candidate) async {
      try {
        return await loader!(candidate);
      } on SourceAccessException catch (e) {
        throw ComicImageException(e.issue.message, issue: e.issue, cause: e);
      }
    }

    try {
      return await fetch(page);
    } on ComicImageException catch (e) {
      if (refreshPage == null ||
          !const {401, 403, 410}.contains(e.issue?.statusCode)) {
        rethrow;
      }
      final refreshed = await refreshPage!(page);
      if (refreshed.url == page.url &&
          refreshed.headers.toString() == page.headers.toString()) {
        rethrow;
      }
      return fetch(refreshed);
    }
  }

  Future<ComicImageBytes> _load(
    ComicImage page, {
    required bool allowRefresh,
  }) async {
    final first = await _fetch(page);
    if (first.error == null) return first.value!;
    final issue = first.issue;
    final expired =
        issue?.statusCode == 401 ||
        issue?.statusCode == 403 ||
        issue?.statusCode == 410 ||
        issue?.kind == SourceAccessKind.unexpectedContent;
    if (allowRefresh && expired && refreshPage != null) {
      final refreshed = await refreshPage!(page);
      if (refreshed.url != page.url ||
          refreshed.headers.toString() != page.headers.toString()) {
        final second = await _fetch(refreshed);
        if (second.error == null) {
          return ComicImageBytes(
            page: refreshed,
            bytes: second.value!.bytes,
            mimeType: second.value!.mimeType,
            fromCache: false,
          );
        }
        throw ComicImageException(
          second.error!.message,
          issue: second.issue,
          cause: second.error,
        );
      }
    }
    throw ComicImageException(
      first.error!.message,
      issue: issue,
      cause: first.error,
    );
  }

  Future<
    ({
      ComicImageBytes? value,
      SourceAccessIssue? issue,
      ComicImageException? error,
    })
  >
  _fetch(ComicImage page, {bool retryTransient = true}) async {
    final uri = Uri.tryParse(page.url);
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      return (
        value: null,
        issue: null,
        error: const ComicImageException('漫画图片地址无效'),
      );
    }
    Future<void> retryDelay() async {
      final request = ReadRequest.current;
      request?.check();
      final delay = Future<void>.delayed(const Duration(milliseconds: 200));
      if (request == null) {
        await delay;
      } else {
        await request.wait(delay);
      }
    }

    late final ComicHttpResponse response;
    try {
      response = await transport.get(
        uri,
        headers: page.headers,
        requestMaxBytes: maxBytes,
        copyImage: config.site == ComicSite.copy,
      );
    } catch (e) {
      if (retryTransient &&
          (e is ComicHttpException || e is TimeoutException)) {
        await retryDelay();
        return _fetch(page, retryTransient: false);
      }
      rethrow;
    }
    // Kira defaults to one image retry after 200ms. Keep this bounded and do
    // not automatically replay access challenges or rate limits.
    if (retryTransient &&
        response.statusCode >= 500 &&
        response.statusCode <= 504) {
      await retryDelay();
      return _fetch(page, retryTransient: false);
    }
    final access = SourceAccessClassifier.classify(
      statusCode: response.statusCode,
      headers: response.headers,
      resource: SourceAccessResource.image,
      target: response.finalUri,
      verificationUri:
          Uri.tryParse(
            config.site == ComicSite.copy
                ? '${config.webBase}/h5/details/comic/${Uri.encodeComponent(page.comicId)}'
                : config.site.id == 'pixiv_manga'
                ? 'https://www.pixiv.net/artworks/${Uri.encodeComponent(page.comicId)}'
                : config.webBase,
          ) ??
          response.finalUri,
      body: response.bytes,
      sourceId: config.site.id,
      sourceRevision: config.sourceRevision,
      expectImage: true,
    );
    if (access != null) {
      final decorated = access.copyWith(
        accountGeneration: _accountGeneration,
        allowedOrigins: [
          config.apiUri,
          config.webUri,
          Uri.parse(response.finalUri.origin),
        ],
        expectedContent: SourceExpectedContent.image,
        requestHeaders: sourceProbeRequestHeaders(page.headers),
      );
      return (
        value: null,
        issue: decorated,
        error: ComicImageException(decorated.message, issue: decorated),
      );
    }
    if (response.statusCode != 200) {
      return (
        value: null,
        issue: null,
        error: ComicImageException('图片加载失败（HTTP ${response.statusCode}）'),
      );
    }
    final mime = imageMime(response.bytes);
    if (mime == null) {
      return (
        value: null,
        issue: null,
        error: const ComicImageException('返回内容不是受支持的图片'),
      );
    }
    return (
      value: ComicImageBytes(
        page: page,
        bytes: Uint8List.fromList(response.bytes),
        mimeType: mime,
        fromCache: false,
      ),
      issue: null,
      error: null,
    );
  }

  void invalidate(ComicImage page) {
    final key = _cacheKey(page);
    _bumpEpoch(_keyEpochs, key);
    _cache.invalidate(key);
    final store = diskCache;
    if (store != null && store.isInitialized) {
      unawaited(
        store
            .removeComicImage(
              siteId: config.site.id,
              scope: _resolvedDiskScope,
              imageKey: _diskImageKey(page),
            )
            .catchError((_) {}),
      );
    }
  }

  Future<void> invalidateChapter(String comicId, String chapterId) async {
    final chapterKey = _chapterKey(comicId, chapterId);
    _bumpEpoch(_chapterEpochs, chapterKey);
    _cache.invalidateWhere(
      (k) => k.contains('|${config.site.name}|$comicId|$chapterId|'),
    );
    final store = diskCache;
    if (store != null && store.isInitialized) {
      await store.removeComicChapterImages(
        siteId: config.site.id,
        scope: _resolvedDiskScope,
        comicId: comicId,
        chapterId: chapterId,
      );
    }
  }

  void clear() {
    _cacheEpoch++;
    _keyEpochs.clear();
    _chapterEpochs.clear();
    _cache.clear();
    _loads.clear();
  }

  static String? imageMime(Uint8List bytes) {
    bool starts(List<int> prefix, [int offset = 0]) {
      if (bytes.length < offset + prefix.length) return false;
      for (var i = 0; i < prefix.length; i++) {
        if (bytes[offset + i] != prefix[i]) return false;
      }
      return true;
    }

    if (starts([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return 'image/png';
    }
    if (starts([0xff, 0xd8, 0xff])) return 'image/jpeg';
    if (starts([0x47, 0x49, 0x46, 0x38])) return 'image/gif';
    if (starts([0x52, 0x49, 0x46, 0x46]) &&
        starts([0x57, 0x45, 0x42, 0x50], 8)) {
      return 'image/webp';
    }
    if (starts([0x42, 0x4d])) return 'image/bmp';
    if (starts([0x66, 0x74, 0x79, 0x70], 4) &&
        (starts([0x61, 0x76, 0x69, 0x66], 8) ||
            starts([0x61, 0x76, 0x69, 0x73], 8))) {
      return 'image/avif';
    }
    return null;
  }
}
