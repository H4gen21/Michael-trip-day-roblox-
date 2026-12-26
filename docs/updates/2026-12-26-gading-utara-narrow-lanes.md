# Narrower lanes on Jalan Gading Utara (km 2.3-2.5)

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Checked in simulation; not verified in Studio.

## What changed

- Jalan Gading Utara from km 2.3 to km 2.5 (studs -25545,-10979 to -26030,-10790, about 146 m) is narrowed to 3.5 m in each direction, down from about 9 to 9.5 m. That fits one car, with a motorbike barely squeezing past. Both carriageways taper in and out over 25 m with a cosine blend (`NARROW_STRETCHES` in `map/builder/build_section.py`). The sidewalks beside the stretch moved inward with the new road edge.
- The hand-placed orange barrier row on Gading Utara from main is kept exactly. The rebuild had regenerated it, and the short barrier at the end of the row came out 1.73 m long and about 8 degrees off the row, instead of main's 1.23 m piece lined up with the row. All 100 hand-placed parts (50 barriers and 50 panels: the 43-barrier row and the 7-barrier row further up Jalan MH Thamrin) were copied from main's `places/world.rbxlx` into the new map in place of the rebuilt ones. That block is byte-for-byte the same as on main. The other barrier rows there are generated on main too and were left as rebuilt.
- `map/builder/sights.py`: the short end run is now placed so a rebuild makes that end barrier 1.23 m long, lined up with the row, at main's position. The rest of the row is still generated, so a future rebuild will be close to main's hand-placed row but not byte-for-byte the same. If the map is rebuilt, copy main's hand-placed barrier parts back in.
- The ride check (`map/builder/check.py`) steers its rider 1.96 m left of the middle of the road. On the narrowed stretch that line is outside the 1.75 m half-width, and the rider spent about 26 s on the sidewalk. The check now keeps that offset inside the half-width of the carriageway the rider is on, 1.0 m from the kerb, through the stretch and its tapers, and starts moving in before the taper by looking ahead. Elsewhere the offset is unchanged.
- The game itself needed no change. Skipping, respawning and R back to the road put the bike on the middle of the route line. NPC cars on a one-lane carriageway ride the middle, and NPC motorbikes stay between 0.45 m from the left kerb and 0.8 m from the right kerb, so their offsets shrink with the road.

## Checks

- Ride from km 2.2 to 2.6, seeds 1-3: rider on the road the whole time, 0 s on the sidewalk; vehicles inside solids 0; came back from the wrong side 0; rider hits 0.
- Barrier stretch from km 3.4 to 4.1, seeds 1-3: reached 4.10 km; vehicles inside solids 0; came back from the wrong side 0; rider hits 0.
- `check_ground.py`: 0 gaps on every ride. `check_street.py`: nothing in the way of the ride. `check_glitches.py`: 0 ground over road, 4 in the road (all rail parts, as before).
- The ride check still stops on "speed bumps without white marks" (427 bumps), which also fails on main. The simulations above were run with that one assertion skipped.
- Not verified in Studio.

## What it affects

`map/builder/build_section.py`, `map/builder/sights.py`, `map/builder/check.py`, `places/world.rbxlx`
