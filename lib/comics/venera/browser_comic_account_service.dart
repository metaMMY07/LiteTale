import 'package:wild/comics/comics.dart';

/// Browser-authenticated sources never inherit COPY's password/token routes.
class BrowserComicAccountService extends ComicAccountService {
  BrowserComicAccountService({
    required super.config,
    required super.transport,
    super.verification,
  }) : super(store: MemoryComicAccountStore());
  Never _browserOnly() => throw const ComicException('此来源请在原站验证页面登录');
  @override
  Future<ComicAccount> loginWithPassword({
    required String username,
    required String password,
  }) async => _browserOnly();
  @override
  Future<ComicAccount> acceptWebToken({
    required String token,
    String userId = '',
    String username = '',
    String nickname = '',
    String avatar = '',
  }) async => _browserOnly();
  @override
  Future<ComicAccount> validateToken(String token) async => _browserOnly();
  @override
  Future<ComicRemoteShelfPage> remoteShelf({
    int page = 0,
    int pageSize = 20,
  }) async => _browserOnly();
  @override
  Future<void> setRemoteBookmark(
    ComicSummary comic, {
    required bool saved,
  }) async => _browserOnly();
}
