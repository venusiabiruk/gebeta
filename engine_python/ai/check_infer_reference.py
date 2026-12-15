"""Checks that infer_reference.py gives the same outputs as the .pt model.

    python engine_python/ai/check_infer_reference.py
    python engine_python/ai/check_infer_reference.py --ckpt runs/stage1/best.pt

Without --ckpt a freshly initialised GebetaNet is used. Needs PyTorch.
"""
import argparse
import json
import os
import random
import sys
import tempfile
from pathlib import Path

import torch

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))

import export  # noqa: E402
import infer_reference as ref  # noqa: E402
from gebeta.engine import (apply_move, encode, is_game_over,  # noqa: E402
                           legal_moves, new_game)
from model import GebetaNet  # noqa: E402

TOLERANCE = 1e-4
POSITIONS = 1000


def positions(count, seed):
    """encode() of positions reached by random play."""
    rng = random.Random(seed)
    found = []
    while len(found) < count:
        state = new_game(rng.randrange(2))
        while not is_game_over(state) and len(found) < count:
            found.append(encode(state))
            state, _ = apply_move(state, rng.choice(legal_moves(state)))
    return found


def largest_difference(net, model, encoded):
    """The largest gap between the two on any logit or value."""
    with torch.no_grad():
        logits, values = net(torch.tensor(encoded, dtype=torch.float32) / 48)
    worst = 0.0
    for row, expected_logits, expected_value in zip(encoded, logits, values):
        got_logits, got_value = ref.forward(model, row)
        worst = max(worst, abs(got_logits - expected_logits.numpy()).max(),
                    abs(got_value - expected_value.item()))
    return float(worst)


def main():
    parser = argparse.ArgumentParser(description="Compare the reference with a .pt model.")
    parser.add_argument("--ckpt", type=Path, help="checkpoint to check (default: a new net)")
    args = parser.parse_args()

    torch.manual_seed(1)
    net = GebetaNet()
    if args.ckpt:
        net.load_state_dict(export.load_checkpoint(args.ckpt))
    net.eval()

    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "model_weights.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(export.build_from_state_dict(net.state_dict()), f)
        model = ref.load(path)

    worst = largest_difference(net, model, positions(POSITIONS, seed=1))
    print("largest difference over %d positions: %.2e (limit %.0e)"
          % (POSITIONS, worst, TOLERANCE))
    if worst >= TOLERANCE:
        sys.exit("FAIL: the reference does not match the model")
    print("ok")


if __name__ == "__main__":
    main()