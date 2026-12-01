#!/usr/bin/env python3
"""build_levels.py - levels/L1..L7.txt  ->  mem/map.mem hdr.mem ent.mem ctl.mem  (T-20, T-22)

Owner: Nattaya.  Spec: RailFlow - Spec: Design, "Level data" and "Track model".

Level file:
  line 1   : time <s> trains <n> gap <half-seconds> gated <0|1> express <0|1>
  13 rows  : 20 characters each
             .  empty      -  W-E     |  N-S      +  crossing
             L  N-E curve  J  N-W     F  S-E      7  S-W
             P  point (controllable)   M  merge (point that trains only enter from a branch)
             E  entry      0-5 station of that colour
             T  tree       H  house  (decoration on an empty tile)
  then     : E<id> col <c> row <r> dir <N|E|S|W>
             P<id> col <c> row <r> trunk <N|E|S|W> turn <L|R>
             M<id> col <c> row <r> trunk <N|E|S|W> turn <L|R>
Rows 11-12 are the river: keep them empty.

Checks (prints PASS/FAIL per level, exit code 1 on any FAIL):
  1. every track tile connects to a neighbour that connects back
  2. R-33: from every entry, some setting of the points reaches every station,
     and every track tile is reachable from at least one entry
  3. no route runs into an empty tile / off the map / back into an entry,
     and no route enters a merge from its trunk side
  4. stations are numbered 0..n-1, at most 15 control items, at most 4 entries
"""
import os, sys, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
N, E, S, W = 0, 1, 2, 3
DIRS = {'N': N, 'E': E, 'S': S, 'W': W}
DXY = {N: (0, -1), E: (1, 0), S: (0, 1), W: (-1, 0)}
T_EMPTY, T_H, T_V, T_NE, T_NW, T_SE, T_SW, T_CROSS, T_POINT, T_ENTRY, T_STATION = range(11)
CURVES = {'L': (T_NE, {N, E}), 'J': (T_NW, {N, W}), 'F': (T_SE, {S, E}), '7': (T_SW, {S, W})}
COLS, ROWS = 20, 13


def opp(d):
    return d ^ 2


def parse(path):
    lines = [l.rstrip('\n') for l in open(path) if l.strip()]
    hdr = dict(zip(lines[0].split()[0::2], map(int, lines[0].split()[1::2])))
    grid = lines[1:1 + ROWS]
    assert len(grid) == ROWS and all(len(r) == COLS for r in grid), f'{path}: grid must be 20x13'
    ents, pts = {}, {}
    for l in lines[1 + ROWS:]:
        m = re.match(r'E(\d+)\s+col\s+(\d+)\s+row\s+(\d+)\s+dir\s+([NESW])', l)
        if m:
            ents[int(m.group(1))] = (int(m.group(2)), int(m.group(3)), DIRS[m.group(4)])
            continue
        m = re.match(r'([PM])(\d+)\s+col\s+(\d+)\s+row\s+(\d+)\s+trunk\s+([NESW])\s+turn\s+([LR])', l)
        if m:
            pts[(int(m.group(3)), int(m.group(4)))] = (m.group(1), int(m.group(2)), DIRS[m.group(5)], 1 if m.group(6) == 'R' else 0)
            continue
        raise SyntaxError(f'{path}: bad line {l!r}')
    return hdr, grid, ents, pts


def point_sides(trunk, turn):
    away = opp(trunk)                       # heading when leaving through the straight side
    div = (away + (1 if turn else 3)) % 4   # heading when leaving through the diverging side
    return trunk, away, div                 # sides: trunk, straight, diverge


def sides_of(ch, c, r, ents, pts):
    if ch in '-':
        return {E, W}
    if ch == '|':
        return {N, S}
    if ch == '+':
        return {N, E, S, W}
    if ch in CURVES:
        return CURVES[ch][1]
    if ch in 'PM':
        return set(point_sides(*pts[(c, r)][2:4]))
    if ch == 'E':
        for _, (ec, er, d) in ents.items():
            if (ec, er) == (c, r):
                return {d}
    return set()


