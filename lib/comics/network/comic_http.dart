import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:wild/services/read_request.dart';
import 'package:wild/services/source_access.dart';

class ComicHttpResponse {
  const ComicHttpResponse({
    required this.statusCode,
    required this.headers,
    required this.bytes,
    required this.finalUri,
  });

  final int statusCode;
  final Map<String, String> headers;
  final Uint8List bytes;
  final Uri finalUri;

  String get text => utf8.decode(bytes, allowMalformed: true);
}

/// Bounded HTTP transport for COPY. Every request uses its own client so
/// cancellation and timeouts close the socket instead of leaking it into the
/// next page read. Account tokens are never injected here; callers decide
/// whether a token belongs to a specific account-only request.
class ComicHttpTransport {
  ComicHttpTransport({
    http.Client Function()? clientFactory,
    this.timeout = const Duration(seconds: 22),
    this.maxBytes = 8 * 1024 * 1024,
    this.sessionAuthority,
    this.sessionScope,
  }) : _clientFactory = clientFactory ?? http.Client.new,
       _usesDefaultClient = clientFactory == null;

  final http.Client Function() _clientFactory;
  final bool _usesDefaultClient;
  static const _iosImages = MethodChannel('litetale/copy_images');
  static const _imageHeaders = {'accept', 'referer', 'user-agent'};
  static int _iosRequestId = 0;
  final Duration timeout;
  final int maxBytes;

  /// Applied only after [SourceSessionAuthority] has a grant for the exact
  /// scope and target origin. Public requests are unchanged when null.
  SourceSessionAuthority? sessionAuthority;
  SourceSessionScope Function()? sessionScope;

