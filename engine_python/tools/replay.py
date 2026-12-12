"""Replay a game recorded by the app and compare the result with the Python engine.

Usage (paste the whole line the app printed, inside quotes):
    python3 engine_python/tools/replay.py "GEBETA first=0 moves=2,7 pits=28,20 winner=0"
"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from gebeta.engine import apply_move, final_pits, is_game_over, new_game, winner  # noqa: E402

LINE = re.compile(r"first=([01]) moves=([\d,]+) pits=(\d+),(\d+) winner=(-?\d+)")


def check(line):
    """Return a list of differences. An empty list means the game matches."""
    found = LINE.search(line)
    if not found:
        return ["the line is not in the expected form"]
    first, moves, pit0, pit1, app_winner = found.groups()
    app_pits = (int(pit0), int(pit1))

    state = new_game(int(first))
    for number, hole in enumerate((int(m) for m in moves.split(",")), start=1):
        if is_game_over(state):
            return [f"Python says the game was already over before move {number}"]
        try:
            state, _ = apply_move(state, hole)
        except ValueError as error:
            return [f"move {number}: {error}"]

    if not is_game_over(state):
        return [f"Python says the game is not over: holes {list(state.holes)}"]

    differences = []
    if final_pits(state) != app_pits:
        differences.append(f"pits: app {app_pits}, Python {final_pits(state)}")
    if winner(state) != int(app_winner):
        differences.append(f"winner: app {app_winner}, Python {winner(state)}")
    return differences


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    differences = check(" ".join(sys.argv[1:]))
    if differences:
        print("DIFFERENT")
        for difference in differences:
            print("  " + difference)
        return 1
    print("MATCH: winner and both pits equal Python")
    return 0


if __name__ == "__main__":
    sys.exit(main())
