# Stop NPCs clipping blocked turns at orange barriers

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Verified in simulation (0 clips across 3 seeds, km 3.4 to 4.1); not yet seen in Studio.

## What changed

- `TrafficServer.server.lua` now checks every segment of a U-turn or turn path with `workspace:Raycast` (`turnBlocked`) before picking or entering it, instead of only checking segment 6->7 and skipping `share` turns.
- `map/builder/check.py` now includes `Road barrier` alongside `Divider` in its `ACROSS` raycast mock so simulated tests match Studio.

## What it affects

`src/server/TrafficServer.server.lua` (`turnBlocked`), `map/builder/check.py`, `places/world.rbxlx`
