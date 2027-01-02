# No traffic appears on top of you

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done. Measured in Studio on PC 1. QA-083 (reopened by ran) and QA-117.

## What was wrong

- The server already put new vehicles at least 105 m away. But a player's screen drew at most 100 vehicles, in no order of distance. On crowded stretches some right beside the player were there without being drawn, and popped up when another one went out of sight.
- After a jump to another place, vehicles already standing there stayed.
- On a busy PC the traffic script worked too long without a pause while starting. Roblox stopped it, and there was no traffic at all (QA-117).

## What changed

- `Traffic.client.lua`: the nearest vehicles are drawn first, those within 42 m at once, and up to 140 in all. When that is full, the farthest one makes room. When no message about anyone arrives for a moment, they stay for up to 3 seconds.
- `TrafficServer.server.lua`: nothing appears where the player could be within 6 seconds, worked out from their position, speed and how fast they speed up (`REACH`). That is at least 179 m ahead, and about 260 m at 110 km/h. In the other directions it is at least 106 m, or half of that reach. Traffic also lives further ahead of fast riders.
- Who is put somewhere else (start, skip, back to road) gets 20 m free of traffic at once; after a long jump 106 m or more, except for what another player can see. Crashed vehicles stay.
- The script looks up less while starting, and pauses in between.
- `check.py`: its test that pushes cars puts the rider right beside them, so it switches the new rule off for that.

## Checked

Nearest place where a vehicle became visible, in simulations with the player's side included:

| Ride | Before | After |
| --- | --- | --- |
| 45 km/h from km 3 | 7.5 m | 105 m |
| 110 km/h from km 2.9 | 6 m | 128 m |
| Jump from km 3.25 to 3.5 | 17 m | 106 m |

- Studio, 60 km/h from km 3 with a jump: no whole vehicle appeared closer than 95 m. Closer by, only the fine parts of vehicles already in sight are added. 42 frames per second.
- The roads are as busy as before. After a long jump it takes about 15 seconds to fill up.
- `check_turns.py`, `check_two.py` and `check_drive.py`: all OK.
- Added later: a stalled connection of up to 1.5 seconds no longer counts as a jump. Without that, all vehicles round a fast player vanished after a stall of 0.6 s (simulated: 74 of 74, now 0 of 72). `check_drive.py` puts the bus right behind vehicles, so it switches the rule off for that.

## Known

- More vehicles are drawn on crowded stretches (up to 140 instead of 100).
- In Studio the player was moved by a script, not ridden on a bike.

## What it affects

`src/client/Traffic.client.lua`, `src/server/TrafficServer.server.lua`, `map/builder/check.py`, `map/builder/check_drive.py`, `places/world.rbxlx` (scripts only)
