# Bethsaida Hospital looks like the real one

- **Date:** 2027-01-01
- **Commit:** see `git log` for this file
- **Status:** Done. Seen in Studio on PC 1, nothing in the console.

## What changed

- The hospital in Gading Serpong was a plain block with blue stripes. It now has a tall blue glass corner between white edges with its (misspelled) name at the top, white floor bands with blue glass, a pale ground floor with a red canopy and a blue roof over the entrance. There is no logo.
- The look comes from pictures in a web image search, looked at only for colours and shape. No image was saved or traced; the footprint and height are the ones already in the map.
- `Street` skips its own windows on an office that is marked as a finished landmark. Without that it stopped with an error for such a building.

## Checks

- `check_street.py`: 27.4 km, at most 10,511 parts, nothing in the way. `check_view.py`: all OK.
- The map was patched in place. The builder has the same building in `landmarks.py`, but no full rebuild was run.

## What it affects

`map/builder/landmarks.py`, `Street`, `places/world.rbxlx` (62 more listed parts near the hospital).
