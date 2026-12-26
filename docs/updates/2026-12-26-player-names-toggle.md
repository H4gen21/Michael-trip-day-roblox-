# Add on/off switch for player names

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Syntax-checked; not yet seen in Studio.

## What changed

- Added a `Player names: on/off` toggle to the M menu (`Hud.item(8, ...)`).
- Toggling it sets `Humanoid.NameDisplayDistance` (`100` when on, `0` when off) locally for all current, newly joining, and respawning players.

## What it affects

`src/client/BikeClient.client.lua`, `places/world.rbxlx`
