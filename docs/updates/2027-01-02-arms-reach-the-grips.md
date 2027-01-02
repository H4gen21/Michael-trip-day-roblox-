# Wide riders reach the grips of the XSR 155 in a turn

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done, only simulated. Found by `check_pose.py`.

## What was wrong

A wide rider with short arms on the XSR 155 held the outer arm nearly straight with the bar turned fully, and the joint came 2 mm apart. The pose stopped leaning forward as soon as an estimate said that the arms would reach. For wide arms that estimate is a little too kind.

## What changed

`RiderPose.lua` now works out the arm itself before it stops leaning. That rider leans 33 degrees instead of 31, and the elbow stays bent. All other riders and motorbikes sit as before.

## Checked

`check_pose.py`: all OK for the first time with all six motorbikes. `check_view.py` and `check_feel.py`: all OK.

## What it affects

`src/shared/RiderPose.lua`, `places/world.rbxlx` (scripts only)
