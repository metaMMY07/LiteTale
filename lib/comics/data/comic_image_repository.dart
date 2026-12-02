import 'dart:typed_data';

import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/read_result_cache.dart';
import 'package:wild/services/source_access.dart';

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
  }) : _cache = ReadResultCache<String, ComicImageBytes>(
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
  final ReadResultCache<String, ComicImageBytes> _cache;

  int get _accountGeneration => accountGeneration?.call() ?? 0;

  Future<ComicImageBytes> load(ComicImage page, {bool forceRefresh = false}) {
    if (forceRefresh) _cache.invalidate(page.cacheKey);
    if (!forceRefresh) {
      final cached = _cache.peek(page.cacheKey);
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
    return _cache.getOrLoad(
      page.cacheKey,
      () => _load(page, allowRefresh: true),
    );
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
  _fetch(ComicImage page) async {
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
    final response = await transport.get(
      uri,
      headers: page.headers,
      requestMaxBytes: maxBytes,
    );
    final access = SourceAccessClassifier.classify(
      statusCode: response.statusCode,
      headers: response.headers,
      resource: SourceAccessResource.image,
      target: response.finalUri,
      verificationUri: Uri.parse(
        '${config.webBase}/h5/details/comic/${Uri.encodeComponent(page.comicId)}',
      ),
      body: response.bytes,
      sourceId: config.site.id,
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
    final mime = _imageMime(response.bytes);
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

  void invalidate(ComicImage page) => _cache.invalidate(page.cacheKey);

  void clear() => _cache.clear();

  static String? _imageMime(Uint8List bytes) {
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
