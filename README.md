# Michael's day trip

A Roblox game about riding a motorbike from Gading Serpong to BINUS Anggrek before class starts.

## Where things are

| Path | What it is |
| --- | --- |
| `src/server/` | Motorbikes and driven buses (`BikeServer`), the traffic and its crashes (`TrafficServer`), and the shared timetables of trains and buses (`RailServer`, `BusServer`) |
| `src/client/` | Bike controls and on-screen display (`BikeClient`), what the traffic (`Traffic`), the commuter trains (`Trains`) and the Transjakarta buses (`Bus`) look and sound like, small things of the merged map near the player (`Scenery`) |
| `src/shared/` | Used by the other scripts: the strip at the top of the screen and its menu (`Hud`), the loading screen and the main menu (`MainMenu`, with `MenuLook`, `MenuSounds`, `Garage` and `SpawnMap`), Low and High graphics (`Graphics`), the motorbikes and cars to pick from (`Bikes`), how a car drives (`Driving`) and its cameras and dashboard (`CarView`), the race mode (`RaceCourses`, `RaceServer`, `RaceClient`, its lobbies `RaceLobby` and `LobbyMenu`, and its item boxes `RaceItems`, `RaceItemServer` and `RaceItemClient`), what vehicles look like (`VehicleModels`, the store models that replace some of them in `VehicleMeshes` and `VehicleMeshSets`, and `BusModel` for the bus), the seats of the bus (`BusSeats`) |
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
2. In Roblox Studio, open `places/world.rbxlx` for everything in one map, or a smaller map if the PC runs short of memory: `places/full-route.rbxlx` (Sektor 1D Gading Serpong to BINUS Anggrek), `places/gading-serpong-to-cisauk.rbxlx` for the ride to Stasiun Cisauk, or `places/pos-pengumben-to-binus.rbxlx` for only the last section.
3. On the **Plugins** tab, open **Rojo** and press **Connect**.
4. Press Play to ride: W and S to go and brake, A and D to steer, R to get back on the road, B to pick another vehicle, V to change the view, H for the horn, P for the menu, N for the map, Z and X for the turn signals, T for a race item. In a car, on the XSR 155 and on the ZX-25R, M switches between automatic and manual gears, with E for up and Q for down. All keys can be changed in the menu.

While Rojo is connected, saving a file in `src/` updates the script in Studio. Edit scripts in the files, not in Studio: Rojo replaces a script changed only in Studio. The map is not managed by Rojo, so it stays as it is in the place file.

## Building a map

Only needed to change the map or build another section. It needs Python 3. Skip this on a PC with little free space: Claude can build maps in the cloud and add them to `places/`.

```powershell
py -m pip install -r requirements.txt
py map/builder/build_section.py --section all --out places/full-route.rbxlx
py map/builder/build_section.py --section 5 --out places/pos-pengumben-to-binus.rbxlx
py map/builder/check.py places/pos-pengumben-to-binus.rbxlx build/check.png
```

After changing only scripts, `py map/builder/refresh_scripts.py FILE` puts them into a finished place file in seconds, without building the map again.

Building over a place file replaces it, including anything added by hand in Studio. `check.py` simulates a ride and looks for crashes and blocked roads. It does not replace a real test in Studio. If `build/` does not exist yet, create it first.

| Section | From | To |
| --- | --- | --- |
| 1 | Sektor 1D Gading Serpong | Graha Raya |
| 2 | Graha Raya | Ciledug |
| 3 | Ciledug | Joglo |
| 4 | Joglo | Pos Pengumben |
| 5 | Pos Pengumben | BINUS Anggrek |

Trees, lamp posts, power poles, shop fronts and signs are drawn on the player's own computer, only near the rider (`src/client/Street.client.lua`, placed by `map/builder/street.py`). `check_street.py FILE` follows a ride and counts those parts.

Studio cuts parts longer than 2048 studs without a warning, which leaves holes. `check_ground.py FILE` samples the ground on every ride, and the land up to 60 metres beside it, and fails on any gap.

