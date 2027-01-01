# More detail on High graphics, sidewalk gaps closed

- **Date:** 2027-01-01
- **Commit:** see `git log` for this file
- **Status:** Done. Seen in Studio on PC 1. The leaf colour and the foot of the trunks were changed slightly after that.

## What changed

- **High graphics**, close to the player. Low draws none of it:
  - Trees have branches and clumps of leaves that cast a shadow. Palms have rings, hanging leaf tips and coconuts.
  - Buildings have roof ridges, gutters, rain pipes, a dark foot, window bars and sills, door frames, shutter slats, roof units and aerials.
  - Sidewalks have paving stones, a pale edge and a yellow guide strip. The strip and the paving are decoration, not taken from the real street.
- The sidewalk no longer has gaps where Jalan Gading Utara gets narrower (QA-104). The builder closes them too.
- "Back to road" finds the small streets again. The darker test in `BikeClient` did not know the new asphalt colour (QA-105).
- The invisible floor under a wreck no longer touches the driven bus, as it already did not touch motorbikes.
- `places/world.rbxlx` has the main menu and the Low and High graphics in it.

## Checks

- Frames per second in Studio on PC 1, riding at 40 km/h. Ciledug (km 17.3): High 36 and 39, Low 44 and 39. km 26: High 34, Low 35.
- Street parts near the player in those rides: 3,572 to 4,084 on High, 1,027 to 1,514 on Low. `check_street.py`: at most 10,511 on High (6,151 before), nothing in the way of the ride.
- `check_view.py`, `check_turns.py`, `check_two.py`: all OK. `check.py` km 3.5-3.6, seed 1: 440 bumps with their marks, 0 building or gate hits.
- `check_drive.py`: the whole S61 ride to Blok M passes; the other lines were still running when this was pushed.
- Playtest of older fixes: see the [QA matrix](../QA-MATRIX.md).

## What it affects

`Street`, `Scenery`, `BikeClient`, `CrashServer`, `map/builder/build_section.py`, `places/world.rbxlx`. The smaller maps in `places/` are not refreshed.
