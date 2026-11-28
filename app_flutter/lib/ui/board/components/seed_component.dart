import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../board_painter.dart';
import '../board_palette.dart';
import '../pebbles.dart';

/// One pebble in the air: a sown seed on its way to the next hole, or a
/// captured seed on its way to the pit. The board (BoardGame) places it, sizes
/// it and shows or hides it on every frame.
class SeedComponent extends PositionComponent {
  SeedComponent({required this.palette, super.priority})
      : super(anchor: Anchor.center);

  BoardPalette palette;

  /// Hidden seeds are not drawn: the board keeps a few and reuses them.
  bool visible = false;

  /// The pebble color, 0 to [pebbleShades] - 1.
  int shade = 0;

  /// The tilt of the oval, in radians.
  double tilt = 0.5;

  @override
  void render(Canvas canvas) {
    if (!visible) return;
    final radius = size.x / 2;
    paintPebble(
      canvas,
      Offset(radius, size.y / 2),
      radius,
      Pebble(x: 0, y: 0, radius: 1, angle: tilt, shade: shade),
      palette,
    );
  }
}
