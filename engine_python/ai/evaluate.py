"""evaluate.py: the tool that judges players and models (A1-03).

Run from the repo root. Examples:

    python engine_python/ai/evaluate.py greedy random --games 400
    python engine_python/ai/evaluate.py minimax:4~20 greedy~50 --games 200
    python engine_python/ai/evaluate.py model:app_flutter/assets/model/model_weights.json minimax:4
    python engine_python/ai/evaluate.py model:PATH --gate amateur
    python engine_python/ai/evaluate.py --levels

A match is player A against player B. The first player alternates: A moves first
in games 0, 2, 4 ... and second in games 1, 3, 5 ... Every game has its own seed,
so a match gives the same numbers every time. A win counts 1, a draw 0.5.

Player specs:
    random             a random legal move
    greedy             the move with the largest pit gain (ties: uniform)
    greedy~P           greedy, but with P percent random moves
    minimax:D          minimax search D turns ahead
    minimax:D~P        minimax with P percent random moves
    model:PATH         the network in a weights file (section 6, "gebeta-mlp");
                       plays the legal move with the highest policy score

Printed for A: the score, its 95% Wilson range, the score as first and as second
player, and the average margin (A's pit minus B's pit at the end).

--gate NAME prints PASS or FAIL and exits 0 or 1. The gate's player is A, and B
is fixed by the gate:
    sanity_random    A scores at least 95% against random
    sanity_greedy    A scores at least 80% against greedy
    amateur          A scores at least 55% against minimax:4
    master           A scores at least 55% against minimax:8 and at least 85%
                     of the games when A plays first
A is the first argument (default for the gates: the model given with --model).

--levels checks the level marks (400 games each): Novice beats random at least
70%, Amateur beats Novice at least 90%, Master beats Amateur at least 90%. The
players of the three levels are the LEVELS table below (override with
--novice, --amateur, --master and any player spec).
"""
import argparse
import json
import math
import os
import random
import sys
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

from gebeta import players as P  # noqa: E402
from gebeta.engine import (apply_move, decode_move, encode, final_pits,  # noqa: E402
                           is_game_over, legal_moves, new_game)

DEFAULT_GAMES = 400

# The players behind the three levels, when no model is given. Edit here if the
# levels change. (Master falls back to minimax depth 8 when the network's gate
# has not passed: decisions.md, 2026-11-20.)
LEVELS = {
    "novice": "greedy~50",
    "amateur": "minimax:2~10",
    "master": "minimax:8",
}

# gate name -> (opponent spec, minimum score, minimum score as first player or None)
GATES = {
    "sanity_random": ("random", 0.95, None),
    "sanity_greedy": ("greedy", 0.80, None),
    "amateur": ("minimax:4", 0.55, None),
    "master": ("minimax:8", 0.55, 0.85),
}

# level marks: (stronger level or spec, weaker level or spec, minimum score)
LEVEL_MARKS = [
    ("novice", "random", 0.70),
    ("amateur", "novice", 0.90),
    ("master", "amateur", 0.90),
]


# ------------------------------------------------------------------- players

def load_model(path):
    """Weights file -> list of (name, input name, weights, bias, activation)."""
    import numpy as np
    with open(path) as f:
        data = json.load(f)
    if data.get("format") != "gebeta-mlp" or data.get("version") != 1:
        raise ValueError(f"{path}: not a gebeta-mlp version 1 file "
                         f"(format {data.get('format')!r}, version {data.get('version')!r})")
    layers = [(layer["name"], layer.get("input"), np.array(layer["weights"], dtype=np.float64),
               np.array(layer["bias"], dtype=np.float64), layer["activation"])
              for layer in data["layers"]]
    return data["input_scale"], layers


def model_player(path):
    """Plays the legal move with the highest policy score (ties: the lowest hole)."""
    import numpy as np
    scale, layers = load_model(path)

    def play(state, rng):
        x = np.array(encode(state), dtype=np.float64) / scale
        values = {}
        for name, source, weights, bias, activation in layers:
            if source is not None:  # a layer that names its input; else the previous one
                x = values[source]
            y = weights @ x + bias
            if activation == "relu":
                y = np.maximum(y, 0.0)
            elif activation == "tanh":
                y = np.tanh(y)
            values[name] = y
            x = y
        logits = values["policy"]
        moves = legal_moves(state)
        return max(moves, key=lambda hole: (logits[hole - decode_move(state, 0)], -hole))

    return play


