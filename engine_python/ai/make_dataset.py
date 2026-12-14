"""make_dataset.py: training positions labelled by minimax (guide, Person 2 step 4).

Run from the repo root:
    python engine_python/ai/make_dataset.py --positions 200000 --depth 8 \
        --out data/stage1.npz --seed 1

The .npz holds, for N positions:
    x      float32 (N, 14)  encode(state) / 48
    policy float32 (N, 6)   uniform over the best moves, by relative index k
    value  float32 (N,)     tanh(minimax_value / 10)
    mask   bool    (N, 6)   which of the mover's six holes can be played
    seed, depth             the settings that made the file
The settings are also written beside it, as <name>.json.

Labelled chunks are saved in <out>.parts/ as they finish. After a crash, run the
same command again: finished chunks are kept.
"""
import argparse
import json
import multiprocessing
import os
import random
import shutil
import sys
import time
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from gebeta.engine import (GameState, apply_move, encode, is_game_over,  # noqa: E402
                           legal_moves, new_game)
from gebeta.players import (minimax_best_moves, minimax_player,  # noqa: E402
                            minimax_value, random_player)

COLLECT_DEPTH = 4
INPUT_SCALE = 48
VALUE_SCALE = 10
CHUNK = 1000


def collect_positions(count, seed):
    """[count] different positions from games that mix random and depth-4 moves.

    Positions with one legal move and finished games are skipped. Two positions
    are duplicates when encode() is equal: the network cannot tell them apart.
    """
    rng = random.Random(seed)
    searcher = minimax_player(COLLECT_DEPTH)
    positions = []
    seen = set()
    while len(positions) < count:
        state = new_game(rng.randrange(2))
        while len(positions) < count and not is_game_over(state):
            moves = legal_moves(state)
            if len(moves) > 1:
                key = encode(state)
                if key not in seen:
                    seen.add(key)
                    positions.append(state)
            player = random_player if rng.random() < 0.5 else searcher
            state, _ = apply_move(state, player(state, rng))
    return positions


def label(state: GameState, depth):
    """The (x, policy, value, mask) row of one position."""
    start = 0 if state.player == 0 else 6
    best = minimax_best_moves(state, depth)
    policy = np.zeros(6, dtype=np.float32)
    for hole in best:
        policy[hole - start] = 1.0 / len(best)
    mask = np.zeros(6, dtype=bool)
    for hole in legal_moves(state):
        mask[hole - start] = True
    x = np.array(encode(state), dtype=np.float32) / INPUT_SCALE
    value = np.float32(np.tanh(minimax_value(state, depth) / VALUE_SCALE))
    return x, policy, value, mask


def label_chunk(task):
    """Labels one chunk and saves it. The rename makes a part appear only whole."""
    path, positions, depth = task
    x, policy, value, mask = zip(*(label(s, depth) for s in positions))
    temporary = path.with_suffix(".tmp")
    with open(temporary, "wb") as f:
        np.savez(f, x=np.stack(x), policy=np.stack(policy),
                 value=np.array(value, dtype=np.float32), mask=np.stack(mask))
    os.replace(temporary, path)
    return len(positions)


def prepare_parts(parts, settings):
    """Creates the parts folder, and refuses parts made with other settings."""
    parts.mkdir(parents=True, exist_ok=True)
    meta = parts / "settings.json"
    if meta.exists():
        found = json.loads(meta.read_text())
        if found != settings:
            sys.exit("%s was made with %s, not %s. Delete it to start again."
                     % (parts, found, settings))
    else:
        meta.write_text(json.dumps(settings))


def build(out, count, depth, seed, workers, chunk=CHUNK):
    settings = {"positions": count, "depth": depth, "seed": seed, "chunk": chunk}
    parts = out.with_name(out.name + ".parts")
    prepare_parts(parts, settings)

    print("Collecting %d positions..." % count, flush=True)
    positions = collect_positions(count, seed)

    paths = [parts / ("part_%05d.npz" % i) for i in range((count + chunk - 1) // chunk)]
    tasks = [(path, positions[i * chunk:(i + 1) * chunk], depth)
             for i, path in enumerate(paths) if not path.exists()]
    done = count - sum(len(t[1]) for t in tasks)
    print("Labelling %d positions at depth %d with %d workers (%d already done)"
          % (count - done, depth, workers, done), flush=True)

    started, first = time.time(), done
    with multiprocessing.Pool(workers) as pool:
        for finished in pool.imap_unordered(label_chunk, tasks):
            done += finished
            rate = (done - first) / (time.time() - started)
            print("%d/%d, about %.0f min left"
                  % (done, count, (count - done) / rate / 60), flush=True)

    loaded = [np.load(path) for path in paths]
    arrays = {name: np.concatenate([part[name] for part in loaded])
              for name in ("x", "policy", "value", "mask")}
    with open(out, "wb") as f:
        np.savez_compressed(f, seed=seed, depth=depth, **arrays)
    out.with_suffix(".json").write_text(json.dumps(settings) + "\n")
    shutil.rmtree(parts)
    print("Wrote %s (%d positions)" % (out, count))


def main():
    parser = argparse.ArgumentParser(description="Make minimax-labelled positions.")
    parser.add_argument("--positions", type=int, default=200000)
    parser.add_argument("--depth", type=int, default=8)
    parser.add_argument("--out", type=Path, default=Path("data/stage1.npz"))
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--workers", type=int, default=os.cpu_count())
    args = parser.parse_args()
    if args.positions < 1 or args.depth < 1 or args.workers < 1:
        parser.error("--positions, --depth and --workers must be at least 1")
    build(args.out, args.positions, args.depth, args.seed, args.workers)


if __name__ == "__main__":
    main()
