import 'package:wild/l10n/app_strings.dart';
import 'package:wild/widgets/platform_controls.dart';
import 'package:flutter/material.dart';
import 'package:wild/sources/shelf_session.dart';
import 'package:wild/sources/source_api.dart' show clearShelfSessionCache;
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/left_aligned_scrollable.dart';

/// Native provider login; only the returned refresh token is retained.
class ShelfLoginPage extends StatefulWidget {
  const ShelfLoginPage({super.key, this.login});
  final Future<void> Function(String email, String password)? login;
  @override
  State<ShelfLoginPage> createState() => _ShelfLoginPageState();
}

class _ShelfLoginPageState extends State<ShelfLoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (widget.login ?? ShelfSession.instance.login)(
        _email.text.trim(),
        _password.text,
      );
      _password.clear();
      clearShelfSessionCache();
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error is StateError ? error.message : '登录失败，请检查网络后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.ui('登录轻书架'))),
    body: SafeArea(
      child: LeftAlignedScrollView(
        phoneInset: 24,
        tabletInset: 32,
        topInset: 24,
        bottomInset: 24,
        child: AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (usesMaterialYou)
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Icon(
                        Icons.auto_stories_rounded,
                        size: 36,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  )
                else
                  Icon(
                    Icons.auto_stories_rounded,
                    size: 56,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                const SizedBox(height: 20),
                Text(
                  context.ui('轻书架账号'),
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  context.ui('使用轻书架的邮箱和密码登录。登录状态会保留，切换书源时无需重复登录。'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                AppTextFormField(
                  controller: _email,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: context.ui('邮箱'),
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator:
                      (value) =>
                          value != null && value.trim().contains('@')
                              ? null
                              : '请输入邮箱',
                ),
                const SizedBox(height: 16),
                AppTextFormField(
                  controller: _password,
                  enabled: !_busy,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: context.ui('密码'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: AppIconButton(
                      tooltip:
                          _obscure ? context.ui('显示密码') : context.ui('隐藏密码'),
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator:
                      (value) =>
                          value == null || value.isEmpty ? '请输入密码' : null,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child:
                        usesMaterialYou
                            ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(
                                  materialInnerRadius,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 18,
                                    color:
                                        Theme.of(
                                          context,
                                        ).colorScheme.onErrorContainer,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: TextStyle(
                                        color:
                                            Theme.of(
                                              context,
                                            ).colorScheme.onErrorContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                            : Text(
                              _error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                  ),
                const SizedBox(height: 24),
                AppButton.filled(
                  onPressed: _busy ? null : _submit,
                  child:
                      usesMaterialYou
                          ? Text(_busy ? context.ui('正在登录…') : context.ui('登录'))
                          : Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Text(
                              _busy ? context.ui('正在登录…') : context.ui('登录'),
                            ),
                          ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