def parse_spec(spec):
    """A player spec -> a function (state, rng) -> hole. Raises ValueError."""
    spec = LEVELS.get(spec, spec)
    if spec.startswith("model:"):
        return model_player(spec[len("model:"):])
    base, _, percent = spec.partition("~")
    if percent:
        try:
            percent = float(percent)
        except ValueError:
            raise ValueError(f"bad player spec {spec!r}: {percent!r} is not a number")
        if not 0 <= percent <= 100:
            raise ValueError(f"bad player spec {spec!r}: percent must be 0 to 100")
        return P.with_randomness(parse_spec(base), percent)
    if base == "random":
        return P.random_player
    if base == "greedy":
        return P.greedy_player
    if base.startswith("minimax:"):
        try:
            depth = int(base[len("minimax:"):])
        except ValueError:
            raise ValueError(f"bad player spec {spec!r}: depth must be a whole number")
        if depth < 1:
            raise ValueError(f"bad player spec {spec!r}: depth must be at least 1")
        return P.minimax_player(depth)
    raise ValueError(f"unknown player spec {spec!r} (random, greedy, greedy~P, "
                     f"minimax:D, minimax:D~P, model:PATH)")


_cache = {}


def player_for(spec):
    if spec not in _cache:
        _cache[spec] = parse_spec(spec)
    return _cache[spec]


# --------------------------------------------------------------------- games

def play_game(job):
    """job = (spec A, spec B, game number, base seed). Returns
    (A's score 1/0.5/0, A's margin, A moved first)."""
    spec_a, spec_b, number, base_seed = job
    a_first = number % 2 == 0
    kinds = (player_for(spec_a), player_for(spec_b)) if a_first \
        else (player_for(spec_b), player_for(spec_a))
    rng = random.Random(base_seed + number)
    state = new_game(0)
    while not is_game_over(state):
        move = kinds[state.player](state, rng)
        if move not in legal_moves(state):
            raise RuntimeError(f"illegal move {move} by player {state.player}: {state}")
        state, _ = apply_move(state, move)
    first_pit, second_pit = final_pits(state)
    margin = (first_pit - second_pit) if a_first else (second_pit - first_pit)
    score = 1.0 if margin > 0 else (0.5 if margin == 0 else 0.0)
    return score, margin, a_first


def wilson(score, n, z=1.96):
    """95% Wilson score interval for a rate of [score] out of [n]."""
    p = score / n
    denominator = 1 + z * z / n
    centre = (p + z * z / (2 * n)) / denominator
    radius = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denominator
    return centre - radius, centre + radius


def run_match(spec_a, spec_b, games, pool=None, base_seed=0):
    """Play [games] games of A against B and summarise them."""
    parse_spec(spec_a), parse_spec(spec_b)  # a bad spec fails here, before the pool
    jobs = [(spec_a, spec_b, i, base_seed) for i in range(games)]
    results = pool.map(play_game, jobs, chunksize=2) if pool else [play_game(j) for j in jobs]
    firsts = [r for r in results if r[2]]
    seconds = [r for r in results if not r[2]]
    total = sum(r[0] for r in results)
    low, high = wilson(total, games)
    return {
        "a": spec_a, "b": spec_b, "games": games,
        "score": total / games, "low": low, "high": high,
        "as_first": sum(r[0] for r in firsts) / len(firsts) if firsts else float("nan"),
        "as_second": sum(r[0] for r in seconds) / len(seconds) if seconds else float("nan"),
        "margin": sum(r[1] for r in results) / games,
    }


def describe(result):
    return (f"{result['a']} vs {result['b']}  games {result['games']}\n"
            f"  score for A      {result['score'] * 100:5.1f}%   "
            f"(95% range {result['low'] * 100:.1f}-{result['high'] * 100:.1f})\n"
            f"  as first player  {result['as_first'] * 100:5.1f}%\n"
            f"  as second player {result['as_second'] * 100:5.1f}%\n"
            f"  average margin   {result['margin']:+.1f} seeds")


