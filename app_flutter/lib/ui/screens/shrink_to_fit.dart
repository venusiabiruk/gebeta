import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Shrinks its child so that it always fits, instead of overflowing.
///
/// The child is laid out at least [minWidth] wide (or as wide as the space,
/// if that is more) and as tall as it needs to be. Then it is scaled down
/// evenly until it fits. It is never scaled up. Used for content that can be
/// too big on a small screen or with large text (NFR-09).
///
/// With [fillHeight] the child is at least as tall as the space, so a Spacer
/// inside it still pushes things to the bottom.
class ShrinkToFit extends StatelessWidget {
  const ShrinkToFit({
    super.key,
    required this.child,
    this.minWidth = 0,
    this.fillHeight = false,
    this.alignment = Alignment.center,
  });

  final Widget child;
  final double minWidth;
  final bool fillHeight;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double? width = constraints.hasBoundedWidth
            ? math.max(constraints.maxWidth, minWidth)
            : (minWidth > 0 ? minWidth : null);
        Widget content = child;
        if (fillHeight && constraints.hasBoundedHeight) {
          content = ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(child: content),
          );
        }
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: SizedBox(width: width, child: content),
        );
      },
    );
  }
}