  Future<ComicHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const {},
    Duration? requestTimeout,
    int? requestMaxBytes,
    bool copyImage = false,
    bool copyReader = false,
  }) => send(
    'GET',
    uri,
    headers: headers,
    requestTimeout: requestTimeout,
    requestMaxBytes: requestMaxBytes,
    copyImage: copyImage,
    copyReader: copyReader,
  );

  Future<ComicHttpResponse> postForm(
    Uri uri, {
    required Map<String, String> form,
    Map<String, String> headers = const {},
    Duration? requestTimeout,
    int? requestMaxBytes,
  }) => send(
    'POST',
    uri,
    headers: headers,
    body: Uri(queryParameters: form).query,
    requestTimeout: requestTimeout,
    requestMaxBytes: requestMaxBytes,
  );

  Future<ComicHttpResponse> postFormBody(
    Uri uri, {
    required String body,
    Map<String, String> headers = const {},
    Duration? requestTimeout,
    int? requestMaxBytes,
  }) => send(
    'POST',
    uri,
    headers: headers,
    body: body,
    requestTimeout: requestTimeout,
    requestMaxBytes: requestMaxBytes,
  );

  Future<ComicHttpResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    String? body,
    Duration? requestTimeout,
    int? requestMaxBytes,
    bool copyImage = false,
    bool copyReader = false,
  }) async {
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const ComicHttpException('漫画请求地址无效');
    }
    final limit = requestMaxBytes ?? maxBytes;
    if (limit <= 0) {
      throw const ComicHttpException('漫画响应超过大小上限');
    }
    final effectiveHeaders = <String, String>{...headers};
    final scope = sessionScope;
    final authority = sessionAuthority;
    var usedSession = false;
    if (scope != null && authority != null) {
      final session = authority.headersFor(scope(), uri);
      if (session != null) {
        usedSession = true;
        effectiveHeaders.removeWhere(
          (k, _) => k.toLowerCase() == 'user-agent',
        );
        effectiveHeaders['User-Agent'] = session.userAgent;
        if (session.cookieHeader.isNotEmpty) {
          effectiveHeaders.removeWhere((k, _) => k.toLowerCase() == 'cookie');
          effectiveHeaders['Cookie'] = session.cookieHeader;
        }
      }
    }
    // The public app envelope uses an empty token. Never forward a session,
    // account token or cookie to the native reader transport.
    final publicReader =
        copyReader &&
        uri.scheme == 'https' &&
        !effectiveHeaders.entries.any(
          (e) =>
              e.key.toLowerCase() == 'cookie' ||
              (e.key.toLowerCase() == 'authorization' &&
                  e.value.trim() != 'Token'),
        );
    if ((publicReader ||
            (copyImage &&
                effectiveHeaders.keys.every(
                  (key) => _imageHeaders.contains(key.toLowerCase()),
                ))) &&
        method == 'GET' &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        _usesDefaultClient &&
        !usedSession) {
      try {
        return await _getIosPublic(
          publicReader,
          uri,
          effectiveHeaders,
          requestTimeout ?? timeout,
          limit,
        );
      } on MissingPluginException {
        // Keep the regular client usable on older native hosts.
      }
    }
    final request =
        http.Request(method, uri)
          ..followRedirects =
              !usedSession &&
              method == 'GET' &&
              !effectiveHeaders.keys.any(
                (key) => const {
                  'authorization',
                  'cookie',
                }.contains(key.toLowerCase()),
              )
          ..headers.addAll(effectiveHeaders);
    if (body != null) request.body = body;
    final client = _clientFactory();
    final readScope = ReadRequest.current;
    final removeCancel = readScope?.onCancel((_) => client.close());
    try {
      readScope?.check();
      final sending = client.send(request);
      final streamed = await sending.timeout(
        requestTimeout ?? timeout,
        onTimeout: () {
          client.close();
          throw TimeoutException('漫画请求超时', requestTimeout ?? timeout);
        },
      );
      final responseHeaders = <String, String>{
        for (final entry in streamed.headers.entries)
          entry.key.toLowerCase(): entry.value,
      };
      final declaredLength = streamed.contentLength;
      if (declaredLength != null && declaredLength > limit) {
        await streamed.stream.listen(null).cancel();
        throw const ComicHttpException('漫画响应超过大小上限');
      }
      Future<Uint8List> readBody() async {
        final builder = BytesBuilder(copy: false);
        await for (final chunk in streamed.stream) {
          readScope?.check();
          if (builder.length + chunk.length > limit) {
            throw const ComicHttpException('漫画响应超过大小上限');
          }
          builder.add(chunk);
        }
        return builder.takeBytes();
      }

      // Headers arriving do not mean the image/body will finish. Bound the
      // entire body read as well and close its socket on timeout.
      final responseBytes = await readBody().timeout(
        requestTimeout ?? timeout,
        onTimeout: () {
          client.close();
          throw TimeoutException('漫画内容读取超时', requestTimeout ?? timeout);
        },
      );
      readScope?.check();
      return ComicHttpResponse(
        statusCode: streamed.statusCode,
        headers: responseHeaders,
        bytes: responseBytes,
        finalUri: streamed.request?.url ?? uri,
      );
    } on TimeoutException {
      rethrow;
    } on ReadCancelled {
      rethrow;
    } on ComicHttpException {
      rethrow;
    } catch (error) {
      readScope?.check();
      throw ComicHttpException('漫画网络请求失败', cause: error);
    } finally {
      removeCancel?.call();
      client.close();
    }
  }

  Future<ComicHttpResponse> _getIosPublic(
    bool reader,
    Uri uri,
    Map<String, String> headers,
    Duration timeout,
    int limit,
  ) async {
    final scope = ReadRequest.current;
    scope?.check();
    final id = ++_iosRequestId;
    final label = reader ? '漫画阅读' : '漫画图片';
    Future<void> cancel() async {
      try {
        await _iosImages.invokeMethod<void>('cancel', id);
      } on PlatformException {
        // The original load still reports its own error or cancellation.
      } on MissingPluginException {
        // The regular HTTP client handles a missing channel.
      }
    }

    final removeCancel = scope?.onCancel((_) => unawaited(cancel()));
    try {
      final load = _iosImages
          .invokeMapMethod<String, dynamic>(reader ? 'reader' : 'get', {
            'id': id,
            'url': uri.toString(),
            'headers': headers,
            'timeoutMs': timeout.inMilliseconds,
            'maxBytes': limit,
          })
          .timeout(
            timeout,
            onTimeout: () {
              unawaited(cancel());
              throw TimeoutException('$label请求超时', timeout);
            },
          );
      final result = await (scope?.wait(load) ?? load);
      final bytes = result?['bytes'];
      final statusCode = result?['statusCode'];
      if (bytes is! Uint8List || statusCode is! int || bytes.length > limit) {
        throw ComicHttpException('$label响应无效');
      }
      final rawHeaders = result?['headers'];
      final responseHeaders = <String, String>{
        if (rawHeaders is Map)
          for (final entry in rawHeaders.entries)
            entry.key.toString().toLowerCase(): entry.value.toString(),
      };
      final rawUrl = result?['url'];
      final finalUri = rawUrl is String ? Uri.tryParse(rawUrl) : null;
      final safeFinalUri =
          finalUri != null &&
                  const {'http', 'https'}.contains(finalUri.scheme) &&
                  finalUri.hasAuthority &&
                  finalUri.userInfo.isEmpty
              ? finalUri
              : uri;
      return ComicHttpResponse(
        statusCode: statusCode,
        headers: responseHeaders,
        bytes: bytes,
        finalUri: safeFinalUri,
      );
    } on PlatformException catch (error) {
      scope?.check();
      if (error.code == 'response_size') {
        throw const ComicHttpException('漫画响应超过大小上限');
      }
      throw ComicHttpException('$label网络请求失败', cause: error);
    } finally {
      removeCancel?.call();
    }
  }
}

class ComicHttpException implements Exception {
  const ComicHttpException(this.message, {this.cause});
  final String message;
  final Object? cause;
  @override
  String toString() => message;
}
