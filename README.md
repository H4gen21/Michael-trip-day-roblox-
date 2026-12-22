# Commute game

A Roblox game about riding a motorbike from Gading Serpong to BINUS Anggrek before class starts.

## Where things are

| Path | What it is |
| --- | --- |
| `src/server/` | Script that gives each player a motorbike |
| `src/client/` | Bike controls and on-screen display (`BikeClient`), traffic and traffic lights (`Traffic`), commuter trains (`Trains`) |
| `places/` | Ready-made maps to open in Roblox Studio |
| `map/route.json` | The whole route, in five sections |
| `map/builder/` | Python code and map data that generate the maps |
| `default.project.json` | Tells Rojo where each script goes in Studio |

## First-time setup on Windows

1. Get the files. If disk space is tight, choose **Code > Download ZIP** on GitHub and extract it; this needs no Git tools. To send your own changes back to GitHub later, install [GitHub Desktop](https://desktop.github.com) and clone the repository instead.
2. Install Rokit, which installs Rojo. In PowerShell:

   ```powershell
   Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
   ```

3. Close PowerShell. Open the repository folder in File Explorer, type `powershell` in the address bar and press Enter, then run:

   ```powershell
   rokit install
   rojo plugin install
   ```

   Say yes if Rokit asks whether you trust `rojo-rbx/rojo`. Restart Studio if it was open.

## Every time you work

1. In the repository folder, run `rojo serve` and leave the window open.
2. In Roblox Studio, open `places/full-route.rbxlx` (Mall SMS to BINUS Anggrek), `places/gading-serpong-to-cisauk.rbxlx` for the ride to Stasiun Cisauk, or `places/pos-pengumben-to-binus.rbxlx` for only the last section.
3. On the **Plugins** tab, open **Rojo** and press **Connect**.
4. Press Play to ride: W and S to go and brake, A and D to steer, R to get back on the road.

While Rojo is connected, saving a file in `src/` updates the script in Studio. Edit scripts in the files, not in Studio: Rojo replaces a script changed only in Studio. The map is not managed by Rojo, so it stays as it is in the place file.

## Building a map

Only needed to change the map or build another section. It needs Python 3. Skip this on a PC with little free space: Claude can build maps in the cloud and add them to `places/`.

```powershell
py -m pip install -r requirements.txt
py map/builder/build_section.py --section all --out places/full-route.rbxlx
py map/builder/build_section.py --section 5 --out places/pos-pengumben-to-binus.rbxlx
py map/builder/check.py places/pos-pengumben-to-binus.rbxlx build/check.png
```

Building over a place file replaces it, including anything added by hand in Studio. `check.py` simulates a ride and looks for crashes and blocked roads. It does not replace a real test in Studio. If `build/` does not exist yet, create it first.

| Section | From | To |
| --- | --- | --- |
| 1 | Summarecon Mall Serpong | Graha Raya |
| 2 | Graha Raya | Ciledug |
| 3 | Ciledug | Joglo |
| 4 | Joglo | Pos Pengumben |
| 5 | Pos Pengumben | BINUS Anggrek |

Trees, lamp posts, power poles, shop fronts and signs are drawn on the player's own computer, only near the rider (`src/client/Street.client.lua`, placed by `map/builder/street.py`). `check_street.py FILE` follows a ride and counts those parts.

`--length-scale 0.25` shortens distances to a quarter; the default is real length. The Jalan Basoka Raya shortcut is only in the full route. The full route keeps side streets and buildings to a narrower strip so it stays light. To check it faster, give `check.py` a part of the route, such as `check.py FILE PNG 1 5 9.5` for kilometres 5 to 9.5.

The scripts in `map/builder/sources/` made the route and data files. They are kept for reference, use scratch folders under `/tmp`, and need extra packages (`pyproj`, `rasterio`).

## Commuter line

`places/commuter-line.rbxlx` is the KRL line from Stasiun Jatake to Stasiun Tanah Abang on its own, at real length. Press Play, walk to a platform and step into a train. The trains follow the real timetable (`map/builder/data/timetable.csv`, 201 trains, valid from 1 December 2026), and the panel shows the time, the train number and where it goes. Most trains stop at every station; a few start or end at Serpong and never reach Jatake. **Bring the next train** and **Skip to** save waiting, and **Stations** takes you to any station.

```powershell
py map/builder/rail.py --out places/commuter-line.rbxlx
py map/builder/check_rail.py places/commuter-line.rbxlx
```

`rail.py` lays the line, `rail_stations.py` holds the layout of each station, `rail_areas.py` holds landmarks, trees, parking and people around them, and `timetable.py` turns the published minutes into seconds and gives each train a platform at Tanah Abang, and `Trains.client.lua` runs the trains. Train length, platform height and the time of day at the start (06:30) are at the top of `rail.py`. `rail_single.py` gives the road maps one station on its own. The check rides the line, measures the space around the tracks and walks from the street to every platform.

## Credits

The map uses open data that must be credited. See [CREDITS.md](CREDITS.md).
