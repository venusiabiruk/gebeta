"""check_model.py: does the app's weights file match the checkpoint? (A3-05)

Run from the repo root, on the machine that has the final best.pt:
    python engine_python/ai/check_model.py

Loads the .pt with PyTorch and the exported JSON with infer_reference.py, and
compares every logit and the value on 1,000 random positions. Exit code 1 if any
differ by 1e-4 or more. Needs PyTorch.
"""
import argparse
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))

import export  # noqa: E402
import infer_reference as ref  # noqa: E402
from check_infer_reference import (POSITIONS, TOLERANCE,  # noqa: E402
                                   largest_difference, positions)
from model import GebetaNet  # noqa: E402


def check(ckpt, weights):
    """The largest difference between the checkpoint and the weights file."""
    net = GebetaNet()
    net.load_state_dict(export.load_checkpoint(ckpt))
    net.eval()
    return largest_difference(net, ref.load(weights), positions(POSITIONS, seed=1))


def main():
    parser = argparse.ArgumentParser(description="Compare a .pt with its export.")
    parser.add_argument("--ckpt", type=Path, default=Path("runs/stage1/best.pt"))
    parser.add_argument("--weights", type=Path, default=export.DEFAULT_OUT)
    args = parser.parse_args()

    worst = check(args.ckpt, args.weights)
    print("largest difference over %d positions: %.2e (limit %.0e)"
          % (POSITIONS, worst, TOLERANCE))
    if not worst < TOLERANCE:  # also fails on NaN
        sys.exit("FAIL: %s does not match %s" % (args.weights, args.ckpt))
    print("ok")


if __name__ == "__main__":
    main()