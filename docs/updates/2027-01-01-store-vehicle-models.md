# Store models for the vehicles, and a colour for your own

- **Date:** 2027-01-01
- **Commit:** the one that adds this file
- **Status:** In progress until it is on main. Seen working in Studio on PC 2, in a cut-out of the real map.

## What changed

- The Xpander, Xenia, Calya, Brio, Carry pickup and angkot in traffic are now models from the Roblox Creator Store, in the same paints as before. The Carry keeps its loads. The Ayla, Pajero and bus stay as they were.
- The Scoopy, in traffic and as your own bike, is a classic scooter in six colours. Its handlebar is one piece with the rest, so it does not turn with the steering.
- Your own Vario is a detailed model. It is too heavy for traffic (about 400,000 triangles), so Varios there keep the light look. The NMAX keeps it too: its store model is also too heavy, and players cannot pick an NMAX.
- Badges, lettering and the texts on number plates were left out.
- The main menu has colour buttons under the vehicles: six for the Scoopy, five for the Vario, none for the bus, which has the colours of its line. Other players see your colour. It is saved with the graphics choice, in the data store `PlayerSettings`.
- Only the numbers of the meshes are in the game. They load from Roblox when it starts, in under a second in Studio. If a model is taken down, that vehicle shows its old part-built look.

## Not tested

- Python checks: PC 2 has no Python.
- The full map, and how fast it runs there. In the cut-out PC 2 had 24 fps at Joglo.
- A crash with one of the new cars. One with a motorbike gave no errors.
- Saving the colour: it needs the published game.
- The colour buttons on a phone screen.

## What it affects

`VehicleMeshes.lua` and `VehicleMeshSets.lua` (new), `Vehicles.lua`, `Bikes.lua`, `RiderView.lua`, `MainMenu.lua`, `Graphics.lua`, `BikeClient`, `BikeServer` and the credits. `places/world.rbxlx` needs `refresh_scripts.py` to get them.
