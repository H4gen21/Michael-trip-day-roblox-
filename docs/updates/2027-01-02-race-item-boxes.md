# Item boxes in races

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done, tested by script only. Not seen in Studio yet, and the strengths need a race with several players to tune.

## What changed

- Parcels with amber tape stand on the route every 220 to 420 m, in one or two of three lanes, at other places in every race. Ride through one to get a random item. You hold one at a time, and use it with **T**, X on a gamepad, or a tap on the item at the right edge.
- The items:

| Item | What it does |
| --- | --- |
| Full tank | 35 % more top speed for 4 s |
| Helmet | Blocks the next item that hits you, for 20 s |
| Polisi tidur | Drops a speed bump behind you; the next rider over it almost stops |
| Telolet | A truck horn that slows everyone within 60 m for 2 s |
| Hujan | Rain on everyone ahead of you: less speed and a grey view for 6 s |

- The first rider mostly gets a helmet or a speed bump, the last one mostly speed and rain. Alone every box is a full tank.
- **Item boxes** is a choice of the lobby, on by default. Races with items do not count for the best times.

## Cheating

The server decides where the boxes are, who rode through one, what was in it and whom it hits. The player's own side slows its vehicle down, as it does all its driving, so a cheat could ignore that.

## Not tested

- Anything in Studio: the look of the parcels, the speed bump and the rain, and the sound of the horn.
- Items between real players.

## What it affects

`RaceItems.lua` (the list and its numbers), `RaceItemServer.lua` and `RaceItemClient.lua` are new. `RaceServer`, `RaceClient`, `LobbyMenu`, one line in `BikeClient`, and `check_race.py`. The horn is a sound the game already uses.
