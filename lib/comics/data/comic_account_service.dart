import 'dart:convert';
import 'dart:math';

import 'package:wild/comics/domain/comic_account.dart';
import 'package:wild/comics/domain/comic_library.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_headers.dart';
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/services/source_access.dart';

class ComicAccountService {
  ComicAccountService({
    required this.config,
    required this.transport,
    required ComicAccountStore store,
    SourceVerificationBroker? verification,
  }) : _store = store,
       _verification = verification;

  final ComicSourceConfig config;
  final ComicHttpTransport transport;
  final ComicAccountStore _store;
  final SourceVerificationBroker? _verification;

  ComicAccount? _account;
  Future<void>? _loaded;
  bool _isLoaded = false;
  int _generation = 0;

  List<Uri> get _allowedOrigins => [config.accountApiUri, config.webUri];

  ComicAccount? get account => _account;
  bool get isLoggedIn => _account?.token.isNotEmpty == true;
  int get generation => _generation;
  SourceVerificationBroker? get verification => _verification;

  Future<ComicAccount?> ensureLoaded() async {
    if (_isLoaded) return _account;
    await (_loaded ??= _load().whenComplete(() => _loaded = null));
    return _account;
  }

  Future<void> _load() async {
    final generation = _generation;
    final stored = await _store.read();
    if (generation != _generation) return;
    _isLoaded = true;
    if (stored == null || stored.token.trim().isEmpty) return;
    _account = stored;
  }

  Future<ComicAccount> loginWithPassword({
    required String username,
    required String password,
  }) async {
    final user = username.trim();
    if (user.isEmpty || password.isEmpty) {
      throw const ComicException('请输入账号和密码。');
    }
    final salt = Random.secure().nextInt(900000) + 100000;
    final encoded = base64Encode(utf8.encode('$password-$salt'));
    final body =
        Uri(
          queryParameters: {
            'username': user,
            'password': encoded,
            'salt': '$salt',
            'platform': '2',
            'version': '2025.12.10',
            'source': 'freeSite',
          },
        ).query;
    final response = await transport.postFormBody(
      Uri.parse('${config.webBase}${config.loginPath}'),
      body: body,
      headers: comicLoginHeaders(config),
    );
    final data = _json(response);
    final code = data?['code'];
    if (response.statusCode == 200 && code == 200) {
      final results = data?['results'];
      if (results is Map) {
        final token = results['token']?.toString().trim() ?? '';
        if (token.isNotEmpty) {
          final profile = await validateToken(token);
          final account = ComicAccount(
            site: config.site,
            token: token,
            userId:
                profile.userId.isNotEmpty
                    ? profile.userId
                    : (results['user_id']?.toString() ?? ''),
            username:
                profile.username.isNotEmpty
                    ? profile.username
                    : (results['username']?.toString() ?? user),
            nickname:
                profile.nickname.isNotEmpty
                    ? profile.nickname
                    : (results['nickname']?.toString() ?? ''),
            avatar:
                profile.avatar.isNotEmpty
                    ? profile.avatar
                    : (results['avatar']?.toString() ?? ''),
          );
          await _commit(account);
          return account;
        }
      }
    }
    final message =
        data?['message']?.toString().trim().isNotEmpty == true
            ? data!['message'].toString().trim()
            : '拷贝漫画登录失败（HTTP ${response.statusCode}）。';
    throw ComicException(message);
  }

  /// The webview login page extracts a candidate token and calls this method.
  /// The candidate is validated by a real account request before it is stored.
  Future<ComicAccount> acceptWebToken({
    required String token,
    String userId = '',
    String username = '',
    String nickname = '',
    String avatar = '',
  }) async {
    final profile = await validateToken(token);
    final account = ComicAccount(
      site: config.site,
      token: token.trim(),
      userId: profile.userId.isNotEmpty ? profile.userId : userId,
      username: profile.username.isNotEmpty ? profile.username : username,
      nickname: profile.nickname.isNotEmpty ? profile.nickname : nickname,
      avatar: profile.avatar.isNotEmpty ? profile.avatar : avatar,
    );
    await _commit(account);
    return account;
  }

