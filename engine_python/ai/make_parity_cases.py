"""make_parity_cases.py: the outputs the Dart network must match (guide section 5).

Run from the repo root, and again every time the weights file changes:
    python engine_python/ai/make_parity_cases.py

Writes tests/model_parity_cases.json: 50 positions with the logits and value of
infer_reference.py on the app's weights file.
"""
import json
import random
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))

import infer_reference as ref  # noqa: E402
from gebeta.engine import (apply_move, encode, is_game_over,  # noqa: E402
                           legal_moves, new_game)

WEIGHTS_FILE = "app_flutter/assets/model/model_weights.json"
OUT = REPO_ROOT / "tests" / "model_parity_cases.json"
COUNT = 50
SEED = 1
TOLERANCE = 0.0001

# encode(): the mover's 6 holes, the other 6 holes, the mover's pit, the other pit.
# Every one holds the 48 seeds of the game.
EXTREMES = [
    [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 24, 24],  # every hole empty
    [0, 0, 0, 0, 0, 0, 4, 4, 4, 4, 4, 4, 12, 12],  # the mover's side empty
    [4, 4, 4, 4, 4, 4, 0, 0, 0, 0, 0, 0, 12, 12],  # the other side empty
    [40, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 4],   # 40 seeds in one hole
    [0, 0, 0, 0, 0, 40, 1, 1, 1, 1, 1, 1, 1, 1],
    [0, 0, 0, 0, 0, 1, 40, 0, 0, 0, 0, 0, 3, 4],
    [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 48, 0],   # every seed in one pit
    [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 48],
]


def positions(count=COUNT, seed=SEED):
    """The opening, the extremes, then different positions from random play."""
    found = [list(encode(new_game()))] + [list(e) for e in EXTREMES]
    rng = random.Random(seed)
    while len(found) < count:
        state = new_game(rng.randrange(2))
        while not is_game_over(state) and len(found) < count:
            encoded = list(encode(state))
            # about one position in five: cases from all stages of many games
            if rng.random() < 0.2 and encoded not in found:
                found.append(encoded)
            state, _ = apply_move(state, rng.choice(legal_moves(state)))
    return found


def build(model):
    cases = []
    for number, encoded in enumerate(positions(), start=1):
        logits, value = ref.forward(model, encoded)
        cases.append({"name": "parity-%03d" % number, "encoded": encoded,
                      "logits": logits.tolist(), "value": value})
    return {"version": 1, "tolerance": TOLERANCE, "weights_file": WEIGHTS_FILE,
            "cases": cases}


def main():
    data = build(ref.load(REPO_ROOT / WEIGHTS_FILE))
    rows = ",\n".join("  " + json.dumps(case) for case in data["cases"])
    header = json.dumps({k: v for k, v in data.items() if k != "cases"})
    OUT.write_text(header[:-1] + ', "cases": [\n' + rows + "\n]}\n", encoding="utf-8")
    print("Wrote %s (%d cases)" % (OUT, len(data["cases"])))


if __name__ == "__main__":
    main()