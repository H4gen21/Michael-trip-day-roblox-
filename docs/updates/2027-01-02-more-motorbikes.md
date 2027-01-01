# Three more motorbikes: NMAX, XSR 155 and ZX-25R

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done. Tested in Studio on PC 2, in a cut-out of the real map.

## What changed

- Three more motorbikes to pick, each in five colours: the N-Maks 155 (NMAX), the XSE 155 (XSR 155) and the NX-25R (ZX-25R). In the menu and on the card (B) the vehicles now scroll sideways.
- The NMAX is a real NMAX model. The store has no free XSR 155 or ZX-25R, so the XSE is a retro 400 with the same shape and the NX-25R is a Ninja 400, its sister model. Badges and lettering were left out.
- They ride with measured numbers of the real ones: 0 to 60 km/h in 5.5 s (NMAX), 3.9 s (XSR 155) and 2.5 s (ZX-25R), and a top speed of 117, 131 and 186 km/h.
- First person works on all three: hands on the swept-back bars, a working speedometer and mirrors. On the NMAX and the ZX-25R the speedometer sits on the fairing, so it does not turn with the handlebar, and neither do the mirrors of the ZX-25R.
- The XSR 155 and the ZX-25R change gear. Their engine sound is the scooter's clip at another speed, much higher for the four cylinders of the ZX-25R.
- A passenger can sit behind the rider, as on the other two.
- The models are too heavy for traffic, so they are only for players.

## Tested

- The riding position, first person and the speedometer of all three, a colour of the NMAX, and getting off and on again in first person on the NMAX: everything stayed in place.
- Measured in the game: 0 to 60 km/h in 2.4 s on the ZX-25R and 3.7 s on the XSR 155.

## Not tested

- How the two new engine sounds and horns sound. Nobody has listened to them yet.
- The passenger's place on the three new ones, and a crash with them.
- Python checks: PC 2 has no Python.

## What it affects

`VehicleMeshSets.lua`, `VehicleModels.lua`, `VehicleSpecs.lua`, `Bikes.lua`, `Engines.lua`, `Horns.lua`, `HeldHorn.lua`, `RiderView.lua`, `MainMenu.lua`, `BikeClient` and the credits.
