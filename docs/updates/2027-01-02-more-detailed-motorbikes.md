# More detail on the six motorbikes

- **Date:** 2027-01-02
- **Commit:** see `git log` for this file
- **Status:** Seen in Studio on PC 2 in the small test map: all six, and the rider's view of the Skupi, Varia 125, N-Maks 155 and XSE 155. Seen in the big map on PC 1.

## What changed

- **All six:** number plates at the front and the back, as they look in Jakarta. The numbers are made up. Motorbikes in the traffic have them too, without the text.
- **Varia 125 and N-Maks 155:** oval mirrors on bent stems, those of the Bit Karbu a little larger, instead of boxes on sticks. The mirror picture lies in the same place in its housing as on the Bit Karbu (QA-127).
- **Skupi and XSE 155:** the round mirrors have a rounded back. The mirror glass did not move.
- **Skupi:** a red tail lamp and orange turn signals.
- **Bit Karbu:** steel grey brake discs, engine and wheel hubs instead of plain white, and orange turn signals.
- **Varia 125:** the lamps are behind clear glass. The brand name on its side is gone (QA-131). With it went the stripes beside it, which were in the same picture.
- **N-Maks 155:** orange turn signals, and no more white dots on the windscreen or red edge below the lamp.
- **XSE 155:** black tyres instead of grey, a gold fork instead of bright yellow, and an engine you can make out.
- **NX-25R:** darker lamp frames and orange turn signals.

The dashboards did not move.

## Checked

- All six from the front, back and side. Front plates clear the fender and the nose. A short ride on the XSE 155 with the handlebar turned. No errors or warnings in the log.

## Not tested yet

- Phones and the motorbikes of other players.

## Seen in the big map

PC 1, 2 January: all six from the front and back and from the rider's seat, plates, mirrors and meters in place, no errors. All Python checks passed. The cape of the avatar used for the test hangs through the rear of the motorbikes.

## What it affects

`VehicleMeshSets.lua`, `Bikes.lua`. `places/world.rbxlx` needs `refresh_scripts.py`.
