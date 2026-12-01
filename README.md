# RailFlow

CPE222 Digital Electronics and Logic Design final project, Group 5 "SpaceDragon" (KMUTT).

RailFlow is a train-routing game written in Verilog for the Nexys A7-100T with VGA output.
Trains enter the map from tunnels; the player switches points and releases waiting trains so
that every train reaches the station of its own colour before time runs out. Crashes cost a
heart (3 per game), and the score is shown on the 7-segment display.

> Status: all modules written; 13/13 testbenches pass in simulation. Not yet run on the board.
> Rules and requirements: `docs/SPEC.md`. Working with Claude: `CLAUDE.md`.

## Rules

Clear all 7 levels in one run for the highest total score. Right station +100, wrong station -50.
Hearts (3) carry through the run and every mistake costs one: a crash, every 3rd wrong station in a level,
or running out of time. Running out of time replays the level (TRY AGAIN, score back to the level start).
GAME OVER only when the hearts run out.
Clearing a level adds 10 per second left and 100 per heart. The best end score stays on the menu until power-off.

## Controls

| State | Control | Action |
| --- | --- | --- |
| MENU | BTNL / BTNR | choose level 1-7 |
| MENU | BTNC | start (level 1 shows the HOW TO PLAY screen first: BTNC to start, BTND back) |
| PLAY | BTNU / BTND / BTNL / BTNR | move the cursor to the nearest point (or entry) in that direction |
| PLAY | BTNC | switch the point / release the waiting train under the cursor |
| PLAY | SW14 up | pause |
| PLAY | SW15 up | speed x2 (trains and timer); the HUD bar shows X2 |
| PAUSE | SW14 down | resume after a 3-2-1 countdown (SW14 up again = back to pause) |
| PAUSE | BTND | quit to menu |
| END | BTNC | back to menu (next level preselected after a clear; after ALL CLEAR the menu is back at level 1 and the next start is a new run) |
| any | CPU_RESET | new game (score 0, hearts 3) |

## Repository layout

```
rtl/          Verilog, one module per file; railflow_pkg.vh holds every shared constant
mem/          .mem ROM images (generated - do not edit by hand)
levels/       L1.txt ... L7.txt level maps (ASCII)
tools/        build_levels.py, make_sprites.py, check_ports.py, build.tcl, ppm2png.py
sim/          tb_*.v testbenches, run_all.sh, results/ (PASS logs for the report)
constraints/  nexys_a7.xdc
docs/         spec exports, BUGS.md, images for the report
```

## Simulate (no board needed)

Needs Icarus Verilog (`brew install icarus-verilog` on Mac) or use https://www.edaplayground.com.

```
python3 tools/check_ports.py     # port names/widths in railflow_top match every module
bash sim/run_all.sh              # every tb_*.v; prints PASS/FAIL per testbench
bash sim/run_all.sh tb_game_fsm  # one testbench
```

No Icarus? `run_all.sh` falls back to `tools/vsim.py`, a small Python simulator that runs the
subset of Verilog this repo uses (no tasks/functions, no signed, X reads as 0). It is slow and is
not a real simulator: re-run everything on Icarus or Vivado xsim before the demo.

```
python3 tools/vsim.py tb_spawner sim/tb_spawner.v rtl/*.v -I rtl --cwd mem
```

Screenshots without a board (about 5 minutes per frame in vsim, seconds in Icarus):

```
cd mem && python3 ../tools/vsim.py tb_frames ../sim/dump_frames.v ../rtl/*.v -I ../rtl -D FRAME=0
python3 ../tools/frame2png.py frame.hex ../docs/frame_play.png   # FRAME 0 PLAY, 1 PAUSE, 2 MENU, 3 END, 4 PLAY blink phase
```

New testbench: copy `sim/template_tb.v` to `sim/tb_<module>.v`.

## Build for the board (lab PC with Vivado)

```
vivado -mode batch -source tools/build.tcl
```

Bitstream: `build/railflow.runs/impl_1/railflow_top.bit`. Program it from Vivado Hardware
Manager. Check `build/reports/timing.txt` for WNS >= 0.

## Team

| Member | Modules |
| --- | --- |
| Thitaree | game_fsm, score_unit, sevenseg, bin2bcd |
| Nattaya | level_rom, spawner, train_ctrl, level maps |
| Napassanan | control_unit, event_detect, hud_draw, sprites |
| Purapong | btn_input, vga_sync, renderer, top, constraints |

## References

- Digilent Nexys A7 reference manual and master XDC (pin assignments).
- Gameplay ideas only (no code or assets): train / traffic routing puzzle games.
- Add every other source here (fonts, code snippets) with what was taken from it.
