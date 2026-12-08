# BUGS.md - problems and solutions log

One row per problem found while building and testing RailFlow. This file feeds the
"problems and solutions" section of the report. Images are in `docs/frames/`.

| # | Module / area | Symptom | Cause | Fix | Caught by | Image |
| --- | --- | --- | --- | --- | --- | --- |
| B-01 | spawner | Express trains never appeared | destination and express bits came from overlapping LFSR bits | destination from lfsr[9:7], express from lfsr[15:14] | tb_spawner (no express in 20 trains) | - |
| B-02 | score_unit | Lint error: `best` register driven twice | best score updated from two always blocks | merged into one always block | check_ports / lint | - |
| B-03 | hud_draw | Text after the rules screen came out as garbage | string ROM was full at 256 characters | string ROM widened to 512 entries (9-bit address) | frame dump (RULES) | frame_rules.png |
| B-04 | hud_draw | HUD bar text drawn over the rules screen | HUD bar was hidden only on MENU | `s_full = s_menu or s_rules` hides the bar on both | frame dump (RULES) | frame_rules.png |
| B-05 | gameplay (levels) | From level 4 trains came too fast to route in time | short gaps between trains, many points, timers too short | longer timers (40-120 s), 3-4 s gaps, entry gate on L4, L6, L7 | play-testing the web version | frame_play.png |
| B-06 | renderer | Players could not see which way a point was set | both branches looked the same | set branch glows yellow (12 px), other branch drawn cut; selected point blinks and the glow extends 12 px | play-testing | point_closeup.png |
| B-07 | control_unit | Cursor jumped around the map in a confusing order | cursor cycled by item index | arrows move to the nearest item in that direction (distance + 2 x sideways); items sorted in reading order | play-testing, tb_control_unit | frame_play.png |
| B-08 | game_fsm | Pass mark (half the trains correct) and hearts punished the same mistake twice | two overlapping fail rules | pass mark removed; every 3rd wrong train costs one heart, shown as X marks | rule review, tb_game_fsm | frame_play.png |
| B-09 | game_fsm | Running out of time ended the whole run | time-out went straight to GAME OVER | time-out costs a heart and replays the level (TRY AGAIN, score restored) | tb_game_fsm | frame_retry.png |
| B-10 | tools (frame2png) | Screen captures shifted 1 px against the browser version | converter skipped the first pixel | fixed the converter; browser and RTL frames now match pixel for pixel | web vs RTL compare | - |
| B-11 | testbench (tb_railflow_top) | Auto-player never pressed a button | Python simulator has no signed numbers, so `-1` compared as a large value | replaced the signed compare with a flag | tb_railflow_top | - |
| B-12 | board (VGA) | Monitor showed "No signal" while the board was running | HDMI-to-VGA cable only converts HDMI to VGA, not VGA to HDMI | use a monitor with a VGA input, or an active VGA-to-HDMI converter | board test | - |
