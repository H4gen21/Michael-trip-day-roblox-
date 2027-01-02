# One gear change at a time in automatic, and a clutch hand you can see

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done, checked in simulation. Not seen in Studio yet.

## What changed

- **Automatic:** letting go of the gas ran through gears 3 to 6 within a fraction of a second, with a clack for each. It changes up at most once every 0.9 seconds now, unless the engine reaches its redline, and stays in its gear for a while after the gas is let go. Down it goes straight to the gear that fits, with at least half a second between two changes.
- **Clutch hand in first person:** all four fingers go to the lever, not two. The fingers of a very dark hand or glove are a little greyer than the rest.
- **From outside:** the left foot lifts 3.5 cm and tips further for a gear change, and the left hand rolls back with the clutch. Only on the player's own screen, as before.

The movements last a little longer: the clutch 0.38 seconds in place of about 0.3. The time without drive is the same. The gearing in cars changed in the same way.

## Checked

- `check_feel.py` has a new test: full gas, then rolling out or braking, on the XSR 155, ZX-25R and Brio. The shortest time between two changes is 0.52 seconds, at most 2 changes up follow after letting go, and the revs stay under the redline.
- `check_view.py`, `check_pose.py`, `check_gauges.py`, `check_car.py`, `check_drive.py` and `check.py`: all OK.
- The gloved hand was drawn with and without the clutch pulled, and looks natural. The movement is clear but small.

## What it affects

`Engines.lua`, `ShiftFeel.lua`, `RiderView.lua`, `RiderPose.lua`, `check_feel.py`, `places/world.rbxlx` (scripts only)
