# Vehicles no longer appear on the player

- **Date:** 2026-12-25
- **Commit:** `918b36b`
- **Status:** Done. Tested in simulation only, not seen in Studio.

## What changed

- A vehicle appears at least 98 m from every player, also on crossing roads and while the road is first filled.
- Where a player is heading, and along their road ahead, at least 150 m.

## What it affects

`TrafficServer.server.lua` (`NEAR`, `AHEAD`, `inSight`). Crowds close to the player may look thinner.
