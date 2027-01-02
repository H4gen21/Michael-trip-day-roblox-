# The loading screen waits for the models, and can be skipped

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done. Seen in Studio on PC 2, in a cut-out of the map.

ran kept seeing a low-poly motorbike and an avatar without its clothes in the main menu, and asked for a loading screen with an option to skip.

## Cause

The loading screen only waited for the road. In the session ran showed, Roblox also refused every download ("Authentication required to access Asset") after a second Studio window was opened, so the models never came.

## What changed

- The loading screen stays until the detailed vehicle, its pictures, the avatar and its clothes are there. Half of the bar is the road, half is those.
- **Skip:** Enter, Space or A, a click, or a tap. At the start it works at once. On the way to a place it works as soon as the road is there. Loading goes on behind it.
- The home, mode, settings and lobby screens never show the stand-in. They stay dark until the vehicle is there, and the home screen says how far it is. Then the street fades in.
- When Roblox refuses the models, the loading screen says so, and goes on by itself after 15 seconds. The game keeps trying.
- It waits at most 2 minutes for the models, and 10 seconds before a race, as the other riders wait too.
- The vehicle picked for a race now stands behind the lobby screens (QA-116).

## How it works

`BikeServer` puts two attributes on the vehicle, `Loaded` (0 to 1, 1 once it wears its detailed model) and `Refused`, and `Dressed` on the character. They come from `VehicleMeshes.progress` and the new `VehicleMeshes.refused` (over 10% of the meshes failed three times). `MainMenu` fetches the pictures of both with `PreloadAsync`.

## Seen in Studio

A normal start (8 seconds), all meshes refused, and refused first and given later; Skip with Enter, a click and a tap on a simulated iPhone; the XSE 155 and the Ekspander behind the lobbies. No script error.

## Not tested

- The full map, a real phone, a gamepad, a race with others, and the Python checks.
- The Skip button before a ride.
