# Reroute Gading Utara turn round the orange barriers (km 3.7-3.8)

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Verified in simulation (0 clips across 5 seeds standing at km 3.74); not yet seen in Studio.

## What changed

- Updated the Jalan Raya Serpong -> Jalan Gading Utara turn (`UTurns.lua`, entry 130, km 3.73) so NPCs pass through the open gap past the end of the Gading Utara orange barrier row (4.27 m clearance from the nearest barrier) instead of cutting through the barriers.

## What it affects

`src/shared/UTurns.lua`, `places/world.rbxlx`