`--length-scale 0.25` shortens distances to a quarter; the default is real length. The Jalan Basoka Raya shortcut is only in the full route. The full route keeps side streets and buildings to a narrower strip so it stays light. To check it faster, give `check.py` a part of the route, such as `check.py FILE PNG 1 5 9.5` for kilometres 5 to 9.5.

The scripts in `map/builder/sources/` made the route and data files. They are kept for reference, use scratch folders under `/tmp`, and need extra packages (`pyproj`, `rasterio`).

## Traffic

The looks of all vehicles and riders are plain data in `src/shared/VehicleModels.lua`; how they behave is in `src/server/TrafficServer.server.lua`, with the numbers to tune at the top. The server drives them, so all players share the same traffic, and `src/client/Traffic.client.lua` draws it. When players are far apart each gets a set of vehicles around them; `CARS` and `MOTORBIKES` are for one set. There are three kinds of motorbike riders: normal, ojol (green jacket) and reckless (no helmet, fast, squeezes between lanes). Riding against traffic, on the sidewalk or through red lights only happens in the sections named in `WILD_SECTIONS` (Joglo, Pos Pengumben) and on the rides in `WILD_RIDES` (Palmerah). If the PC is slow, lower `CARS` and `MOTORBIKES` first. Jalan Raya Serpong gets extra cars, set in `JAMS`. Vehicles make U-turns through the openings listed in `src/shared/UTurns.lua`; how many of them is `U_TURN.share`.

Engines (`src/shared/Engines.lua`) follow the speed and the throttle: your own bike, and the few closest vehicles in traffic. The clips, their loudness and how many sound at once are at the top.

Drivers keep a distance that depends on their speed, brake early, and look behind them and for oncoming traffic before they change lanes, overtake or ride against traffic (`CARE`, and the gaps in `RIDERS`). On Jalan Dokter Sutomo (`EAGER`) motorbikes ride on the other side as long as nobody comes the other way. Cars never cross the middle line. Outside Joglo and Pos Pengumben drivers honk much less (`WARN_KEPT`, `HONKS_KEPT`).

Drivers honk when something right in front nearly makes them crash: you, someone cutting in, or a rider coming the wrong way. At the big crossing of Jalan Raya Pos Pengumben and Jalan Panjang (`HONK_SECTION` and `HONK_LIGHT`), everyone waiting honks as soon as it turns green, and the crossing road honks at you if you run the red. Crossing roads that share part of their length with the ride are added by `BUSY` in `build_section.py`. Every vehicle has its own horn in `src/shared/Horns.lua`; these are Creator Store sounds tuned to the real pitch. `map/sounds/horns.py` makes sounds to measure in `map/sounds/horns/`; they need an upload to Roblox before they can be used (`IDS`). There each side has its own green in turn, riders use the other side of the road from the last U-turn on (`LAST_U_TURN`), and they leave one car's width free (`ONE_CAR`). While you are in the queue there, its green stays on longer (`GREEN_MORE`), so you usually get across on one green.

What a crash does to the vehicles is worked out on the server, in `src/shared/CrashServer.lua`, with the numbers to tune at the top: `SLIP`, `STARTLED`, `LATE` and `DREAMS` are the chances that a driver loses control or notices a crash too late. Vehicles around a crash are solid for each other there (`keepApart`; `AROUND`, `GRIP`, `APART`). The people and the ambulance are in `src/shared/CrashScene.lua`. Your own fall and the sounds are in `src/shared/Crash.lua`. The sounds are recordings from the Creator Store, listed in `KINDS`. `map/sounds/crashes.py` writes a file with calculated ones, `map/sounds/crashes.wav`, to use instead: upload it and put its id in `SOUNDS`. `check_crash.py` tests the outcomes without a map. `check_two.py places/full-route.rbxlx` puts two players in one world, with late and lost messages, and checks that both see the same traffic and the same crash. `check_turns.py places/full-route.rbxlx` checks that the cars roll round bends instead of sliding. `check_riders.py places/world.rbxlx` puts two players in one train and in one bus and checks that each sees the other in the right place.

