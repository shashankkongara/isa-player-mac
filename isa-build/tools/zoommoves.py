#!/usr/bin/env python3
"""Reads a zoomrec frame list (r<n>.txt) and finds every separate move of the picture's edges.
Pass mark for one press of B: exactly one move, then the edges stay put to the end of the recording
(no second zoom). Uses each edge separately and ignores an edge whose frames are dark (bright < 10),
where content can be mistaken for a bar.
Prints: "moves N | <start>-<end>s top a->b bottom c->d | ... | still after: X s"  """
import re, sys
rows = []
for line in open(sys.argv[1]):
    m = re.match(r"\s*\d+\s+([\d.]+) top\s+(-?\d+) bottom\s+(-?\d+) height\s+(\d+) bright\s+(\d+)", line)
    if m: rows.append(tuple(float(m.group(1)) if i == 0 else int(m.group(i + 1)) for i in range(5)))
if len(rows) < 3: print("moves ? | too few frames"); sys.exit()
moves = []; cur = None
for a, b in zip(rows, rows[1:]):
    if b[1] < 0 or a[1] < 0:   # black frame
        continue
    dt, db = abs(b[1] - a[1]), abs(b[2] - a[2])
    moving = dt > 2 or (db > 2 and b[4] >= 10)
    if moving:
        if cur and b[0] - cur["end"] <= 0.15: cur["end"] = b[0]; cur["t1"], cur["b1"] = b[1], b[2]
        else:
            cur = {"start": a[0], "end": b[0], "t0": a[1], "b0": a[2], "t1": b[1], "b1": b[2]}; moves.append(cur)
# ignore tiny wobbles (< 4 px total) from content, and the control bar or a message appearing or going
# at the bottom (the bottom edge jumps by 100+ px within a frame or two while the top stays still)
moves = [m for m in moves if abs(m["t1"] - m["t0"]) >= 4 or abs(m["b1"] - m["b0"]) >= 4]
moves = [m for m in moves if not (abs(m["t1"] - m["t0"]) < 3 and abs(m["b1"] - m["b0"]) > 100 and m["end"] - m["start"] < 0.05)]
desc = " | ".join(f'{m["start"]:.2f}-{m["end"]:.2f}s top {m["t0"]}->{m["t1"]} bottom {m["b0"]}->{m["b1"]}' for m in moves)
still = rows[-1][0] - (moves[-1]["end"] if moves else rows[0][0])
print(f"moves {len(moves)} | {desc} | still after: {still:.1f} s")
