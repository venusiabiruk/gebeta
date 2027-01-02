import 'dart:convert'; 
// U3-02: the three stores, on top of a mocked shared_preferences.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ai/levels.dart';
import 'package:gebeta/engine/engine.dart';
import 'package:gebeta/services/saved_game_store.dart';
import 'package:gebeta/services/settings_store.dart';
import 'package:gebeta/services/stats_store.dart';
import 'package:gebeta/state/game_ui_state.dart';
import 'package:gebeta/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

const savedKey = 'gebeta_saved_game';
const statsKey = 'gebeta_stats';

SharedPreferencesSavedGameStore savedStore() =>
    SharedPreferencesSavedGameStore(SharedPreferences.getInstance());
SharedPreferencesStatsStore statsStore() =>
    SharedPreferencesStatsStore(SharedPreferences.getInstance());
SharedPreferencesSettingsStore settingsStore() =>
    SharedPreferencesSettingsStore(SharedPreferences.getInstance());

GameSnapshot snapshot() => GameSnapshot(
      state: GameState(
        holes: const [6, 6, 2, 7, 1, 6, 1, 0, 6, 6, 0, 1],
        pits: const [6, 0],
        player: 1,
        turns: 1,
      ),
      config: const GameConfig(
        mode: GameMode.vsAi,
        level: Level.master,
        firstMove: FirstMove.ai,
      ),
      humanPlayer: 0,
      nextFirstPlayer: 1,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SavedGameStore', () {
    test('round trip', () async {
      await savedStore().save(snapshot());

      final loaded = (await savedStore().load())!;

      expect(loaded.state, snapshot().state);
      expect(loaded.config.mode, GameMode.vsAi);
      expect(loaded.config.level, Level.master);
      expect(loaded.config.firstMove, FirstMove.ai);
      expect(loaded.humanPlayer, 0);
      expect(loaded.nextFirstPlayer, 1);
    });

    test('nothing saved gives null, and clear removes a game', () async {
      expect(await savedStore().load(), isNull);

      await savedStore().save(snapshot());
      await savedStore().clear();

      expect(await savedStore().load(), isNull);
    });

    final unreadable = <String, Object>{
      'text that is not JSON': 'not json {',
      'JSON of the wrong shape': '[1, 2, 3]',
      'missing fields': '{"mode": "vsAi"}',
      'a value that is not text': 42,
    };
    for (final entry in unreadable.entries) {
      test('${entry.key} gives null and is cleared', () async {
        SharedPreferences.setMockInitialValues({savedKey: entry.value});

        expect(await savedStore().load(), isNull);

        final preferences = await SharedPreferences.getInstance();
        expect(preferences.containsKey(savedKey), false);
      });
    }
        final impossible = <String, void Function(Map<String, dynamic>)>{
      'a missing hole': (j) => (j['state']['holes'] as List).removeLast(),
      'negative seeds': (j) {
        j['state']['holes'][0] = -1;
        j['state']['holes'][1] = 13;
      },
      'too many seeds': (j) => j['state']['holes'][0] = 1000,
      'an unknown player': (j) => j['state']['player'] = 2,
      'negative turns': (j) => j['state']['turns'] = -1,
      'an unknown first player': (j) => j['nextFirstPlayer'] = 2,
      'an unknown level': (j) => j['level'] = 'expert',
      'a computer game with no level': (j) => j['level'] = null,
      'a computer game with no human': (j) => j['humanPlayer'] = null,
    };
    for (final entry in impossible.entries) {
      test('${entry.key} gives null and is cleared', () async {
        final json =
            jsonDecode(jsonEncode(snapshot().toJson())) as Map<String, dynamic>;
        entry.value(json);
        SharedPreferences.setMockInitialValues({savedKey: jsonEncode(json)});

        expect(await savedStore().load(), isNull);

        final preferences = await SharedPreferences.getInstance();
        expect(preferences.containsKey(savedKey), false);
      });
    }
  });

  group('StatsStore', () {
    test('counts games, wins, losses and draws per level', () async {
      await statsStore().record(Level.novice, Outcome.win);
      await statsStore().record(Level.novice, Outcome.win);
      await statsStore().record(Level.novice, Outcome.loss);
      await statsStore().record(Level.master, Outcome.draw);

      final stats = await statsStore().load();

      expect(stats.count(Level.novice, Outcome.win), 2);
      expect(stats.count(Level.novice, Outcome.loss), 1);
      expect(stats.games(Level.novice), 3);
      expect(stats.count(Level.master, Outcome.draw), 1);
      expect(stats.games(Level.amateur), 0);
      expect(stats.twoPlayerGames, 0);
    });

    test('counts two-player games separately', () async {
      await statsStore().recordTwoPlayer(Outcome.win);
      await statsStore().recordTwoPlayer(Outcome.draw);
      await statsStore().record(Level.novice, Outcome.loss);

      final stats = await statsStore().load();

      expect(stats.twoPlayerCount(Outcome.win), 1);
      expect(stats.twoPlayerCount(Outcome.draw), 1);
      expect(stats.twoPlayerGames, 2);
      expect(stats.games(Level.novice), 1);
    });

    test('reset sets every count back to zero', () async {
      await statsStore().record(Level.novice, Outcome.win);
      await statsStore().recordTwoPlayer(Outcome.win);

      await statsStore().reset();

      final stats = await statsStore().load();
      expect(stats.games(Level.novice), 0);
      expect(stats.twoPlayerGames, 0);
    });

    test('corrupt JSON gives empty stats, and recording still works', () async {
      SharedPreferences.setMockInitialValues({statsKey: 'not json {'});
      expect((await statsStore().load()).games(Level.novice), 0);

      await statsStore().record(Level.novice, Outcome.win);

      expect((await statsStore().load()).games(Level.novice), 1);
    });

    test('remembers who started last', () async {
      expect(await statsStore().lastFirstPlayer(), isNull);

      await statsStore().setLastFirstPlayer(1);

      expect(await statsStore().lastFirstPlayer(), 1);
    });
  });

  group('SettingsStore', () {
    test('starts with the defaults', () async {
      final store = settingsStore();

      expect(await store.soundEnabled(), true);
      expect(await store.musicEnabled(), false);
      expect(await store.hapticsEnabled(), true);
      expect(await store.animationSpeed(), AnimationSpeed.normal);
      expect(await store.boardTheme(), BoardTheme.darkWood);
    });

    test('round trip', () async {
      final store = settingsStore();
      await store.setSoundEnabled(false);
      await store.setMusicEnabled(true);
      await store.setHapticsEnabled(false);
      await store.setAnimationSpeed(AnimationSpeed.fast);
      await store.setBoardTheme(BoardTheme.lightWood);

      final again = settingsStore();
      expect(await again.soundEnabled(), false);
      expect(await again.musicEnabled(), true);
      expect(await again.hapticsEnabled(), false);
      expect(await again.animationSpeed(), AnimationSpeed.fast);
      expect(await again.boardTheme(), BoardTheme.lightWood);
    });

    test('every key starts with gebeta', () async {
      await settingsStore().setSoundEnabled(false);
      await statsStore().setLastFirstPlayer(0);
      await savedStore().save(snapshot());

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getKeys(), everyElement(startsWith('gebeta')));
    });
  });

  test('a finished two-player game is recorded by the controller', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    // Player 1 has no seeds to move, so the game is over: 28 to 20.
    container.read(gameControllerProvider.notifier).resumeGame(
          GameSnapshot(
            state: GameState(
              holes: const [0, 0, 0, 0, 2, 2, 0, 0, 0, 0, 0, 0],
              pits: const [24, 20],
              player: 1,
            ),
            config: const GameConfig(mode: GameMode.twoPlayers),
            humanPlayer: null,
            nextFirstPlayer: 1,
          ),
        );
    await pumpEventQueue();

    final stats = await statsStore().load();
    expect(stats.twoPlayerCount(Outcome.win), 1);
    expect(stats.twoPlayerGames, 1);
  });
}
