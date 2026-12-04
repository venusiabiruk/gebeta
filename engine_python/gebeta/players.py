"""Baseline players and the minimax search (guide, section 6).

A player is a function (state, rng) -> hole, where rng is a random.Random. The
caller checks that the game is not over: a player is never asked to move when
legal_moves(state) is empty.

The search is negamax with alpha-beta pruning. Depth counts turns, where one turn
is one apply_move including all its relays. A score is always from the point of
view of the player to move.
"""
import random
from typing import Callable, List

from .engine import GameState, apply_move, legal_moves, side_total

Player = Callable[[GameState, random.Random], int]

# Any integer larger than 1000 will do (guide, section 6): no score gets near it.
INF = 10 ** 6

# Counts the steps (calls of negamax) of every search, so that the size of a
# search can be measured. Reset it to [0] before measuring.
NODES = [0]


def random_player(state: GameState, rng: random.Random) -> int:
    """A uniformly random legal move."""
    return rng.choice(legal_moves(state))


def _pit_gain(state: GameState, hole: int) -> int:
    """How much the mover's pit grows by playing hole."""
    child, _ = apply_move(state, hole)
    return child.pits[state.player] - state.pits[state.player]


def greedy_player(state: GameState, rng: random.Random) -> int:
    """The move with the largest pit gain; uniformly random among ties."""
    moves = legal_moves(state)
    gains = [_pit_gain(state, m) for m in moves]
    best = max(gains)
    return rng.choice([m for m, g in zip(moves, gains) if g == best])


def with_randomness(player: Player, percent: float) -> Player:
    """A player that plays a random legal move [percent]% of the turns and the
    move of [player] the rest of the time.

    A number is drawn uniformly from 0 up to (not including) 100; below
    [percent] a random move is played. So 0 never plays randomly and 100 always
    does."""

    def play(state: GameState, rng: random.Random) -> int:
        if rng.random() * 100 < percent:
            return random_player(state, rng)
        return player(state, rng)

    return play


def negamax(state: GameState, depth: int, alpha: int, beta: int) -> int:
    """The value of [state] for the player to move, searching [depth] turns.

    * The mover has no seeds: the game is over. The other player keeps the seeds
      on their own side, and the value is (mine - theirs) * 10.
    * depth 0: the difference of the pits, mine - theirs.
    * Otherwise: the best of the moves, each valued as minus the value of the
      position it leads to. The 300-turn cap is not applied inside the search.

    Alpha-beta pruning never changes the value that is returned, so the value
    does not depend on the order of the moves; the moves are tried with the
    largest pit gain first only because that prunes more.
    """
    NODES[0] += 1
    moves = legal_moves(state)
    me = state.player
    them = 1 - me
    if not moves:
        mine = state.pits[me]
        theirs = state.pits[them] + side_total(state.holes, them)
        return (mine - theirs) * 10
    if depth == 0:
        return state.pits[me] - state.pits[them]

    children = []
    for move in moves:
        child, _ = apply_move(state, move)
        children.append((child.pits[me] - state.pits[me], child))
    # Largest gain first. The sort is stable: equal gains keep the increasing
    # order of the holes.
    children.sort(key=lambda gain_child: -gain_child[0])

    best = -INF
    for _, child in children:
        value = -negamax(child, depth - 1, -beta, -alpha)
        best = max(best, value)
        alpha = max(alpha, best)
        if alpha >= beta:
            break
    return best


def minimax_value(state: GameState, depth: int) -> int:
    """negamax over the whole window: the exact value of [state]."""
    return negamax(state, depth, -INF, INF)


def minimax_best_moves(state: GameState, depth: int) -> List[int]:
    """Every legal move whose own value is the best, in increasing order.

    The value of a move is -negamax(child, depth - 1, -INF, +INF), searched with
    a full window and no shortcuts, so that ties are found exactly. Used by the
    tests and by the training data, so it may be slow. [depth] is at least 1.
    """
    if depth < 1:
        raise ValueError("depth must be at least 1")
    moves = legal_moves(state)
    values = []
    for move in moves:
        child, _ = apply_move(state, move)
        values.append(-negamax(child, depth - 1, -INF, INF))
    if not values:
        return []
    best = max(values)
    return [m for m, v in zip(moves, values) if v == best]


def minimax_player(depth: int) -> Player:
    """A player that searches [depth] turns ahead and plays a best move, chosen
    uniformly among the equally good ones.

    The legal moves are shuffled, then evaluated in that order with alpha-beta;
    the best move is replaced only by a strictly larger value, so the first of
    the best moves in the shuffled order wins, which is uniform."""
    if depth < 1:
        raise ValueError("depth must be at least 1")

    def play(state: GameState, rng: random.Random) -> int:
        moves = legal_moves(state)
        rng.shuffle(moves)
        best_move = moves[0]
        best_value = -INF
        alpha = -INF
        for move in moves:
            child, _ = apply_move(state, move)
            value = -negamax(child, depth - 1, -INF, -alpha)
            if value > best_value:
                best_value = value
                best_move = move
            alpha = max(alpha, best_value)
        return best_move

    return play