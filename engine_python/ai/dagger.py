"""dagger.py: stage 2, improve the model on the positions it reaches (guide step 4).

Run from the repo root:
    python engine_python/ai/dagger.py --start runs/m5/seed2/best.pt \
        --data data/merged.npz --out runs/stage2 --rounds 3

Each round:
  1. The current model plays against itself and against minimax:4 (both sides).
     Positions where the model is to move, with two or more legal moves, that are
     not in the data yet are collected. 10% of the model's moves are random, to
     reach positions it would not choose.
  2. They are labelled with depth-8 minimax and added to the data.
  3. A new network is trained on all the data (train.py).
  4. The four gates are played (export.py --gates) and saved in round<N>/.
The best round by the Master gate (then amateur, greedy, random) is copied to
<out>/best.pt, with its weights file and manifest. Round 0 is the starting model.
A finished step is not repeated if the command is run again.
"""
import argparse
import json
import multiprocessing
import os
import random
import shutil
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))

import export  # noqa: E402
import make_dataset  # noqa: E402
from gebeta.engine import (apply_move, encode, is_game_over,  # noqa: E402
                           legal_moves, new_game)
from gebeta.players import minimax_player  # noqa: E402
from model_player import model_player  # noqa: E402

NAMES = ("x", "policy", "value", "mask")
RANDOM_RATE = 0.1
GAMES_PER_JOB = 20
DEPTH = 8
_players = {}


def _opponent(kind, weights):
    key = (kind, weights)
    if key not in _players:
        _players[key] = (minimax_player(4) if kind == "minimax"
                         else model_player(weights))
    return _players[key]


def play_games(job):
    """Games of one job. Returns the model's decision positions, as States."""
    weights, kind, first, seed = job
    rng = random.Random(seed)
    model = _opponent("model", weights)
    other = _opponent(kind, weights)
    found = []
    for game in range(GAMES_PER_JOB):
        state = new_game(first)
        # In a game against minimax the model is player (game % 2); in self-play
        # it moves for both sides.
        model_side = game % 2
        while not is_game_over(state):
            by_model = kind == "model" or state.player == model_side
            if by_model and len(legal_moves(state)) > 1:
                found.append(state)
            if by_model and rng.random() >= RANDOM_RATE:
                move = model(state, rng)
            elif by_model:
                move = rng.choice(legal_moves(state))
            else:
                move = other(state, rng)
            state, _ = apply_move(state, move)
    return found


def collect(weights, count, seed, known, pool):
    """[count] new positions from self-play and games against minimax:4."""
    found, seen, job = [], set(known), 0
    while len(found) < count:
        jobs = [(weights, ("model", "minimax", "minimax")[(job + i) % 3],
                 (job + i) % 2, seed * 1000003 + job + i) for i in range(12)]
        job += 12
        for states in pool.imap_unordered(play_games, jobs):
            for state in states:
                key = encode(state)
                if key not in seen and len(found) < count:
                    seen.add(key)
                    found.append(state)
    return found


def label_all(states, pool):
    rows = pool.map(_label, states, chunksize=200)
    x, policy, value, mask = zip(*rows)
    return {"x": np.stack(x), "policy": np.stack(policy),
            "value": np.array(value, dtype=np.float32), "mask": np.stack(mask)}


def _label(state):
    return make_dataset.label(state, DEPTH)


def known_positions(arrays):
    return {tuple(row) for row in np.rint(arrays["x"] * 48).astype(int).tolist()}


def score_key(gates):
    """Master first, then amateur, greedy and random."""
    return tuple(gates[name]["score"]
                 for name in ("master", "amateur", "sanity_greedy", "sanity_random"))


def run_gates(checkpoint, folder, games=None):
    """Exports the checkpoint and plays the gates. Saves folder/gates.json."""
    import torch  # noqa: F401  (load_checkpoint needs it)
    weights = folder / "model_weights.json"
    if not (folder / "gates.json").exists():
        export.write_json(weights, export.build_from_state_dict(
            export.load_checkpoint(checkpoint)))
        gates, _ = export.measure_gates(str(weights), games)
        (folder / "gates.json").write_text(json.dumps(gates, indent=1) + "\n")
    return json.loads((folder / "gates.json").read_text())


def main():
    parser = argparse.ArgumentParser(description="Stage 2: retrain on visited positions.")
    parser.add_argument("--start", type=Path, required=True, help="starting .pt")
    parser.add_argument("--data", type=Path, default=Path("data/merged.npz"))
    parser.add_argument("--out", type=Path, default=Path("runs/stage2"))
    parser.add_argument("--rounds", type=int, default=3)
    parser.add_argument("--positions", type=int, default=80000, help="new per round")
    parser.add_argument("--epochs", type=int, default=60)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--gate-games", type=int, default=None, help="games per gate (default 400)")
    args = parser.parse_args()

    import train
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "config.json").write_text(json.dumps({
        "seed": args.seed, "start": str(args.start), "data": str(args.data),
        "rounds": args.rounds, "positions_per_round": args.positions,
        "epochs": args.epochs, "depth": DEPTH, "random_rate": RANDOM_RATE}) + "\n")

    with np.load(args.data) as f:
        arrays = {name: f[name] for name in NAMES}
    checkpoint = args.start
    history = {}

    round0 = args.out / "round0"
    round0.mkdir(exist_ok=True)
    shutil.copy(checkpoint, round0 / "best.pt") if not (round0 / "best.pt").exists() else None
    history[0] = run_gates(round0 / "best.pt", round0, args.gate_games)

    for number in range(1, args.rounds + 1):
        folder = args.out / ("round%d" % number)
        folder.mkdir(exist_ok=True)
        added = folder / "added.npz"
        if not added.exists():
            weights = str((args.out / ("round%d" % (number - 1))
                           / "model_weights.json").resolve())
            with multiprocessing.Pool(os.cpu_count()) as pool:
                states = collect(weights, args.positions,
                                 args.seed * 100 + number, known_positions(arrays), pool)
                print("round %d: labelling %d visited positions" % (number, len(states)),
                      flush=True)
                new = label_all(states, pool)
            np.savez_compressed(added, **new)
        with np.load(added) as f:
            arrays = {name: np.concatenate([arrays[name], f[name]]) for name in NAMES}
        combined = folder / "data.npz"
        np.savez(combined, **arrays)
        if not (folder / "best.pt").exists():
            train.train(combined, args.epochs, folder, args.seed + number)
        combined.unlink()
        history[number] = run_gates(folder / "best.pt", folder, args.gate_games)
        print("round %d gates: %s" % (number, {k: v["score"] for k, v in history[number].items()}),
              flush=True)

    best = max(history, key=lambda n: score_key(history[n]))
    for name in ("best.pt", "model_weights.json", "gates.json"):
        shutil.copy(args.out / ("round%d" % best) / name, args.out / name)
    summary = {"best_round": best, "rounds": history}
    (args.out / "summary.json").write_text(json.dumps(summary, indent=1) + "\n")
    print("best round: %d" % best)
    for number, gates in history.items():
        print("round %d  " % number + "  ".join(
            "%s %.1f%%%s" % (k, 100 * v["score"], "" if v["passed"] else "*")
            for k, v in gates.items()))
    print("(* = gate not passed)")


if __name__ == "__main__":
    main()