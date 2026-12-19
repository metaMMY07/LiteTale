import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'kira_loading_indicator.dart';

/// Kira v1.7.8 uses material3_expressive_loading_indicator 0.1.2.
/// Keep its 650 ms spring-driven morph cadence (including the settling pause),
/// 4666 ms global rotation and original seven shapes. The circular implementation
/// is vendored unchanged apart from reduced-motion lifecycle support, because the
/// package declares Dart 3.8 while LiteTale currently builds with Dart 3.7.
class ExpressiveLoadingIndicator extends StatelessWidget {
  const ExpressiveLoadingIndicator({super.key, this.size = 48, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => KiraExpressiveLoadingIndicator(
    color: color,
    constraints: BoxConstraints.tightFor(width: size, height: size),
    semanticsLabel: context.ui('正在加载'),
  );
}

class CenteredLoadingIndicator extends StatelessWidget {
  const CenteredLoadingIndicator({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: ExpressiveLoadingIndicator());
}
