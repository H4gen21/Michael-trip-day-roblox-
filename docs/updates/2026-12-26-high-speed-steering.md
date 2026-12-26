# Widen motorbike turning radius smoothly above 50 km/h

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Replaced on 2026-12-26 by [Turn tighter smoothly above 50 km/h](2026-12-26-tighter-high-speed-steering.md): the wider turns were the wrong direction.

## What changed

- Added a smoothstep lean taper in `Riding.lua` from 33° at 50 km/h down to 20° at 100 km/h (`LEAN_FAST`, `LEAN_FROM`, `LEAN_TO`).
- Steering below 50 km/h is completely unchanged; above 50 km/h the turning radius widens gradually with no sudden step (40 km/h: 19.4 m -> 19.4 m; 50 km/h: 30.3 m -> 30.3 m; 60 km/h: 43.6 m -> 46.0 m; 80 km/h: 77.5 m -> 108.1 m; 100 km/h: 121.1 m -> 216.1 m).
- Applies to both Scoopy and Vario.

## What it affects

`src/shared/Riding.lua`, `places/world.rbxlx`
