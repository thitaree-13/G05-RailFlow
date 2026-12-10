# RailFlow

CPE222 Digital Electronics and Logic Design final project, Group 5 "SpaceDragon" (KMUTT).

RailFlow is a train-routing game written in Verilog for the Nexys A7-100T with VGA output.
Trains enter the map from tunnels; the player switches points and releases waiting trains so
that every train reaches the station of its own colour before time runs out. Crashes cost a
heart (3 per game), and the score is shown on the 7-segment display.

> Status: all modules written; 13/13 testbenches pass in simulation. Built in Vivado and run on the Nexys A7 board.
> Rules and requirements: `docs/SPEC.md`.

## How to build and run

### What you need

- Digilent Nexys A7-100T board, a micro-USB cable, a VGA cable and a VGA monitor
- Xilinx Vivado (tested flow: `tools/build.tcl`, part `xc7a100tcsg324-1`)
- Python 3 only if you change the level maps or sprites (standard library only)

### Build the bitstream

From the repository root:

```
vivado -mode batch -source tools/build.tcl
```

The script makes a Vivado project in `build/`, adds `rtl/*.v`, `rtl/*.vh`, `mem/*.mem` and
`constraints/nexys_a7.xdc`, then runs synthesis, implementation and bitstream generation.

- Bitstream: `build/railflow.runs/impl_1/railflow_top.bit`
- Reports: `build/reports/` (check `timing.txt` for WNS >= 0)

Using the Vivado GUI instead: create an RTL project for `xc7a100tcsg324-1`, add every file in
`rtl/` and `mem/` as design sources, add `constraints/nexys_a7.xdc`, set the include directory
to `rtl/`, set `railflow_top` as top, then click Generate Bitstream.

### Run on the board

1. Connect the VGA monitor to the board's VGA port and the board to the PC with USB.
2. Turn the board on and open Vivado Hardware Manager: Open target -> Auto Connect -> Program device,
   and choose `railflow_top.bit`.
3. The menu appears on the monitor. Press BTNC to start (see Controls below).
4. Press CPU_RESET at any time for a new game.

### Rebuild the ROM files (only after editing levels or sprites)

```
python3 tools/build_levels.py    # levels/L*.txt -> mem/map.mem, ctl.mem, ent.mem, hdr.mem
python3 tools/make_sprites.py    # sprites and font -> mem/sprite.mem, font.mem, str.mem, rtl/hud_strings.vh
python3 tools/make_web.py        # refresh web/railflow_play.html from the new .mem files
```

Then build the bitstream again.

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
tools/        build_levels.py, make_sprites.py, check_ports.py, build.tcl, vsim.py, frame2png.py, make_web.py
sim/          tb_*.v testbenches, run_all.sh, dump_frames.v (screenshots)
constraints/  nexys_a7.xdc
web/          playable browser version built from the same .mem files (railflow_play.html)
docs/         SPEC.md, BUGS.md, block diagram, screen captures, proposal
```

## Play in a browser (no board, no tools)

Open `web/railflow_play.html` in any browser. Keys: arrows = BTNU/D/L/R, Space or Enter = BTNC,
P = SW14 pause, F = SW15 speed x2, R = CPU_RESET. The browser version reads the same ROM files as
the Verilog and was checked pixel for pixel against the simulated VGA frames.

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
python3 ../tools/frame2png.py frame.hex ../docs/frames/frame_play.png
# FRAME 0 PLAY, 1 PAUSE, 2 MENU, 3 END, 4 PLAY blink phase, 5 ALL CLEAR, 6 TRY AGAIN, 7 RULES
```

New testbench: copy `sim/template_tb.v` to `sim/tb_<module>.v`.

## Team

| Member | Modules |
| --- | --- |
| Thitaree | game_fsm, score_unit, sevenseg, bin2bcd |
| Nattaya | level_rom, spawner, train_ctrl, level maps |
| Napassanan | control_unit, event_detect, hud_draw, sprites |
| Purapong | btn_input, vga_sync, renderer, top, constraints |

## Third-party code and credits

RailFlow contains no third-party code: every Verilog module, testbench, Python tool and the web
version was written by the team. No Vivado IP cores (clock wizard, block RAM generator, etc.) are used;
ROMs are inferred from `$readmemh` and the pixel clock enable is divided from the 100 MHz clock in `rtl/`.
The Python tools use only the Python standard library.

Sources we used and credit:

- Digilent, *Nexys A7 Reference Manual* and the *Nexys-A7-100T master XDC*: the pin assignments in
  `constraints/nexys_a7.xdc` are copied from the master XDC (only the pins RailFlow uses).
- VGA 640x480 @ 60 Hz timing standard (800 x 525 total, negative sync) for `rtl/vga_sync.v`.
- Double dabble (shift-and-add-3) binary-to-BCD algorithm for `rtl/bin2bcd.v`.
- 16-bit LFSR (x^16 + x^14 + x^13 + x^11 + 1) for random train order in `rtl/spawner.v`.
- Gameplay ideas only, no code or assets taken: *Control the Traffic in the City* and *Traffic Car Escape!*
  (routing vehicles to matching exits by switching junctions).
- All font glyphs and sprites were drawn by the team in `tools/make_sprites.py`.
- Icarus Verilog / EDA Playground were used to run the testbenches.
- AI assistance (Claude) was used for code review, testbench ideas and documentation; every module was
  checked by its owner with the testbenches in `sim/`.
