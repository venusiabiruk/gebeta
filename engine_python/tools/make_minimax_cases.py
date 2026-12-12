"""Write tests/minimax_cases.json (A1-02).

Usage (from the repo root):  python engine_python/tools/make_minimax_cases.py

About 60 positions from random play, searched at depths 1 to 5. Each case holds the
exact value of the position and every best move, from a full window. The answers
come from the plain minimax in ai/check_minimax.py (no pruning), and the script
stops if gebeta/players.py disagrees, so the file never holds a wrong answer.
The Python runner (run_ai_tests.py) and the Dart runner both read this file.
"""
import json
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.dirname(HERE))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "ai"))

from gebeta import players as P  # noqa: E402
from gebeta.engine import apply_move, is_game_over, legal_moves, new_game  # noqa: E402
from check_minimax import plain_answer  # noqa: E402

OUT = os.path.join(ROOT, "tests", "minimax_cases.json")
VERSION = 1
SEED = 2026
ABOUT = ("Minimax cases shared by the Python and Dart engines. Boards list holes 0-11; "
         "pits are [player 0, player 1]. value is the negamax value of the position for the "
         "player to move at the given depth (end of game: (own pit - other pit - other side) "
         "* 10; depth 0: pit difference). best_moves are all legal moves with the best "
         "value, in increasing order, from a full window; [] when the player to move has "
         "no seeds. Answers come from a plain minimax with no pruning.")


def collect(rng):
    """Positions from random play: ordinary, forced (one legal move), game over."""
    ordinary, forced, over = [], [], []
    while min(len(ordinary), len(forced), len(over)) < 1 or len(ordinary) < 200 or len(forced) < 20 or len(over) < 20:
        state = new_game(rng.randint(0, 1))
        while True:
            moves = legal_moves(state)
            if not moves:
                over.append(state)
                break
            if state.turns >= 300:
                break
            (forced if len(moves) == 1 else ordinary).append(state)
            state, _ = apply_move(state, rng.choice(moves))
    return ordinary, forced, over


def case(name, state, depth):
    value, best = plain_answer(state, depth)
    assert P.minimax_value(state, depth) == value, name
    if best:
        assert P.minimax_best_moves(state, depth) == best, name
    return {"name": name, "player": state.player, "holes": list(state.holes),
            "pits": list(state.pits), "turns": state.turns, "depth": depth,
            "value": value, "best_moves": best}


def main():
    rng = random.Random(SEED)
    ordinary, forced, over = collect(rng)
    cases = []
    for i, state in enumerate(rng.sample(ordinary, 46)):
        depth = 1 + i % 5
        cases.append(case(f"random-{i + 1:02d}-depth-{depth}", state, depth))
    for i, state in enumerate(rng.sample(forced, 7)):
        depth = 1 + (i * 2) % 5
        cases.append(case(f"one-legal-move-{i + 1}-depth-{depth}", state, depth))
    for i, state in enumerate(rng.sample(over, 7)):
        depth = 1 + (i * 2) % 5
        cases.append(case(f"game-over-{i + 1}-depth-{depth}", state, depth))
    lines = [json.dumps(c, separators=(",", ":")) for c in cases]
    text = ('{\n "version": %d,\n "about": %s,\n "cases": [\n  %s\n ]\n}\n'
            % (VERSION, json.dumps(ABOUT), ",\n  ".join(lines)))
    with open(OUT, "w") as f:
        f.write(text)
    print(f"wrote {len(cases)} cases to {OUT}")


if __name__ == "__main__":
    main()
