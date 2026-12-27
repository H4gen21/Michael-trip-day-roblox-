# Open Jalan MH. Thamrin / Jalan Gading Utara junction with curved orange barriers

- **Date:** 2026-12-27 (WIB)
- **Status:** done
- **Files:** `places/world.rbxlx`, `map/builder/sights.py`

## What changed

Commit `f2a8ee2` had replaced the Jalan MH. Thamrin / Jalan Gading Utara junction layout with one continuous straight row of 43 `RANBARRIER` barriers (`RANBARRIER1001`–`1086`) running straight across the intersection.

This change reopens the intersection to match Randy's layout:

- **Kept southern median row (`RANBARRIER1055`–`1086`):** 16 barriers + 16 yellow panels along the median from pos 0 to 73.3, sealing the gap between the two green medians and hugging the right edge of the upper green median.
- **Removed middle straight barriers (`RANBARRIER1001`–`1054`):** removed the 27 barriers + 27 panels that sealed the open intersection.
- **Added upper-median nose curve (`RANBARRIER1001`–`1008`):** 4 barriers + 4 panels curving smoothly left from the top of `RANBARRIER1055` (pos 73.5, lat 0.0) around the nose of the upper green median to (pos 69.0, lat -11.2), staying well south of the white stop line (pos 89.6).
- **Added far-side sweeping curve (`RANBARRIER1009`–`1040`):** 16 barriers + 16 panels sweeping smoothly up and right from (pos 132.0, lat -23.5) to meet the far-side traffic-light median cleanly at (pos 198.5, lat 0.0) without protruding into the southbound lanes or obstructing `UTurns.lua` entry 130. Leaves ~56 studs (~15.7 m) wide open across the middle of the intersection and ~22.5 studs (~6.3 m) of leftmost northbound through-lanes clear.
- **Builder sync (`map/builder/sights.py`):** extended `road_barriers()` to accept polylines and updated the Gading Utara barrier runs so future map builds reproduce the curved layout.
- **Untouched:** triangular island row (`R241761`–`R241783`), footbridge pillar runs, `RANBARRIER1`–`13` further up Jalan MH. Thamrin, and `src/shared/UTurns.lua` entry 130.

## Checks

- Visual top-down geometry check rendered from patched `places/world.rbxlx`: 0 overlaps, smooth spacing, clean alignment with road edges, stop line, green medians, and `UTurns.lua` entry 130.
- `map/builder/check.py` (km 3.4–4.1, skipping the pre-existing speed-bump white-marks assertion): `bad parts 0`, `paths blocked []`, motorbike ride passed (exit 0).
- `map/builder/check_turns.py` at km 3.73: 17 minutes of cars, 0.00% sliding sideways, 0 jumps, `ALL OK`.
- Not yet tested in Roblox Studio (Studio was open during the patch; reload `places/world.rbxlx` before publishing).
