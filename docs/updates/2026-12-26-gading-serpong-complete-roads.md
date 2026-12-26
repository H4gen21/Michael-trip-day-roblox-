# Rest of the Gading Serpong roads rendered

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Checked in simulation; not verified in Studio.

## What changed

- The Gading Serpong area in `map/route.json` (`gading`, world map only) is wider, so the world build includes the roads that were left out or cut off. It now reaches the north-west notch by Sektor 1D, the north edge along Jalan Lotus Raya, Jalan Arafah and Cluster Cana, the west edge along Jalan Pascal Raya and Jalan Asri Kencana, the south edge along Jalan Boulevard Matera and Jalan Telaga Serpong Raya, and the east edge along Jalan Leora Utama and Jalan Boulevard Timur. The road data is the project's existing Overture Maps data (`segment.parquet`, `ground.npz`), not Google Maps.
- `map/builder/build_section.py` keeps pieces of road longer than 8 m that the overlap pruning used to throw away, for example on Jalan Boulevard Gading Serpong. It also joins back clusters of Gading Serpong streets that sit within 20 m of the connected network and were dropped because they did not touch it within 0.3 m. A join is not made across water or within 15 m of the commute route.
- In the built map, the drawn street network gained 1,823 pieces, about 52.8 km, and 691 buildings. Compared with the source data inside the Gading Serpong area, 44.5 km of road was missing before and none is missing now.
- The commute route points are unchanged. The hand-placed Gading Utara barrier row (100 parts) was copied back from the previous `places/world.rbxlx` byte for byte, because a rebuild regenerates that row. The narrowed lanes on Jalan Gading Utara from km 2.3 to km 2.5 are still 3.5 m each way.

## Checks

- `check_ground.py`: 0 gaps on every ride. `check_street.py`: nothing in the way of the ride.
- `check_glitches.py` (road): 0 ground over road, 4 in the road, all rail parts, as before.
- Sampled every metre along the new road pieces: 0 samples without ground.
- Ride from km 2.2 to 2.6, seeds 1-3: reached 2.60 km, rider on the road the whole time, 0 building/gate hits, vehicles inside solids 0, came back from the wrong side 0.
- Barrier stretch from km 3.4 to 4.1, seeds 1-3: reached 4.10 km, rider on the road the whole time, 0 building/gate hits, vehicles inside solids 0, came back from the wrong side 0.
- `check.py`, with the speed-bump white-mark assertion skipped: the ride part ran (the full ride stopped at km 2.49 because the check has a 240 s time limit). 440 speed bumps have no white marks, up from 427, because the new streets add bumps. After the ride, the check stops with a Lua error in `Crash` line 253 (`mass` is nil). That comes from the driven-bus change in `16da2d9`, not from this map change.
- Not verified in Studio.

## What it affects

`map/route.json`, `map/builder/build_section.py`, `places/world.rbxlx`
