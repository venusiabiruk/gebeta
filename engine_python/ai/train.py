"""train.py: teaches GebetaNet to imitate depth-8 minimax (guide, Person 2 step 4).

Run from the repo root:
    python engine_python/ai/train.py --data data/stage1.npz --epochs 20 --out runs/stage1

The loss is cross entropy of the masked policy logits against the target
distribution, plus 0.5 x the mean squared error of the value. A tenth of the
positions are held out and never trained on.

Writes into <out>:
    best.pt      state_dict of the epoch with the best holdout agreement
    config.json  the settings of the run, with the seed
    log.csv      one row per epoch
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
import torch
from torch.nn import functional as F

sys.path.insert(0, str(Path(__file__).resolve().parent))

from model import GebetaNet  # noqa: E402

LEARNING_RATE = 1e-3
BATCH = 256
HOLDOUT = 0.1
VALUE_WEIGHT = 0.5
ILLEGAL = -1e9
TARGET = 0.85


def masked(logits, mask):
    """Gives illegal moves so low a logit that softmax makes them zero."""
    return logits.masked_fill(~mask, ILLEGAL)


def loss_of(logits, value, policy, target_value, mask):
    """Cross entropy against the target distribution + 0.5 x value MSE."""
    log_probs = F.log_softmax(masked(logits, mask), dim=1)
    cross_entropy = -(policy * log_probs).sum(dim=1).mean()
    return cross_entropy + VALUE_WEIGHT * F.mse_loss(value, target_value)


def agreement(logits, policy, mask):
    """Share of positions where the best legal move is among the minimax best."""
    choice = masked(logits, mask).argmax(dim=1, keepdim=True)
    return (policy.gather(1, choice) > 0).float().mean().item()


def load_data(path):
    """The (x, policy, value, mask) tensors of a make_dataset.py file."""
    with np.load(path) as data:
        return tuple(torch.from_numpy(data[name])
                     for name in ("x", "policy", "value", "mask"))


def split(data, seed):
    """(training, holdout) tensors. The same seed gives the same split."""
    order = torch.randperm(len(data[0]),
                           generator=torch.Generator().manual_seed(seed))
    held = int(len(order) * HOLDOUT)
    return ([t[order[held:]] for t in data], [t[order[:held]] for t in data])


def train_epoch(net, optimizer, data, generator):
    """One pass over the training positions. Returns the mean loss."""
    net.train()
    total = 0.0
    for batch in torch.randperm(len(data[0]), generator=generator).split(BATCH):
        x, policy, value, mask = (t[batch] for t in data)
        loss = loss_of(*net(x), policy, value, mask)
        optimizer.zero_grad()
        loss.backward()
        optimizer.step()
        total += loss.item() * len(batch)
    return total / len(data[0])


@torch.no_grad()
def evaluate(net, data):
    """(loss, top-1 agreement) on the held-out positions."""
    net.eval()
    x, policy, value, mask = data
    logits, predicted = net(x)
    return (loss_of(logits, predicted, policy, value, mask).item(),
            agreement(logits, policy, mask))


def train(data_path, epochs, out, seed):
    """Trains, saves the best epoch and returns its holdout agreement."""
    torch.manual_seed(seed)
    training, holdout = split(load_data(data_path), seed)
    net = GebetaNet()
    optimizer = torch.optim.Adam(net.parameters(), lr=LEARNING_RATE)
    generator = torch.Generator().manual_seed(seed)

    out.mkdir(parents=True, exist_ok=True)
    (out / "config.json").write_text(json.dumps({
        "seed": seed, "data": str(data_path), "epochs": epochs,
        "learning_rate": LEARNING_RATE, "batch": BATCH, "holdout": HOLDOUT,
    }) + "\n")

    best = 0.0
    with open(out / "log.csv", "w", encoding="utf-8") as log:
        log.write("epoch,train_loss,holdout_loss,agreement\n")
        for epoch in range(1, epochs + 1):
            train_loss = train_epoch(net, optimizer, training, generator)
            holdout_loss, score = evaluate(net, holdout)
            saved = score > best
            if saved:
                best = score
                torch.save(net.state_dict(), out / "best.pt")
            log.write("%d,%.4f,%.4f,%.4f\n" % (epoch, train_loss, holdout_loss, score))
            log.flush()
            print("epoch %2d  train loss %.4f  holdout loss %.4f  top-1 %.2f%%%s"
                  % (epoch, train_loss, holdout_loss, 100 * score,
                     "  (saved)" if saved else ""), flush=True)

    print("Best holdout agreement %.2f%%: %s the %d%% target"
          % (100 * best, "above" if best > TARGET else "BELOW", 100 * TARGET))
    return best


def main():
    parser = argparse.ArgumentParser(description="Train GebetaNet.")
    parser.add_argument("--data", type=Path, default=Path("data/stage1.npz"))
    parser.add_argument("--epochs", type=int, default=20)
    parser.add_argument("--out", type=Path, default=Path("runs/stage1"))
    parser.add_argument("--seed", type=int, default=1)
    args = parser.parse_args()
    if args.epochs < 1:
        parser.error("--epochs must be at least 1")
    train(args.data, args.epochs, args.out, args.seed)


if __name__ == "__main__":
    main()
