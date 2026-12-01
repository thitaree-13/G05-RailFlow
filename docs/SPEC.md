# RailFlow spec (snapshot for the repo)

This file is the repo copy of the team's spec, kept so anyone (and Claude) working from GitHub
has the rules in one place. The live spec docs are owned by Thitaree on claude.ai:

- Requirements: https://claude.ai/artifact/AyjAXJTVNYmPxqzxg92JPg
- Design: https://claude.ai/artifact/U45wV5BoHo12g5pnuz7zSa
- Tasks: https://claude.ai/artifact/HWKipyKotv9imm9r1HLbnZ
- Playable web version: https://claude.ai/artifact/BBddwmrTUikHb7TSg5PFRF (also `web/railflow_play.html`)

If this file and the code disagree, the code plus passing testbenches win; then fix this file.
Snapshot date: 1 Dec 2026.

## 1. Game in one paragraph

Trains enter from tunnels on the left. Each train has the colour of its destination station
(stations are on the right edge, colour + number 0-3). The player moves a cursor between control
items (points and gated entries) and presses BTNC to switch a point or release a waiting train.
Goal: clear all 7 levels in one run with the highest total score.

## 2. Screens and states (`game_fsm`)

| State | Code | Shown |
| --- | --- | --- |
| MENU | `ST_MENU` 0 | title RAILFLOW, `LEVEL < n >`, `BEST nnnnnn`, help lines |
| RULES | `ST_RULES` 5 | HOW TO PLAY, 9 short lines; only before level 1 |
| PLAY | `ST_PLAY` 1 | HUD bar (64 px) + 20 x 13 tile field (32 px tiles) |
| PAUSE | `ST_PAUSE` 2 | PAUSED pop-up, `SW14 DOWN TO RESUME`, `BTND MENU` |
| COUNTDOWN | `ST_COUNT` 3 | 3-2-1 (1 s each), then PLAY |
| END | `ST_END` 4 | CLEAR! / ALL CLEAR / TRY AGAIN / GAME OVER + `SCORE nnnnnn`, `PRESS BTNC` |

Flow: MENU -> (RULES if level 1) -> PLAY <-> PAUSE/COUNTDOWN -> END -> MENU or replay.

## 3. Controls

| State | Control | Action |
| --- | --- | --- |
| MENU | BTNL / BTNR | level -1 / +1 (1-7) |
| MENU | BTNC | start (level 1 goes to RULES first) |
| RULES | BTNC / BTND | start level 1 / back to MENU |
| PLAY | BTNU/D/L/R | cursor jumps to the nearest control item in that direction: cost = distance along the direction + 2 x sideways distance; tie -> lower index; nothing that way -> stay |
| PLAY | BTNC | switch the point / release the gated train under the cursor |
| PLAY | SW14 up | PAUSE (level-sensitive) |
| PAUSE | SW14 down | COUNTDOWN 3-2-1; SW14 up during countdown = back to PAUSE |
| PAUSE | BTND | quit to MENU |
| PLAY | SW15 up | speed x2 (trains and timer); HUD shows `X2` |
| END | BTNC | win -> MENU with next level; ALL CLEAR -> MENU at level 1, next start is a new run; TRY AGAIN -> replay same level; GAME OVER -> MENU |
| any | CPU_RESET | new game: level 1, score 0, hearts 3, MENU (BEST is kept) |

Buttons are debounced and give one pulse per press. A train standing on a point locks it.

## 4. Rules and scoring

- Right station +100. Wrong station -50, score never below 0.
- 3 hearts for the whole run; they do not refill between levels.
- Lose 1 heart on: a crash (two trains closer than 32 px in x and y); every 3rd wrong-station
  train in a level (counter resets each level; HUD shows X marks under the hearts);
  time running out.
- Time out with hearts left -> TRY AGAIN: replay the level, score restored to its value at level start.
- 0 hearts -> GAME OVER (only way to lose).
- Level cleared (all trains arrived) -> bonus 10 per second left + 100 per heart left.
- After level 7 -> ALL CLEAR.
- BEST score: highest END score, shown on MENU; survives CPU_RESET, lost at power-off.
- No pass mark (removed on purpose; it overlapped with hearts).

## 5. Levels (`levels/L1.txt` ... `L7.txt`, header line)

| Level | Time (s) | Trains | Gap between trains | Entry gate | Express trains |
| --- | --- | --- | --- | --- | --- |
| 1 | 40 | 6 | 4 s | no | no |
| 2 | 50 | 8 | 3.5 s | no | no |
| 3 | 50 | 10 | 3 s | no | no |
| 4 | 70 | 12 | 4 s | yes | no |
| 5 | 80 | 12 | 4 s | no | no |
| 6 | 100 | 14 | 4 s | yes | yes |
| 7 | 120 | 16 | 4 s | yes | yes |

`gap` in the header is in 0.5 s units (8 = 4 s). Trains move 60 px/s, express 120 px/s.
Up to 6 trains on screen. Control items are numbered in reading order (row, then column).

## 6. Display details

- VGA 640 x 480 @ 60 Hz, 12-bit colour.
- HUD bar: LEVEL, TIME (red when <= 10 s), LEFT (trains left), 3 hearts with X marks under them,
  yellow `X2` between the hearts and NEXT while SW15 is up (x 358, y 25, scale 2), NEXT = colours of the next 2 trains.
- Points: the outer 12 px of the branch the point is set to glow (rail `FFA`, sleepers `FD3`);
  the other branch is drawn cut (grass + dim sleepers `473`). The selected point blinks
  (frame bit 4) and its glow extends 12 px into the next tile.
- Score and best are also on the 7-segment display (8 digits, leading zeros blank).

## 7. Requirement IDs (short)

R-01..R-09 menu/start/level select/pause/countdown/speed/reset/debounce/end screens ·
R-10..R-19 VGA, map, pause pop-up, HUD fields, 7-seg, menu, hearts ·
R-20..R-29 spawning, colours, scoring, crash, time-out, clear bonus, 7 levels, hearts, game over ·
R-30 cursor move · R-31 point switch and glow · R-32 entry gate (L4, L6, L7) · R-33 every level
solvable · R-34 BEST score · R-35 every 3rd wrong = -1 heart · R-36 X marks · R-37 rules screen.
Every R-xx has a testbench check (see `sim/tb_*.v`).

## 8. Module owners

| Member | Modules |
| --- | --- |
| Thitaree | game_fsm, score_unit, sevenseg, bin2bcd |
| Nattaya | level_rom, spawner, train_ctrl, level maps |
| Napassanan | control_unit, event_detect, hud_draw, sprites |
| Purapong | btn_input, vga_sync, renderer, top, constraints |
