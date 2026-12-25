# Crowds, waiting angkots and barriers from ran's drawing map

- **Date:** 2026-12-25
- **Commit:** see `git log` for this file
- **Status:** Scripts done and tested in simulation only (not seen in Studio). The barriers need a world build.

## What changed

- `TrafficServer.server.lua`, list `JAMS`: stretches with more vehicles, in km as on the game screen. Each has `cars` and `bikes`, how many times as many as on a normal road.
  - 5x cars and motorbikes: Jalan Boulevard Gading Serpong (1.1 to 1.85), Raya Serpong (3.2 to 3.8 and 5.2 to 5.6).
  - 5x motorbikes, 2x cars: the Alam Sutera roundabout (5.6 to 5.75) and Joglo Raya (18.8 to 20.7).
  - 3x motorbikes, 1.5x cars: Cokroaminoto to the start of Joglo Raya (16.4 to 18.8), Joglo Raya (20.7 to 21.2).
- Not done: Pos Pengumben (22 to 25.1) and Jalan KH. Hasyim Ashari (14.4 to 15.7). With 3x there the test rider stood still for minutes and vehicles overlapped, while the old traffic passed in about 3.5 minutes, so they stay as they were. Raising them needs a look at their lights first.
- Motorbikes now use `JAMS` too (before only cars did). Each set holds the most extras any stretch needs, so sets are bigger: lower the numbers if a PC struggles.
- `NGETEM`: an angkot that passes km 5.45, 16.62, 16.7 or 17.0 stops for 20 to 45 seconds. Only angkots that come by do this, so it depends on one being on the road.
- `map/builder/sights.py`: four more runs of orange barriers around Jalan Raya Serpong / Jalan Gading Utara, at ran's four marks. They show up after the next world build.

## What it affects

Traffic only, plus the barriers after a world build. Tested with `check.py` on 3.0-4.0, 16.3-17.3, 18.6-19.6 and 1.0-2.0 km (the white-marks assertion skipped: the streamed map has no real bump parts).
