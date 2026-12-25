# First-person view with working mirrors

- **Date:** 2026-12-25
- **Commit:** `db78160` (also `377f034`, `75df171`, `662663c`)
- **Status:** Done. The last mirror fix was only tested in simulation.

## What changed

- V switches to the rider's eyes, with hands, speedometer and mirrors. C turns free look on or off.
- Made it much cheaper to draw and filled the missing chunks in the mirrors.

## What it affects

`RiderView.lua`, `check_view.py`
