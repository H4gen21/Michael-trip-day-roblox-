# Detailed vehicles always load, also in traffic

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done, seen in Studio in the full map on PC 1: the garage opened about 22 s after Play with every vehicle detailed except the Bit Karbu, and 49 to 55 frames per second.

ran saw low-poly stand-ins for every vehicle in the garage on PC 1, twice.

## Cause

All 770 or so meshes were asked for at the same moment, by the player's side. If those of a vehicle took more than 60 s, or one of them failed, the game kept the part-built stand-in until the next start. On PC 1 the detailed models once showed up about 45 s after Play, close to that limit. There is no log of the two runs ran saw, so this is the most likely cause, not a proven one.

## What changed

- At most 96 meshes load at once, those of the vehicle you look at first. One that fails or does not answer in 30 s is asked for again, for as long as it takes. A small part that fails five times is left out.
- The server only loads the vehicles somebody drives or crashes into.
- The garage says "Loading the model" instead of showing the stand-in. After two minutes it shows the stand-in after all, until the model is there.
- Traffic that was made before its model had arrived is made again with it.
- The Varia (125 and 150) and the N-Maks in traffic use the detailed models, with 36 and 26 of their larger parts.
- Motorbikes have more gloss, and the garage lamps are twice as bright for them.
- The brand name on the side of the Varia is gone, and two textures of the Zenia that PC 1 was not allowed to load.

## Tested

In Studio on PC 2: a normal start (all models in 9 s), a start with a third of the requests refused and some never answered (all models arrived, the last after 3 minutes), and a slow one (4 to 8 s per mesh: the N-Maks was there first). The garage with five of the motorbikes, all 14 kinds of traffic side by side, no script error.

## Not tested

- An N-Maks in traffic in the full map: none was clearly recognised.
- The Bit Karbu was still part-built here; see [its detailed model](2027-01-02-detailed-bit-karbu.md).

## What it affects

`VehicleMeshes.lua`, `VehicleMeshSets.lua`, `Garage.lua`, `Bikes.lua`, `Traffic` and `BikeClient`. `places/world.rbxlx` needs `refresh_scripts.py`.
