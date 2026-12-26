# Keep crowd spawns out of sight without thinning traffic

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Verified in simulation (535 spawns over 2 km: min 105 m anywhere, min 181 m ahead, avg 60 / max 135 drawn vehicles); not yet seen in Studio.

## What changed

- Raised `AHEAD` to 640 studs (179 m, past `Traffic.client.lua` `DRAWN = 620`), `NEAR` to 380 studs (106 m), `FAR` to 820, `GONE` to 920, and `SEEN` to 900 so vehicles ahead spawn past the draw horizon and drive smoothly into view.
- Widened the forward exclusion cone in `inSight` to 70 degrees / 80-stud strip.
- Forward spawns now sample `[AHEAD, FAR]` directly instead of `[NEAR, FAR]` (which previously discarded ~80% of forward attempts), and `SPAWN_TRIES` rose from 6 to 8 so busy stretches stay full.

## What it affects

`src/server/TrafficServer.server.lua`, `places/world.rbxlx`
