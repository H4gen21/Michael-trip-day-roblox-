# Traffic, crashes, buses and trains on the server

- **Date:** 2026-12-24
- **Commit:** `0d4c42d` (also `9c78a01`, `efcdc4e`, `b654196`, `330fd1b`)
- **Status:** Done.

## What changed

- All players see the same traffic, crashes, buses and trains.
- NPC drivers are more careful, so they crash less by themselves.
- "Bring" always brings a train or bus, or says why not.

## What it affects

`src/server/`, `CrashServer.lua`, `RailRuns.lua`, `BusRuns.lua`
