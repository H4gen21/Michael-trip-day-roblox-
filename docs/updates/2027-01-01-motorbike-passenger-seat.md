# A passenger seat on the motorbikes

- **Date:** 2027-01-01
- **Commit:** the one that adds this file
- **Status:** Done. Tested in Studio on PC 2 with one player and a stand-in for the rider, in a cut-out of the real map.

## What changed

- Another player can ride along behind the rider of a motorbike: walk up to it while it stands still and press E ("Get on"). Jumping gets you off beside it, on the left, or on the right when something is in the way.
- The passenger sits astride, with the feet on the pegs and the hands at the rider's waist.
- In a crash that throws the rider off, the passenger comes off too. They get up where they lie, while the rider gets the bike back close by.
- The prompt also puts you back on your own bike when nobody rides it.

## Not tested

- Two real players on one motorbike, riding and crashing together.
- Python checks: PC 2 has no Python.

## What it affects

`Pillion.lua` (new), `Bikes.lua`, `RiderPose.lua`, `Crash.lua`, `BikeClient` and `BikeServer`.
