"""Run the AI checks against the Python engine.

Usage (from the repo root):  python engine_python/run_ai_tests.py
Exit code 0 means every check passed. CI runs this on every push.

It checks the baseline players and the minimax search (A1-01), the minimax cases
of tests/minimax_cases.json and the pruned search against a plain minimax (A1-02).
It also checks the model parity cases of tests/model_parity_cases.json (A3),
which needs numpy.

Every check names what it is checking, and a failure says which value differs.
"""
import json
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from gebeta import players as P  # noqa: E402
from gebeta.engine import (GameState, apply_move, is_game_over,  # noqa: E402
                           legal_moves, new_game, side_total)


# ------------------------------------------------------------------- helpers

def random_positions(count, seed, include_terminal=False):
    """Positions reached by random play from the start position."""
    rng = random.Random(seed)
    positions = []
    while len(positions) < count:
        state = new_game(rng.randint(0, 1))
        while not is_game_over(state) and len(positions) < count:
            positions.append(state)
            state, _ = apply_move(state, rng.choice(legal_moves(state)))
    return positions


def plain_negamax(state, depth):
    """The same value as P.negamax, written the plain way: no pruning and no
    ordering of the moves. A different program for the same definition."""
    moves = legal_moves(state)
    me, them = state.player, 1 - state.player
    if not moves:
        return (state.pits[me] - (state.pits[them] + side_total(state.holes, them))) * 10
    if depth == 0:
        return state.pits[me] - state.pits[them]
    return max(-plain_negamax(apply_move(state, m)[0], depth - 1) for m in moves)


def plain_move_values(state, depth):
    return {m: -plain_negamax(apply_move(state, m)[0], depth - 1) for m in legal_moves(state)}


def check(condition, message):
    if not condition:
        raise AssertionError(message)


def same(name, got, expected):
    check(got == expected, f"{name}: got {got!r}, expected {expected!r}")


EXAMPLE3 = GameState((0, 0, 0, 1, 0, 2, 3, 2, 5, 0, 0, 4), (0, 0), 0, 0)  # legal: 3, 5
START = new_game()


# -------------------------------------------------------------------- checks

def check_random_player():
    rng = random.Random(1)
    seen = set()
    for _ in range(300):
        move = P.random_player(EXAMPLE3, rng)
        check(move in legal_moves(EXAMPLE3), f"move {move} is not legal")
        seen.add(move)
    same("moves seen in 300 draws", seen, {3, 5})
    a = [P.random_player(START, random.Random(7)) for _ in range(5)]
    b = [P.random_player(START, random.Random(7)) for _ in range(5)]
    same("same seed, same moves", a, b)


def check_greedy_player():
    rng = random.Random(2)
    # Hole 3 captures 2 seeds; hole 5 captures nothing: greedy always plays 3.
    same("greedy on spec example 3", {P.greedy_player(EXAMPLE3, rng) for _ in range(50)}, {3})
    # Never a move with a smaller gain than the best one.
    for state in random_positions(300, seed=3):
        move = P.greedy_player(state, rng)
        gains = {m: P._pit_gain(state, m) for m in legal_moves(state)}
        check(gains[move] == max(gains.values()), f"{state}: played {move}, gains {gains}")
    # Ties are broken uniformly: the start position has moves that tie.
    tied = [m for m in legal_moves(START) if P._pit_gain(START, m) == max(P._pit_gain(START, x) for x in legal_moves(START))]
    check(len(tied) > 1, "expected a tie at the start position")
    seen = {P.greedy_player(START, random.Random(s)) for s in range(200)}
    same("moves seen among tied moves", seen, set(tied))


def check_with_randomness():
    def lowest(state, rng):
        return legal_moves(state)[0]

    state = EXAMPLE3  # two legal moves, 3 and 5; lowest plays 3
    rng = random.Random(4)
    never = P.with_randomness(lowest, 0)
    check(all(never(state, rng) == 3 for _ in range(500)), "0 percent must always play the player's move")
    always = P.with_randomness(lowest, 100)
    seen = {always(state, rng) for _ in range(500)}
    same("100 percent plays random moves, so both are seen", seen, {3, 5})
    half = P.with_randomness(lowest, 50)
    draws = 4000
    base = sum(half(state, rng) == 3 for _ in range(draws)) / draws
    # The player's move is played half the time, and a random move (3 or 5) is
    # the same move half of the other half: 0.5 + 0.25.
    check(abs(base - 0.75) < 0.03, f"50 percent: share of the player's move {base:.3f}, expected about 0.75")


