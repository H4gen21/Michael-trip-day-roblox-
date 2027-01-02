# 2 January 2027: motorbikes get louder from 50 km/h

**Asked by ran:** the Vario's engine should be louder at 50 to 60 km/h and beyond, instead of staying the same until 60 to 70.

## Cause

The loudness hardly followed the speed: on full gas only 0.9 dB more at 60 km/h than at 30, and 1.5 dB at 80. All six motorbikes had the same flat curve. The revs of a scooter also stay about the same from 40 to 60 km/h on full gas, as on the real one, so the pitch did not help either.

## What changed

Your own motorbike, all six: up to 40 km/h as before, then clearly louder. Full gas, compared with 30 km/h:

| km/h | before | now |
| --- | --- | --- |
| 50 | 0.6 dB | 2.5 dB |
| 60 | 0.9 dB | 5.0 dB |
| 80 | 1.5 dB | 7.5 dB |
| 100 | 1.5 dB | 8.4 dB |

Cars, the bus and the traffic are as before. Honking still turns your own engine down. Only the game's own sound is changed.

## Where

`ROAR` at the top of `src/shared/Engines.lua`. The numbers are Claude's choice.

## Tested

`check_revs.py` measures the loudness of all six at eight speeds. Not heard in Studio yet.
