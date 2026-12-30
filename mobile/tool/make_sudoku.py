"""Builds assets/games/sudoku.json: Sudoku puzzles with exactly one solution, in four levels.

Each puzzle is stored as two 81-character strings: the puzzle (0 = empty) and its solution.
The daily puzzle is picked by the server from the "medium" list (same puzzle for everyone today).
Run:  python3 tool/make_sudoku.py
"""
import json
import random

rng = random.Random(2026)

ROWS = [[r * 9 + c for c in range(9)] for r in range(9)]
COLS = [[r * 9 + c for r in range(9)] for c in range(9)]
BOXS = [[(br * 3 + r) * 9 + bc * 3 + c for r in range(3) for c in range(3)] for br in range(3) for bc in range(3)]
PEERS = [set() for _ in range(81)]
for unit in ROWS + COLS + BOXS:
    for i in unit:
        PEERS[i].update(j for j in unit if j != i)
PEERS = [sorted(p) for p in PEERS]


def candidates(grid, i):
    used = {grid[j] for j in PEERS[i]}
    return [d for d in range(1, 10) if d not in used]


def solve_count(grid, limit=2):
    """Number of solutions, stopping at `limit` (most-constrained cell first)."""
    best, best_c = -1, None
    for i in range(81):
        if grid[i] == 0:
            c = candidates(grid, i)
            if not c:
                return 0
            if best_c is None or len(c) < len(best_c):
                best, best_c = i, c
                if len(c) == 1:
                    break
    if best < 0:
        return 1
    n = 0
    for d in best_c:
        grid[best] = d
        n += solve_count(grid, limit - n)
        grid[best] = 0
        if n >= limit:
            break
    return n


def full_grid():
    grid = [0] * 81

    def fill(i=0):
        if i == 81:
            return True
        if grid[i]:
            return fill(i + 1)
        c = candidates(grid, i)
        rng.shuffle(c)
        for d in c:
            grid[i] = d
            if fill(i + 1):
                return True
        grid[i] = 0
        return False

    fill()
    return grid


def make(clues_target):
    sol = full_grid()
    grid = sol[:]
    cells = list(range(81))
    rng.shuffle(cells)
    filled = 81
    # First in symmetric pairs, like printed puzzles; then single cells to reach the level.
    for i in cells:
        if filled <= clues_target:
            break
        j = 80 - i
        if grid[i] == 0 or grid[j] == 0:
            continue
        keep_i, keep_j = grid[i], grid[j]
        grid[i] = 0
        grid[j] = 0
        if solve_count(grid[:]) == 1:
            filled -= 1 if i == j else 2
        else:
            grid[i], grid[j] = keep_i, keep_j
    rng.shuffle(cells)
    for i in cells:
        if filled <= clues_target:
            break
        if grid[i] == 0:
            continue
        keep = grid[i]
        grid[i] = 0
        if solve_count(grid[:]) == 1:
            filled -= 1
        else:
            grid[i] = keep
    return ''.join(map(str, grid)), ''.join(map(str, sol)), 81 - grid.count(0)


LEVELS = {'easy': (40, 160), 'medium': (32, 200), 'hard': (27, 140), 'expert': (24, 60)}
out = {}
for name, (clues, count) in LEVELS.items():
    items, seen = [], set()
    while len(items) < count:
        p, s, n = make(clues)
        if p in seen or n > clues + 2:
            continue
        seen.add(p)
        items.append([p, s])
    out[name] = items
    print(name, len(items), 'puzzles, about', clues, 'clues')

with open('assets/games/sudoku.json', 'w') as f:
    json.dump(out, f, separators=(',', ':'))
print('wrote assets/games/sudoku.json')