def encode(ch, c, r, ents, pts, grid):
    """12-bit tile word: [11:8] type [7:6] dir [5] turn [3:0] id"""
    if ch == '.':
        return 0
    if ch == 'T':
        return (T_EMPTY << 8) | 1
    if ch == 'H':
        return (T_EMPTY << 8) | 2
    if ch == '-':
        return T_H << 8
    if ch == '|':
        return T_V << 8
    if ch == '+':
        return T_CROSS << 8
    if ch in CURVES:
        return CURVES[ch][0] << 8
    if ch in 'PM':
        kind, pid, trunk, turn = pts[(c, r)]
        return (T_POINT << 8) | (trunk << 6) | (turn << 5) | (pid if kind == 'P' else 15)
    if ch == 'E':
        for eid, (ec, er, d) in ents.items():
            if (ec, er) == (c, r):
                return (T_ENTRY << 8) | (d << 6) | eid
        raise ValueError(f'entry at {c},{r} has no E line')
    if ch in '012345':
        # dir = side where the track connects (for drawing)
        side = 0
        for d in (N, E, S, W):
            nc, nr = c + DXY[d][0], r + DXY[d][1]
            if 0 <= nc < COLS and 0 <= nr < ROWS and opp(d) in sides_of(grid[nr][nc], nc, nr, ents, pts):
                side = d
        return (T_STATION << 8) | (side << 6) | int(ch)
    raise ValueError(f'unknown tile {ch!r}')


def next_dirs(word, d, point_options):
    """All headings a train can leave with, entering this tile with heading d (hardware rule)."""
    t = word >> 8
    if t in (T_H, T_V, T_CROSS, T_ENTRY):
        return [d]
    if t in (T_NE, T_NW, T_SE, T_SW):
        sides = {T_NE: {N, E}, T_NW: {N, W}, T_SE: {S, E}, T_SW: {S, W}}[t]
        entered = opp(d)
        rest = list(sides - {entered})
        return rest if entered in sides else []
    if t == T_POINT:
        trunk, turn = (word >> 6) & 3, (word >> 5) & 1
        _, straight_h, div_h = point_sides(trunk, turn)
        if opp(d) == trunk:
            return [straight_h, div_h] if point_options else [straight_h]
        return [trunk]
    return []


def check(name, hdr, grid, ents, pts, words):
    errs = []
    for r in (11, 12):
        if grid[r] != '.' * COLS:
            errs.append(f'row {r} must stay empty (river)')
    # 1. connectivity
    for r in range(ROWS):
        for c in range(COLS):
            ch = grid[r][c]
            for d in sides_of(ch, c, r, ents, pts):
                nc, nr = c + DXY[d][0], r + DXY[d][1]
                if ch == 'E' and False:
                    continue
                if not (0 <= nc < COLS and 0 <= nr < ROWS):
                    errs.append(f'{ch} at ({c},{r}) runs off the map going {"NESW"[d]}')
                    continue
                nch = grid[nr][nc]
                if nch in '012345':
                    continue
                if opp(d) not in sides_of(nch, nc, nr, ents, pts):
                    errs.append(f'{ch} at ({c},{r}) side {"NESW"[d]} has no matching track at ({nc},{nr})')
    stations = sorted({int(ch) for row in grid for ch in row if ch in '012345'})
    n_stn = len(stations)
    if stations != list(range(n_stn)):
        errs.append(f'stations must be 0..n-1, got {stations}')
    # 2/3. route search: state = (c, r, heading) at tile centre before deciding
    reached_tiles = set()
    for eid, (ec, er, d0) in sorted(ents.items()):
        seen = set()
        stack = [(ec, er, d0)]
        st_reached = set()
        while stack:
            c, r, d = stack.pop()
            if (c, r, d) in seen:
                continue
            seen.add((c, r, d))
            reached_tiles.add((c, r))
            w = words[r][c]
            t = w >> 8
            if t == T_STATION:
                st_reached.add(w & 15)
                continue
            if t == T_POINT and (w & 15) == 15 and opp(d) == (w >> 6) & 3:
                errs.append(f'entry {eid}: merge at ({c},{r}) entered from its trunk side')
            outs = next_dirs(w, d, True)
            if not outs:
                errs.append(f'entry {eid}: train stuck at ({c},{r}) heading {"NESW"[d]}')
            for nd in outs:
                nc, nr = c + DXY[nd][0], r + DXY[nd][1]
                if not (0 <= nc < COLS and 0 <= nr < ROWS):
                    errs.append(f'entry {eid}: route leaves the map at ({c},{r})')
                    continue
                nw = words[nr][nc]
                if nw >> 8 == T_EMPTY:
                    errs.append(f'entry {eid}: route runs into empty tile ({nc},{nr})')
                    continue
                if nw >> 8 == T_ENTRY:
                    errs.append(f'entry {eid}: route runs back into entry ({nc},{nr})')
                    continue
                stack.append((nc, nr, nd))
        missing = set(range(n_stn)) - st_reached
        if missing:
            errs.append(f'R-33: entry {eid} cannot reach station(s) {sorted(missing)}')
    for r in range(ROWS):
        for c in range(COLS):
            if (words[r][c] >> 8) != T_EMPTY and (c, r) not in reached_tiles:
                errs.append(f'R-33: track at ({c},{r}) is unreachable')
    n_ctl = sum(1 for k in pts.values() if k[0] == 'P') + (len(ents) if hdr['gated'] else 0)
    if n_ctl > 15:
        errs.append(f'{n_ctl} control items (max 15)')
    if not 1 <= len(ents) <= 4:
        errs.append('need 1..4 entries')
    pids = sorted(k[1] for k in pts.values() if k[0] == 'P')
    if pids != list(range(len(pids))):
        errs.append(f'point ids must be 0..n-1, got {pids}')
    return errs, n_stn, n_ctl


