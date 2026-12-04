import '../engine/events.dart';

abstract class SoundService {
  void setEnabled(bool enabled);
  void setMusicEnabled(bool enabled);
  void setHapticsEnabled(bool enabled);
  void onEvent(GameEvent event);
}

class NoopSoundService implements SoundService {
  @override
  void setEnabled(bool enabled) {}

  @override
  void setMusicEnabled(bool enabled) {}

  @override
  void setHapticsEnabled(bool enabled) {}

  @override
  void onEvent(GameEvent event) {}
}
