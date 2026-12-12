"""A1-02: check the minimax search against a plain minimax with no pruning.

Usage (from the repo root):  python engine_python/ai/check_minimax.py
Exit code 0 means the search agrees with the plain version on 200 random
positions at depths 1 to 4. run_ai_tests.py runs this check too.

The plain version below is written a different way on purpose, so that a mistake
in the pruned search in gebeta/players.py cannot hide in both. It has no alpha-beta
window, no ordering of the moves, and no negation trick: one player maximises and
the other minimises, and every value is read from the point of view of one fixed
player, the player to move at the top.
"""
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

from gebeta import players as P  # noqa: E402
from gebeta.engine import (apply_move, is_game_over, legal_moves,  # noqa: E402
                           new_game, side_total)

POSITIONS = 200
SEED = 4242


def random_positions(count, seed):
    """Positions reached by random play from the start position."""
    rng = random.Random(seed)
    positions = []
    while len(positions) < count:
        state = new_game(rng.randint(0, 1))
        while not is_game_over(state) and len(positions) < count:
            positions.append(state)
            state, _ = apply_move(state, rng.choice(legal_moves(state)))
    return positions


def plain_value(state, depth, root):
    """Value of [state] for player [root]: the root player maximises, the other
    player minimises. No pruning."""
    moves = legal_moves(state)
    mover, other = state.player, 1 - state.player
    sign = 1 if mover == root else -1
    if not moves:  # the mover has no seeds: the game is over
        return sign * (state.pits[mover] - (state.pits[other] + side_total(state.holes, other))) * 10
    if depth == 0:
        return sign * (state.pits[mover] - state.pits[other])
    values = [plain_value(apply_move(state, m)[0], depth - 1, root) for m in moves]
    return max(values) if mover == root else min(values)


def plain_move_values(state, depth):
    """{move: value for the player to move} for every legal move. [depth] >= 1."""
    root = state.player
    return {m: plain_value(apply_move(state, m)[0], depth - 1, root)
            for m in legal_moves(state)}


def plain_answer(state, depth):
    """(value, best_moves) the plain way. best_moves is [] when the game is over
    for the mover. The value of a position with no legal move is its end value."""
    if not legal_moves(state):
        return plain_value(state, depth, state.player), []
    values = plain_move_values(state, depth)
    best = max(values.values())
    return best, sorted(m for m, v in values.items() if v == best)


def main():
    failures = 0
    for index, state in enumerate(random_positions(POSITIONS, SEED)):
        depth = 1 + index % 4
        value, best = plain_answer(state, depth)
        got_value = P.minimax_value(state, depth)
        got_best = P.minimax_best_moves(state, depth)
        if got_value != value or got_best != best:
            failures += 1
            print(f"FAIL position {index} depth {depth}: {state}")
            print(f"  value      got {got_value}, plain {value}")
            print(f"  best moves got {got_best}, plain {best}")
    if failures:
        print(f"{failures} of {POSITIONS} positions differ from the plain minimax")
        sys.exit(1)
    print(f"OK: {POSITIONS} positions, depths 1-4, equal to the plain minimax")


if __name__ == "__main__":
    main()
