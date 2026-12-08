import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../ai/levels.dart';

/// The possible outcomes of a game.
enum Outcome { win, loss, draw }

/// Statistics per difficulty level, and for two-player games.
/// In two-player games "win" means Player 1 won and "loss" that Player 2 won.
class StatsData {
  const StatsData({this.counts = const {}, this.twoPlayer = const {}});

  final Map<Level, Map<Outcome, int>> counts;
  final Map<Outcome, int> twoPlayer;

  int count(Level level, Outcome outcome) => counts[level]?[outcome] ?? 0;

  /// Games played against this level.
  int games(Level level) =>
      Outcome.values.fold(0, (sum, outcome) => sum + count(level, outcome));

  int twoPlayerCount(Outcome outcome) => twoPlayer[outcome] ?? 0;

  /// Two-player games played.
  int get twoPlayerGames => Outcome.values
      .fold(0, (sum, outcome) => sum + twoPlayerCount(outcome));

  factory StatsData.fromJson(Map<String, dynamic> json) {
    final counts = <Level, Map<Outcome, int>>{};

    for (final level in Level.values) {
      final levelData = json[level.name];
      if (levelData is Map) {
        counts[level] = _outcomesFrom(levelData);
      }
    }

    final twoPlayer = json['twoPlayer'];
    return StatsData(
      counts: counts,
      twoPlayer: twoPlayer is Map ? _outcomesFrom(twoPlayer) : const {},
    );
  }

  Map<String, dynamic> toJson() => {
        for (final entry in counts.entries)
          entry.key.name: _outcomesToJson(entry.value),
        'twoPlayer': _outcomesToJson(twoPlayer),
      };

  static Map<Outcome, int> _outcomesFrom(Map<dynamic, dynamic> data) {
    final outcomes = <Outcome, int>{};
    for (final outcome in Outcome.values) {
      final value = data[outcome.name];
      if (value is int) {
        outcomes[outcome] = value;
      }
    }
    return outcomes;
  }

  static Map<String, int> _outcomesToJson(Map<Outcome, int> outcomes) => {
        for (final entry in outcomes.entries) entry.key.name: entry.value,
      };
}

/// Contract for reading and updating game statistics.
abstract class StatsStore {
  Future<void> reset();

  Future<StatsData> load();

  Future<int?> lastFirstPlayer();

  Future<void> setLastFirstPlayer(int player);

  Future<void> record(Level level, Outcome outcome);

  Future<void> recordTwoPlayer(Outcome outcome);
}

/// Persistent statistics implementation using SharedPreferences.
class SharedPreferencesStatsStore implements StatsStore {
  SharedPreferencesStatsStore(this._preferences);

  final Future<SharedPreferences> _preferences;

  static const _statsKey = 'gebeta_stats';
  static const _lastFirstPlayerKey = 'gebeta_last_first_player';

  @override
  Future<StatsData> load() async {
    final preferences = await _preferences;

    try {
      final raw = preferences.getString(_statsKey);
      if (raw == null) return const StatsData();
      return StatsData.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const StatsData();
    }
  }

  @override
  Future<int?> lastFirstPlayer() async {
    final preferences = await _preferences;
    return preferences.getInt(_lastFirstPlayerKey);
  }

  @override
  Future<void> setLastFirstPlayer(int player) async {
    if (player != 0 && player != 1) {
      throw ArgumentError.value(player, 'player', 'Must be 0 or 1');
    }

    final preferences = await _preferences;
    await preferences.setInt(_lastFirstPlayerKey, player);
  }

  @override
  Future<void> reset() async {
    final preferences = await _preferences;
    await preferences.remove(_statsKey);
  }

  @override
  Future<void> record(Level level, Outcome outcome) async {
    final stats = await load();

    final updated = <Level, Map<Outcome, int>>{
      for (final entry in stats.counts.entries)
        entry.key: Map<Outcome, int>.from(entry.value),
    };

    final levelCounts = updated.putIfAbsent(level, () => {});
    levelCounts[outcome] = (levelCounts[outcome] ?? 0) + 1;

    await _write(StatsData(counts: updated, twoPlayer: stats.twoPlayer));
  }

  @override
  Future<void> recordTwoPlayer(Outcome outcome) async {
    final stats = await load();
    final updated = Map<Outcome, int>.from(stats.twoPlayer);
    updated[outcome] = (updated[outcome] ?? 0) + 1;

    await _write(StatsData(counts: stats.counts, twoPlayer: updated));
  }

  Future<void> _write(StatsData stats) async {
    final preferences = await _preferences;
    await preferences.setString(_statsKey, jsonEncode(stats.toJson()));
  }
}
