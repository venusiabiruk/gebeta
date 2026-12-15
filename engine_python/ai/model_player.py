"""model_player.py: lets the network play (guide, Person 2 step 4).

    play = model_player("runs/stage1/best.pt")   # or a weights .json, or a GebetaNet
    hole = play(state, rng)

Every source is turned into the section 6 "gebeta-mlp" weights and run with the
same plain 64-bit math as the Dart code, so a .pt file and its export choose the
same moves. PyTorch is only needed for a .pt file or a module.
"""
import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))

import export  # noqa: E402
from gebeta.engine import decode_move, encode, legal_moves  # noqa: E402


def load_model(path_or_module):
    """(input scale, layers) from a .json path, a .pt path or a torch module.

    A layer is (name, input name or None, weights, bias, activation).
    """
    if hasattr(path_or_module, "state_dict"):
        data = export.build_from_state_dict(path_or_module.state_dict())
    elif str(path_or_module).endswith(".pt"):
        data = export.build_from_state_dict(export.load_checkpoint(path_or_module))
    else:
        with open(path_or_module, encoding="utf-8") as f:
            data = json.load(f)
    if data.get("format") != "gebeta-mlp" or data.get("version") != 1:
        raise ValueError("%s: not a gebeta-mlp version 1 file (format %r, version %r)"
                         % (path_or_module, data.get("format"), data.get("version")))
    layers = [(layer["name"], layer.get("input"),
               np.array(layer["weights"], dtype=np.float64),
               np.array(layer["bias"], dtype=np.float64), layer["activation"])
              for layer in data["layers"]]
    return data["input_scale"], layers


def forward(model, encoded):
    """Every layer's output, by name, for one encode(state). See section 6."""
    scale, layers = model
    x = np.array(encoded, dtype=np.float64) / scale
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
    return values


def model_player(path_or_module):
    """f(state, rng) -> the legal hole with the largest logit (ties: lowest hole)."""
    model = load_model(path_or_module)

    def play(state, rng):
        logits = forward(model, encode(state))["policy"]
        # Output k is the mover's k-th hole; illegal holes are never looked at.
        return max(legal_moves(state),
                   key=lambda hole: (logits[hole - decode_move(state, 0)], -hole))

    return play