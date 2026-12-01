# CLAUDE.md - RailFlow (CPE222 Group 5 SpaceDragon)

Train-routing puzzle game in Verilog-2001 for the Digilent Nexys A7-100T (xc7a100tcsg324-1), VGA output.
Read `docs/SPEC.md` first: it has the rules, controls, level table and requirement IDs.
`README.md` has the build and simulation commands.

## How the team works (spec-first)

1. A rule or parameter change goes into the spec first (`docs/SPEC.md`; tell the user that
   Thitaree's claude.ai Requirements/Design docs and the playable artifact need the same change -
   those are not in this repo).
2. Then change the code, the testbench, and the web port (`web/`).
3. Every change must keep all testbenches passing: `bash sim/run_all.sh` must end with `0 failed`,
   and `python3 tools/check_ports.py` must PASS.
4. New behaviour gets a self-checking check in a `sim/tb_*.v` (prints PASS/FAIL), tagged with its R-xx.
5. Log any bug found in `docs/BUGS.md`.

## Git rules

- Do NOT commit or push unless the user asks. Run `git pull` before starting work.
- One logical change per commit, short English message.
- Never commit `build/`, Vivado `.Xil/`, `*.jou`, `*.log` (see `.gitignore`).

## Layout

- `rtl/` one module per file; `railflow_pkg.vh` holds every shared constant (sizes, states, tile codes, colours).
  Top is `railflow_top.v`. Use the macros from the package, never magic numbers.
- `mem/` generated ROM images - do not edit by hand:
  - `python3 tools/build_levels.py` -> map/hdr/ent/ctl.mem from `levels/L*.txt` (also checks every level is connected).
  - `python3 tools/make_sprites.py` -> sprite/font/str.mem and `rtl/hud_strings.vh` (on-screen strings, max 512 chars).
- `levels/L1.txt`..`L7.txt` ASCII maps; header `time trains gap(0.5 s units) gated express`.
- `sim/` testbenches, `run_all.sh` (uses Icarus if installed, else `tools/vsim.py`), `dump_frames.v` for screenshots.
- `web/` playable JavaScript port: edit `web/template.html`, then `python3 tools/make_web.py` builds
  `web/railflow_play.html` from the real .mem files. It must match the RTL frames pixel for pixel.
- `constraints/nexys_a7.xdc` pins (SW14 = U11 pause, SW15 speed).
- `tools/build.tcl` builds the bitstream in Vivado: `vivado -mode batch -source tools/build.tcl`.

## Design conventions

- One 100 MHz clock; slower things use clock enables (`pix_ce` every 4th clock, `frame_ce`, `step_ce`), no derived clocks.
- Synchronous active-high reset from CPU_RESET (button is active-low on the board).
- `$readmemh` uses plain file names (`"map.mem"`); in Vivado add all `mem/*.mem` as design sources.
- `tools/vsim.py` is a small Python simulator: no signed, no tasks/functions, X reads as 0.
  Keep testbench code inside that subset or it will not run without Icarus.
