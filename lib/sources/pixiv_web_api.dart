import 'dart:async';
import 'dart:convert';

import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/source_access.dart';

/// The official website JSON protocol used by the supplied Pixiv bundle.
/// Browser credentials are injected only by the transport's exact source scope.
class PixivWebApi {
  PixivWebApi({
    required this.transport,
    required this.sourceId,
    required this.sourceRevision,
  });
  final ComicHttpTransport transport;
  final String sourceId;
  final int Function() sourceRevision;
  SourceAccessIssue? lastAccessIssue;
  static const headers = {
    'User-Agent': 'Mozilla/5.0',
    'Referer': 'https://www.pixiv.net/',
    'Accept': 'application/json',
  };

  Future<dynamic> read(
    String path, {
    Map<String, String> query = const {},
    SourceAccessResource resource = SourceAccessResource.other,
    Uri? verificationPage,
  }) async {
    final uri = Uri(
      scheme: 'https',
      host: 'www.pixiv.net',
      path: '/ajax/$path',
      queryParameters: {'lang': 'zh', ...query},
    );
    final page = verificationPage ?? Uri.parse('https://www.pixiv.net/');
    SourceAccessIssue issue(
      SourceAccessKind kind,
      String message, {
      int? status,
    }) => SourceAccessIssue(
      kind: kind,
      sourceId: sourceId,
      sourceRevision: sourceRevision(),
      resource: resource,
      target: uri,
      verificationUri: page,
      statusCode: status,
      allowedOrigins: [Uri.parse('https://www.pixiv.net')],
      expectedContent: SourceExpectedContent.json,
      requestHeaders: headers,
      message: message,
    );
    try {
      final response = await transport.get(uri, headers: headers);
      final access = SourceAccessClassifier.classify(
        statusCode: response.statusCode,
        headers: response.headers,
        resource: resource,
        target: uri,
        verificationUri: page,
        body: response.bytes,
        sourceId: sourceId,
        sourceRevision: sourceRevision(),
        expectJson: true,
      );
      if (access != null) {
        throw SourceAccessException(
          access.copyWith(
            expectedContent: SourceExpectedContent.json,
            allowedOrigins: [Uri.parse('https://www.pixiv.net')],
            requestHeaders: headers,
          ),
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw SourceAccessException(
          issue(
            SourceAccessKind.network,
            'Pixiv 请求失败（HTTP ${response.statusCode}）',
            status: response.statusCode,
          ),
        );
      }
      dynamic value;
      try {
        value = jsonDecode(response.text);
      } on FormatException {
        throw SourceAccessException(
          issue(SourceAccessKind.unexpectedContent, 'Pixiv 未返回有效数据，请重试或验证原站。'),
        );
      }
      if (value is! Map || value['error'] != false || value['body'] == null) {
        final message = value is Map ? '${value['message'] ?? ''}' : '';
        final login = RegExp(
          r'login|log in|ログイン|登录|登入|permission|閲覧',
          caseSensitive: false,
        ).hasMatch(message);
        throw SourceAccessException(
          issue(
            login
                ? SourceAccessKind.loginRequired
                : SourceAccessKind.unexpectedContent,
            message.isEmpty ? 'Pixiv 没有返回作品内容。' : message,
          ),
        );
      }
      lastAccessIssue = null;
      return value['body'];
    } on TimeoutException {
      lastAccessIssue = issue(SourceAccessKind.network, 'Pixiv 连接超时，请检查网络后重试。');
      throw SourceAccessException(lastAccessIssue!);
    } on ComicHttpException {
      lastAccessIssue = issue(SourceAccessKind.network, '无法连接 Pixiv，请检查网络后重试。');
      throw SourceAccessException(lastAccessIssue!);
    } on SourceAccessException catch (error) {
      lastAccessIssue = error.issue;
      rethrow;
    }
  }
}
