# 2 January 2027: the traffic no longer stops after a crash

**Found by** `check.py` and `check_drive.py`, which stopped with an error on main since the lighter traffic (9cdfbb1).

## Cause

The server keeps a number `v.rank` for each vehicle: how busy a road must be before it comes out. The lighter traffic began to use the same name for a list of parts. When a vehicle crashed, the server built the wreck and its number was replaced by the list. The next time that vehicle was to come out, the traffic script on the server stopped with an error.

## What changed

The list is now called `v.seenTo` (`src/shared/Vehicles.lua`, `src/client/Traffic.client.lua`). Nothing else changed.

## Tested

`check.py` and `check_drive.py` pass again. Not seen in Studio.
