# Fix fly mode camera, Space unseating, and anchoring

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Syntax/load-tested via simulation; not yet seen in Studio.

## What changed

- Guarded `Vector3.new(look.X, 0, look.Z).Unit` so looking straight up or down no longer produces NaN and teleports the flyer.
- Anchored the flown root part while flying (and cleanly unanchored on landing/reset) so gravity and Humanoid physics no longer fight `PivotTo`.
- Disabled `HumanoidStateType.Jumping` while flying so pressing Space to fly up does not eject the rider from the motorbike.
- Normalized diagonal movement, added `RightControl`/`RightShift` support, and guarded `workspace.CurrentCamera`.

## What it affects

`src/client/BikeClient.client.lua` (`fly`, `stopFly`), `places/world.rbxlx`
