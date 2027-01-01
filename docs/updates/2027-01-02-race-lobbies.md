# Race lobbies, each on a server of its own

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done, tested by script only. Not seen in Studio yet. Moving between servers can only be tested in the published game.

## What changed

- Races are no longer started on the free roam server. Main menu, Play, Race, pick a vehicle, and there is a list of race lobbies. "Race lobbies" in the M menu opens it too.
- **Create lobby** asks for the route (all 13, also from the map), the most players (1 to 10) and NPC traffic on or off. The lobby shows who is in it, the route and its best times. The host starts the race, ends it, and can change the rules between two races. When the host leaves, the next player becomes host.
- Each lobby is a reserved server of the same place, so there is no second place to publish. Creating or joining one teleports the player there with the picked vehicle; leaving it teleports back to a normal server. After a race everyone stays in the lobby for the next one.
- The list is shared between servers through a memory store. A lobby says every 15 s that it is still there and disappears 45 s after its server stops. Someone who comes too late for the last place is sent back and told why.
- With NPC traffic off there are no cars and motorbikes of the city. Buses and trains keep running. Those races have their own best times, as they are easier.
- The invitation in free roam, the 20 s to join and the "Race" list in the M menu are gone.
- Cars stand further apart at the start than motorbikes.

## In Studio

Studio cannot teleport. There the lobby, its list and the race are all on the one server, with everything else the same.

## Not tested

- The teleports, the shared list and the way back: publish, then join with two accounts.
- The screens in Studio. They were drawn outside Roblox from the real scripts, for a PC, an upright phone and a phone on its side.

## What it affects

`RaceLobby.lua` (the lobbies, on the server) and `LobbyMenu.lua` (the screens) are new. `RaceServer`, `RaceClient`, `MainMenu`, `MenuLook` (the rows of the settings are now `Look.form`), `Garage`, `BikeClient`, `BikeServer`, `TrafficServer` (the player attribute `NoTraffic`), `check_race.py` and `check_two.py`.