def check_negamax_end_of_game():
    # The mover (player 0) has no seeds: the other player keeps the seeds on
    # their side. mine = 18, theirs = 24 + (3 + 1 + 0 + 2) = 30, value (18 - 30) * 10.
    over = GameState((0, 0, 0, 0, 0, 0, 3, 1, 0, 2, 0, 0), (18, 24), 0, 40)
    same("value when the mover has no seeds", P.minimax_value(over, 4), -120)
    same("the same, whatever the depth", P.minimax_value(over, 0), -120)
    # The same position seen by the other player.
    other = GameState(over.holes, over.pits, 1, 40)
    check(legal_moves(other) != [], "player 1 should still have moves")


def check_negamax_depth_zero():
    state = GameState((1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1), (5, 3), 1, 0)
    same("depth 0 is the pit difference for the mover (player 1)", P.minimax_value(state, 0), 3 - 5)
    same("and for player 0", P.minimax_value(GameState(state.holes, state.pits, 0, 0), 0), 5 - 3)


def check_value_definition():
    # The value is the best of minus the values of the positions the moves lead to.
    for state in random_positions(60, seed=5):
        for depth in (1, 2, 3):
            expected = max(-P.minimax_value(apply_move(state, m)[0], depth - 1) for m in legal_moves(state))
            same(f"value of {state} at depth {depth}", P.minimax_value(state, depth), expected)


def check_pruning_does_not_change_the_value():
    for state in random_positions(120, seed=6):
        for depth in (1, 2, 3):
            same(f"pruned value of {state} at depth {depth}",
                 P.minimax_value(state, depth), plain_negamax(state, depth))


def check_best_moves():
    for state in random_positions(60, seed=7):
        for depth in (1, 2, 3):
            values = plain_move_values(state, depth)
            best = max(values.values())
            want = sorted(m for m, v in values.items() if v == best)
            same(f"best moves of {state} at depth {depth}", P.minimax_best_moves(state, depth), want)
    same("best moves when the mover has no seeds",
         P.minimax_best_moves(GameState((0,) * 6 + (3, 1, 0, 2, 0, 0), (18, 24), 0, 40), 3), [])


def check_minimax_player_plays_a_best_move():
    rng = random.Random(8)
    for state in random_positions(100, seed=9):
        for depth in (1, 2, 3):
            move = P.minimax_player(depth)(state, rng)
            best = P.minimax_best_moves(state, depth)
            check(move in best, f"{state} depth {depth}: played {move}, best moves {best}")


def check_minimax_player_chooses_uniformly_among_equal_moves():
    # Find positions with several best moves and see that every one of them is played.
    found = 0
    for state in random_positions(200, seed=10):
        best = P.minimax_best_moves(state, 2)
        if len(best) < 2:
            continue
        found += 1
        seen = {P.minimax_player(2)(state, random.Random(s)) for s in range(80)}
        same(f"moves played at {state}", seen, set(best))
        if found == 8:
            break
    check(found >= 3, f"only {found} positions with tied best moves were found")


def check_depth_must_be_positive():
    for bad in (lambda: P.minimax_player(0), lambda: P.minimax_best_moves(START, 0)):
        try:
            bad()
        except ValueError:
            continue
        raise AssertionError("depth 0 must raise ValueError")


def check_players_play_whole_games():
    kinds = {
        "random": P.random_player,
        "greedy": P.greedy_player,
        "greedy~50": P.with_randomness(P.greedy_player, 50),
        "minimax:2~10": P.with_randomness(P.minimax_player(2), 10),
    }
    names = list(kinds)
    for i, a in enumerate(names):
        for b in names[i:]:
            rng = random.Random(11)
            state = new_game()
            turns = 0
            while not is_game_over(state):
                player = kinds[a] if state.player == 0 else kinds[b]
                move = player(state, rng)
                check(move in legal_moves(state), f"{a} vs {b}: illegal move {move} at {state}")
                state, _ = apply_move(state, move)
                turns += 1
            check(turns <= 300, f"{a} vs {b}: {turns} turns")


def check_search_sizes():
    """The average number of search steps per move, in real games, is close to the
    sizes in the guide (section 6): about 80, 380, 1500 and 5000 at depths 4, 6, 8 and 10."""
    for depth, games, low, high in ((4, 12, 40, 160), (6, 6, 200, 700),
                                   (8, 6, 700, 2600), (10, 3, 2500, 10000)):
        steps = moves = 0
        for g in range(games):
            rng = random.Random(100 + g)
            search = P.minimax_player(depth)
            state = new_game(g % 2)
            while not is_game_over(state):
                P.NODES[0] = 0
                move = search(state, rng)
                steps += P.NODES[0]
                moves += 1
                if rng.random() < 0.1:  # a random move now and then: varied games
                    move = rng.choice(legal_moves(state))
                state, _ = apply_move(state, move)
        average = steps / moves
        check(low <= average <= high,
              f"depth {depth}: {average:.0f} steps per move, expected between {low} and {high}")


MINIMAX_CASES = os.path.join(os.path.dirname(HERE), "tests", "minimax_cases.json")
KNOWN_VERSION = 1


