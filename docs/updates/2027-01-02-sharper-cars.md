# Sharper cars: new Aila, Pajeru Sport and Zenia, and shiny paint

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done, seen in Studio on PC 2 in a cut-out of the map. Not seen on the full map.

ran asked for cars as sharp as in Rojek Simulator. That game was only looked at; nothing of it is used.

## What changed

- The Aila and Pajeru Sport were built from blocks. They now have real models from the Creator Store, with lamps, grille, rims and panel gaps. The Zenia has a more detailed model too.
- Cars in traffic use the same models with only their larger parts. The small parts are on your own car alone.
- On High graphics, paint, windows and chrome reflect the sky. Low has no reflections. Black paint stays black.
- The lamps of the garage are weaker, because shiny paint turned white under them.
- In the Zenia the driver sees side mirrors with glass, and no bonnet.

## Where the models come from

The store models came with scripts. Those were deleted on loading and never ran. Only mesh and texture numbers and measurements are in the game. Badges, lettering and plate texts are left out. The sources are in [CREDITS.md](../../CREDITS.md).

## Tested

In Studio on PC 2, alone, almost no traffic: all three cars driven or sat in with both cameras, the Zenia in white and blue, the three as traffic, and no script error. 30 frames per second there.

## Not tested

- The full map: frames per second in heavy traffic.
- Low graphics, phones, a crash with the new models, a race, two players.
- The Python checks: PC 2 has no Python.
- The Kalya's orange looks brownish. It did before as well.

## What it affects

`VehicleMeshSets.lua` (the models, and a new `shineN` flag), `VehicleMeshes.lua`, `Bikes.lua`, `Graphics.lua`, `Garage.lua`, `Credits.lua` and `CREDITS.md`. `places/world.rbxlx` needs `refresh_scripts.py` to get the scripts.
