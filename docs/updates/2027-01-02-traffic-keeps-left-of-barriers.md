# Traffic keeps left of the orange barriers (km 3.7)

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done. Seen in Studio on PC 1: 51 vehicles passed the row in 2 minutes and none touched it. QA-085.

## What changed

- The curved row at Jalan Gading Utara starts in the middle of the commute's side of Jalan Raya Serpong. The traffic only knew dividers, and used that whole side: vehicles rode through the row, and those who waited for the light or the turn stood in it. The earlier fixes only looked at the line of the turns.
- `TrafficServer.server.lua` now reads where the `Road barrier` parts in `Workspace.Landmarks` stand on a road. Vehicles move over to the left from 40 m before a row, and wait before it when there is no room yet. The barriers did not move. A row that moves in the map is followed without a change in the script.
- Who waits to get past the row no longer vanishes after 20 seconds. Who cannot get over to the turn behind the row in time rides on.
- `map/builder/check.py` gives the traffic the barriers of the map too.

## Checked

- Simulated, standing at km 3.72 for 200 s: before, 31 and 40 vehicles were in the row (two seeds), one of them for 52 s; now 0.
- `check.py` from km 3.4 to 4.1: 47 samples in the barriers before, 0 now. `check_turns.py`: all OK.

## Known

- The road is narrower for traffic now, so fewer vehicles get past km 3.76: 34 and 44 in 200 s, before 43 and 68. The queue there is longer.

## What it affects

`src/server/TrafficServer.server.lua`, `map/builder/check.py`, `places/world.rbxlx` (scripts only)
