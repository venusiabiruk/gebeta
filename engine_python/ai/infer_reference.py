"""infer_reference.py: the reference forward pass (guide section 6).

Reads only the exported JSON and computes with numpy float64. The Dart network
must match these numbers within 1e-4.

    x[i]   = encoded[i] / input_scale
    a1     = relu(h1.weights x + h1.bias)
    a2     = relu(h2.weights a1 + h2.bias)
    logits = policy.weights a2 + policy.bias
    value  = tanh(value.weights a2 + value.bias)

weights[o][i] is the weight from input i to output o. The logits are not masked:
choosing a legal move is the caller's job.
"""
import json

import numpy as np

FORMAT = "gebeta-mlp"
VERSION = 1
LAYER_NAMES = ("h1", "h2", "policy", "value")


def load(path):
    """The weights file as {"input_scale": s, name: (weights, bias), ...}."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    if data.get("format") != FORMAT or data.get("version") != VERSION:
        raise ValueError("%s: not a %s version %d file (format %r, version %r)"
                         % (path, FORMAT, VERSION, data.get("format"),
                            data.get("version")))
    model = {"input_scale": data["input_scale"]}
    for layer in data["layers"]:
        weights = np.array(layer["weights"], dtype=np.float64)
        bias = np.array(layer["bias"], dtype=np.float64)
        if weights.shape != (layer["out"], layer["in"]) or bias.shape != (layer["out"],):
            raise ValueError("%s: layer %s has the wrong shape" % (path, layer["name"]))
        model[layer["name"]] = (weights, bias)
    missing = [name for name in LAYER_NAMES if name not in model]
    if missing:
        raise ValueError("%s: missing layers %s" % (path, ", ".join(missing)))
    return model


def relu(x):
    return np.maximum(x, 0.0)


def linear(layer, x):
    weights, bias = layer
    return weights @ x + bias


def forward(model, encoded):
    """(6 policy logits, value) for one encode(state): 14 seed counts."""
    x = np.array(encoded, dtype=np.float64) / model["input_scale"]
    a1 = relu(linear(model["h1"], x))
    a2 = relu(linear(model["h2"], a1))
    logits = linear(model["policy"], a2)
    value = np.tanh(linear(model["value"], a2))[0]
    return logits, float(value)