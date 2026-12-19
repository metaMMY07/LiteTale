import 'dart:async';
import 'dart:convert';

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:wild/comics/data/comic_image_repository.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/rule_source_registry.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/sources/rules/rule_source_models.dart';
import 'package:wild/theme/horizontal_page_transitions.dart';
import 'package:wild/theme/ios_system_colors.dart';
import 'package:wild/widgets/apple_glass_chrome.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:wild/widgets/source_website.dart';
import 'package:wild/widgets/wenku_webview.dart';

/// Extracts the original request metadata from a novel source access failure.
SourceAccessIssue? sourceAccessIssueOf(Object? error) {
  if (error is SourceAccessException) return error.issue;
  if (error is RuleSourceAccessException) return error.issue;
  if (error is ComicImageException) return error.issue;
  return null;
}

/// Hosts visible in-app verification for any [SourceVerificationBroker].
class NavigatorSourceVerificationPresenter
    implements SourceVerificationPresenter {
  NavigatorSourceVerificationPresenter({
    required this.navigatorKey,
    this.isStillValid,
    this.webViewFactory,
    this.sessionAuthority,
    this.onConfirmSession,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final bool Function(SourceAccessIssue issue)? isStillValid;
  final WenkuWebView Function()? webViewFactory;
  final SourceSessionAuthority? sessionAuthority;
  final Future<bool> Function(SourceAccessIssue issue, WenkuWebView web)?
  onConfirmSession;

  @override
  Future<bool> present(SourceVerificationRequest request) async {
    final issue = request.issue;
    final navigator = navigatorKey.currentState;
    if (navigator == null || !navigator.mounted) return false;
    if (isStillValid?.call(issue) == false) return false;

    final route = HorizontalCoverPageRoute<bool>(
      fullscreenDialog: true,
      builder:
          (_) => SourceAccessVerificationPage(
            issue: issue,
            isStillValid: isStillValid,
            webViewFactory: webViewFactory,
            sessionAuthority: sessionAuthority,
            onConfirmSession: onConfirmSession,
          ),
    );
    final result = await navigator.push<bool>(route);
    await route.completed;
    if (result != true) return false;
    return isStillValid?.call(issue) ?? true;
  }
}

/// Visible, user-cancellable in-app WebView page used for Cloudflare
/// challenges and source login recovery for built-in and imported novel sources.
class SourceAccessVerificationPage extends StatefulWidget {
  const SourceAccessVerificationPage({
    super.key,
    required this.issue,
    this.isStillValid,
    this.webViewFactory,
    this.sessionAuthority,
    this.onConfirmSession,
    this.sourceWebsiteUrl,
    this.allowManualVerification = false,
  });

  final SourceAccessIssue issue;
  final bool Function(SourceAccessIssue issue)? isStillValid;
  final WenkuWebView Function()? webViewFactory;
  final SourceSessionAuthority? sessionAuthority;
  final Future<bool> Function(SourceAccessIssue issue, WenkuWebView web)?
  onConfirmSession;
  final String? sourceWebsiteUrl;
  final bool allowManualVerification;

  @override
  State<SourceAccessVerificationPage> createState() =>
      _SourceAccessVerificationPageState();
}

class _SourceAccessVerificationPageState
    extends State<SourceAccessVerificationPage> {
  static const _accessProbeScript = '''
(function () {
  var body = (document.body && document.body.innerText) ? document.body.innerText : '';
  var html = (document.documentElement && document.documentElement.innerHTML) ? document.documentElement.innerHTML : '';
  var title = document.title || '';
  var text = (title + ' ' + body).toLowerCase();
  var lowerHtml = html.toLowerCase();
  var challenge =
    lowerHtml.indexOf('cf_chl_opt') >= 0 ||
    lowerHtml.indexOf('cf-chl-') >= 0 ||
    lowerHtml.indexOf('challenge-platform') >= 0 ||
    text.indexOf('just a moment') >= 0 ||
    text.indexOf('checking your browser') >= 0 ||
    text.indexOf('attention required') >= 0;
  return JSON.stringify({
    challenge: challenge,
    href: location.href,
    title: title
  });
})()
''';

  late final WenkuWebView _web = (widget.webViewFactory ?? WenkuWebView.new)();
  late final SourceId _initialSource = activeSource.value;
  late final int _initialRevision = sourceRevision.value;
  late final Object? _initialDefinition =
      RuleSourceRegistry.instance[widget.issue.sourceId]?.definition;
  final Completer<void> _disposed = Completer<void>();

  Future<T> _bounded<T>(Future<T> operation, Duration timeout) =>
      Future.any<T>([
        operation,
        _disposed.future.then<T>(
          (_) => throw StateError('Verification route closed'),
        ),
      ]).timeout(timeout);

  bool _initialized = false;
  bool _loading = true;
  bool _confirming = false;
  bool _closed = false;
  bool _challengeVisible = false;
  bool _probeFailed = false;
  String? _error;

  bool get _stillValid =>
      mounted &&
      !_closed &&
      activeSource.value == _initialSource &&
      sourceRevision.value == _initialRevision &&
      (_initialDefinition == null ||
          identical(
            RuleSourceRegistry.instance[widget.issue.sourceId]?.definition,
            _initialDefinition,
          )) &&
      (widget.isStillValid?.call(widget.issue) ?? true);

  @override
  void initState() {
    super.initState();
    // Capture the route identity before asynchronous WebView initialization.
    _initialSource;
    _initialRevision;
    _initialDefinition;
    activeSource.addListener(_handleScopeChange);
    sourceRevision.addListener(_handleScopeChange);
    unawaited(_initialize());
  }

  void _handleScopeChange() {
    if (!mounted || _closed) return;
    if (!_stillValid) {
      setState(() => _error = '当前来源已切换，请返回后重新打开验证。');
      scheduleMicrotask(() {
        if (mounted && !_closed && ModalRoute.isCurrentOf(context) == true) {
          Navigator.of(context).pop<bool>(false);
        }
      });
    }
  }

  bool _allowNavigation(String url) {
    if (url == 'about:blank') return true;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return false;
    }
    final allowedOrigins = {
      for (final origin in widget.issue.trustedOrigins) origin.origin,
    };
    return allowedOrigins.contains(uri.origin);
  }

  Future<void> _initialize() async {
    try {
      await _bounded(
        _web.initialize(
          normalBrowserUserAgent: true,
          iosBiliCompatibility: const {
            'www.bilinovel.com',
            'bilinovel.com',
            'www.linovelib.com',
            'linovelib.com',
            'tw.linovelib.com',
            'w.linovelib.com',
          }.contains(widget.issue.verificationUri.host.toLowerCase()),
          enableVerificationCookies: true,
          allowMainFrameNavigation: _allowNavigation,
          onLoaded: () => unawaited(_onPageLoaded()),
          onError: (msg) {
            if (!_stillValid) return;
            setState(() {
              _loading = false;
              _error = msg;
            });
          },
          onNavigationBlocked: () {
            if (!_stillValid) return;
            setState(() => _error = '已拦截跳转到无关外站，请留在当前站点完成验证。');
          },
        ),
        const Duration(seconds: 15),
      );
      if (!_stillValid) return;
      setState(() => _initialized = true);
      await WidgetsBinding.instance.endOfFrame;
      if (!_stillValid) return;
      await _reload();
    } catch (_) {
      if (mounted && !_closed) {
        setState(() {
          _loading = false;
          _error = '站点验证网页组件未能启动，请检查系统 WebView 后重试。';
        });
      }
    }
  }

  Future<void> _reload() async {
    if (!_initialized || !_stillValid) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _bounded(
        _web.loadUrl(widget.issue.verificationUri.toString()),
        const Duration(seconds: 8),
      );
    } catch (_) {
      if (mounted && !_closed) {
        setState(() {
          _loading = false;
          _error = '原站页面加载失败，请检查网络或切换线路后重试。';
        });
      }
    }
  }

  Future<void> _onPageLoaded() async {
    if (!_initialized || !_stillValid) return;
    try {
      final raw = await _bounded(
        _web.executeScript(_accessProbeScript),
        const Duration(seconds: 4),
      );
      if (!_stillValid) return;
      bool? challenge;
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded.containsKey('challenge')) {
          challenge = decoded['challenge'] == true;
        }
      } else if (raw is Map && raw.containsKey('challenge')) {
        challenge = raw['challenge'] == true;
      }
      if (challenge == null) {
        setState(() {
          _loading = false;
          _probeFailed = true;
          _challengeVisible = false;
          _error = '未能识别当前网页验证状态，请刷新网页重试。';
        });
        return;
      }
      setState(() {
        _loading = false;
        _probeFailed = false;
        _challengeVisible = challenge!;
        if (!challenge) _error = null;
      });
    } catch (_) {
      if (mounted && !_closed) {
        setState(() {
          _loading = false;
          _probeFailed = true;
        });
      }
    }
  }

  Future<void> _confirmAndContinue() async {
    if (_confirming || !_initialized || !_stillValid) return;
    setState(() {
      _confirming = true;
      _error = null;
    });
    try {
      await _bounded(_web.persistSession(), const Duration(seconds: 8));
      final customConfirm = widget.onConfirmSession;
      if (customConfirm != null) {
        final ok = await customConfirm(widget.issue, _web);
        if (!_stillValid) return;
        if (!ok) {
          setState(() {
            _confirming = false;
            _error = '尚未检测到有效访问状态，请先在网页内完成验证或登录后再试。';
          });
          return;
        }
      } else {
        await _onPageLoaded();
        if (!_stillValid) return;
        if (_probeFailed) {
          setState(() {
            _confirming = false;
            _error = '页面验证状态探测失败，请确认网页已正常加载后再试。';
          });
          return;
        }
        if (_challengeVisible) {
          setState(() {
            _confirming = false;
            _error = '页面仍停留在验证挑战中，请等待或手动完成验证后再继续。';
          });
          return;
        }
        final authority =
            widget.sessionAuthority ?? SourceSessionAuthority.instance;
        final session = await _bounded(
          _web.captureScopedSession(widget.issue),
          const Duration(seconds: 8),
        );
        if (!_stillValid) return;
        if (session == null) {
          setState(() {
            _confirming = false;
            _error = '未能捕获原站验证会话，请确认网页已完成加载后重试。';
          });
          return;
        }
        final accepted = await authority.confirmSession(
          widget.issue,
          session,
          allowManualVerification: widget.allowManualVerification,
        );
        if (!_stillValid) {
          authority.invalidateScope(widget.issue.sessionScope);
          return;
        }
        if (!accepted) {
          setState(() {
            _confirming = false;
            _error = '原站复核仍未通过（可能仍需验证、登录或受限），请继续完成后重试。';
          });
          return;
        }
      }
      if (!mounted || _closed) return;
      Navigator.of(context).pop<bool>(true);
    } catch (e) {
      if (mounted && !_closed) {
        setState(() {
          _confirming = false;
          _error = '确认状态失败：$e';
        });
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    if (!_disposed.isCompleted) _disposed.complete();
    activeSource.removeListener(_handleScopeChange);
    sourceRevision.removeListener(_handleScopeChange);
    unawaited(_web.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final apple = usesAppleGlass;
    final theme = Theme.of(context);
    final issue = widget.issue;
    final isLogin = issue.kind == SourceAccessKind.loginRequired;
    final title = isLogin ? context.ui('原站登录验证') : context.ui('原站验证');

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading:
            apple
                ? Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: Center(
                    child: AppleGlassButton(
                      symbol: 'xmark',
                      glyph: CupertinoIcons.xmark,
                      label: context.ui('取消'),
                      onPressed: () => Navigator.of(context).pop<bool>(false),
                      fallback: IconButton(
                        tooltip: context.ui('取消'),
                        onPressed: () => Navigator.of(context).pop<bool>(false),
                        icon: const Icon(CupertinoIcons.xmark),
                      ),
                    ),
                  ),
                )
                : IconButton(
                  tooltip: context.ui('取消'),
                  onPressed: () => Navigator.of(context).pop<bool>(false),
                  icon: const Icon(Icons.close),
                ),
        actions: [
          IconButton(
            tooltip: context.ui('刷新网页'),
            onPressed: _initialized && !_confirming ? _reload : null,
            icon: Icon(apple ? CupertinoIcons.refresh : Icons.refresh_rounded),
          ),
        ],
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
                  _error ??
                      (isLogin
                          ? '请在下方原站页面完成登录或线路验证，然后点击「我已完成，继续请求」复核原内容。仅关闭页面不会生效。'
                          : _challengeVisible
                          ? '当前页正在进行人机/安全检查，请按页面提示完成验证后点击「我已完成，继续请求」。'
                          : '请在下方原站确认页面可正常浏览后，点击「我已完成，继续请求」重新验证原请求。'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color:
                        _error != null
                            ? theme.colorScheme.onErrorContainer
                            : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.filled(
                        onPressed:
                            _initialized && !_confirming && !_challengeVisible
                                ? _confirmAndContinue
                                : (_initialized && !_confirming
                                    ? _confirmAndContinue
                                    : null),
                        child: Text(_confirming ? '正在复核...' : '我已完成，继续请求'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppButton.outlined(
                      onPressed: () => Navigator.of(context).pop<bool>(false),
                      child: Text(context.ui('取消')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child:
                _initialized
                    ? _web.buildTransferable()
                    : Center(
                      child:
                          _error != null
                              ? Text(context.ui('网页组件未就绪'))
                              : const AppLoadingIndicator(),
                    ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
        ],
      ),
    );
  }
}

/// One verification pill beside one circular reload action for novel sources.
class SourceAccessRecoveryCard extends StatefulWidget {
  const SourceAccessRecoveryCard({
    super.key,
    required this.error,
    required this.onRetry,
    this.broker,
    this.sessionAuthority,
    this.verifyOverride,
    this.fallbackWebsiteUrl,
    this.errorIconColor,
    this.compact = false,
    this.actionsOnly = false,
  });

  final Object? error;
  final Future<void> Function() onRetry;
  final SourceVerificationBroker? broker;
  final SourceSessionAuthority? sessionAuthority;
  final Future<bool> Function(BuildContext context, SourceAccessIssue issue)?
  verifyOverride;
  final String? fallbackWebsiteUrl;
  final Color? errorIconColor;
  final bool compact;
  final bool actionsOnly;

  @override
  State<SourceAccessRecoveryCard> createState() =>
      _SourceAccessRecoveryCardState();
}

class _SourceAccessRecoveryCardState extends State<SourceAccessRecoveryCard> {
  bool _verifying = false;

  Future<void> _startVerify(SourceAccessIssue issue) async {
    if (_verifying) return;
    final error = widget.error;
    final source = activeSource.value;
    final revision = sourceRevision.value;
    bool current() =>
        mounted &&
        identical(widget.error, error) &&
        activeSource.value == source &&
        sourceRevision.value == revision;
    setState(() => _verifying = true);
    try {
      final bool verified;
      if (widget.verifyOverride != null) {
        verified = await widget.verifyOverride!(context, issue);
      } else if (widget.broker != null && issue.isRecoverable) {
        verified = await widget.broker!.verify(issue);
      } else {
        final route = HorizontalCoverPageRoute<bool>(
          fullscreenDialog: true,
          builder:
              (_) => SourceAccessVerificationPage(
                issue: issue,
                allowManualVerification: true,
                isStillValid: (_) => current(),
                sessionAuthority:
                    widget.sessionAuthority ?? SourceSessionAuthority.instance,
              ),
        );
        final result = await Navigator.of(context).push<bool>(route);
        await route.completed;
        verified = result == true;
      }
      if (!current() || !verified) return;
      await widget.onRetry();
    } catch (_) {
      if (mounted && current()) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(context.ui('未能完成原站验证，请稍后重试。'))));
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  String _describeIssue(SourceAccessIssue issue) {
    return switch (issue.kind) {
      SourceAccessKind.verificationRequired =>
        issue.message.isNotEmpty ? issue.message : '原站要求在应用内完成浏览器验证。',
      SourceAccessKind.loginRequired =>
        issue.message.isNotEmpty ? issue.message : '原站需要登录后才能查看该内容。',
      SourceAccessKind.rateLimited =>
        issue.retryAfter != null
            ? '请求过于频繁（429），建议等待 ${issue.retryAfter!.inSeconds} 秒后手动重试。'
            : (issue.message.isNotEmpty ? issue.message : '请求过于频繁（429），请稍后再试。'),
      SourceAccessKind.hardDenied =>
        issue.message.isNotEmpty
            ? issue.message
            : '原站拒绝了当前请求（403），可能不支持直接访问或需登录。',
      SourceAccessKind.unexpectedContent =>
        issue.message.isNotEmpty ? issue.message : '原站返回了非预期网页内容，可尝试原站检查或重试。',
      SourceAccessKind.network =>
        issue.message.isNotEmpty ? issue.message : '网络请求失败，请检查网络或线路后重试。',
    };
  }

  @override
  Widget build(BuildContext context) {
    final issue = sourceAccessIssueOf(widget.error);
    final theme = Theme.of(context);
    final message =
        issue != null ? _describeIssue(issue) : '${widget.error ?? '加载失败'}';
    final canVerifyInApp =
        issue != null && issue.kind != SourceAccessKind.rateLimited;

    final content = Padding(
      padding: EdgeInsets.all(
        widget.actionsOnly ? 0 : (widget.compact ? 12 : 16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.actionsOnly) ...[
            Icon(
              canVerifyInApp
                  ? Icons.verified_user_outlined
                  : Icons.error_outline_rounded,
              size: widget.compact ? 28 : 36,
              color:
                  canVerifyInApp
                      ? theme.colorScheme.primary
                      : widget.errorIconColor ?? theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
          if (widget.fallbackWebsiteUrl case final url?
              when url.isNotEmpty) ...[
            const SizedBox(height: 12),
            SelectableText(
              url,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 14),
          SourceErrorActionRow(
            action:
                canVerifyInApp
                    ? AppButton.filledIcon(
                      onPressed: _verifying ? null : () => _startVerify(issue),
                      icon: const Icon(Icons.open_in_browser_rounded),
                      label: Text(
                        _verifying ? context.ui('验证中…') : context.ui('原站验证'),
                      ),
                    )
                    : null,
            reload: SourceReloadIconButton(
              onPressed: _verifying ? null : () => unawaited(widget.onRetry()),
            ),
          ),
        ],
      ),
    );

    if (widget.actionsOnly) return content;
    if (usesAppleGlass) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: IosSystemColors.color('secondarySurface', theme.brightness),
          borderRadius: BorderRadius.circular(18),
        ),
        child: content,
      );
    }

    return Card(child: content);
  }
}
