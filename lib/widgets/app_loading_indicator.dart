import 'package:wild/l10n/app_strings.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:wild/widgets/expressive_loading_indicator.dart';

/// A platform-adaptive loading indicator with shared semantics and reduced motion.
class AppLoadingIndicator extends StatelessWidget {
  const AppLoadingIndicator({super.key, this.size, this.color});

  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return ExpressiveLoadingIndicator(size: size ?? 48, color: color);
    }
    final extent = size ?? 24.0;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Semantics(
      label: context.ui('正在加载'),
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox.square(
            dimension: extent,
            child: CupertinoActivityIndicator(
              color: color,
              animating: !reduceMotion,
              radius: extent / 2,
            ),
          ),
        ),
      ),
    );
  }
}

class CenteredLoadingIndicator extends StatelessWidget {
  const CenteredLoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(child: AppLoadingIndicator());
}