  Future<ComicAccount> validateToken(String token) async {
    final candidate = token.trim();
    if (candidate.isEmpty) {
      throw const ComicException(
        '登录凭证为空。',
        kind: ComicFailureKind.accountRequired,
      );
    }
    final response = await transport.get(
      config.accountApiUri
          .resolve('/api/v3/member/info')
          .replace(queryParameters: {'platform': '${config.platform}'}),
      headers: comicAccountHeaders(config, candidate),
      requestMaxBytes: 512 * 1024,
    );
    final data = _json(response);
    if (response.statusCode == 200 && data?['code'] == 200) {
      final results = data?['results'];
      if (results is Map) {
        final map = Map<String, dynamic>.from(results);
        return ComicAccount(
          site: config.site,
          token: candidate,
          userId: (map['user_id'] ?? map['id'] ?? '').toString(),
          username: map['username']?.toString() ?? '',
          nickname: map['nickname']?.toString() ?? '',
          avatar: map['avatar']?.toString() ?? '',
        );
      }
    }
    if (response.statusCode == 401 || data?['code'] == 401) {
      throw SourceAccessException(
        SourceAccessIssue(
          kind: SourceAccessKind.loginRequired,
          sourceId: config.site.id,
          resource: SourceAccessResource.account,
          target: response.finalUri,
          verificationUri: config.webLoginUri,
          statusCode: response.statusCode,
          message: '登录已失效，请重新登录拷贝漫画。',
          accountGeneration: _generation,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
        ),
      );
    }
    if (response.statusCode == 429) {
      final issue =
          SourceAccessClassifier.classify(
            statusCode: 429,
            headers: response.headers,
            resource: SourceAccessResource.account,
            target: response.finalUri,
            verificationUri: config.webLoginUri,
            body: response.bytes,
            sourceId: config.site.id,
            accountGeneration: _generation,
          )!;
      throw SourceAccessException(
        issue.copyWith(
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
        ),
      );
    }
    throw ComicException(data?['message']?.toString() ?? '拷贝漫画账号资料校验失败。');
  }

  Future<void> _commit(ComicAccount account) async {
    await _store.write(account);
    _account = account;
    _isLoaded = true;
    _generation++;
  }

  Future<void> logout() async {
    _account = null;
    _isLoaded = true;
    _generation++;
    await _store.clear();
    _verification?.cancelAll();
  }

  Future<ComicRemoteShelfPage> remoteShelf({
    int page = 0,
    int pageSize = 20,
  }) async {
    final current = await ensureLoaded();
    if (current == null || current.token.isEmpty) {
      throw const ComicException(
        '请先登录拷贝漫画账号。',
        kind: ComicFailureKind.accountRequired,
      );
    }
    final response = await transport.get(
      config.accountApiUri
          .resolve('/api/v3/member/collect/comics')
          .replace(
            queryParameters: {
              'free_type': '1',
              'limit': '$pageSize',
              'offset': '${page * pageSize}',
              'ordering': '-datetime_modifier',
              'platform': '${config.platform}',
            },
          ),
      headers: comicAccountHeaders(config, current.token),
      requestMaxBytes: 4 * 1024 * 1024,
    );
    final data = _json(response);
    if (response.statusCode == 401 || data?['code'] == 401) {
      throw SourceAccessException(
        SourceAccessIssue(
          kind: SourceAccessKind.loginRequired,
          sourceId: config.site.id,
          resource: SourceAccessResource.account,
          target: response.finalUri,
          verificationUri: config.webLoginUri,
          statusCode: response.statusCode,
          accountGeneration: _generation,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
          message: '登录已失效，请重新登录。',
        ),
      );
    }
    final results = data?['results'];
    if (response.statusCode != 200 || data?['code'] != 200 || results is! Map) {
      throw ComicException(data?['message']?.toString() ?? '拷贝漫画远端书架读取失败。');
    }
    final rawList = results['list'];
    final items = <ComicSummary>[];
    if (rawList is List) {
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final comic = raw['comic'];
        if (comic is Map) {
          items.add(
            ComicSummary.fromJson(
              Map<String, dynamic>.from(comic),
              site: config.site,
            ),
          );
        }
      }
    }
    return ComicRemoteShelfPage(
      items: items,
      total: _int(results['total']) ?? items.length,
    );
  }

  /// Only called by an explicit user action. It never runs from discovery,
  /// detail loading, history, or image requests.
  Future<void> setRemoteBookmark(
    ComicSummary comic, {
    required bool saved,
  }) async {
    final current = await ensureLoaded();
    if (current == null || current.token.isEmpty) {
      throw const ComicException(
        '请先登录拷贝漫画账号。',
        kind: ComicFailureKind.accountRequired,
      );
    }
    final response = await transport.postForm(
      config.accountApiUri.resolve('/api/v3/member/collect/comic'),
      form: {'comic_id': comic.pathWord, 'is_collect': saved ? '1' : '0'},
      headers: comicAccountHeaders(config, current.token),
      requestMaxBytes: 512 * 1024,
    );
    final data = _json(response);
    if (response.statusCode == 401 || data?['code'] == 401) {
      throw SourceAccessException(
        SourceAccessIssue(
          kind: SourceAccessKind.loginRequired,
          sourceId: config.site.id,
          resource: SourceAccessResource.account,
          target: response.finalUri,
          verificationUri: config.webLoginUri,
          statusCode: response.statusCode,
          requestMethod: 'POST',
          accountGeneration: _generation,
          allowedOrigins: _allowedOrigins,
          expectedContent: SourceExpectedContent.json,
          message: '登录已失效，请重新登录。',
        ),
      );
    }
    if (response.statusCode != 200 || data?['code'] != 200) {
      throw ComicException(data?['message']?.toString() ?? '拷贝漫画远端收藏操作失败。');
    }
  }

  Map<String, dynamic>? _json(ComicHttpResponse response) {
    try {
      final decoded = jsonDecode(response.text);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }
}

int? _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}