At red lights many riders wait past the line. In the areas above some then inch on and go through the red when nothing comes. Drivers signal before they turn or change lane, brake and honk when you push in, and go round you when you block the way. The shares per kind of rider are in `RIDERS`. How crowded each stretch is, by km and direction, is one table in `src/shared/Crowds.lua`; its numbers are for a typical weekday around 7:00.

Vehicle names are the real model names and have no logos. They are only shown to players through `Name` in the data, so they can be changed there before publishing.

## Brand names

Players do not see the real names of companies, schools and shops. `map/builder/brandnames.py` changes them: well-known brands get a changed name (`CHAINS` and `WORDS`), and every other shop shows what it is, such as "Warteg" or "Kopi". The builders and `refresh_scripts.py` apply it when they write a place file; the map data itself keeps the real names. After a change there, run `refresh_scripts.py` on the maps. `brandnames.py FILE` lists what a map shows.

## Everything in one map

`places/world.rbxlx` holds all motorbike rides, the commuter line and the Transjakarta buses at the same time, at real length. You start on the motorbike. **Go to a train station** and **Go to a bus stop** in the menu take you to the trains and the buses, and the trains and buses share one clock. All players see the same trains and buses. **Bring** calls the next one that nobody rides in, for everyone. **Skip to** moves the one you are in with everybody aboard, once more than half of them have pressed it (`src/shared/RunControl.lua`).

Other players can ride along in a bus that a player drives: walk up to a door while it stands still and press E ("Get on"). "Next seat" changes seats, jumping gets you off beside the bus. The seats are in `BusModel` and `BusSeats`. The seat behind the rider of a motorbike works the same way (`Pillion`, and its place in `Bikes`).

You can also drive a bus yourself: **Drive the bus** in the menu, or the third tile of the card at the start (B), then pick one of the four lines. Gas, brake and steering are the same as on the motorbike, H is the horn, F opens and closes the doors when the bus stands still, V switches to the driver's view, and R puts the bus back in its lane. On a phone the doors are a button under the status and the view is in the menu. The status shows the next stop and how many stops you have served. **Change ride** takes the bus to the commute roads, and picking a motorbike ends the bus trip. `check_drive.py` drives all four lines and through traffic without Roblox.

```powershell
py map/builder/build_section.py --section all --world --out places/world.rbxlx
py map/builder/build_section.py --section all --world --all-parts --out build/world-all-parts.rbxlx
py map/builder/uturns.py places/world.rbxlx
py map/builder/refresh_scripts.py places/world.rbxlx build/world-all-parts.rbxlx
py map/builder/check_scenery.py places/world.rbxlx build/world-all-parts.rbxlx
```

`uturns.py` finds the openings in the dividers of the new map where traffic can make a U-turn, and writes them to `src/shared/UTurns.lua`. Run it after every build, before the checks.

`world.py` puts the three builders on one shared ground. To save memory, more than half of the parts (rails, wires, pavements, side streets, buildings, trees) are not in the place file as parts. They are lists in `ReplicatedStorage.Scenery`, and `src/client/Scenery.client.lua` builds them near the player. So they only show up after pressing Play, not in the edit view. `--all-parts` makes a map with everything as real parts, only for the checks: give that file to `check.py`, `check_ground.py`, `check_rail.py`, `check_bus.py`, `check_street.py` and `check_land.py FILE 8535 -2046`.

`check_glitches.py FILE` looks through an all-parts map for things that float, stand in a road, lie under the ground, flicker, hang low over stairs, cover a sign, or lane lines that sink into the road. It prints a list with places instead of a pass or fail: compare it with the list of the map before. It needs about 6 GB of memory.

## Commuter line

