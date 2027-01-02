# More detailed vehicles, a new pickup and a new angkot

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Seen in Studio on PC 2 in the small test map: all vehicles in the garage, the pickup, angkot and cars on a street, and a short drive. Not seen in the big map yet.

## What changed

- **Gloss:** paint, chrome and wheel rims reflect the sky and have highlights, in the colour you picked. The three surfaces are in `src/shared/Finishes.model.json`, which Rojo puts in `ReplicatedStorage.Finishes`; the builder and `refresh_scripts.py` add them to the place file too. Without that folder the vehicles look as before.
- **Cars:** see-through windows with a floor and door lining inside, number plates, and lamps. The Ekspander has its grille bars and round lamps, the Pajeru its chrome bars, the Zenia grey rims, and the Kalya is a clearer orange.
- **Pickup:** a new model with lamps, grille, wheels, a ribbed bed and plates. It has 50 parts instead of 107. Its loads are real sacks, or a tarpaulin with three straps, instead of blocks.
- **Angkot:** a new model with seats you can see, a roof rack, a bar in front and yellow plates, in 24 parts.
- **No logos:** badges and lettering of the store models are left out or covered, also the name pressed into the tail gate of the pickup.
- **NX-25R:** its exhaust and brake discs are steel grey instead of plain white.
- **Garage light:** the light from everywhere is low while the garage is open, and the lamps follow the brightness of the paint. Dark motorbikes can be seen, and white cars keep their shape. The old light comes back when it closes.

## Checked

- All 13 vehicles in the garage, no script errors. In the first seconds after opening, the garage is darker until Roblox has worked out the lamps (about 15 seconds on PC 2, which is slow).
- Frame rate on PC 2 with 13 vehicles close by: 15.7 and 18.5 with the gloss, 18.0 and 18.5 without.

## Not tested yet

- The big map and its traffic, the frame rate on PC 1, crashes with the new surfaces, phones, the Low graphics setting, and the Python checks.

## What it affects

`VehicleMeshSets.lua`, `VehicleMeshes.lua`, `Bikes.lua`, `CrashParts.lua`, `Garage.lua`, `Credits.lua`, `Finishes.model.json`, `map/builder/refresh_scripts.py`, `map/builder/build_section.py`, `CREDITS.md`. `places/world.rbxlx` needs `refresh_scripts.py`.
