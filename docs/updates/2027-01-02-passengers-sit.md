# Passengers sit

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done, checked in simulation. Not seen in Studio yet.

## What was wrong

ran saw a passenger standing on the seat in the picture of the Bit Karbu from PC 1. That was the test dummy: only the characters of real players got a sitting pose, and a dummy has no animations of its own. In cars and buses real passengers had the usual Roblox pose, with the legs straight ahead.

## What changed

- Everyone on the seat behind the rider sits, player or not: bent knees, feet at the pegs, hands at the rider's waist. The feet are 4 cm higher and 3 cm further forward than before, so that short legs bend too.
- Passengers in the cars, in a bus that a player drives and in the buses of the timetable sit with bent knees, feet on the floor and hands on the thighs.
- Each player's side works this out for everyone it sees, as for the riders, so all players see the same.

The drivers of cars and buses still have the usual Roblox pose.

## Checked

`check_pose.py` has new tests: both body shapes behind the rider of all six motorbikes, in all six cars and in both kinds of bus, and a dummy on each motorbike, also getting off. `check_view.py`, `check_feel.py`, `check_drive.py`, `check_two.py`, `check_riders.py` and `check.py` are fine as well. Rider and passenger were drawn on all six motorbikes.

## What it affects

`RiderPose.lua`, `check_pose.py`, `places/world.rbxlx` (scripts only)