`places/commuter-line.rbxlx` is the KRL line from Stasiun Jatake to Stasiun Tanah Abang on its own, at real length. Press Play, walk to a platform and step into a train. The trains follow the real timetable (`map/builder/data/timetable.csv`, 201 trains, valid from 1 December 2026), and the panel shows the time, the train number and where it goes. Most trains stop at every station; a few start or end at Serpong and never reach Jatake. **Bring the next train** and **Skip to** save waiting, and **Stations** takes you to any station.

```powershell
py map/builder/rail.py --out places/commuter-line.rbxlx
py map/builder/check_rail.py places/commuter-line.rbxlx
py map/builder/check_land.py places/commuter-line.rbxlx
```

`rail.py` lays the line, `rail_stations.py` holds the layout of each station, `rail_areas.py` holds landmarks, trees, parking and people around them, and `timetable.py` turns the published minutes into seconds and gives each train a platform at Tanah Abang, and `Trains.client.lua` runs the trains. Train length, platform height and the time of day at the start (06:30) are at the top of `rail.py`. `rail_single.py` gives the road maps one station on its own. The check rides the line, measures the space around the tracks and walks from the street to every platform.

## Transjakarta bus

`places/transjakarta.rbxlx` is the bus trip from Flavor Bliss in Alam Sutera to Stasiun Palmerah on its own, at real length and over the toll road. No single route goes all the way: take the S61 to Petamburan and change there to the 9E, which stops at St. Palmerah 1. To go back, take the 9E from Ps. Palmerah and change to the S61 at Kemanggisan Arah Utara.

Press Play at the Flavor Bliss stop and step in at the front door. **Bring the S61** and **Skip to** save waiting, and **Stops** takes you to any stop.

```powershell
py map/builder/bus.py --out places/transjakarta.rbxlx
py map/builder/check_bus.py places/transjakarta.rbxlx
```

- **From the official Transjakarta feed:** the two routes, the stops and their names, the first and last bus, and the time between buses (S61 every 20 minutes, 9E about every 18, from 05:00 to 22:00).
- **Worked out by us:** the time between two stops, from the speeds at the top of `bus.py`. The 9E's times are moved by up to a minute so that its buses do not drive into those of the S61.
- **The bus:** a 12 m high-floor bus in Transjakarta's blue and white. The S61 is the diesel Mercedes-Benz with a Laksana Cityline type of body, and the 9E is the electric VKTR bus of DAMRI, which has nearly the same shape, so both share one model with other colours inside and other words outside. It follows notes in words on photos and videos of both routes ([inside an S61 bus](https://www.merahputih.com/post/read/mengintip-rute-baru-bus-transjakarta-koridor-s61-dengan-rute-alam-sutera-blok-m), [the electric bus](https://investortrust.id/business/82619/vktr-dan-laksana-kolaborasi-hadirkan-80-bus-listrik-transjakarta)). Other types run on both routes as well. No logos are copied.
- **Gading Serpong:** the whole area is built, with every street and house, the golf course and the lakes. Sektor 1D is in every map, the rest only in `world.rbxlx`. It is made by `map/builder/gading_serpong.py` from the outlines under `areas` in `map/route.json`. With it a build of the whole world takes about 13 minutes.
- **The Flavor Bliss:** the restaurant area behind the first stop can be walked: the restaurant rows, the food court, The Broadway, the garden and the car parks. It is made by `map/builder/flavor_bliss.py` and is also in the map with everything. Building outlines and most restaurant names and places are from Overture Maps. The looks follow notes in words made by eye, The Broadway as it was in November 2022 and the car parks in January 2024, so some restaurants may have changed. Guesses are the seats, parked vehicles, people, the look of McDonald's, the exact place of the stage, carousel and slides, and every front without a note. A name only stands on a building where the map data or the notes have it.
- **Guesses:** the sizes of the bus apart from its length, the exact shape of its stripes, the number of seats, the look of stops and stations, lane positions, colours, heights of ramps and footbridges, names on the toll gates and overhead signs, and the ramp where the S61 leaves the toll road at Slipi.

## Credits

The map uses open data that must be credited. See [CREDITS.md](CREDITS.md).
