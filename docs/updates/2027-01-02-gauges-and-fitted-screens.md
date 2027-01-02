# Speed and revs on the screen, a round XSR meter, mirrors that fit

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done, only simulated. Not seen in Studio yet. QA-122, QA-123 and QA-124.

## What changed

- **Speed and revs on the screen** (`Gauges.lua`): two round dials at the bottom right, on a touch screen at the bottom in the middle. One shows the speed with the transmission below it (AUTO or MANUAL), the other the revs with the red zone and the gear (N, R, 1 and up; D on scooters and the bus). For every vehicle the player drives. "Speed and revs" in Settings, or in the menu during a ride, hides them; the choice is kept. While they show, the status line at the top leaves the speed out.
- **XSR 155:** the screen is a round meter that fills the round housing: a ring for the revs, the speed, the gear and AUTO or MANUAL.
- **ZX-25R:** the mirrors and the dashboard have round corners and lie inside their housings, at their angle. Their places were measured from ran's screenshot. The road in a tilted mirror stays level.
- **Screens in digits** (Vario, NMAX, ZX-25R): a new layout that stays clear of the corners and of the cable on the ZX-25R. Motorbikes with gears show the gear instead of the trip.
- `check_drive.py`: put the bus right behind other vehicles, which the newer traffic rules clear away after a jump. It switches that off while ramming.

## For new vehicle models

Give a "Mirror glass" or "Dash screen" row in `VehicleMeshSets.lua` the flags `clear1 round0.4`: the corners of the picture are then rounded by 0.4 of its shorter side, and the part itself is not seen. Turn the row (rz) as the housing is turned. A cylinder gives a round mirror or the round meter.

## Checked

- `check_gauges.py` (new), `check_view.py`, `check_car.py`, `check_race.py`, `check_drive.py`: all OK.
- The new outlines drawn over ran's ZX-25R screenshot lie inside both mirror housings and the dashboard window.

## Known

- The ZX-25R mirrors show an oval inside an angular housing: Roblox cannot cut a picture to any other outline. The dark edge around it is the housing.
- The number of mirror pictures per second is unchanged.

## What it affects

`src/shared/Gauges.lua`, `RiderView.lua`, `VehicleMeshSets.lua`, `VehicleMeshes.lua`, `VehicleModels.lua`, `Gearbox.lua`, `Engines.lua`, `Graphics.lua`, `MainMenu.lua`, `src/client/BikeClient.client.lua`, `src/server/BikeServer.server.lua`, `map/builder/check_gauges.py`, `map/builder/check_drive.py`, `places/world.rbxlx` (scripts only)
