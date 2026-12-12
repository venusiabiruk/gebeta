/// The three difficulty levels (guide section 6).
enum Level { novice, amateur, master }

/// Which search a level uses.
enum AiKind { greedy, minimax }

/// How a level plays: the search, how deep it looks, and how often it plays a
/// random legal move instead (an integer percent, 0 to 100).
class LevelConfig {
  const LevelConfig({
    required this.kind,
    required this.randomPercent,
    this.depth = 0,
  });

  final AiKind kind;

  /// Turns the minimax search looks ahead. 0 for greedy.
  final int depth;

  /// Percent of the turns on which a random legal move is played instead.
  final int randomPercent;
}

/// Novice: greedy, 50% random moves. Amateur: minimax depth 4, 10% random moves.
/// Master: minimax depth 8, no random moves (or the network, see AiService).
LevelConfig configFor(Level level) {
  switch (level) {
    case Level.novice:
      return const LevelConfig(kind: AiKind.greedy, randomPercent: 50);
    case Level.amateur:
      return const LevelConfig(
        kind: AiKind.minimax,
        depth: 4,
        randomPercent: 10,
      );
    case Level.master:
      return const LevelConfig(
        kind: AiKind.minimax,
        depth: 8,
        randomPercent: 0,
      );
  }
}
