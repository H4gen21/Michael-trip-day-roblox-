# Server capacity estimate

Estimate based on `src/server/TrafficServer.server.lua`, `src/shared/Vehicles.lua`, `src/server/BikeServer.server.lua`, `src/server/BusServer.server.lua`, `src/server/RailServer.server.lua`, and `places/world.rbxlx` (2026-12-26).

## Summary

| Players | Verdict | Main bottleneck |
| --- | --- | --- |
| **10** | **Comfortable (recommended: 10–15)** | Well within server CPU and network limits |
| **20** | **Tight / playable** | OK on normal roads (`FULL_FOR = 8`); CPU can dip if 10+ players spread across `JAMS` stretches at once |
| **50** | **Not viable on current code** | `O(N²)` `send()` loop (~6.3M checks/s), uncapped jam extras, ~5,000 replicated player-bike parts, and `FULL_FOR = 8` thins normal crowds to 16% per solo player |

## Reasoning from the code

- **Per-player traffic pool (`TrafficServer.server.lua`):** Each concurrent player gets a set of `CARS (26) + MOTORBIKES (40) = 66` base vehicles plus `extraCars (73) + extraBikes (112) = 185` jam extras = **251 vehicle slots per player**.
- **Global normal-road cap (`FULL_FOR = 8`):** Normal-road spawns scale by `p.part = min(8 / groups, 1)`, capping active normal-road traffic around ~370 vehicles regardless of player count. However, `JAMS` extra vehicles bypass `p.part`, so spread-out players on the 7 jam stretches can each activate ~130–160 vehicles.
- **Server CPU (`STEP = 1/20`, `SEND = 1/10`):** `send()` loops over every player × every vehicle slot (`N × 251N` at 10 Hz): ~250k checks/s at 10 players, ~1.0M/s at 20 players, ~6.3M/s at 50 players.
- **Network (`Vehicles.lua`):** `TrafficSnapshot` packs `10 + 14 × count` bytes per `UnreliableRemoteEvent` packet (`MOST = 58` vehicles/packet) at 10 Hz: ~7–10 KB/s per player on normal roads and ~23 KB/s on jam stretches (~100–230 KB/s server outbound at 10 players; ~0.5–1.15 MB/s at 50 players).
- **Workspace parts & timetables:** `places/world.rbxlx` has ~1,686 static solid parts on the server (`Scenery` builds detail client-side). `BusServer` and `RailServer` are pure clock/timetable scripts with negligible CPU. Player motorbikes (`BikeServer`) are 90–111 parts each in Workspace (~1,000 parts at 10 players, ~5,000 at 50 players).
