# The colours of the Skupi only colour its body

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Seen in Studio on PC 2, small test map. Not seen in the big map yet.

## What was wrong

ran picked Mint and saw bright blue tyres, rims, headlight, grips and trim (QA-136). The model has one yellow picture for everything, and a colour was made by multiplying that picture. To get mint out of yellow, blue was multiplied by 3, and that also hit the black and grey parts. Cream had the same fault, and Green a little of it.

## What changed

- Your own Skupi uses the model of the white one in all seven colours. Its body panels are parts of their own, so a colour only reaches the body.
- The Skupis in the traffic still have the picture. Their tints no longer have much more blue than red.

## Checked

All 69 colours of the six motorbikes and six cars side by side: tyres, rims, lamps and trim keep their own colour everywhere. No other vehicle has its colours made this way.

## What it affects

`VehicleMeshSets.lua`, `Bikes.lua`. `places/world.rbxlx` needs `refresh_scripts.py`.
