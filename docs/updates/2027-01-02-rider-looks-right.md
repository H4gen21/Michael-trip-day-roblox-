# The avatar looks right on the motorbike and in the menu

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done. Seen in Studio on PC 2, in a cut-out of the map.

## Why

ran asked why their avatar looks like that in the main menu (QA-120). Seen without clothes and accessories, in normal light, three things were ours:

- The resize to 1.6 m made the arms about 17 cm wide but 27 cm deep, so they looked like slabs.
- The elbows were pushed outwards.
- The hips hung about 12 cm above the seat and far in front of it, so the rider stood instead of sitting. Roblox leaves that room for legs that point straight ahead.

The blue tint and a camera almost straight in front made it worse. The dark outfit, the cape and the large accessories are the player's own and stay.

## What changed

- `RiderSize`: the chest, arms and legs are at most 25 cm deep (was 34).
- `RiderPose`: the hips go down onto the seat (`RiderPose.down`) and stay further back, and the elbows point down.
- `MainMenu`: less blue, more light on the rider, and the camera more from the side.

## Seen in Studio

Side and front on the Skupi, Varia and ZX-25R, the first-person view on the Skupi, and the Brivo, where the glass hides the driver. No script errors.

## Not tested

- The full map, a passenger behind the rider, the NMAX, XSR 155 and Beat, and other avatars.
- `check_pose.py`: PC 2 has no Python. Its seat got a size, which the pose now needs.
- ran's screenshot also has a plain lavender shirt with the Roblox logo. It did not come back in the tests; most likely their own clothes had not loaded yet.

## What it affects

Everyone on a motorbike, also other players and passengers. Cars and buses use another pose.
