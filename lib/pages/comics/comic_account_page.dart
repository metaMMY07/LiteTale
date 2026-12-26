import 'dart:async';
import 'dart:convert';

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:wild/comics/comics.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/pages/comics/comic_routes.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_dock_insets.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/comics/comic_cover_card.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/reader_controls.dart';
import 'package:wild/widgets/source_access_recovery.dart';
import 'package:wild/widgets/wenku_webview.dart';

Future<bool> _openCopyWebLogin(
  BuildContext context,
  ComicRepository repo,
) async {
  final route = HorizontalCoverPageRoute<bool>(
    fullscreenDialog: true,
    builder: (_) => ComicWebLoginPage(repository: repo),
  );
  final ok = await Navigator.of(context).push<bool>(route);
  await route.completed;
  if (ok != true) return false;
  ComicWorkspaceController.instance.invalidateCopySession();
  ComicWorkspaceController.instance.notifyLibraryChanged();
  return true;
}

class ComicAccountPage extends StatefulWidget {
  const ComicAccountPage({super.key, required this.repository});

  final ComicRepository repository;

  @override
  State<ComicAccountPage> createState() => _ComicAccountPageState();
}

class _ComicAccountPageState extends State<ComicAccountPage> {
  final _userController = TextEditingController();
  final _passController = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_ensureLoaded());
  }

  Future<void> _ensureLoaded() async {
    await widget.repository.ensureReady();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _userController.dispose();
    _passController.dispose();
    super.dispose();
  }

  Future<void> _loginWithPassword() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.account.loginWithPassword(
        username: _userController.text,
        password: _passController.text,
      );
      ComicWorkspaceController.instance.invalidateCopySession();
      ComicWorkspaceController.instance.notifyLibraryChanged();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.ui('拷贝漫画登录成功'))));
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openWebLogin() async {
    if (_busy) return;
    final ok = await _openCopyWebLogin(context, widget.repository);
    if (ok && mounted) {
      setState(() => _error = null);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.ui('已完成网页登录校验'))));
    }
  }

  Future<void> _logout() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.account.logout();
      ComicWorkspaceController.instance.invalidateCopySession();
      ComicWorkspaceController.instance.notifyLibraryChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final account = widget.repository.account.account;
    final loggedIn = widget.repository.account.isLoggedIn;
    final theme = Theme.of(context);

    return IosTopBarScaffold(
      appBar: AppBar(
        title: Text(context.ui('拷贝漫画账号与内存缓存')),
        automaticallyImplyLeading: !apple,
        leadingWidth: apple ? 60 : null,
        leading:
            apple
                ? Padding(
                  padding: const EdgeInsetsDirectional.only(start: 16),
                  child: Center(
                    child: IosReaderBackButton(
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ),
                )
                : null,
      ),
      body: LeftAlignedScrollView(
        phoneInset: 16,
        topInset: 12,
        bottomInset: 24 + MediaQuery.paddingOf(context).bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loggedIn ? '已登录拷贝漫画' : '未登录拷贝漫画',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      loggedIn
                          ? '${account!.nickname.isNotEmpty ? account.nickname : account.username} (ID: ${account.userId})'
                          : '浏览公开目录与阅读章节无需登录；远端书架与云端收藏才需要账号。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        AppButton.filled(
                          onPressed: _busy ? null : _openWebLogin,
                          child: Text(loggedIn ? '切换/网页重登' : '在应用内网页登录'),
                        ),
                        if (loggedIn)
                          AppButton.outlined(
                            onPressed: _busy ? null : _logout,
                            child: Text(context.ui('退出登录')),
                          ),
                      ],
                    ),
                    if (loggedIn) ...[
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.cloud_outlined),
                        title: Text(context.ui('拷贝远端书架')),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap:
                            () => Navigator.of(context).push(
                              HorizontalCoverPageRoute<void>(
                                builder:
                                    (_) => _ComicRemoteShelfPage(
                                      repository: widget.repository,
                                    ),
                              ),
                            ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (!loggedIn) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        context.ui('账号密码登录'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _userController,
                        enabled: !_busy,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: context.ui('用户名 / 账号'),
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passController,
                        enabled: !_busy,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        onSubmitted:
                            (_) =>
                                _busy ? null : unawaited(_loginWithPassword()),
                        decoration: InputDecoration(
                          labelText: context.ui('密码'),
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            tooltip:
                                _obscure
                                    ? context.ui('显示密码')
                                    : context.ui('隐藏密码'),
                            onPressed:
                                () => setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      AppButton.tonal(
                        onPressed: _busy ? null : _loginWithPassword,
                        child: Text(
                          _busy ? context.ui('登录中...') : context.ui('账号密码登录'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              SourceAccessRecoveryCard(
                error: _error,
                broker: widget.repository.verification,
                onRetry: _loginWithPassword,
              ),
            ],
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.cleaning_services_outlined),
                title: Text(context.ui('清理漫画图片内存缓存')),
                onTap: () {
                  unawaited(ComicWorkspaceController.instance.clearCaches());
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(context.ui('已清理漫画图片缓存'))),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Visible WebView login for CopyManga; extracts a candidate token on the
/// official web host only and verifies it against `/api/v3/member/info` via
/// [ComicAccountService.acceptWebToken] before recording any account state.
class ComicWebLoginPage extends StatefulWidget {
  const ComicWebLoginPage({
    super.key,
    required this.repository,
    this.webViewFactory,
  });

  final ComicRepository repository;
  final WenkuWebView Function()? webViewFactory;

  @override
  State<ComicWebLoginPage> createState() => _ComicWebLoginPageState();
}

class _ComicWebLoginPageState extends State<ComicWebLoginPage> {
  static const _extractScript = r'''
(function () {
  try {
    var out = { cookie: document.cookie || '', ls: {}, ss: {} };
    for (var i = 0; i < localStorage.length; i++) {
      var k = localStorage.key(i);
      out.ls[k] = localStorage.getItem(k);
    }
    for (var j = 0; j < sessionStorage.length; j++) {
      var k2 = sessionStorage.key(j);
      out.ss[k2] = sessionStorage.getItem(k2);
    }
    return JSON.stringify(out);
  } catch (e) {
    return JSON.stringify({ error: String(e) });
  }
})()
''';

  late final WenkuWebView _web = (widget.webViewFactory ?? WenkuWebView.new)();
  bool _initialized = false;
  bool _verifying = false;
  bool _closed = false;
  String? _error;

  Uri get _loginUri => widget.repository.config.webLoginUri;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  bool _allowUrl(String url) {
    if (url == 'about:blank') return true;
    final uri = Uri.tryParse(url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) return false;
    if (uri.userInfo.isNotEmpty) return false;
    final config = widget.repository.config;
    return uri.origin == config.webUri.origin;
  }

  Future<void> _init() async {
    try {
      await _web
          .initialize(
            normalBrowserUserAgent: true,
            enableVerificationCookies: true,
            allowMainFrameNavigation: _allowUrl,
            onLoaded: () {},
            onError: (msg) {
              if (mounted && !_closed) setState(() => _error = msg);
            },
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted || _closed) return;
      setState(() => _initialized = true);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _closed) return;
      await _web.useCopyDesktopLogin().timeout(const Duration(seconds: 4));
      if (!mounted || _closed) return;
      await _web
          .loadUrl(_loginUri.toString())
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      if (mounted && !_closed) {
        setState(() => _error = '登录网页组件未能启动，请检查网络或尝试账号密码登录。');
      }
    }
  }

  String? _findTokenInValue(Object? value, [int depth = 0]) {
    if (depth > 4 || value == null) return null;
    if (value is Map) {
      final direct = _tokenValue(value['token']);
      if (direct != null && direct.isNotEmpty) return direct;
      for (final nested in value.values) {
        final found = _findTokenInValue(nested, depth + 1);
        if (found != null) return found;
      }
      return null;
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          return _findTokenInValue(jsonDecode(trimmed), depth + 1);
        } catch (_) {
          return null;
        }
      }
    }
    return null;
  }

  String? _tokenValue(Object? value) {
    if (value is! String) return null;
    var token = value.trim();
    if (token.length > 1 && token.startsWith('"') && token.endsWith('"')) {
      token = token.substring(1, token.length - 1).trim();
    }
    return token.isEmpty ? null : token;
  }

  String? _extractTokenFromSnapshot(Object? raw) {
    final Map<dynamic, dynamic>? map;
    if (raw is String && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      map = decoded is Map ? decoded : null;
    } else if (raw is Map) {
      map = raw;
    } else {
      map = null;
    }
    if (map == null) return null;

    final cookieStr = map['cookie']?.toString() ?? '';
    for (final part in cookieStr.split(';')) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      final key = part.substring(0, idx).trim();
      if (key == 'token') {
        try {
          final val = _tokenValue(Uri.decodeComponent(part.substring(idx + 1)));
          if (val != null) return val;
        } on FormatException {
          continue;
        }
      }
    }
    for (final scopeKey in const ['ls', 'ss']) {
      final scope = map[scopeKey];
      if (scope is Map) {
        final direct = _findTokenInValue(scope);
        if (direct != null) return direct;
      }
    }
    return null;
  }

  Future<String?> _readNativeToken(Uri current) async {
    final config = widget.repository.config;
    final session = await _web
        .captureScopedSession(
          SourceAccessIssue(
            kind: SourceAccessKind.loginRequired,
            sourceId: config.site.id,
            resource: SourceAccessResource.account,
            target: current,
            verificationUri: _loginUri,
            allowedOrigins: [config.webUri],
            accountGeneration: widget.repository.account.generation,
          ),
        )
        .timeout(const Duration(seconds: 5));
    for (final cookie
        in session?.cookiesByOrigin[current.origin] ??
            const <SourceBrowserCookie>[]) {
      if (cookie.name == 'token' && cookie.matches(current)) {
        final token = _tokenValue(cookie.value);
        if (token != null) return token;
      }
    }
    return null;
  }

  Future<void> _probeLogin() async {
    if (!_initialized || _verifying || _closed || !mounted) return;

    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await _web.persistSession();
      final current = await _web.currentUrl().timeout(
        const Duration(seconds: 4),
      );
      if (!mounted || _closed) return;
      if (current == 'about:blank' || !_allowUrl(current)) {
        setState(() {
          _verifying = false;
          _error = '当前不在拷贝漫画官网域内，无法采集登录凭证。';
        });
        return;
      }
      final raw = await _web
          .executeScript(_extractScript)
          .timeout(const Duration(seconds: 5));
      if (!mounted || _closed) return;
      final token =
          _extractTokenFromSnapshot(raw) ??
          await _readNativeToken(Uri.parse(current));
      final after = await _web.currentUrl().timeout(const Duration(seconds: 4));
      if (!mounted || _closed) return;
      if (Uri.tryParse(after)?.host != widget.repository.config.webUri.host ||
          !_allowUrl(after)) {
        setState(() {
          _verifying = false;
          _error = '请回到拷贝官网后再校验账号。';
        });
        return;
      }
      if (token == null || token.isEmpty) {
        setState(() {
          _verifying = false;
          _error = '尚未检测到登录状态。请在拷贝官网完成登录，再校验账号。';
        });
        return;
      }
      await widget.repository.account.acceptWebToken(token: token);
      if (mounted && !_closed) {
        Navigator.of(context).pop<bool>(true);
      }
    } catch (e) {
      if (mounted && !_closed) {
        setState(() {
          _verifying = false;
          _error = '服务端账号校验未通过：$e';
        });
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_web.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.ui('网页登录拷贝漫画')),
        leading: IconButton(
          tooltip: context.ui('关闭'),
          onPressed: () => Navigator.of(context).pop<bool>(false),
          icon: const Icon(Icons.close),
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color:
                _error != null
                    ? theme.colorScheme.errorContainer
                    : theme.colorScheme.surfaceContainerHighest,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _error ?? '请在下方官网完成登录后，点击「已完成登录，校验账号」。关闭页面不会视为登录成功。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color:
                        _error != null
                            ? theme.colorScheme.onErrorContainer
                            : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                AppButton.filled(
                  onPressed: _initialized && !_verifying ? _probeLogin : null,
                  child: Text(_verifying ? '正在校验账号...' : '已完成登录，校验账号'),
                ),
              ],
            ),
          ),
          Expanded(
            child:
                _initialized
                    ? _web.buildTransferable()
                    : const CenteredLoadingIndicator(),
          ),
        ],
      ),
    );
  }
}

