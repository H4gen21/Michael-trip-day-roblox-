# Lighter traffic

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Seen in Studio on PC 2 in the small test map: a ride with traffic on High and Low, and crashes. The jam on PC 1 has to be measured again.

## Why

PC 1 measured 44 fps on High and 43 on Low standing in a jam, where it was 49 to 55 before the more detailed vehicles, and 53 on an open road. Low was no faster than High.

## What changed

- **Far away, less detail.** Every part of a vehicle in traffic has a rank by its size. Small ones disappear first: on High from 45, 120 and 300 studs, on Low from 20, 60 and 150. There is some slack, so nothing flickers on the border.
- **Lighter stand-ins.** The Varia, N-Maks, pickup, Pajeru, Ekspander, Zenia, Aila and Kalya have rims, tyres or engines of thousands of triangles. These are only drawn close by. Further away simpler ones take their place.
- **Low looks cheaper.** No gloss layer, no reflection, dark windows with no interior behind them and no parts smaller than one stud.
- **Shadows** in traffic only from parts of 2.3 studs or more.
- Changing the graphics in Settings rebuilds the traffic a few vehicles at a time.
- Your own vehicle, the garage and wrecks keep full detail.
- **Brivo:** hub caps over the wheels' centre. The picture of the store model had a real brand's logo there (QA-134).

- **First crash with a kind of car:** the car turned into the old part-built one, because the server only began to load its detailed model at the crash (QA-135). The server now loads the models of the traffic from 15 s after the start.

## Checked

A test jam of 80 vehicles on PC 2 (no graphics card), against the version before:

| | Parts | Triangles | Frames per second |
| --- | --- | --- | --- |
| Before | 3757 | 3.93 million | 9 to 10.7 |
| High | 3024 | 2.46 million | 11.0 to 11.2 |
| Low | 2226 | 1.93 million | 11.6 to 12.9 |

In a ride on PC 2: Settings switched from High to Low and back with traffic around, the distances hold, and no script error. A crash at 93 km/h showed the old car; after the fix the first crash of a visit kept the detailed Ekspander, with its dents.

PC 2 is much slower than the target PC, so these numbers only compare the versions.

## Not tested yet

- The same jam on PC 1, the big map, phones and the Python checks.
- A crash within the first 15 seconds or so can still show the old car.

## What it affects

`VehicleMeshSets.lua`, `VehicleMeshes.lua`, `Vehicles.lua`, `Traffic.client.lua`. `places/world.rbxlx` needs `refresh_scripts.py`.
