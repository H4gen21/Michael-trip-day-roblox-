# Rides, trains and buses in one map

- **Date:** 2026-12-23
- **Commit:** `7daf178` (also `ff0a5e9`, `4395e3c`, `31520b5`, `5003aa4`, `376a7cf`)
- **Status:** Done.

## What changed

- All maps are now in one place file.
- Roads, side streets and buildings are drawn only near the player, to save memory.

## What it affects

`map/builder/world.py`, `Scenery.client.lua`, `places/world.rbxlx`
