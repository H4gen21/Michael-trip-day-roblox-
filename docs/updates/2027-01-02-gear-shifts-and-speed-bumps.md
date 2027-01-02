# Gear changes you feel, speed bumps to respect

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done. Seen in Studio in the small map only (PC 2, 2 January), results in the [QA matrix](../QA-MATRIX.md). Not seen in the big map, and not heard yet. No bug on record.

## Gear changes (XSR 155 and ZX-25R)

- A clack, and the engine: changing up the revs fall at once, changing down they blip.
- Changing up by hand, the drive is gone for about a tenth of a second. The nose and the view nod a little.
- The left hand pulls the clutch in the rider's view. From outside the clutch lever moves and the left foot works the shifter.
- In automatic the same happens, softer, and without losing drive: those speeds come from road tests with the changes in them.
- The left lever of these two no longer moves with the brake, because it is the clutch.

## Speed bumps

What a motorbike does, in km/h:

| | Usual bump (8 cm) | Tall one, as in Graha Raya (15 cm) |
| --- | --- | --- |
| A gentle rock | up to 22 | up to 8 |
| The rider flies off the seat and lands hard | 22 to 42 | 8 to 24 |
| The motorbike jumps and comes down wobbling | from 42 | from 24 |
| The rider can be thrown off, more often when faster, leaning or braking | from 62 | from 38 |

- A jump is 0.15 to 0.8 m high. In the air there is no gas and hardly any steering.
- Coming off uses the same fall as a crash, so the passenger flies too and the bike comes back 15 m before the bump.
- Who sits behind, and riders other players see, are thrown up off the seat as well.
- Cars need about a third more speed for the same and jump half as high. The bus only thumps. Nobody falls out of either.
- Rumble strips rattle now, and still only shake a little.
- Speed lost: a fifth of what was too much, where it was more than half. The fall is what makes you slow down now.

**Camera kick** in Settings (Off, Soft, Full) sets how much the view moves for both. It is kept for the next visit.

## Where

- `ShiftFeel.lua` and `SpeedBumps.lua` hold the numbers, at the top of each. `RideFeel.lua` passes them on to the views and the rider's body.
- Sounds: clips the game already used (a toggle switch and a thud), at other speeds.
- `SpeedBumps.lua`, not `Bumps.lua`: RouteData has a module of that name.

## Checked

- `check_feel.py` (new): every speed for the three sorts of vehicle, at 15 to 144 frames per second. Nobody falls below 62 and 38 km/h, whatever the luck.
- `check.py`, `check_view.py`, `check_car.py`, `check_drive.py`, `check_race.py`, `check_two.py`, `check_riders.py`: all OK.
- `check_pose.py`: two cases fail, as they did before this change: the body "bulky, short legs" on the XSR 155 with the bar turned. Fixed afterwards: [arms reach the grips](2027-01-02-arms-reach-the-grips.md).

## Known

- In the rider's own view the legs are hidden, so the foot on the shifter is only seen from outside. Other players do not see the clutch hand and foot.

## What it affects

`src/shared/ShiftFeel.lua`, `SpeedBumps.lua`, `RideFeel.lua`, `RiderView.lua`, `RiderPose.lua`, `Engines.lua`, `Gearbox.lua`, `Crash.lua`, `Graphics.lua`, `MainMenu.lua`, `src/client/BikeClient.client.lua`, `src/server/BikeServer.server.lua`, `map/builder/check_feel.py`, `check.py`, `check_race.py`, `places/world.rbxlx` (scripts only)
