"""Checks model_player.py. Run: python engine_python/ai/check_model_player.py

The checks that need PyTorch are skipped when it is not installed.
"""
import json
import os
import random
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import export  # noqa: E402
import model_player as M  # noqa: E402
from gebeta.engine import (GameState, apply_move, encode, is_game_over,  # noqa: E402
                           legal_moves, new_game)


def weights_preferring(scores):
    """A weights file whose policy logits are always [scores]."""
    data = export.build_random_weights(1)
    policy = data["layers"][2]
    policy["weights"] = [[0.0] * 128 for _ in range(6)]
    policy["bias"] = list(scores)
    return data


def positions(count, seed):
    rng = random.Random(seed)
    found = []
    while len(found) < count:
        state = new_game(rng.randrange(2))
        while not is_game_over(state) and len(found) < count:
            found.append(state)
            state, _ = apply_move(state, rng.choice(legal_moves(state)))
    return found


def check_picks_the_largest_legal_logit(folder):
    path = os.path.join(folder, "w.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(weights_preferring([1, 2, 3, 4, 5, 6]), f)
    play = M.model_player(path)
    # Player 0 may play holes 3 and 5; player 1, mirrored, holes 9 and 11.
    holes = (0, 0, 0, 1, 0, 2)
    assert play(GameState(holes + (3, 2, 5, 0, 0, 4), (0, 0), 0, 0), None) == 5
    assert play(GameState((3, 2, 5, 0, 0, 4) + holes, (0, 0), 1, 0), None) == 11


def check_ties_go_to_the_lowest_hole(folder):
    path = os.path.join(folder, "w.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(weights_preferring([0.0] * 6), f)
    assert M.model_player(path)(new_game(), None) == 0


def check_rejects_another_format(folder):
    path = os.path.join(folder, "bad.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"format": "other", "version": 1}, f)
    try:
        M.load_model(path)
    except ValueError:
        return
    raise AssertionError("a file of another format was accepted")


def check_pt_json_and_module_agree(folder):
    import torch
    from model import GebetaNet
    torch.manual_seed(1)
    net = GebetaNet()
    pt = os.path.join(folder, "n.pt")
    exported = os.path.join(folder, "n.json")
    torch.save(net.state_dict(), pt)
    with open(exported, "w", encoding="utf-8") as f:
        json.dump(export.build_from_state_dict(net.state_dict()), f)
    models = [M.load_model(source) for source in (net, pt, exported)]
    for state in positions(200, seed=2):
        outputs = [M.forward(model, encode(state)) for model in models]
        with torch.no_grad():
            logits, value = net(torch.tensor([encode(state)], dtype=torch.float32) / 48)
        for out in outputs:
            assert abs(out["policy"] - logits[0].numpy()).max() < 1e-4
            assert abs(out["value"][0] - value.item()) < 1e-4
        assert len({M.model_player(s)(state, None) for s in (net, pt, exported)}) == 1


def main():
    checks = [check_picks_the_largest_legal_logit, check_ties_go_to_the_lowest_hole,
              check_rejects_another_format, check_pt_json_and_module_agree]
    for check in checks:
        with tempfile.TemporaryDirectory() as folder:
            try:
                check(folder)
            except ImportError as error:
                print("skip  %s (%s)" % (check.__name__, error))
                continue
        print("ok    %s" % check.__name__)


if __name__ == "__main__":
    main()