class _ComicRemoteShelfPage extends StatefulWidget {
  const _ComicRemoteShelfPage({required this.repository});
  final ComicRepository repository;

  @override
  State<_ComicRemoteShelfPage> createState() => _ComicRemoteShelfPageState();
}

class _ComicRemoteShelfPageState extends State<_ComicRemoteShelfPage> {
  bool _loading = false;
  ComicRemoteShelfPage? _page;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.repository.remoteShelf();
      if (mounted) setState(() => _page = page);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    return IosTopBarScaffold(
      appBar: AppBar(
        title: Text(context.ui('拷贝远端书架')),
        automaticallyImplyLeading: !apple,
        leadingWidth: apple ? 60 : null,
        leading:
            apple
                ? Padding(
                  padding: const EdgeInsetsDirectional.only(start: 16),
                  child: Center(
                    child: IosReaderBackButton(
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ),
                )
                : null,
        actions: [
          IconButton(
            tooltip: context.ui('刷新远端书架'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body:
          _loading && _page == null
              ? const CenteredLoadingIndicator()
              : _error != null
              ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SourceAccessRecoveryCard(
                    error: _error,
                    broker: widget.repository.verification,
                    verifyOverride:
                        sourceAccessIssueOf(_error)?.kind ==
                                SourceAccessKind.loginRequired
                            ? (context, _) =>
                                _openCopyWebLogin(context, widget.repository)
                            : null,
                    onRetry: _load,
                  ),
                ),
              )
              : (_page?.items.isEmpty ?? true)
              ? Center(child: Text(context.ui('远端书架暂无收藏')))
              : CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      8,
                      12,
                      24 + IosDockInsets.bottomOf(context),
                    ),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = _page!.items[index];
                        return ComicCoverCard(
                          comic: item,
                          onTap:
                              (heroTag) => openComicDetail(
                                context,
                                repository: widget.repository,
                                comic: item,
                                heroTag: heroTag,
                              ),
                          onTapFlight:
                              (flight, heroTag) => openComicDetail(
                                context,
                                repository: widget.repository,
                                comic: item,
                                heroTag: heroTag,
                                coverFlight: flight,
                              ),
                        );
                      }, childCount: _page!.items.length),
                      gridDelegate: const BookGridDelegate(
                        preferredCardWidth: 160,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 12,
                      ),
                    ),
                  ),
                ],
              ),
    );
  }
}
