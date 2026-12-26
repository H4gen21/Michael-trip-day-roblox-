# Turn tighter smoothly above 50 km/h

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Verified in simulation for Scoopy and Vario; not yet seen in Studio.

## What changed

- Replaces the change of `3a3f84a`, which widened the turns. The bike felt stiff at speed, so it now turns tighter.
- In `Riding.lua` the most lean allowed grows with a smoothstep from 33 degrees at 50 km/h to 41.2 degrees at 75 km/h, and stays there above. The tyre grip (8.8 m/s2) still caps it, so hard braking while turning is unchanged.
- Below 50 km/h nothing changes, and there is no step at 50 km/h. Turning radius, original to new: 40 km/h 19.4 to 19.4 m, 50 km/h 30.3 to 30.3 m, 60 km/h 43.6 to 39.1 m (10% tighter), 80 km/h 77.5 to 57.5 m (26% tighter), 100 km/h 121.1 to 89.8 m (26% tighter). Same for Scoopy and Vario. The bus is not affected.

## What it affects

`src/shared/Riding.lua`, `places/world.rbxlx`
