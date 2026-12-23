# Map data credits

These credits must also appear in the published game.

- **Roads, road widths, traffic lights, rivers, bridges, places, railway tracks, stations, platforms and building outlines:** © OpenStreetMap contributors, available under the [Open Database License (ODbL)](https://www.openstreetmap.org/copyright), via [Overture Maps Foundation](https://overturemaps.org), release 2026-12-16.0. Overture's building outlines combine OpenStreetMap with other open datasets, listed on its [attribution page](https://docs.overturemaps.org/attribution/).
- **Building heights:** Google Open Buildings 2.5D Temporal Dataset (2023), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Heights were measured for each building outline near the route.
- **Land heights:** Copernicus GLO-30 elevation model, © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018, provided under COPERNICUS by the European Union and ESA; all rights reserved. Buildings and trees were filtered out of it, so heights are approximate.
- **Train times:** the Rangkasbitung line timetable of Gapeka 2026, valid from 1 December 2026, as compiled by [168Railway](https://168railway.com/gapeka-2026/krl/rangkasbitung) from the lists of the Directorate General of Railways (DJKA). It is not an official KAI Commuter publication. Which train goes back as which, and the platforms at Tanah Abang, are guesses.
- **Names of shops and other businesses:** Overture Maps places, which combine data from Meta, Microsoft, Foursquare and others; sources and licences are on the same [attribution page](https://docs.overturemaps.org/attribution/).
- **The Flavor Bliss:** what is in the garden and over The Broadway, from articles by [Orami](https://www.orami.co.id/magazine/the-flavor-bliss-alam-sutera) and [Popmama](https://www.popmama.com/big-kid/6-9-years-old/tempat-makan-di-broadway-area-the-flavor-bliss-yang-ramah-anak-00-yx1d8-b9rx9p); no text or picture from them is used.
- **Street photos used as reference:** KartaView contributors, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), [kartaview.org](https://kartaview.org). They were looked at for colours and shapes; no photo is in the game or in this repository.
- **Horns in traffic:** Roblox Creator Store sounds: 9120382947, 9120382656 and 9112971706 by ProSoundEffects, and 98887155647851 and 132801953673382 (siren), uploaded by users. A user's upload can disappear or turn out not to be theirs, so check those two before publishing.
- **Your own horn:** asset 98887155647851, "Car horn 5" by diman's group in the Creator Store, free; its description says "feel free to use in games".
- **Horns not in use yet:** `map/sounds/horns/`, calculated from scratch by `map/sounds/horns.py`; no recordings. Nothing to credit.
- **Crash sounds:** `map/sounds/crashes.wav`, calculated from scratch by `map/sounds/crashes.py`; no recordings. Nothing to credit. They are used once the file is uploaded and its id is in `src/shared/Crash.lua`. Until then the metal gate sound from Roblox's own documentation stands in (asset 5930776613).

Files that contain this data: everything in `map/builder/data/`, `map/route.json`, `map/commute-route.png` and the maps in `places/`. If this repository is made public, the ODbL applies to the map databases in it.

No Google Maps or Street View images, outlines or measurements are used, because Google's terms do not allow copying them. How crowded each stretch of road is (`src/shared/Crowds.lua`) was rated by eye in four coarse levels after looking at Google's typical traffic. For the commuter line stations and The Flavor Bliss, colours and general shapes were noted in words after looking at photos there; the positions and outlines come from the sources above.