# --------------------------------------------------------------------- gates

def judge(result, minimum, minimum_first=None):
    """Lines and verdict for one result against its pass marks."""
    lines, ok = [], True
    passed = result["score"] >= minimum
    ok &= passed
    lines.append(f"  score {result['score'] * 100:.1f}% needs at least {minimum * 100:.0f}%: "
                 f"{'ok' if passed else 'too low'}")
    if minimum_first is not None:
        passed = result["as_first"] >= minimum_first
        ok &= passed
        lines.append(f"  as first player {result['as_first'] * 100:.1f}% needs at least "
                     f"{minimum_first * 100:.0f}%: {'ok' if passed else 'too low'}")
    return lines, ok


def run_gate(name, spec_a, games, pool, base_seed):
    opponent, minimum, minimum_first = GATES[name]
    result = run_match(spec_a, opponent, games, pool, base_seed)
    print(describe(result))
    lines, ok = judge(result, minimum, minimum_first)
    print("\n".join(lines))
    print(f"{'PASS' if ok else 'FAIL'}: {name}")
    return ok


def run_levels(games, pool, base_seed, overrides):
    levels = dict(LEVELS, **{k: v for k, v in overrides.items() if v})
    everything = True
    for stronger, weaker, minimum in LEVEL_MARKS:
        a, b = levels.get(stronger, stronger), levels.get(weaker, weaker)
        result = run_match(a, b, games, pool, base_seed)
        print(f"{stronger} ({a}) beats {weaker} ({b})")
        print(describe(result))
        lines, ok = judge(result, minimum)
        print("\n".join(lines))
        print(f"{'PASS' if ok else 'FAIL'}: {stronger} beats {weaker}")
        everything &= ok
    print(f"{'PASS' if everything else 'FAIL'}: level marks")
    return everything


# ----------------------------------------------------------------------- CLI

def main(argv=None):
    parser = argparse.ArgumentParser(description="Judge Gebeta players and models.")
    parser.add_argument("a", nargs="?", help="player A (a player spec)")
    parser.add_argument("b", nargs="?", help="player B (a player spec)")
    parser.add_argument("--games", type=int, default=DEFAULT_GAMES, help="games per match (400)")
    parser.add_argument("--gate", choices=sorted(GATES), help="check a pass mark; exit 0 or 1")
    parser.add_argument("--levels", action="store_true", help="check the level marks")
    parser.add_argument("--novice", help="player spec for Novice (with --levels)")
    parser.add_argument("--amateur", help="player spec for Amateur (with --levels)")
    parser.add_argument("--master", help="player spec for Master (with --levels)")
    parser.add_argument("--seed", type=int, default=0, help="first game seed (0)")
    parser.add_argument("--workers", type=int, default=os.cpu_count() or 1)
    args = parser.parse_args(argv)

    if args.games < 2:
        parser.error("--games must be at least 2")
    if not args.levels and not args.a:
        parser.error("give player A (and player B), or --levels")
    if not args.levels and not args.gate and not args.b:
        parser.error("give player B, or use --gate")
    if args.gate and args.b:
        parser.error("--gate fixes player B; give only player A")
    try:
        specs = [s for s in (args.a, args.b) if s]
        for spec in specs + [s for s in (args.novice, args.amateur, args.master) if s]:
            parse_spec(spec)
    except (ValueError, OSError, KeyError) as error:
        parser.error(str(error))

    with Pool(args.workers) as pool:
        if args.levels:
            ok = run_levels(args.games, pool, args.seed,
                            {"novice": args.novice, "amateur": args.amateur,
                             "master": args.master})
            sys.exit(0 if ok else 1)
        if args.gate:
            sys.exit(0 if run_gate(args.gate, args.a, args.games, pool, args.seed) else 1)
        print(describe(run_match(args.a, args.b, args.games, pool, args.seed)))


if __name__ == "__main__":
    main()
