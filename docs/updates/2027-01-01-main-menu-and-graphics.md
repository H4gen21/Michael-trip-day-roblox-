# Loading screen, main menu, and Low or High graphics

- **Date:** 2027-01-01
- **Commit:** the one that adds this file
- **Status:** Done. Seen working in Studio on PC 2, in a cut-out of the real map.

## What changed

- A loading screen covers the game until the player sits on a vehicle and the road under it is there. It gives up after 30 s.
- The main menu follows: Scoopy, Vario or the bus, where to start, and Low or High graphics. Motorbikes start at any section of any ride, buses at any stop of their line but the last.
- "Main menu" in the M menu opens it again during a ride, with a Close button. The small card on B stays for a quick change of vehicle.
- While either screen is open, the keys and the touch stick do nothing in the game.
- High draws what the game drew before, and turns shadows on: the place files never set them. Low has no shadows, light effects or details on buildings, and draws trees, buildings and small things less far. In two spots in the cut-out it drew a half to two thirds of the scenery parts and about a third of the street parts.
- The graphics choice is saved per player, in the data store `PlayerSettings`.

## Not tested

- Saving: it needs the published game. In Studio without it, the choice lasts for the visit.
- The Python checks: PC 2 has no Python. They now run without the menu, so that the card still asks at the start.
- The streaming radius stays the same on Low: Roblox has one for the whole place, not one per player.

## What it affects

`MainMenu.lua` and `Graphics.lua` (new), `Hud.lua`, `BikeClient`, `BikeServer`, `Street`, `Scenery`, and the stand-ins in `check*.py`. `places/world.rbxlx` needs `refresh_scripts.py` to get them.
