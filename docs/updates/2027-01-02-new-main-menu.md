# New main menu: free roam or race, a garage, and a map to pick the start

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done. Tested in Studio on PC 2 with keys and mouse, and on a simulated iPhone, in a cut-out of the real map.

## What changed

- The main menu has a new look: a city at night with a low sun, a train and a moving road, and slanted strips in ink, cobalt and amber. Persona 3 and 5 and racing games were the inspiration; nothing was copied from them.
- **Play, Settings, Credits.** During a ride the menu also has Continue.
- **Play** asks for a mode: Free roam or Race.
- **Garage:** the vehicle on a turntable you can turn by dragging, its colours, its top speed, 0 to 60 km/h and brakes, and all vehicles in a row that scrolls. The numbers are the ones the game drives with. It takes any number of vehicles.
- **Map, free roam:** move the cursor over the map and a marker runs along the road with the street name and the distance left. A click pins the start there. Drag to move, wheel or two fingers to zoom. A list beside it has the known places. A bus starts at one of its stops.
- **Map, race:** pick a route; it always starts at the beginning.
- **Loading screens:** before the menu and before every ride. They wait for the road, the map, and for up to 6 s for pictures that are still on their way. They give up after 30 s.
- **Sounds:** a soft tick when the cursor or the keys move to an option, a firmer click for a choice, and a swish between screens.
- **Settings:** graphics, sound on or off, and the volume in ten steps. They only change the sound of the game, never that of the device. They are saved with the graphics choice.
- Everything works with the mouse, arrow keys or WASD with Enter and Backspace, a gamepad, and touch.

## For the race mode

Race only picks the route and puts the player at its start. The clock, the other riders and the finish come from the [race mode](2027-01-02-race-mode.md), added right after this. The server sets two attributes on the player at the start: `Mode` is `"FreeRoam"` or `"Race"`, and `RaceRide` is the name of the ride, or nothing in free roam.

## Not tested

- A real phone, a gamepad and two-finger zoom.
- How the sounds sound: nobody has listened to them yet.
- Saving the sound settings: it needs the published game.
- The Python checks: PC 2 has no Python. They leave the menu out.

## After the first version

- On a phone lying down everything is larger, so that the words can be read. On an upright one the colours and numbers have a dark panel behind them.
- A long vehicle fits on its card, and the map of a bus asks for a stop instead of the road.
- Seen in Studio: all 13 vehicles in the garage, starting on the bus, Continue, and every screen but the credits on a simulated iPhone 17 Pro, with a tap on the map to pick the start.

## What it affects

`MainMenu.lua` (rewritten), `MenuLook.lua`, `MenuSounds.lua`, `Garage.lua` and `SpawnMap.lua` (new), `RoadMap.lua`, `Graphics.lua`, `BikeClient`, `BikeServer` and the credits. `places/world.rbxlx` needs `refresh_scripts.py` to get them.
