# Driven bus ploughs through traffic, with quicker acceleration and a higher top speed

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Checked in simulation; not verified in Studio.

## What changed

- **Why the bus was weak:** when the driven bus hit traffic, the crash code shared the push between the bus and the vehicle by weight, and the bus lost speed from that. Below 20 km/h it was also braked to a stop against anything it touched. On top of that, the hidden boxes of the traffic vehicles and the wrecks were solid for the bus, so they pushed it back physically. In the drive check before the change, hitting a car at 75 km/h cost the bus 3 to 8 km/h, and a motorbike under 1 km/h, and the physical push came on top of that in the game.
- **No speed loss:** a hit by the driven bus no longer takes any speed off it, and it no longer stops against vehicles in front. Only when it backs up slowly does it still stop against what it touches, so it does not reverse through traffic. The bus body and its contact balls are in a new collision group, `DrivenBus`, which does not collide with the traffic boxes (`TrafficSolid`) or with wrecks (`Wreck`, `Wreckage`). Walls, kerbs and the road still stop it. On each player's side the traffic boxes are also not solid while that player drives a bus or sits in one someone else drives, so passengers are not pushed about.
- **Flinging:** from 8 km/h up, whatever the driven bus hits is wrecked: motorbikes go over and their riders are thrown, cars spin out. The server throws the vehicle the way the bus goes and out to the side it is on, faster than the bus, up to 130 km/h, harder the faster the bus goes. Before, a hard hit was also multiplied by 1.3, which would have sent wrecks off at up to about 170 km/h; that multiplier is now skipped for hits by the bus. The outcome is decided on the server, as before.
- **Acceleration and top speed:** the driven bus is capped at 102 km/h instead of 80 (+27.5%). Its acceleration comes from `VehicleSpecs`: `Bus` launch 1.2 to 1.98 m/s2 and power 9.4 to 15.5, `BusElectric` (line 9E) launch 1.3 to 2.15 and power 11.9 to 19.6, and both top speeds 100 to 115 so the new cap can be reached. Only the driven bus reads these two entries; the timetabled buses follow `BusRuns` and are unchanged. Brakes are unchanged (21 studs/s2, about 5.9 m/s2), so a stop from top speed grows from about 42 m to about 68 m. Steering is unchanged; the tightest turn grows from about 45 m at 80 km/h to about 73 m at 102 km/h, because the grip limit stays the same.
- Motorbike crashes against traffic are unchanged: the new behaviour only applies when the crash code is told the player drives the bus.

| Driven bus | Before | After |
| --- | --- | --- |
| 0 to 50 km/h, Bus | 14.0 s | 8.4 s (40% quicker) |
| 0 to 50 km/h, BusElectric | 12.0 s | 7.2 s (40% quicker) |
| Top speed | 80 km/h | 102 km/h |

## Checks

- `check_drive.py places/world.rbxlx`: ALL OK. All four lines driven stop to stop, doors, passengers, getting off, horn, back to the motorbike. Line times went from 22:52, 24:05, 3:50 and 3:15 to 21:46, 22:44, 3:32 and 3:00. Driving into 6 cars and 6 motorbikes at 75 km/h: every car and 5 of the 6 motorbikes wrecked, none driven through, the bus lost 0.0 km/h in every hit (before: cars 2.8 to 7.9 km/h, motorbikes 0.1 to 0.7 km/h), driver stayed seated.
- A probe on top of the drive check, at 30, 50 and 75 km/h: when the bus caught a vehicle, the bus lost no speed, the driver stayed seated, and wrecks left at up to 130 km/h. Some runs never caught the vehicle, mostly at 30 km/h behind motorbikes. In three runs the bus slowed a lot within 0.6 s after the hit (by 11, 18 and 23 km/h); the cause was not found, and speed bumps are one possibility.
- The simulation does not move parts by physics, so how far wrecks fly, and the collision groups themselves, are not tested there.
- Changed scripts compile with lupa (Lua 5.4).
- `places/world.rbxlx` had its scripts refreshed with `refresh_scripts.py`; only the seven changed scripts differ from main. No map build.
- Not verified in Studio.

## What it affects

`src/client/BikeClient.client.lua`, `src/client/Traffic.client.lua`, `src/server/BikeServer.server.lua`, `src/shared/Crash.lua`, `src/shared/CrashParts.lua`, `src/shared/CrashServer.lua`, `src/shared/VehicleSpecs.lua`, `places/world.rbxlx`
