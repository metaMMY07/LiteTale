import 'package:wild/comics/comics.dart';
import 'venera_comic_api.dart';
import 'venera_runtime.dart';

class VeneraAccountService extends ComicAccountService {
  VeneraAccountService({
    required this.runtime,
    required this.api,
    required super.config,
    required super.transport,
    super.verification,
  }) : super(store: MemoryComicAccountStore()) {
    runtime.accountGeneration = () => generation;
  }
  final VeneraRuntime runtime;
  final VeneraComicApi api;
  int _generation = 0;
  @override
  bool get isLoggedIn => runtime.data['__logged'] == true;
  @override
  int get generation => _generation + runtime.settingsRevision;
  @override
  ComicAccount? get account =>
      !isLoggedIn
          ? null
          : ComicAccount(
            site: config.site,
            token: '',
            username:
                '${runtime.data['__username'] ?? config.site.displayName}',
          );
  @override
  Future<ComicAccount?> ensureLoaded() async => account;
  @override
  Future<ComicAccount> loginWithPassword({
    required String username,
    required String password,
  }) async {
    if (username.trim().isEmpty || password.isEmpty) {
      throw const ComicException('请输入账号和密码');
    }
    final result = await runtime.call('account.login', [username, password]);
    if (result == false || (result is Map && result['success'] == false)) {
      throw const ComicException('登录失败，请检查账号或密码');
    }
    await runtime.setLoggedIn(true, username: username);
    _generation++;
    api.clearSourceState();
    transport.sessionAuthority?.invalidateSource(config.site.id);
    verification?.cancelAll();
    return account!;
  }

  @override
  Future<void> logout() async {
    await runtime.call('account.logout');
    await runtime.setLoggedIn(false);
    _generation++;
    api.clearSourceState();
    transport.sessionAuthority?.invalidateSource(config.site.id);
    verification?.cancelAll();
  }

  @override
  Future<ComicAccount> acceptWebToken({
    required String token,
    String username = '',
    String userId = '',
    String nickname = '',
    String avatar = '',
  }) async => throw const ComicException('此漫画源请使用自己的账号登录接口');
  @override
  Future<ComicAccount> validateToken(String token) async =>
      throw const ComicException('此漫画源不使用拷贝漫画令牌');
  @override
  Future<ComicRemoteShelfPage> remoteShelf({
    int page = 0,
    int pageSize = 20,
  }) async {
    if (!isLoggedIn) throw const ComicException('请先登录此漫画源账号');
    final raw = await runtime.call('favorites.loadComics', [page + 1, null]);
    final comics =
        ((raw as Map)['comics'] as List? ?? [])
            .whereType<Map>()
            .map(api.summary)
            .toList();
    final max = (raw['maxPage'] as num?)?.toInt() ?? page + 1;
    return ComicRemoteShelfPage(items: comics, total: max * pageSize);
  }

  @override
  Future<void> setRemoteBookmark(
    ComicSummary comic, {
    required bool saved,
  }) async {
    if (!isLoggedIn) throw const ComicException('请先登录此漫画源账号');
    await runtime.call('favorites.addOrDelFavorite', [
      comic.pathWord,
      null,
      saved,
    ]);
  }
}
