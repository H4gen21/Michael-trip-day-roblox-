# Cleaner menus: the street behind, a lit garage, one narrow font

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done. Seen in Studio on PC 2, in a cut-out of the real map, on desktop and on a simulated iPhone 17 Pro both ways.

## Why

ran liked the direction of the [new main menu](2027-01-02-new-main-menu.md) but found it messy, unpolished and chunky. Menus of Persona 3 Reload, Forza Horizon 5, Gran Turismo 7 and Need for Speed were compared with ours. They show a real car or world with small words at the edges, one narrow font, thin lines, one accent colour, and a white bar for what is picked. Nothing was copied from them.

## What changed

- **Main menu, modes, settings, credits and race lobbies** lie over the player's own vehicle on the real street, with a slow camera and a blue tint. The drawn city and the coloured slabs are gone.
- **Garage:** a 3D studio with real lights and a round stand, in the world itself instead of a small picture. Name, numbers and colours on the right, all vehicles in a row below.
- **Map and routes:** a flat list with thin lines. Each ride also says where it starts, as two rides can end at the same place.
- **Loading:** one thin bar with the name of the place.
- **Race lobbies:** the list, the form and the lobby in the same look.
- **During a ride:** the status, the menu and "Change the keys" use the same font and colours, with the keys on the right and a white bar under the cursor.
- The path at the top left says where you are. Key hints at the bottom can be clicked, and are left out on a touch screen.
- Going back to the main menu keeps the option you came from.

## Seen in Studio

Free roam on the Skupi and in the Pajeru Sport, the bus map, a lobby made and changed, a route picked on the map, a race started from it, Continue, settings, credits and the key page. No script errors.

## Not tested

- The full map, a real phone, a gamepad, and the sounds by ear.
- The Python checks: PC 2 has no Python. Their stand-ins for Roblox got `Font`, `MouseEnter` and `MouseLeave`, and `check_car.py` reads the key beside a menu line.
- `places/world.rbxlx` has the new scripts, put in with a small stand-in for `refresh_scripts.py`. That file has not been opened since.

## What it affects

`MenuLook`, `MainMenu`, `Garage`, `SpawnMap`, `LobbyMenu`, `RoadMap`, `Hud`, colours in `RaceClient` and `BikeClient`, and the checks named above. `BikeClient` gives the menu `body()`: where the vehicle stands. New screens should use `MenuLook`: `header`, `keys`, `form`, `labelled` and `line`.
