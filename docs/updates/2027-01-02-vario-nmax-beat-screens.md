# Screens and mirrors of the Vario, NMAX and Bit Karbu fit their housings

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done, measured on pictures from PC 1. The new fit was seen in Studio in the small map only (PC 2, 2 January) and looks right; not in the big map yet.

## What was wrong, and what changed

- **Vario:** the screen floated 2 cm above its window, stuck out at the top and left a light strip below. It lies in the window now, with round corners, and the glass behind it is as dark as the screen.
- **NMAX:** the handlebar cover hides most of the model's own screen, so the game's screen stands a little higher. It had sharp corners, no frame and a gap with a grey strip below it. It has round corners and a dark frame now, and reaches down to the cover.
- **Bit Karbu:** the mirror pictures were level rectangles in slanted oval glasses, and one corner stuck out. They are ovals with the slant of the housing now, and the rest of the glass is dark, like a rim.

The mirrors of the Vario and NMAX fitted already.

## Checked

- The camera of each picture was worked out from parts whose place is known, within 0.7 pixels, and the new outlines were drawn over the pictures: they lie inside the windows.
- `check_view.py`, `check_gauges.py`, `check_pose.py` and `check_car.py`: all OK.

## What it affects

`src/shared/VehicleMeshSets.lua`, `places/world.rbxlx` (scripts only)
