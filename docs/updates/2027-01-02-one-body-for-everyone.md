# One body for every player

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Done, checked in simulation. Not seen in Studio yet.

## Why

ran asked to make all the player models the same. Until now only the height was the same: a slim, bulky or short-legged avatar kept its own shape, and the riding pose had to work around it.

## What changed

- Every player gets the standard Roblox torso, arms and legs, all the same size: about 1.6 m tall, 66 cm over both arms, a chest 25 cm deep.
- The head, face, hair, clothes, accessories and colours stay the player's own. Heads have different shapes, so the total height can differ by a few centimetres.
- It is the player's character itself that changes, so it is the same in the menu, the garage, the lobby, on foot and on every seat. The loading screen waits for it.
- If Roblox does not give the look of a player, it is tried three times. After that they keep their own shape, at the same size.
- `RiderPose` takes the new body at once when it arrives while someone already sits.

A body bought as a bundle (torso, arms, legs) no longer shows in this game. Avatars of the old R6 kind only get the height, but the game does not ask for those.

## Checked

- `check_body.py` (new): a standard, a slim, a tiny and a bulky avatar end up with the same parts, and keep their head and clothes; a look that comes late or never; a new body while sitting.
- `check_pose.py` with exactly this body, as rider on all six motorbikes and as passenger everywhere.
- `check_view.py`, `check_feel.py`, `check_race.py`, `check_drive.py`, `check_two.py` and `check.py`.

## What it affects

`RiderSize.lua`, `RiderPose.lua`, `BikeServer.server.lua`, `check_body.py`, `check_pose.py`, `check.py`, `places/world.rbxlx` (scripts only)
