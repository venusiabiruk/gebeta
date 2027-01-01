import 'dart:ui';

/// Records a drawing once and replays it until [key] changes, so that a frame
/// in which nothing changed creates no paints, shaders or text layouts.
class CachedPicture {
  Object? _key;
  Picture? _picture;

  void paint(Canvas canvas, Object key, void Function(Canvas canvas) draw) {
    if (_picture == null || key != _key) {
      dispose();
      final recorder = PictureRecorder();
      draw(Canvas(recorder));
      _picture = recorder.endRecording();
      _key = key;
    }
    canvas.drawPicture(_picture!);
  }

  void dispose() {
    _picture?.dispose();
    _picture = null;
  }
}
