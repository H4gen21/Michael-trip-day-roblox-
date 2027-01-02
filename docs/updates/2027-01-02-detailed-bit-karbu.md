# A detailed Bit Karbu

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** In progress. Seen in the garage in Studio on PC 2; the front fender, the riding pose and first person still have to be seen.

The Bit Karbu was the last motorbike built from plain shapes. It now has the store model "Mio City", a small scooter of the same shape, scaled to the size of the real Honda Beat.

## What changed

- 102 meshes in place of the plain shapes, in the same six colours. Without the scripts, lettering, stickers and tuning parts of the store model.
- The store model has no front fender, so it has the one of the Varia, made smaller.
- A paint in `VehicleMeshSets` can now say itself how much it mirrors the sky (`shine`).

## What it affects

`VehicleMeshSets.lua`, `VehicleMeshes.lua`, `CREDITS.md` and `Credits.lua`. `places/world.rbxlx` needs `refresh_scripts.py`.
