# BUGS.md - problems and solutions log

One row per bug, added the moment it is found. This file becomes the
"problems and solutions" section of the report, so attach a screenshot or
waveform in `docs/img/` where you can.

| Date | Found by | Module | Symptom | Cause | Fix | Caught by (tb / board) | Image |
| --- | --- | --- | --- | --- | --- | --- | --- |
| | | | | | | | |

| B-?? | spawner | Express trains never appeared: destination and express came from overlapping LFSR bits | tb_spawner (no express in 20 trains) | use lfsr[9:7] for dst, lfsr[15:14] for express | fixed |
