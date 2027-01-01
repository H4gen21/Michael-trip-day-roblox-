# The handlebar stays in place after getting off

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done. Tested in Studio on PC 2 on both motorbikes, in a cut-out of the real map.

## What changed

- After first person, getting off, getting back on and first person again, the rider's hands, brake levers and mirror pictures hung about half a metre above the handlebar. They now stay where they belong, however often you get off or switch views.

## Why it happened

The game remembers where each turning part belongs on the bike. It kept that in a list that Lua may empty when nobody rides, and then worked the places out again from a handlebar that had already been moved. The place is now kept on the part itself.

## Tested

- The old version, with the same steps: the hands went from 1.75 to 3.45 studs above the bike's middle.
- The fixed version: the same height before and after on both motorbikes, and the bars of the Vario still turn when you steer.

## What it affects

`RiderView.lua`.
