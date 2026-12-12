import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wild/comics/network/comic_network_settings.dart';
import 'package:wild/settings/settings_widgets.dart';
import 'package:wild/widgets/ios_top_bar_backdrop.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';
import 'package:wild/widgets/platform_controls.dart';

class ComicNetworkSettingsPage extends StatefulWidget {
  const ComicNetworkSettingsPage({super.key});

  @override
  State<ComicNetworkSettingsPage> createState() =>
      _ComicNetworkSettingsPageState();
}

class _ComicNetworkSettingsPageState extends State<ComicNetworkSettingsPage> {
  final _settings = ComicNetworkSettings.instance;
  bool _ready = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    await _settings.ensureLoaded();
    await _settings.refreshSystemProxy();
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _apply(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('网络设置保存失败，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _test() async {
    await _settings.refreshSystemProxy();
    await _settings.testConnections(switchToFastest: true);
  }

  Future<void> _chooseProxy(ComicProxyMode? value) async {
    if (value == null) return;
    if (value == ComicProxyMode.manual) {
      final endpoint = await showDialog<ComicProxyEndpoint>(
        context: context,
        builder: (_) => _ProxyDialog(initial: _settings.manualProxy),
      );
      if (!mounted || endpoint == null) return;
      await _apply(() => _settings.setProxy(value, endpoint: endpoint));
    } else {
      await _apply(() => _settings.setProxy(value));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _settings,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final measurements = _settings.latencies.values.whereType<int>();
      final best =
          measurements.isEmpty
              ? null
              : measurements.reduce((a, b) => a < b ? a : b);
      final measured = _settings.latencies.isNotEmpty;
      final status =
          _settings.testing
              ? '正在测速'
              : best != null
              ? '有可用节点'
              : measured
              ? '暂无可用节点'
              : '尚未测速';
      return IosTopBarScaffold(
        appBar: settingsAppBar(
          context,
          '网络',
          actions: [
            AppIconButton(
              tooltip: '刷新网络状态',
              icon: const Icon(Icons.refresh_rounded),
              onPressed:
                  !_ready || _saving || _settings.testing
                      ? null
                      : () => _apply(_test),
            ),
          ],
        ),
        body:
            !_ready
                ? const Center(child: CircularProgressIndicator.adaptive())
                : LeftAlignedScrollView(
                  phoneInset: 16,
                  topInset: 12,
                  bottomInset: 28,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SettingsCard(
                        child: ListTile(
                          leading: Icon(
                            Icons.circle,
                            size: 14,
                            color:
                                best != null
                                    ? colors.primary
                                    : measured
                                    ? colors.error
                                    : colors.outline,
                          ),
                          title: Text(status),
                          subtitle: best == null ? null : Text('最佳延迟 $best ms'),
                          trailing: AppButton.tonalIcon(
                            onPressed:
                                _saving || _settings.testing
                                    ? null
                                    : () => _apply(_test),
                            icon: const Icon(Icons.bolt_rounded),
                            label: const Text('测速'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SettingsCard(
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.shield_outlined),
                              title: const Text('代理设置'),
                              subtitle: Text(switch (_settings.proxyMode) {
                                ComicProxyMode.system =>
                                  '系统代理：${_settings.systemProxy?.label ?? '未检测到'}',
                                ComicProxyMode.manual =>
                                  _settings.manualProxy!.label,
                                ComicProxyMode.direct => '直连',
                              }),
                              trailing: DropdownButton<ComicProxyMode>(
                                value: _settings.proxyMode,
                                onChanged: _saving ? null : _chooseProxy,
                                items: const [
                                  DropdownMenuItem(
                                    value: ComicProxyMode.system,
                                    child: Text('系统'),
                                  ),
                                  DropdownMenuItem(
                                    value: ComicProxyMode.manual,
                                    child: Text('手动'),
                                  ),
                                  DropdownMenuItem(
                                    value: ComicProxyMode.direct,
                                    child: Text('直连'),
                                  ),
                                ],
                              ),
                            ),
                            if (_settings.proxyMode == ComicProxyMode.manual)
                              ListTile(
                                title: const Text('编辑代理地址'),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap:
                                    _saving
                                        ? null
                                        : () =>
                                            _chooseProxy(ComicProxyMode.manual),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SettingsCard(
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.alt_route_rounded),
                              title: const Text('线路与节点'),
                              trailing: DropdownButton<bool>(
                                value: _settings.fixedNode != null,
                                onChanged:
                                    _saving
                                        ? null
                                        : (fixed) {
                                          if (fixed == true) {
                                            final base =
                                                _settings.readerBases.first;
                                            unawaited(
                                              _apply(
                                                () =>
                                                    _settings.selectNode(base),
                                              ),
                                            );
                                          } else {
                                            unawaited(
                                              _apply(
                                                () => _settings.selectRoute(
                                                  _settings.route,
                                                ),
                                              ),
                                            );
                                          }
                                        },
                                items: const [
                                  DropdownMenuItem(
                                    value: false,
                                    child: Text('线路'),
                                  ),
                                  DropdownMenuItem(
                                    value: true,
                                    child: Text('固定节点'),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                              child: Column(
                                children: [
                                  for (
                                    var i = 0;
                                    i < ComicNetworkSettings.routes.length;
                                    i++
                                  )
                                    _route(i),
                                  _group('其他', [
                                    _node('拷贝节点', ComicNetworkSettings.copyApi),
                                    _node('拷贝登录', ComicNetworkSettings.copyWeb),
                                  ]),
                                ],
                              ),
                            ),
                            SwitchListTile.adaptive(
                              title: const Text('定时测速并切换线路'),
                              value: _settings.auto,
                              onChanged:
                                  _saving
                                      ? null
                                      : (value) => _apply(
                                        () => _settings.setAuto(value),
                                      ),
                            ),
                            if (_settings.auto)
                              ListTile(
                                title: const Text('测速间隔'),
                                trailing: DropdownButton<int>(
                                  value: _settings.interval,
                                  onChanged:
                                      _saving
                                          ? null
                                          : (value) => _apply(
                                            () => _settings.setAuto(
                                              true,
                                              interval: value,
                                            ),
                                          ),
                                  items: [
                                    for (final hour
                                        in ComicNetworkSettings.intervals)
                                      DropdownMenuItem(
                                        value: hour,
                                        child: Text('$hour 小时'),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                        child: Text(
                          '设置适用于拷贝漫画请求。内置网页登录使用设备的系统网络设置。',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
      );
    },
  );

  Widget _route(int index) {
    final route = ComicNetworkSettings.routes[index];
    final latency = _settings.averageLatency(index);
    final measured = route.any(_settings.latencies.containsKey);
    final caption =
        latency != null
            ? ' · 平均 ${latency.round()} ms'
            : measured
            ? ' · 不可用'
            : '';
    return _group(
      '线路 ${index + 1}$caption',
      [
        for (var i = 0; i < route.length; i++)
          _node(
            '节点 ${index * route.length + i + 1}',
            route[i],
            selectable: _settings.fixedNode != null,
          ),
      ],
      selected: _settings.route == index,
      onTap:
          _settings.fixedNode == null && !_saving
              ? () => _apply(() => _settings.selectRoute(index))
              : null,
    );
  }

  Widget _group(
    String title,
    List<Widget> rows, {
    bool selected = false,
    VoidCallback? onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            ListTile(
              dense: true,
              title: Text(title),
              onTap: onTap,
              trailing: selected ? const Text('使用中') : null,
            ),
            ...rows,
          ],
        ),
      ),
    );
  }

  Widget _node(String title, String base, {bool selectable = false}) {
    final latency = _settings.latencies[base];
    final measured = _settings.latencies.containsKey(base);
    final selected = _settings.fixedNode == base;
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      selected: selected,
      leading: Icon(
        selected ? Icons.check_circle : Icons.circle,
        size: 12,
        color:
            !measured
                ? colors.outline
                : latency == null
                ? colors.error
                : colors.primary,
      ),
      title: Text(title),
      trailing: Text(
        latency != null
            ? '$latency ms'
            : measured
            ? '不可用'
            : '—',
      ),
      onTap:
          selectable && !_saving
              ? () => _apply(() => _settings.selectNode(base))
              : null,
    );
  }
}

class _ProxyDialog extends StatefulWidget {
  const _ProxyDialog({this.initial});
  final ComicProxyEndpoint? initial;

  @override
  State<_ProxyDialog> createState() => _ProxyDialogState();
}

class _ProxyDialogState extends State<_ProxyDialog> {
  final _form = GlobalKey<FormState>();
  late final _host = TextEditingController(text: widget.initial?.host);
  late final _port = TextEditingController(
    text: widget.initial?.port.toString(),
  );
  late var _type = widget.initial?.type ?? ComicProxyType.http;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('手动代理'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<ComicProxyType>(
            value: _type,
            decoration: const InputDecoration(labelText: '类型'),
            items: const [
              DropdownMenuItem(value: ComicProxyType.http, child: Text('HTTP')),
              DropdownMenuItem(
                value: ComicProxyType.socks5,
                child: Text('SOCKS5'),
              ),
            ],
            onChanged: (value) => setState(() => _type = value!),
          ),
          TextFormField(
            controller: _host,
            decoration: const InputDecoration(labelText: '服务器地址'),
            keyboardType: TextInputType.url,
            validator:
                (value) =>
                    ComicProxyEndpoint.parse(value ?? '', '1', _type) == null
                        ? '请输入主机名或 IP 地址'
                        : null,
          ),
          TextFormField(
            controller: _port,
            decoration: const InputDecoration(labelText: '端口'),
            keyboardType: TextInputType.number,
            validator:
                (value) =>
                    ComicProxyEndpoint.parse('localhost', value ?? '', _type) ==
                            null
                        ? '请输入 1–65535 的端口'
                        : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(
              context,
              ComicProxyEndpoint.parse(_host.text, _port.text, _type),
            );
          }
        },
        child: const Text('保存'),
      ),
    ],
  );
}
