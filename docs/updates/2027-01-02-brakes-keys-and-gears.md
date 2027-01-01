# Stronger brakes, heavier cars, keys to choose, manual gears and a car dashboard

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done, tested by script only. Not seen in Studio yet.

## What changed

- **Brakes:** the player's motorbikes brake as hard as the real ones plus 20 %, as ran asked. Metres from 60 km/h to a stop, in a simulation:

| Motorbike | Before | Now |
| --- | --- | --- |
| Scoopy | 19.7 | 16.4 |
| Beat | 20.2 | 16.9 |
| Vario 125 | 18.8 | 15.6 |
| NMAX | 17.9 | 14.9 |
| XSR 155 | 17.9 | 13.5 |
| ZX-25R | 16.8 | 11.9 |

  The ZX-25R goes from 100 km/h to a stop in 31.5 m instead of 43.9. The XSR 155 is from a road test (Autocar India). No test of the ZX-25R was found: its figure is an estimate from larger sport bikes. Sources are in `VehicleSpecs.lua`.
- **Cars plough through motorbikes:** the car keeps its speed and shakes a little, the motorbike is thrown. Cars, and wrecks of cars, still stop a car.
- **Keys:** Z signals left and X right (was Q and E). E shifts up and Q down. The menu moved from M to **P**.
- **M switches automatic and manual** in the six cars, the XSR 155 and the ZX-25R. In manual an engine at its limit stops pulling, and a gear too high pulls weakly. It does not stall. S still brakes and then reverses. Scooters and the bus have no gears. Touch screens stay automatic.
- **Change the keys:** a page in the menu (P) for 18 keys, the race item included. A key that is already used swaps places. Kept for the next visit.
- **Driver's seat of a car:** dials for revs and speed with needles, a small screen with gear, trip and fuel, warning lamps, a middle screen with street, time and heading, and a fuller cabin. The fuel is only for show.

## Checks

`check_car.py` is new: brakes, gears, ploughing, keys and the cabin. It, `check_view.py`, `check_pose.py`, `check_crash.py hits`, `check_drive.py`, `check_race.py` and a stretch of `check.py` (km 5 to 6.5) pass.

## Not tested

- Anything in Studio: how the brakes and gears feel, the look of the cabin, and the frame rate with it.
- Whether the keys are still there on the next visit. Needs the published game.

## What it affects

`Keys.lua` and `Gearbox.lua` are new. A script that needs a key asks `Keys.is(input, "Horn")` and shows `Keys.label("Horn")`, and a new key goes in the list in `Keys.lua`. Also `VehicleSpecs`, `Riding`, `Driving`, `Engines`, `Crash*`, `CarView`, `Hud`, `Graphics`, `BikeClient` and `BikeServer`.
