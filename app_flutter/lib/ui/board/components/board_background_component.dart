import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../board_painter.dart';
import '../board_palette.dart';
import 'cached_picture.dart';

/// The wooden board behind everything. The game gives it the size of the board.
class BoardBackgroundComponent extends PositionComponent {
  BoardBackgroundComponent({required this.palette, super.priority});

  BoardPalette palette;

  final CachedPicture _picture = CachedPicture();

  @override
  void render(Canvas canvas) {
    final board = Size(size.x, size.y);
    _picture.paint(
      canvas,
      (board, palette),
      (c) => paintBoardBackground(c, board, palette),
    );
  }
}
