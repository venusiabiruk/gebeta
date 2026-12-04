import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../board_painter.dart';
import '../board_palette.dart';

/// The count of the seeds in the player's hand, as a pill that follows the
/// flying seed. The board (BoardGame) places, fills and shows it.
class HandComponent extends PositionComponent {
  HandComponent({required this.palette, super.priority})
      : super(anchor: Anchor.center);

  BoardPalette palette;

  /// Seeds in the hand.
  int count = 0;

  bool visible = false;

  @override
  void render(Canvas canvas) {
    if (!visible) return;
    // The component is as big as a hole; the pill is a quarter of its height,
    // like the count pill of a hole.
    paintPill(
      canvas,
      Offset(size.x / 2, size.y / 2),
      '$count',
      size.y * 0.25,
      palette,
    );
  }
}
