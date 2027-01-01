# Asphalt roads, lane arrows, tiled roofs

- **Date:** 2027-01-01
- **Commit:** see `git log` for this file
- **Status:** Done. Seen in Studio at the start and at the Joglo lights; after that the asphalt was made a little lighter, and the arrow heads and repaired spots changed slightly, which has not been seen yet.

## What changed

- Roads are asphalt and the pale stretches concrete, instead of smooth plastic. Overlapping pieces lie a hair apart so their grain does not flicker.
- Repaired spots and manhole lids on the longer pieces of road, drawn only near the player.
- White arrows in every lane, 9 and 32 m before the lights on the ridden roads.
- Roofs have clay tiles, shutters are metal, and windows mirror a little of the sky. No extra parts for these.
- `check.py` now also finds the white marks of speed bumps in the merged map: all 440 bumps have them. They always did; the check could not see them (QA-096).

## Checks

- Only the surface and colour of 489 road parts differ in `places/world.rbxlx`; all 64,832 items are still there. Scripts are refreshed.
- Scenery script run at 21 spots of the commute: 5 to 240 extra small parts near the player, all lying flat.
- `check.py` km 3.4-3.6, seed 1: 440 bumps, 0 without blocks; 0 building/gate hits. `check_turns.py`: all OK.
- Frame rate was not measured.

## What it affects

`map/builder/finish.py` (new, used by every build and by `refresh_scripts.py`), `check.py`, `check_scenery.py`, Scenery, Street and Traffic client scripts, `places/world.rbxlx`. The smaller maps in `places/` are not refreshed yet.
