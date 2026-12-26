import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wild/l10n/app_strings.dart';
import 'package:wild/theme/ios_page_arrival.dart';

typedef AppleReaderChange =
    Future<Map<String, Object?>> Function(Map<Object?, Object?> event);

/// One native form, not a platform view for every slider. The invisible Flutter
/// route owns modality so reader gestures/volume keys pause while UIKit is up.
class AppleReaderPanel {
  static const channel = MethodChannel('litetale/reader_panel');
  static int _nextId = 0;
  static final _routes = <int, _AppleReaderRoute>{};
  static Future<bool>? _support;
  static bool? _supported;
  static bool _listening = false;

  static bool? get knownSupport => _supported;

  static bool isPresentationRoute(Route<dynamic> route) =>
      route is _AppleReaderRoute;

  /// Lets widget tests exercise the native-panel route on non-iOS hosts.
  @visibleForTesting
  static bool? debugAvailableOverride;

  static Future<bool> get available {
    if (debugAvailableOverride case final available?) {
      return SynchronousFuture(available);
    }
    if (kIsWeb || !Platform.isIOS) return SynchronousFuture(_supported = false);
    return _support ??= channel
        .invokeMethod<bool>('supported')
        .timeout(const Duration(seconds: 1))
        .then(
          (v) => _supported = v == true,
          onError: (Object _) => _supported = false,
        );
  }

  static Future<Map<Object?, Object?>?> show(
    BuildContext context, {
    required Map<String, Object?> Function() configuration,
    AppleReaderChange? onChange,
    Stream<Map<String, Object?>>? updates,
    RouteSettings? routeSettings,
  }) {
    if (!_listening) {
      _listening = true;
      channel.setMethodCallHandler((call) async {
        final args = call.arguments;
        if (args is! Map) return null;
        final route = _routes[args['session']];
        if (route == null || !route.isActive) return null;
        if (call.method == 'change') {
          return route.onChange?.call(Map<Object?, Object?>.from(args));
        }
        if (call.method == 'dismissed') {
          route.finish(
            args['selection'] is Map
                ? Map<Object?, Object?>.from(args['selection'] as Map)
                : null,
          );
        }
        return null;
      });
    }
    final route = _AppleReaderRoute(
      ++_nextId,
      configuration,
      onChange,
      updates: updates,
      settings: routeSettings,
    );
    _routes[route.id] = route;
    return Navigator.of(context).push(route);
  }
}

class _AppleReaderRoute extends PopupRoute<Map<Object?, Object?>> {
  _AppleReaderRoute(
    this.id,
    this.configuration,
    this.onChange, {
    this.updates,
    super.settings,
  });
  final int id;
  final Map<String, Object?> Function() configuration;
  final AppleReaderChange? onChange;
  final Stream<Map<String, Object?>>? updates;
  bool _finished = false;
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => false;
  @override
  String? get barrierLabel => '面板';
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _AppleReaderRouteHost(route: this);

  void finish(Map<Object?, Object?>? value) {
    if (_finished || !isActive) return;
    _finished = true;
    // Never pop a different route if navigation changed during dismissal.
    if (isCurrent) {
      navigator?.pop(value);
    } else {
      navigator?.removeRoute(this);
    }
  }

  @override
  void dispose() {
    AppleReaderPanel._routes.remove(id);
    unawaited(
      AppleReaderPanel.channel
          .invokeMethod<void>('dismiss', {'session': id})
          .catchError((Object _) {}),
    );
    super.dispose();
  }
}

class _AppleReaderRouteHost extends StatefulWidget {
  const _AppleReaderRouteHost({required this.route});
  final _AppleReaderRoute route;
  @override
  State<_AppleReaderRouteHost> createState() => _AppleReaderRouteHostState();
}

class _AppleReaderRouteHostState extends State<_AppleReaderRouteHost> {
  StreamSubscription<Map<String, Object?>>? _updateSub;
  bool _presenting = true;
  Map<String, Object?>? _pendingUpdate;

  bool get _sessionActive =>
      mounted && widget.route.isActive && !widget.route._finished;

  void _pushUpdate(Map<String, Object?> config) {
    if (!_sessionActive) return;
    unawaited(
      AppleReaderPanel.channel
          .invokeMethod<void>('update', {
            'session': widget.route.id,
            'configuration': config,
          })
          .catchError((Object _) {}),
    );
  }

  @override
  void initState() {
    super.initState();
    _updateSub = widget.route.updates?.listen((config) {
      if (!_sessionActive) return;
      if (_presenting) {
        _pendingUpdate = config;
        return;
      }
      _pushUpdate(config);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_sessionActive) {
        _pendingUpdate = null;
        await _updateSub?.cancel();
        _updateSub = null;
        return;
      }
      try {
        // Configuration reads the freshest state right before presenting;
        // any updates emitted prior to this call are already included in it.
        _pendingUpdate = null;
        await AppleReaderPanel.channel.invokeMethod<void>('present', {
          'session': widget.route.id,
          'configuration': widget.route.configuration(),
        });
        _presenting = false;
        if (!_sessionActive) {
          _pendingUpdate = null;
          await _updateSub?.cancel();
          _updateSub = null;
          return;
        }
        final pending = _pendingUpdate;
        _pendingUpdate = null;
        if (pending != null) {
          _pushUpdate(pending);
        }
      } catch (error) {
        _presenting = false;
        _pendingUpdate = null;
        await _updateSub?.cancel();
        _updateSub = null;
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(context.uiField('无法打开面板', error))));
        widget.route.finish(null);
      }
    });
  }

  @override
  void dispose() {
    _pendingUpdate = null;
    unawaited(_updateSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const AbsorbPointer(child: SizedBox.expand());
}

/// Also used by “我的 → 显示 → 阅读显示”; the same native form has a single
/// clipping/scrolling owner on this page and in the modal reader sheet.
class AppleReaderSettingsView extends StatefulWidget {
  const AppleReaderSettingsView({
    super.key,
    required this.configuration,
    required this.onChange,
  });
  final Map<String, Object?> Function() configuration;
  final AppleReaderChange onChange;
  @override
  State<AppleReaderSettingsView> createState() =>
      _AppleReaderSettingsViewState();
}

class _AppleReaderSettingsViewState extends State<AppleReaderSettingsView> {
  MethodChannel? _channel;
  bool _acceptChanges = false;
  @override
  void didUpdateWidget(covariant AppleReaderSettingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(
      _channel
          ?.invokeMethod<void>('update', widget.configuration())
          .catchError((Object _) {}),
    );
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final atRest = IosPageArrival.chromeAtRestOf(context);
    final onstage = TickerMode.of(context) && route?.offstage != true;
    _acceptChanges = onstage && atRest && route?.isCurrent != false;
    return Offstage(
      offstage: !onstage,
      child: IgnorePointer(ignoring: !_acceptChanges, child: _buildForm()),
    );
  }

  Widget _buildForm() => UiKitView(
    viewType: 'litetale/reader_settings',
    creationParams: widget.configuration(),
    creationParamsCodec: const StandardMessageCodec(),
    onPlatformViewCreated: (id) {
      _channel?.setMethodCallHandler(null);
      final channel = MethodChannel('litetale/reader_settings/$id');
      _channel = channel;
      channel.setMethodCallHandler((call) async {
        if (!mounted || !_acceptChanges) return null;
        if (call.method != 'change' || call.arguments is! Map) return null;
        return widget.onChange(
          Map<Object?, Object?>.from(call.arguments as Map),
        );
      });
    },
  );
}
