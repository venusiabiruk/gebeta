import 'dart:async';

import 'package:flame_audio/flame_audio.dart';

import '../engine/events.dart';
import 'haptics_service.dart';

/// Every sound effect. The files live in assets/audio/.
enum SoundEffect {
  tap('tap.wav', 0.6),
  lift('lift.wav', 0.6),
  sow('sow.wav', 0.35), // plays many times in a row: keep it quiet
  capture('capture.wav', 1.0), // the loudest effect
  win('win.wav', 0.8),
  lose('lose.wav', 0.7), // gentle, not harsh
  draw('draw.wav', 0.7);

  const SoundEffect(this.fileName, this.volume);

  final String fileName;
  final double volume;
}

const String musicFile = 'music_loop.mp3';
const double musicVolume = 0.25; // quieter than the effects

/// What the app needs for sound, music and haptics. Nothing here ever throws.
abstract class SoundService {
  void setEnabled(bool enabled); // sound effects
  void setMusicEnabled(bool enabled);
  void setHapticsEnabled(bool enabled);

  /// Keeps the music quiet for a while, for example on the result screen.
  void holdMusic(bool hold);

  void play(SoundEffect effect);
  void onEvent(GameEvent event);
}

/// Silent. Tests get this one, so they never touch the audio plugin.
class NoopSoundService implements SoundService {
  @override
  void setEnabled(bool enabled) {}

  @override
  void setMusicEnabled(bool enabled) {}

  @override
  void setHapticsEnabled(bool enabled) {}

  @override
  void holdMusic(bool hold) {}

  @override
  void play(SoundEffect effect) {}

  @override
  void onEvent(GameEvent event) {}
}

/// A small wrapper so that tests can replace the real audio engine.
abstract class AudioBackend {
  Future<void> preload(SoundEffect effect);
  Future<void> playEffect(SoundEffect effect);
  Future<void> playMusic(String file, double volume);
  Future<void> stopMusic();
}

/// The real one, using flame_audio. Files are looked up in assets/audio/.
class FlameAudioBackend implements AudioBackend {
  // A pool reuses a few players, so quick sounds do not create new ones.
  final Map<SoundEffect, AudioPool> _pools = {};

  @override
  Future<void> preload(SoundEffect effect) async {
    await FlameAudio.audioCache.load(effect.fileName); // fails if missing
    _pools[effect] =
        await FlameAudio.createPool(effect.fileName, maxPlayers: 3);
  }

  @override
  Future<void> playEffect(SoundEffect effect) async {
    await _pools[effect]?.start(volume: effect.volume);
  }

  @override
  Future<void> playMusic(String file, double volume) async {
    await FlameAudio.audioCache.load(file); // fails if missing
    // Pauses the music while the app is in the background.
    await FlameAudio.bgm.initialize();
    await FlameAudio.bgm.play(file, volume: volume);
  }

  @override
  Future<void> stopMusic() async {
    await FlameAudio.bgm.stop();
  }
}

class GameSoundService implements SoundService {
  GameSoundService({AudioBackend? backend, HapticsService? haptics})
      : _backend = backend ?? FlameAudioBackend(),
        _haptics = haptics ?? HapticsService();

  final AudioBackend _backend;
  final HapticsService _haptics;

  bool _soundOn = true;
  bool _musicOn = false; // the same default as SettingsStore
  bool _musicHeld = false;
  bool _musicPlaying = false;

  // Music changes run one after another, so quick toggles cannot overlap.
  Future<void> _musicQueue = Future<void>.value();

  /// Completes when the music has caught up with the latest change.
  Future<void> get musicSettled => _musicQueue;

  /// Loads the effects, so the first sound has no delay.
  /// A missing file is skipped.
  Future<void> init() async {
    for (final effect in SoundEffect.values) {
      try {
        await _backend.preload(effect);
      } catch (_) {
        // The file is missing or cannot be read: this effect stays silent.
      }
    }
  }

  @override
  void setEnabled(bool enabled) => _soundOn = enabled;

  @override
  void setMusicEnabled(bool enabled) {
    _musicOn = enabled;
    _updateMusic();
  }

  @override
  void setHapticsEnabled(bool enabled) => _haptics.setEnabled(enabled);

  @override
  void holdMusic(bool hold) {
    _musicHeld = hold;
    _updateMusic();
  }

  @override
  void play(SoundEffect effect) {
    // Haptics have their own setting, so they work with the sound off.
    if (effect == SoundEffect.tap) unawaited(_haptics.tap());
    if (_soundOn) unawaited(_playQuietly(effect));
  }

  /// Lift, Sow and Capture have a sound. TurnEnd does nothing.
  @override
  void onEvent(GameEvent event) {
    switch (event) {
      case LiftEvent():
        play(SoundEffect.lift);
      case SowEvent():
        play(SoundEffect.sow);
      case CaptureEvent():
        unawaited(_haptics.capture());
        play(SoundEffect.capture);
      case TurnEndEvent():
        break;
    }
  }

  Future<void> _playQuietly(SoundEffect effect) async {
    try {
      await _backend.playEffect(effect);
    } catch (_) {
      // Missing file or audio error: stay silent.
    }
  }

  void _updateMusic() {
    _musicQueue = _musicQueue.then((_) async {
      final wanted = _musicOn && !_musicHeld;
      if (wanted == _musicPlaying) return;
      try {
        if (wanted) {
          await _backend.playMusic(musicFile, musicVolume);
        } else {
          await _backend.stopMusic();
        }
        _musicPlaying = wanted;
      } catch (_) {
        // Missing music file or audio error: stay silent.
      }
    });
  }
}
