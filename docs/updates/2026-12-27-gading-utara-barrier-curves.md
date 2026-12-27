# Open Jalan MH. Thamrin / Jalan Gading Utara junction with curved orange barriers

- **Date:** 2026-12-27 (WIB)
- **Status:** done
- **Files:** `places/world.rbxlx`, `map/builder/sights.py`

## What changed

Commit `f2a8ee2` had replaced the Jalan MH. Thamrin / Jalan Gading Utara junction layout with one continuous straight row of 43 `RANBARRIER` barriers (`RANBARRIER1001`–`1086`) running straight across the intersection. Commit `3bf058b` reopened the intersection, but its upper-median nose curve cut across the 15.5-stud grey concrete end-cap extending north of the upper green hedge (`pos 72.1`–`87.7`), and the southern straight row overlapped the lower concrete median and upper green hedge.

This follow-up realigns all three runs to match Randy's Box 1 markup with strict positive clearance from every green hedge (`Street` `H`) and grey concrete median border (`Scenery` look 7):

- **Southern straight median row (`RANBARRIER1001`–`1038`, 19 barriers + 19 panels):** starts north of the lower concrete median (`pos 12.2`, `lat +0.80`) to seal the gap between the two green medians, then runs cleanly along the right edge of the upper green median and its grey concrete end-cap up to `pos 98.8`, `lat +0.80`.
- **Lower curve (`RANBARRIER1039`–`1056`, 9 barriers + 9 panels):** wraps smoothly from left of the upper green median (`pos 73.0`, `lat -8.1`) past the white stop line (`pos 87.5`) and clear of the north-west corner of the grey concrete end-cap (`pos 87.7`, `lat -4.23`), sweeping across the front of the median to meet the straight row and hook gently right to `(pos 106.8, lat +5.1)`.
- **Upper sweeping curve (`RANBARRIER1057`–`1098`, 21 barriers + 21 panels):** sweeps smoothly up-right from `(pos 110.0, lat -25.4)` to `(pos 198.0, lat +9.5)`, passing cleanly south of the far-side concrete median (`pos 200.3`, `lat [-0.09, 3.06]`).
- **Builder sync (`map/builder/sights.py`):** updated the three Gading Utara barrier runs so future map builds reproduce the corrected layout.
- **Untouched:** triangular island row (`R241761`–`R241783`), footbridge pillar runs, `RANBARRIER1`–`13` further up Jalan MH. Thamrin, and `src/shared/UTurns.lua` entry 130.

## Checks

- **Geometry & XML check on patched `places/world.rbxlx`:** 49 barriers + 49 panels (`RANBARRIER1001`–`1098`), 64,831 unique referents (0 duplicates), 0 barrier-to-barrier overlaps (min spacing `0.147` studs), **0 barrier-to-median-border overlaps** (minimum clearance **`0.516` studs** across all concrete median blocks and green hedges).
- **Visual check:** true-scale top-down plot rendered from patched `places/world.rbxlx` and reprojected onto Randy's Box 1 screenshot to confirm exact alignment and zero median-border conflict.
- **`build/check_nobump.py` (km 3.4–4.1, skipping the pre-existing speed-bump white-marks assertion):** `bad parts 0`, `paths blocked []`, `building/gate hits 0`, `frames touching traffic 0`, motorbike ride passed (exit 0).
- **`map/builder/check_turns.py` at km 3.73:** 17 minutes of cars, 0.00% sliding sideways, 0 jumps, `ALL OK` (exit 0).
- **Studio:** Roblox Studio was not running during the patch; open `places/world.rbxlx` in Studio to inspect or publish.