def main():
    maps = [[0] * 4096]
    hdrs, entw, ctl = [0] * 8, [0] * 8, [0] * 128
    mapw = [0] * 4096
    ok = True
    summary = []
    for lv in range(7):
        path = os.path.join(ROOT, 'levels', f'L{lv + 1}.txt')
        hdr, grid, ents, pts = parse(path)
        words = [[encode(grid[r][c], c, r, ents, pts, grid) for c in range(COLS)] for r in range(ROWS)]
        errs, n_stn, n_ctl = check(f'L{lv + 1}', hdr, grid, ents, pts, words)
        if errs:
            ok = False
            for e in sorted(set(errs)):
                print(f'FAIL L{lv + 1}: {e}')
        else:
            n_pts = sum(1 for k in pts.values() if k[0] == 'P')
            summary.append(f'L{lv + 1}: entries {len(ents)}, stations {n_stn}, points {n_pts}, '
                           f'trains {hdr["trains"]}, time {hdr["time"]} s')
            print(f'PASS L{lv + 1}: entries {len(ents)}, stations {n_stn}, points {n_pts}, controls {n_ctl}')
        for r in range(ROWS):
            for c in range(COLS):
                mapw[(lv << 9) | (r << 5) | c] = words[r][c]
        hdrs[lv] = (hdr['time'] & 255) | (hdr['trains'] << 8) | (hdr['gap'] << 13) | (n_stn << 17) | \
                   ((len(ents) - 1) << 20) | (hdr['gated'] << 22) | (hdr['express'] << 23) | (n_ctl << 24)
        e = 0
        for eid, (ec, er, d) in ents.items():
            e |= ((ec << 6) | (er << 2) | d) << (eid * 11)
        entw[lv] = e
        items = [(c, r, 0, k[1], k[2], k[3]) for (c, r), k in pts.items() if k[0] == 'P']
        if hdr['gated']:
            items += [(ec, er, 1, eid, 0, 0) for eid, (ec, er, d) in ents.items()]
        items.sort(key=lambda t: (t[1], t[0]))      # reading order (item 0 = first cursor position)
        for i, (c, r, kind, iid, trunk, turn) in enumerate(items):
            ctl[(lv << 4) | i] = (trunk << 15) | (turn << 14) | (kind << 13) | (iid << 9) | (c << 4) | r
    os.makedirs(os.path.join(ROOT, 'mem'), exist_ok=True)
    with open(os.path.join(ROOT, 'mem', 'map.mem'), 'w') as f:
        f.write('\n'.join(f'{w:03x}' for w in mapw) + '\n')
    with open(os.path.join(ROOT, 'mem', 'hdr.mem'), 'w') as f:
        f.write('\n'.join(f'{w:08x}' for w in hdrs) + '\n')
    with open(os.path.join(ROOT, 'mem', 'ent.mem'), 'w') as f:
        f.write('\n'.join(f'{w:011x}' for w in entw) + '\n')
    with open(os.path.join(ROOT, 'mem', 'ctl.mem'), 'w') as f:
        f.write('\n'.join(f'{w:05x}' for w in ctl) + '\n')
    print('PASS build_levels: all 7 levels' if ok else 'FAIL build_levels')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
