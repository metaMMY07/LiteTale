import 'dart:async';
import 'dart:convert';

import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:wild/widgets/app_loading_indicator.dart';
import 'package:wild/widgets/wenku_webview.dart';
import 'package:wild/services/wenku8_browser.dart';
import 'package:wild/sources/source_api.dart' show getSessionCookieString;

/// 通过平台 WebView 完成验证后执行一次书架操作。
class CfActionLoader extends StatefulWidget {
  final String apiHost;
  final String? actionPath;
  final String? jsAction;
  final String successUrlKeyword;
  final String successBodyKeyword;
  final void Function() onSuccess;
  final void Function(String error) onError;

  const CfActionLoader({
    super.key,
    required this.apiHost,
    this.actionPath,
    this.jsAction,
    required this.successUrlKeyword,
    required this.successBodyKeyword,
    required this.onSuccess,
    required this.onError,
  }) : assert(
         actionPath != null || jsAction != null,
         'actionPath 或 jsAction 必须提供其中一个',
       );

  @override
  State<CfActionLoader> createState() => _CfActionLoaderState();
}

class _CfActionLoaderState extends State<CfActionLoader> {
  final WenkuWebView _controller = WenkuWebView();
  bool _initialized = false;
  bool _done = false;
  bool _homeLoaded = false;
  bool _handlingNavigation = false;
  bool _pendingNavigation = false;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    _timeout = Timer(const Duration(seconds: 60), () {
      _fail('操作超时，Cloudflare 验证未完成，请重试。');
    });

    try {
      await _controller.initialize(
        onLoaded: _onNavigationCompleted,
        onError: (error) {
          _fail(error);
        },
      );
      if (!mounted) return;
      setState(() => _initialized = true);
      await _controller.loadUrl('${widget.apiHost}/');
    } catch (e) {
      _fail('网页组件初始化失败: $e');
    }
  }

  Future<void> _onNavigationCompleted() async {
    if (_done || !mounted) return;
    if (_handlingNavigation) {
      _pendingNavigation = true;
      return;
    }
    _handlingNavigation = true;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      if (_done || !mounted) return;

      final challenge =
          await _controller.executeScript(r'''
(function() {
  var title = (document.title || '').toLowerCase();
  return document.getElementById('challenge-form') !== null ||
    title.includes('just a moment') || title.includes('请稍候');
})()
''')
              as bool? ??
          false;
      if (challenge) return;

      final blocked =
          await _controller.executeScript(r'''
(function() {
  var title = (document.title || '').toLowerCase();
  var text = document.body ? document.body.innerText : '';
  return title.includes('blocked') || text.includes('Sorry, you have been blocked');
})()
''')
              as bool? ??
          false;
      if (blocked) {
        _fail('IP 被 Cloudflare 封锁，请更换网络后重试。');
        return;
      }

      if (!_homeLoaded) {
        _homeLoaded = true;
        await _injectCookies();
        if (_done) return;

        // Discard duplicate home callbacks, but keep a result that arrives
        // before the platform finishes the submit command.
        _pendingNavigation = false;
        if (widget.jsAction != null) {
          await _controller.executeScript(widget.jsAction!);
        } else {
          await _controller.loadUrl('${widget.apiHost}${widget.actionPath}');
        }
        return;
      }

      final url =
          await _controller.executeScript('location.href') as String? ?? '';
      final page = Uri.tryParse(url);
      if (page != null &&
          Wenku8BrowserSession.sameOrigin(url, widget.apiHost) &&
          page.pathSegments.lastOrNull == widget.successUrlKeyword) {
        _succeed();
        return;
      }

      final body =
          await _controller.executeScript(
                'document.body ? document.body.innerText : ""',
              )
              as String? ??
          '';
      if (body.contains(widget.successBodyKeyword)) {
        _succeed();
        return;
      }

      final preview = body.length > 200 ? body.substring(0, 200) : body;
      _fail('操作失败: $preview');
    } catch (e) {
      _fail('解析操作结果失败: $e');
    } finally {
      _handlingNavigation = false;
      if (_pendingNavigation && mounted && !_done) {
        _pendingNavigation = false;
        unawaited(_onNavigationCompleted());
      }
    }
  }

  Future<void> _injectCookies() async {
    try {
      if (await Wenku8BrowserSession.instance.enabled()) return;
      final cookieStr = await getSessionCookieString();
      for (final part in cookieStr.split('; ')) {
        final eq = part.indexOf('=');
        if (eq <= 0) continue;
        final cookie =
            '${part.substring(0, eq)}=${part.substring(eq + 1)}; '
            'path=/; secure';
        await _controller.executeScript(
          'document.cookie = ${jsonEncode(cookie)};',
        );
      }
    } catch (e) {
      _fail('注入登录信息失败: $e');
    }
  }

  void _succeed() {
    if (_done) return;
    _done = true;
    _timeout?.cancel();
    widget.onSuccess();
  }

  void _fail(String message) {
    if (_done) return;
    _done = true;
    _timeout?.cancel();
    widget.onError(message);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    if (_initialized) unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (_initialized)
          Positioned(
            left: -1100,
            top: 0,
            width: 1024,
            height: 768,
            child: _controller.build(),
          ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppLoadingIndicator(),
              const SizedBox(height: 16),
              Text(
                context.ui('正在处理，请稍候...'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