def state_of(case):
    return GameState(tuple(case["holes"]), tuple(case["pits"]), case["player"], case["turns"])


def load_minimax_cases(path=MINIMAX_CASES):
    """The cases of a minimax file. Refuses a version this runner does not know."""
    with open(path) as f:
        data = json.load(f)
    version = data.get("version")
    if version != KNOWN_VERSION:
        raise AssertionError(f"{os.path.basename(path)} version {version} is not "
                             f"{KNOWN_VERSION}; update the runner")
    return data["cases"]


def run_minimax_cases(cases):
    """Failures as (case name, field, expected, got). Empty when all pass."""
    failures = []
    for case in cases:
        state = state_of(case)
        depth = case["depth"]
        got = {"value": P.minimax_value(state, depth),
               "best_moves": P.minimax_best_moves(state, depth) if legal_moves(state) else []}
        for field in ("value", "best_moves"):
            if got[field] != case[field]:
                failures.append((case["name"], field, case[field], got[field]))
    return failures


def check_minimax_cases():
    """Every case of tests/minimax_cases.json: value and best moves (A1-02)."""
    cases = load_minimax_cases()
    check(len(cases) >= 50, f"only {len(cases)} cases")
    failures = run_minimax_cases(cases)
    check(not failures, "; ".join(f"{n}: {f} expected {e!r}, got {g!r}"
                                  for n, f, e, g in failures[:5])
          + (f" ... {len(failures)} cases differ" if failures else ""))


def check_minimax_case_runner_reports_mistakes():
    """The runner refuses an unknown version and names the case and field of a
    wrong answer, so a failing case can be found."""
    import tempfile
    cases = load_minimax_cases()
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "bad_version.json")
        with open(path, "w") as f:
            json.dump({"version": 999, "cases": cases}, f)
        try:
            load_minimax_cases(path)
        except AssertionError as error:
            check("version 999" in str(error), f"unclear message: {error}")
        else:
            raise AssertionError("an unknown version was accepted")
    wrong = [dict(cases[0], value=cases[0]["value"] + 1)]
    failures = run_minimax_cases(wrong)
    same("reported failure", failures, [(cases[0]["name"], "value", cases[0]["value"] + 1,
                                         cases[0]["value"])])


def check_search_agrees_with_plain_minimax():
    """200 random positions, depths 1-4: the pruned search equals a plain minimax
    with no pruning (ai/check_minimax.py, run here as a program)."""
    import subprocess
    script = os.path.join(HERE, "ai", "check_minimax.py")
    result = subprocess.run([sys.executable, script], capture_output=True, text=True)
    check(result.returncode == 0, (result.stdout + result.stderr).strip()[:600])


def check_model_parity_cases():
    """The reference still gives the numbers of tests/model_parity_cases.json on
    the app's weights file, which is what the Dart network is held to (A3)."""
    sys.path.insert(0, os.path.join(HERE, "ai"))
    import infer_reference as ref

    root = os.path.dirname(HERE)
    with open(os.path.join(root, "tests", "model_parity_cases.json")) as f:
        data = json.load(f)
    same("parity file version", data["version"], KNOWN_VERSION)
    check(len(data["cases"]) == 50, f"{len(data['cases'])} parity cases, expected 50")
    model = ref.load(os.path.join(root, data["weights_file"]))
    for case in data["cases"]:
        logits, value = ref.forward(model, case["encoded"])
        got = list(logits) + [value]
        expected = case["logits"] + [case["value"]]
        worst = max(abs(g - e) for g, e in zip(got, expected))
        check(len(got) == len(expected) and worst <= data["tolerance"],
              f"{case['name']}: differs by {worst}; run ai/make_parity_cases.py "
              "again if the weights changed")


CHECKS = [
    check_random_player,
    check_greedy_player,
    check_with_randomness,
    check_negamax_end_of_game,
    check_negamax_depth_zero,
    check_value_definition,
    check_pruning_does_not_change_the_value,
    check_best_moves,
    check_minimax_player_plays_a_best_move,
    check_minimax_player_chooses_uniformly_among_equal_moves,
    check_depth_must_be_positive,
    check_players_play_whole_games,
    check_search_sizes,
    check_minimax_cases,
    check_minimax_case_runner_reports_mistakes,
    check_search_agrees_with_plain_minimax,
    check_model_parity_cases,
]


def main():
    failures = 0
    for check_function in CHECKS:
        name = check_function.__name__.replace("check_", "").replace("_", " ")
        try:
            check_function()
        except AssertionError as error:
            failures += 1
            print(f"FAIL  {name}: {error}")
        else:
            print(f"ok    {name}")
    if failures:
        print(f"{failures} of {len(CHECKS)} checks failed")
        sys.exit(1)
    print(f"OK: all {len(CHECKS)} AI checks passed")


if __name__ == "__main__":
    main()