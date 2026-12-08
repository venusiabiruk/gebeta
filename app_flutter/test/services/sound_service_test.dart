// U3-03: sound effects, music and haptics, with a fake audio engine.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/engine/events.dart';
import 'package:gebeta/services/haptics_service.dart';
import 'package:gebeta/services/sound_service.dart';

class FakeBackend implements AudioBackend {
  FakeBackend({this.filesMissing = false});

  final bool filesMissing;
  final List<SoundEffect> played = [];
  final List<String> music = []; // 'play' and 'stop', in order

  void _check() {
    if (filesMissing) throw Exception('missing file');
  }

  @override
  Future<void> preload(SoundEffect effect) async => _check();

  @override
  Future<void> playEffect(SoundEffect effect) async {
    _check();
    played.add(effect);
  }

  @override
  Future<void> playMusic(String file, double volume) async {
    _check();
    music.add('play');
  }

  @override
  Future<void> stopMusic() async => music.add('stop');
}

void main() {
  late List<String> haptics;
  late FakeBackend backend;
  late GameSoundService sound;

  GameSoundService build(FakeBackend audio) => GameSoundService(
        backend: audio,
        haptics: HapticsService(
          selectionClick: () async => haptics.add('selection'),
          mediumImpact: () async => haptics.add('medium'),
        ),
      );

  setUp(() {
    haptics = [];
    backend = FakeBackend();
    sound = build(backend);
  });

  test('Lift, Sow and Capture play, TurnEnd does not', () {
    sound
      ..onEvent(const LiftEvent(2, 4))
      ..onEvent(const SowEvent(3))
      ..onEvent(const CaptureEvent(8, 2))
      ..onEvent(const TurnEndEvent(TurnEndReason.captured));

    expect(backend.played,
        [SoundEffect.lift, SoundEffect.sow, SoundEffect.capture]);
    expect(haptics, ['medium']);
  });

  test('sound off plays nothing, but haptics still work', () {
    sound
      ..setEnabled(false)
      ..play(SoundEffect.tap)
      ..onEvent(const CaptureEvent(8, 2));

    expect(backend.played, isEmpty);
    expect(haptics, ['selection', 'medium']);
  });

  test('haptics off does not vibrate', () {
    sound
      ..setHapticsEnabled(false)
      ..play(SoundEffect.tap)
      ..onEvent(const CaptureEvent(8, 2));

    expect(haptics, isEmpty);
    expect(backend.played, [SoundEffect.tap, SoundEffect.capture]);
  });

  test('missing files never throw', () async {
    final silent = build(FakeBackend(filesMissing: true));

    await silent.init();
    for (final effect in SoundEffect.values) {
      silent.play(effect);
    }
    silent.setMusicEnabled(true);
    await silent.musicSettled;
    await pumpEventQueue(); // an uncaught error would fail the test here
  });

  test('the music follows the setting', () async {
    sound.setMusicEnabled(true);
    sound.setMusicEnabled(true); // does not start twice
    await sound.musicSettled;
    expect(backend.music, ['play']);

    sound.setMusicEnabled(false);
    await sound.musicSettled;
    expect(backend.music, ['play', 'stop']);
  });

  test('held music stops, and comes back afterwards', () async {
    sound.setMusicEnabled(true);
    await sound.musicSettled;
    sound.holdMusic(true);
    await sound.musicSettled;
    sound.holdMusic(false);
    await sound.musicSettled;

    expect(backend.music, ['play', 'stop', 'play']);
  });

  test('every audio file is in assets/audio', () {
    final files = [for (final e in SoundEffect.values) e.fileName, musicFile];
    for (final file in files) {
      expect(File('assets/audio/$file').existsSync(), true, reason: file);
    }
  });
}
