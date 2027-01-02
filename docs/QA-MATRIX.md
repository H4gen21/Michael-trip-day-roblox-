# QA matrix

Every bug on record, its fix and whether the fix was seen working. Dates are in Jakarta time (WIB), all 2026. Newest version first, like the [patch notes](PATCH-NOTES.md).

Last updated: 2 January 2027, for the colours of the Skupi (QA-136), for the lighter traffic (QA-134 and QA-135) and the white Skupi and black XSE 155 (no bug on record), for the death wobble on speed bumps (QA-133), for the real revs of the motorbikes (QA-132), for the more detailed motorbikes (QA-131), for the same body for every player (QA-130), for passengers that sit (QA-129), for the gear changes in automatic (QA-128), for a Studio test on PC 2, in the small map only, of the gear changes, speed bumps and fitted screens (no new bug; QA-127 looks right there), for the more detailed vehicles (no bug on record), for the screens and mirrors of the Vario, NMAX and Bit Karbu (QA-127), for the arms of wide riders on the XSR 155 (QA-126), for the vehicle behind the lobbies (QA-116 fixed), for the gear changes and speed bumps (no bug on record), for the speed and revs on the screen and the fitted mirrors (QA-124 and QA-125), for the check of the bus in traffic (QA-122 and QA-123, both caused by the fix of QA-083), for the "Get on" prompt over the main menu (QA-121), for the avatar that looked odd in the menu (QA-120), for the vehicles that stayed low-poly (QA-118 and QA-119), for the vehicles that appeared on top of the player (QA-083 reopened by ran and fixed, QA-117 found and fixed), for the sharper cars (no bug on record), for a Studio test on PC 1 of the lobbies, item boxes, brakes and keys (QA-112 and QA-113 fixed, QA-114 to QA-116 found), for the cleaner menus (no bug), for the brakes, keys, gears and car dashboard (QA-112 and QA-113), for the race lobbies and item boxes (no bug), for the traffic at the orange barriers (QA-085 fixed), for the feet and the lean on the ZX-25R (QA-110 and QA-111), for a Studio test on PC 1 of the cars and the Python checks (QA-107 fixed, QA-109 found; its fix was run, QA-110 found, its fix was run and two cases still fail; QA-111 found on the store ZX-25R), for the cars to drive and the Beat (QA-108 fixed), for a Studio test on PC 1 of the older fixes, the store vehicles and the new bikes (QA-085 reopened, QA-108), and for the race mode (QA-107, found on the way), the new main menu, three more motorbikes (no new bugs) and the handlebar that jumped up after getting off (QA-106), after a Studio test on PC 2 in a cut-out of the map.

| Status | Meaning | Bugs |
| --- | --- | --- |
| open | No fix yet. | 7 |
| fixed-untested-in-Studio | The fix is on main, but no Studio test of it is on record. Simulated tests do not count. | 25 |
| fixed | Claude saw the fix working in Studio. For Tools: the script was run. | 104 |
| verified by ran | ran played it and said it works. | 0 |

No bug is marked "verified by ran" yet, because no such confirmation is on record. ran can change any row to it after a ride.

**Version fixed** is the first upload with the whole fix in it. An upload by ran on 24 December may be missing here, because its version was never confirmed. **Found** is the day of the first report; where no report is on record, it is the day of the fix.

## How to update it

1. Every change that finds or fixes a bug updates this file in the same push.
2. New bug: add it under "Open bugs" with the next free ID. IDs are never reused or renumbered.
3. Fixed: move the row to "Not released yet", add the commit and set `fixed-untested-in-Studio`. Use `fixed` only after a Studio test.
4. ran confirms it: set `verified by ran`.
5. A fixed bug comes back: move it to "Open bugs" with the same ID and say so in the note.
6. New upload to Roblox: rename "Not released yet" to the next version with its date and commit, and change `main` to that version in its rows. Then start a new, empty "Not released yet" section.
7. Update the counts and the "Last updated" line.

## Not tested yet

Not bugs: the [lighter traffic](updates/2027-01-02-lighter-traffic.md) in the big map and its frames per second in a jam, the [white Skupi and black XSE 155](updates/2027-01-02-white-skupi-black-xse.md) in the big map, the [more detailed motorbikes](updates/2027-01-02-more-detailed-motorbikes.md) in the big map, with the new mirrors of the Vario and NMAX, the [more detailed vehicles, pickup and angkot](updates/2027-01-02-more-detailed-vehicles.md) in the big map, parts of the [store vehicle models and colours](updates/2027-01-01-store-vehicle-models.md), the [passenger seat](updates/2027-01-01-motorbike-passenger-seat.md), the [three newer motorbikes](updates/2027-01-02-more-motorbikes.md), the [cars to drive](updates/2027-01-02-cars-to-drive.md), the [race mode](updates/2027-01-02-race-mode.md) and the [new main menu](updates/2027-01-02-new-main-menu.md) nobody has tried. Take a line out once it is tested, and give what fails an ID below.

Measured on PC 1 (8 GB) in Studio on 2 January, in heavy traffic, High / Low graphics: Joglo 40 / 39 fps, Ciledug 37 / 40, km 26 39 / 42. With the new bikes: 47 (XSR 155) and 37 to 39 (ZX-25R). All three crash into traffic without a script error (NMAX at 53, XSR 155 at 74, ZX-25R at 126 km/h).

Race mode, seen in Studio on PC 1 on 2 January (Stasiun Palmerah to BINA Syahdan, alone): picked from the main menu, GO, both checkpoints, the finish gate, and the card with the time (2:23.913, on time) and best times. In a second race R put the motorbike back on a road and a crash at 49 km/h did not end the race; it finished late (5:38.450) and kept the best. The long stretches were moved by a script along the route at 72 km/h, so the feel of a hand-ridden race is not judged. On a course this short the status is red from the start, as the "late soon" warning begins 5 minutes before you are late.

Race with item boxes, seen in Studio on PC 1 on 2 January (`bcbd330`, alone, the bike moved along the route by a script): lobby created, started, parcels picked up (full tank), used with T, finished in 3:07.368 with no best time. One press of T right after picking up did nothing; the next two presses used the item. Not looked into.

Detailed Bit Karbu and first-person views, seen in Studio on PC 1 on 2 January (full map, `2a13c99`): the Bit Karbu loads detailed in the garage, rides, and in first person shows its speedometer with both mirror pictures inside the housings (they do not fill them). The Vario 125 and NMAX mirrors and screens are inside their frames. The passenger's place was not judged: a test dummy on the seat is not posed as a player is. All automatic checks pass on `e549cfa`; its loading screen, lobby vehicle, gear shifts and speed bumps are not yet seen on PC 1.

Seen in Studio on PC 1 on 2 January (full map, `682c447` then `9e01140`). Passed: loading screen with its progress, Skip at 43%, new cars in the garage, the picked vehicle behind the lobby, gear changes on the XSR 155 (automatic changes at least 0.9 s apart, manual M, E and Q work), the tall Graha Raya bump at 7, 18 and 30 km/h with no fall and a fall at 48 and 62, a usual bump up to 59 km/h with no fall, passengers, and the standard body. Frame rate standing in traffic: 44 on High and 43 on Low, under the earlier 49 to 55; standing without a jam it was 53. Not seen: a crash into a car (scripted tries missed), 100 km/h over a usual bump, the clutch hand during a change, the sound of the gear clack.

Revs and death wobble, PC 1, 2 January, full map, `ef0c3d3`, XSR 155, scripted riding. Usual bump at 66 km/h, 12 runs: 3 fine, 4 wobbles, 5 instant falls. Tall bump at 36 to 40 km/h, 16 runs: 5 fine, 6 wobbles, 5 instant falls. A new press on the lit side each time saves it; no press and the wrong side are falls. The prompt goes after a fall, after R and after getting off. First person: the handlebar shakes. iPhone 17 Pro emulator: the two buttons are clear of the stick and jump button (tapping them not tried). ZX-25R at 101 km/h in 3rd: the rev counter reads about 15,000. Sound not heard.

Gear changes, speed bumps and the fitted screens, seen in Studio on PC 2 on 2 January in the small map only (`c25b826`, alone, about 15 to 30 fps, driven by a test script, no script errors). The big map still has to confirm them.

- **Gear changes, XSR 155 and ZX-25R:** by hand and automatic the clutch hand, the lever and the left foot move. By hand the nose nods 0 / 0.35 / 0.70 degrees and the view 0 / 7 / 14 mm with Camera kick on Off / Soft / Full; automatic is half of that. The M, E and Q keys were pressed on the ZX-25R and work. With a black glove on the ZX-25R the clutch fingers are hard to see, and from outside the lever and foot are hardly visible on a dark outfit. Letting go of the gas in automatic runs through several gears within a fraction of a second, so the clacks come right after each other; whether that sounds wrong has to be judged by ear.
- **Usual bump, XSR 155:** 15 km/h a gentle rock; 35 off the seat (35 to 32 km/h); 55 a jump of 0.40 s, wobble, no fall (55 to 49); 100 a jump of 0.6 to 0.7 s and thrown off in all 4 runs, back near the bump. Never through the ground. On the ZX-25R at 100, with a test wall 14, 20 and 25 m past the bump, the rider was thrown off all 3 times, and rider and motorbike stopped in front of the wall.
- **Tall bump:** the small map has none. With a usual bump set to count as tall (so only the numbers, not the shape): 7 km/h gentle, 15 off the seat, 30 a jump, 60 a jump and thrown off in 1 of 3 runs.
- **Car and bus:** the Ekspander at 90 km/h drops to 81 and hops about 7 cm, hardly visible; the bus at 60 drops to 51 with a thump. No fall, never through the ground.
- **QA-127:** in first person the screens and mirrors of the Vario and NMAX and the dial and oval mirrors of the Bit Karbu fit. From the front the Bit Karbu's mirrors are closed housings with nothing sticking out.
- **Not shown by the small map:** a real tall bump in Graha Raya, traffic around a fall, the frame rate of the big map, a second player or passenger, and sound.

Cars, seen in Studio on PC 1 on 2 January (full map, High graphics, main at `97c9d05`, alone): the Aila picked in the garage and driven from Joglo and on Jalan Raya Serpong, both cameras and the speedometer, 0 to 60 km/h in about 6 s, 60 to 0 in about 2 s, then reverse. At speed in traffic it knocked a motorbike over and the driver stayed seated, with no script error. A race from Stasiun Palmerah to BINA Syahdan in the Aila finished with its card and best times (2:07.577); the long stretch was moved by a script at 72 km/h. Frames per second, standing in traffic: Ekspander 44, Zenia 42, Kalya 36, Brivo 42, Pajeru Sport 46, Aila 38 to 44, Bit Karbu 41.

| Area | What to try | Status |
| --- | --- | --- |
| Crashes | A crash with the Brio and the Calya, and with the new models of the Xenia, Ayla and Pajero Sport. Xpander, Carry and Angkot were crashed into on 2 Jan. | untested |
| Cars | The sharper cars on the full map: frames per second in traffic, and Low graphics. A cut-out worked on PC 2 on 2 Jan. | untested |
| Cars | The Python checks after the sharper cars. PC 2 has no Python. | untested |
| Menu | The new main menu on a real phone, with two-finger zoom on the start map. A simulated iPhone worked on 2 Jan. | untested |
| Menu | The cleaner menus on the full map, where the street behind them still has to load, and the frame rate there. A cut-out worked on 2 Jan. | untested |
| Menu | The Python checks after the cleaner menus. PC 2 has no Python; the stand-ins got `Font`, `MouseEnter` and `MouseLeave`. | untested |
| Menu | The lobby list with lobbies in it, and a lobby with more than one rider, in the new look. | untested |
| Menu | The menu with a gamepad. | untested |
| Menu | The hover, choice and swish sounds, by ear. | untested |
| Menu | The sound settings are still there on the next visit. Needs the published game. | untested |
| Menu | The picked colour is still there on the next visit. Needs the published game. | untested |
| Cars | Two real players in one car: getting in at each door, riding, getting out, and a crash. | untested (needs two players) |
| Cars | The engine sounds and horns of the six cars and the Beat, by ear. | untested |
| Cars | The View button and looking around on a phone, and driving with a gamepad. | untested |
| Motorbike | A passenger on the seat behind the rider of all six motorbikes (QA-129): sits, knees bent, feet at the pegs, hands at the rider's waist, and not inside the rider. A dummy on the seat shows it too. | seen on PC 1 (2 Jan, 9e01140) with a dummy on all six: sits. Feet at the pegs not judged closely. |
| Cars | A passenger in a car (front and back, a low one such as the Brio and a high one such as the Pajero), in a driven bus and in a Transjakarta bus (QA-129): knees bent, feet on the floor, not through the seat ahead. | seen on PC 1 (2 Jan, 9e01140) with dummies: Brio, Pajero and a player-driven Transjakarta, knees bent, feet low. Timetable bus not seen. |
| Players | The same body for everyone (QA-130): with at least two avatars of a different shape, also one with a bundle body and one with layered clothes. Own face, hair, clothes and colours still there, in the menu, garage, lobby, on foot and riding; no gaps or jumps when the body arrives; after a reset and after a fall too. | seen on PC 1 (2 Jan) with one avatar only: own clothes and accessories, same sizes after a reset and a fall, no warning. Other avatar shapes and on foot not seen. |
| Motorbike | The real revs on all six motorbikes (QA-132), on the rev counter and by ear: idling, full gas from standing, holding a speed, letting go. ZX-25R: 100 km/h in third is about 15,000, and by hand it cuts at 18,200; its sound is higher than before, listen that it is not harsh. Scooters: near 5,000 when setting off, about 7,000 on full gas, rising near the top. | untested |
| Motorbike | A usual bump at 60 to 70 km/h, ten times or more: about a third fine, a third or more a death wobble, a third a fall. In the wobble: steer the side that lights up and it is saved; do nothing, or the wrong way, and you fall. The prompt goes away after a fall, R, and getting off. | untested (QA-133) |
| Motorbike | The death wobble with changed steering keys, with the touch stick and buttons of the phone emulator, and in first person (the handlebar shakes). | untested (QA-133) |
| Motorbike | The new sitting position on the NMAX, XSR 155 and Beat, for a passenger, and for other avatars; and `check_pose.py`. | untested |
| Motorbike | The passenger's place on the Beat. | untested |
| Motorbike | Two real players on one motorbike: riding, getting off, and a crash. | untested |
| Motorbike | The engine sounds and horns of the XSR 155 and ZX-25R, by ear. | untested |
| Motorbike | The passenger's place on the NMAX, XSR 155 and ZX-25R. | untested |
| Motorbike | The stronger brakes on all six motorbikes, by feel. The ZX-25R and XSR 155 were timed on 2 Jan (about as designed); the other four were not. | untested |
| Cars | Ploughing through motorbikes at high speed, and that other cars still stop you. At low speed it worked on 2 Jan. | untested |
| Cars | The frame rate with the new dashboard and cabin, with nothing else running on the PC. Look and dials were fine on 2 Jan. | untested |
| Motorbike | Changing gear on the XSR 155 and ZX-25R, by hand and automatic: the clack and revs by ear, the jolt, the clutch hand in first person, the lever and left foot from outside, and Camera kick on Off, Soft and Full. | seen in the small map only (2 Jan); changed since (QA-128), look again; big map and sound untested |
| Motorbike | Speed bumps at 15, 35, 55 and 100 km/h, and a tall one in Graha Raya at 7, 20, 35 and 70: rock, off the seat, jump, and mostly thrown off (by luck since the death wobble). Nobody goes through the ground or a wall, and the bike comes back before the bump. | usual bump seen in the small map only (2 Jan); big map and a real tall bump untested |
| Cars | Speed bumps with a car at 90 km/h and with the bus at 60: a thump, a small jump of the car, no crash. | seen in the small map only (2 Jan); big map untested |
| Motorbike | A passenger on a speed bump: thrown up, and thrown off with the rider. | untested (needs two players) |
| Screen | The speed and revs at the right, for each vehicle: clear of mirrors, touch buttons and the item box, in a window and on a phone; hiding them in Settings; frame rate. Seen on PC 1 on 2 Jan on the XSR 155 and ZX-25R in a window; the rest is untested. | untested |
| Motorbike | The round meter of the XSR 155, and the mirrors and dashboards of all six motorbikes: inside their housings, nothing cut off. The Vario, NMAX and Bit Karbu were fitted again after photos from PC 1 (QA-127): look at those once more in the big map; they fit in the small map on 2 Jan. Seen on PC 1 on 2 Jan on the XSR 155 and ZX-25R in a window; the rest is untested. | untested |
| Controls | Manual gears (M, E up, Q down) on the XSR 155 and the ZX-25R. In a car they worked on 2 Jan. | the keys work on the ZX-25R in the small map (2 Jan); XSR 155 keys and big map untested |
| Controls | Changed keys are still there on the next visit. Needs the published game. Changing, swapping and resetting worked on 2 Jan. | untested (needs the published game) |
| Race | Lobbies in the published game: creating one moves you to its own server, a second account sees and joins it, leaving goes back. | untested (needs the published game) |
| Race | The lobby screens on a phone. On a PC they worked on 2 Jan. | untested |
| Race | Item boxes: the four items besides the full tank, and the tap on a phone. The parcels, the full tank and T worked on 2 Jan. | untested (needs two players) |
| Race | Best times of a race with NPC traffic off and item boxes off. The empty roads were seen on 2 Jan. | untested |
| Race | Two players: standing side by side, going at the same moment, and places. | untested (needs two players) |
| Race | A death during a race: it goes on, and only costs time. A crash and R were seen to work on 2 Jan. | untested |
| Race | Best times are still there on the next visit. Needs the published game. | untested |
| Race | The status, the countdown and the card on a phone screen. | untested |

## Open bugs

| ID | Area | Bug | Found | Fix commit | Version fixed | Status | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| QA-097 | Traffic | A car brushes the divider at km 25.3, in one spot. | 25 Dec | none | none | open | Seen in Studio. No fix on record. |
| QA-098 | Traffic | With 3 to 5 times the crowd, Pos Pengumben (km 22 to 25.1) and Jalan KH. Hasyim Ashari (km 14.4 to 15.7) jam and vehicles overlap. | 25 Dec | none | none | open | The extra crowd was left out there. Look at the traffic lights first. |
| QA-099 | Multiplayer | The other player jumps back and forth by up to 0.8 m in a moving train. | 24 Dec | none | none | open | Seen once in Studio, could not be repeated. |
| QA-100 | Map | The toll road link at studs (5782, 2836) lies 0.3 m above the lanes. | 25 Dec | none | none | open | Found by `check_glitches.py`. |
| QA-101 | Map | Some floating props, parts in the road and flicker remain after four glitch rounds. | 25 Dec | none | none | open | Last counts: 247 in the road, 777 floating, most of them meant to be there. Flicker was last counted after round 2 (5,115). |
| QA-102 | Multiplayer | 50 players on one server will not work. | 26 Dec | none | none | open | An estimate from the code: 10 to 15 is best. See [server-capacity.md](server-capacity.md). |
| QA-103 | Tools | `check_rail.py` on the separate train map fails "cici calls the train behind them". | 25 Dec | none | none | open | Also failed before the glitch fixes. |

## Not released yet: main after `63cc27e`, up to 2 January 2027

No upload of these is on record.

| ID | Area | Bug | Found | Fix commit | Version fixed | Status |
| --- | --- | --- | --- | --- | --- | --- |
| QA-133 | Motorbike | Too fast over a speed bump was always a fall. Now it is luck by speed: fine, a death wobble to catch with a quick-time event, or a fall. | 2 Jan | [2027-01-02 death wobble](updates/2027-01-02-death-wobble.md) | main | fixed (seen on PC 1, 2 Jan) |
| QA-136 | Bike | In Mint, and less so in Cream and Green, the tyres, rims, lamp and trim of the Skupi are bright blue. Reported by ran. | 2 Jan | [2027-01-02 Skupi colours](updates/2027-01-02-skupi-colours.md) | main | fixed (seen on PC 2, small map) |
| QA-135 | Crashes | The first car of a kind that crashes turns into the old low-poly one: the server only began to load its detailed model then. Found on PC 2. | 2 Jan | [2027-01-02 lighter traffic](updates/2027-01-02-lighter-traffic.md) | main | fixed (seen on PC 2, small map) |
| QA-134 | Traffic | The wheels of the Brivo show the logo of a real brand: it was in the picture of the store model. Hub caps cover it. | 2 Jan | [2027-01-02 lighter traffic](updates/2027-01-02-lighter-traffic.md) | main | fixed (seen on PC 2, small map) |
| QA-132 | Bike | The revs of the motorbikes are not realistic. Reported by ran. They follow the real gear ratios, limiters and belts now. | 2 Jan | [2027-01-02 real revs](updates/2027-01-02-real-revs.md) | main | fixed (seen on PC 1, 2 Jan) |
| QA-130 | Players | Players have bodies of different shapes, so not everyone fits the seats the same way. Asked for by ran: one body for everyone. | 2 Jan | [2027-01-02 one body for everyone](updates/2027-01-02-one-body-for-everyone.md) | main | fixed-untested-in-Studio |
| QA-129 | Bike | A passenger stands on the seat behind the rider, seen on PC 1 with a test dummy and reported by ran. In cars and buses the legs of passengers point straight ahead. | 2 Jan | [2027-01-02 passengers sit](updates/2027-01-02-passengers-sit.md) | main | fixed (seen on PC 1, 2 Jan) |
| QA-131 | Bike | The Varia 125 in its first colour has the brand name of the real one on its side: it was in the picture of the store model. Found on PC 2 while adding detail; the panels have plain glossy paint now. | 2 Jan | [2027-01-02 more detailed motorbikes](updates/2027-01-02-more-detailed-motorbikes.md) | main | fixed |
| QA-128 | Bike | In automatic, letting go of the gas runs through gears 3 to 6 within a fraction of a second, with several clacks in a row. The clutch fingers in a black glove are hard to see, and the lever and foot barely show from outside. Seen on PC 2 in the small map. | 2 Jan | [2027-01-02 calmer automatic](updates/2027-01-02-calmer-automatic.md) | main | fixed (seen on PC 1, 2 Jan) |
| QA-127 | Bike | The screen of the Vario floats above its window, the one of the NMAX has no frame and a gap below it, and the mirror pictures of the Bit Karbu do not follow their slanted glass. Seen on PC 1. The new fit was seen in Studio on PC 2 on 2 Jan, in the small map only: all three fit. The big map still has to confirm it. | 2 Jan | [2027-01-02 vario, nmax and beat screens](updates/2027-01-02-vario-nmax-beat-screens.md) | main | fixed-untested-in-Studio |
| QA-126 | Bike | With the bar of the XSR 155 turned fully, the outer arm of a wide rider with short arms is nearly straight and comes 2 mm apart. Found by `check_pose.py`. | 2 Jan | [2027-01-02 arms reach the grips](updates/2027-01-02-arms-reach-the-grips.md) | main | fixed-untested-in-Studio |
| QA-118 | Vehicles | Every vehicle in the garage on PC 1 is the low-poly stand-in. Reported by ran. Most likely the meshes took more than 60 s, after which the game gave up on them. It now keeps trying. Seen working on PC 2, also with refusals and delays put in by hand, and in the full map on PC 1 at `73105a8`: the garage opened about 22 s after Play with every vehicle detailed except the part-built Bit Karbu. Still low-poly in ran's window at 12:43 on 2 Jan with the current scripts: Roblox refused every mesh and clothing texture there ("Authentication required to access Asset") from 11:50, just after a second Studio window was opened from it, which had no such errors. Likely the first window's sign-in went stale (inferred from the timing). Closing all Studio windows and reopening should fix it; not yet confirmed. Do not open a second Studio on PC 1 while ran's is open. After Studio was restarted, all models loaded detailed on PC 1 (2 Jan, `bcbd330`), with no sign-in errors. | 2 Jan | `a2d92a4` | main | fixed |
| QA-116 | Menu | Before the first race of a visit, the vehicle shown behind the lobby screens can be the yellow Skupi although another one was picked in the garage. | 2 Jan | this commit | main | fixed |
| QA-125 | Bike | On the ZX-25R the mirror pictures stick out of their housings, and the dashboard does not fill its window and has its text cut off. Reported by ran. Seen on PC 1 on 2 Jan (`bcbd330`): mirrors inside their housings, dashboard fits, nothing cut off. | 2 Jan | [2027-01-02 gauges and fitted screens](updates/2027-01-02-gauges-and-fitted-screens.md) | main | fixed |
| QA-124 | Bike | The XSR 155 has a rectangular screen in its round meter. Reported by ran. Seen on PC 1 on 2 Jan (`bcbd330`): a round meter with speed and gear. | 2 Jan | [2027-01-02 gauges and fitted screens](updates/2027-01-02-gauges-and-fitted-screens.md) | main | fixed |
| QA-121 | UI | The "Get on" prompt (E) of the player's own motorbike shows over the main menu. Reported by ran. Seen on PC 1 on 2 Jan (`bcbd330`): no prompt on the home, garage and lobby screens. | 2 Jan | this commit | main | fixed |
| QA-119 | Vehicles | The Varia shows its brand name on its side. | 2 Jan | `a2d92a4` | main | fixed |
| QA-120 | Bike | The avatar looks wrong in the menu: arms like slabs, elbows out, and standing in front of the seat. Reported by ran. | 2 Jan | this commit | main | fixed |
| QA-115 | Menu | The lobby form cuts off its text when NPC traffic is off and item boxes are on. The text is shorter now. Seen on PC 1 on 2 Jan: the text fits. | 2 Jan | this commit | main | fixed |
| QA-114 | Menu | The Race card says seven routes, but there are thirteen. It no longer gives a number. | 2 Jan | this commit | main | fixed-untested-in-Studio |
| QA-123 | Traffic | When the connection of a fast player stalls for about half a second, all vehicles round them vanish: the server takes it for a jump to another place. Caused by 429a369. Simulated, 110 km/h, 8 stalls of 0.6 s: 74 of 74 vehicles within 20 m gone before, 0 of 72 now. In Studio on PC 1 on 2 Jan (`bcbd330`): 8 scripted stalls of 0.6 s at 108 km/h on Jalan Raya Serpong, the traffic within 20 m stayed every time. | 2 Jan | [2027-01-02 no traffic on top of you](updates/2027-01-02-no-traffic-on-top-of-you.md) | main | fixed |
| QA-122 | Tools | `check_drive.py` fails: the bus and the cars hit nothing. Only the test: it puts the bus down right behind a vehicle, which the game now takes away. In the game the bus still ploughs through. Caused by 429a369. | 2 Jan | [2027-01-02 no traffic on top of you](updates/2027-01-02-no-traffic-on-top-of-you.md) | main | fixed (run 2 Jan on PC 1: all OK) |
| QA-117 | Traffic | On a busy PC there is no traffic at all: Roblox stops the traffic script because it works too long while starting. Seen in Studio on PC 1. | 2 Jan | [2027-01-02 no traffic on top of you](updates/2027-01-02-no-traffic-on-top-of-you.md) | main | fixed |
| QA-113 | Crashes | The cars ran drives are too weak: a motorbike in the way slows or stops them. Reported by ran. Seen on PC 1 on 2 Jan with the Xpander, at low speed. | 2 Jan | [2027-01-02 brakes, keys and gears](updates/2027-01-02-brakes-keys-and-gears.md) | main | fixed |
| QA-112 | Bike | The brakes are too weak, the ZX-25R most of all. Reported by ran. Real figures plus 20 % now. Seen on PC 1 on 2 Jan: the ZX-25R and XSR 155 stop in about 1.3 to 1.4 s from 60 km/h. | 2 Jan | [2027-01-02 brakes, keys and gears](updates/2027-01-02-brakes-keys-and-gears.md) | main | fixed |
| QA-085 | Traffic | NPCs drive through the orange barriers at km 3.7 to 3.8 (57 vehicles in one simulated ride). | 25 Dec | [f2a8ee2](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/f2a8ee2), [a3ca47e](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/a3ca47e), [79ccf27](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/79ccf27), see [update](updates/2027-01-02-traffic-keeps-left-of-barriers.md) | main | fixed (seen 2 Jan: 51 vehicles passed the row in 2 minutes, none touched it) |
| QA-111 | Bike | On the store ZX-25R, which players see, the rider's soles sit about 5 cm above the footpegs. The bike model has no rider footpeg on the left: what is there is the gear lever and the side stand, lower down. It has footpegs under both soles now, and the seat is 2 cm lower for riders with short legs. Seen on PC 2. | 2 Jan | [2027-01-02 cars to drive](updates/2027-01-02-cars-to-drive.md) | main | fixed |
| QA-110 | Bike | `check_pose.py` fails the rider's pose on the part-built NMAX and ZX-25R: feet above the footboard (fixed in `22a9e9a`, run on PC 1), and the standard rider on the ZX-25R leans 37 degrees with the bar turned (limit 36). Its handlebar is 5 cm higher now: the pose code, run in Studio with the riders of the check, gives 30 degrees. Run on 2 Jan on PC 1 (`fbe2457`): `check_pose.py` and `check_view.py` are both all OK. | 2 Jan | [2027-01-02 cars to drive](updates/2027-01-02-cars-to-drive.md) | main | fixed |
| QA-109 | Tools | `check_pose.py` stops at the NMAX ("attempt to index a nil value (local 'floor')"): it measures the feet from a part called "Floor", and the footboard of the plain NMAX had another name. It is called "Floor" now. Run on 2 Jan on PC 1 (`33d6368`): it gets through all six motorbikes. What it then reports is QA-110. | 2 Jan | [2027-01-02 cars to drive](updates/2027-01-02-cars-to-drive.md) | main | fixed |
| QA-108 | Crashes | The dent on a store-model vehicle is a rust-brown block that sticks out of the bumper or body. | 2 Jan | [2027-01-02 cars to drive](updates/2027-01-02-cars-to-drive.md) | main | fixed |
| QA-107 | Tools | `check_view.py` stops with an error at the speedometer of the NMAX, so the newest three motorbikes are not checked. | 2 Jan | [2027-01-02 cars to drive](updates/2027-01-02-cars-to-drive.md) | main | fixed (run 2 Jan on PC 1: `check_view.py` all OK, and `check.py` on a short stretch exits 0; `check_pose.py` is now QA-109) |
| QA-084 | Map | The orange barrier rows at Gading Utara cross each other and a light pole. | 25 Dec | [f2a8ee2](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/f2a8ee2) | main | fixed |
| QA-086 | Traffic | Crowds look thinner after the spawn distance fix. | 26 Dec | [ef5ebf7](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/ef5ebf7) | main | fixed (seen 2 Jan: 16 to 17 cars within 200 m at Joglo, roads look busy; a count, with no before to compare) |
| QA-087 | Bike | Fly mode: looking straight up or down teleports you, Space throws you off the bike, and gravity pulls you down. | 26 Dec | [14368cb](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/14368cb) | main | fixed |
| QA-088 | Bike | The bike feels stiff above 50 km/h. The first fix (3a3f84a) made turns wider, the wrong way. | 26 Dec | [45cd56a](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/45cd56a) | main | fixed-untested-in-Studio (2 Jan: it turns within 0.5 s at 66 km/h, but how it feels needs a rider) |
| QA-089 | Map | Jalan Gading Utara is too wide from km 2.3 to 2.5. | 26 Dec | [fb17a69](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/fb17a69) | main | fixed |
| QA-090 | Bus | The driven bus loses 3 to 8 km/h when it hits a car, and stops against vehicles below 20 km/h. | 26 Dec | [16da2d9](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/16da2d9) | main | fixed |
| QA-091 | Map | 44.5 km of Gading Serpong roads are missing or cut off. | 26 Dec | [01510d7](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/01510d7) | main | fixed-untested-in-Studio (2 Jan: not tried) |
| QA-092 | Crashes | A hard motorbike crash stops with a script error ("mass" is nil). Caused by 16da2d9. | 26 Dec | [68ee302](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/68ee302) | main | fixed (seen 2 Jan: crashes at 46 to 126 km/h, no script error) |
| QA-093 | Map | One straight barrier row blocks the MH Thamrin / Gading Utara junction. Caused by f2a8ee2. | 27 Dec | [3bf058b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/3bf058b) | main | fixed |
| QA-094 | Map | The reopened barriers cut into the medians and hedges at that junction. Caused by 3bf058b. | 27 Dec | [5ad5d98](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/5ad5d98) | main | fixed |
| QA-096 | Tools | `check.py` stops with "speed bumps without white marks" (440 bumps). False alarm: the merged map draws the marks near the player, and the check only counted real parts. | 25 Dec | see `git log` of [this update](updates/2027-01-01-road-surfaces-and-roofs.md) | main | fixed |
| QA-095 | Bus | The driven bus sometimes loses 11, 18 or 23 km/h within 0.6 s after a hit. Not a bug: it was a speed bump on the spot, which slows the bus as it slows a motorbike (seen in Studio: 59 to 36 km/h on the bump near km 5, no loss in five crashes beside it). | 26 Dec | none needed | main | fixed |
| QA-104 | Map | The sidewalk makes steps with gaps where Jalan Gading Utara gets narrower, km 2.3 to 2.5. Caused by fb17a69. | 1 Jan 2027 | see [update](updates/2027-01-01-high-detail-and-sidewalk-gaps.md) | main | fixed |
| QA-105 | Bike | "Back to road" (R) no longer finds small streets that are not on a ride, since the asphalt has a new colour. Caused by cac41e6. In Studio the streets are found again; R from deep inside such a street was not tried. | 1 Jan 2027 | see [update](updates/2027-01-01-high-detail-and-sidewalk-gaps.md) | main | fixed (seen 2 Jan: R from deep in a small street keeps the bike on that street) |
| QA-106 | Bike | After getting off, switching to third person and going back to first person, the hands, brake levers and mirror pictures hang half a metre above the handlebar. Reported by ran. | 1 Jan 2027 | see [update](updates/2027-01-02-handlebar-stays-in-place.md) | main | fixed |

## v3: uploaded 25 Dec 2026, 22:39 (`63cc27e`)

The newest upload on record. It went up with the crossing barrier rows, 084.

| ID | Area | Bug | Found | Fix commit | Version fixed | Status |
| --- | --- | --- | --- | --- | --- | --- |
| QA-083 | Traffic | Crowd vehicles appear on top of the player. | 25 Dec | [918b36b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/918b36b) | v3 | fixed. Reopened by ran on 2 Jan and fixed again, see [update](updates/2027-01-02-no-traffic-on-top-of-you.md): some vehicles close by were not drawn until late (seen in Studio with a scripted ride: none appeared under 95 m) |

## v2: uploaded 25 Dec 2026, 13:33 (`86cf222`)

Studio found some of these in maps that were never uploaded.

| ID | Area | Bug | Found | Fix commit | Version fixed | Status |
| --- | --- | --- | --- | --- | --- | --- |
| QA-027 | Traffic | Vehicles drive through the divider beside U-turn gaps (km 2.6, 14.3 and 25.1). | 23 Dec | [fbe86b8](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/fbe86b8) | v2 | fixed |
| QA-028 | Traffic | Traffic moves sideways into the player and gets stuck against them. | 23 Dec | [37c6380](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/37c6380) | v2 | fixed |
| QA-029 | Traffic | The crowd on Jalan Raya Serpong ends at the wrong light. | 23 Dec | [915d6fd](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/915d6fd) | v2 | fixed |
| QA-030 | Tools | The red-light check counts vehicles that had already crossed the line. | 23 Dec | [fbe86b8](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/fbe86b8) | v2 | fixed |
| QA-031 | Map | Lakes in Gading Serpong cut into the road beside them. | 23 Dec | [46d61b0](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/46d61b0) | v2 | fixed-untested-in-Studio (2 Jan: the script that looks for lake overlap ran out of time) |
| QA-032 | Bike | R moves the player to the end of the ride instead of bringing the motorbike. | 23 Dec | [b520547](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/b520547), [46fdb8f](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/46fdb8f) | v2 | fixed |
| QA-033 | Map | The red lights at Pos Pengumben stand on the divider, not on their real spots. | 23 Dec | [7b46a91](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/7b46a91), [49c57dc](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/49c57dc) | v2 | fixed |
| QA-034 | Map | Some lights stand in a lane, and a small divider sits inside the Pos Pengumben / Jalan Panjang junction. | 24 Dec | [49c57dc](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/49c57dc), [38eb799](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/38eb799) | v2 | fixed |
| QA-035 | Bus | The driven bus drives through a motorbike it has only bumped. | 24 Dec | [8494a8b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/8494a8b) | v2 | fixed-untested-in-Studio (2 Jan: the bus bump was not set up) |
| QA-036 | Bus | The driven bus hops at the joints of some roads. | 24 Dec | [8002938](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/8002938) | v2 | fixed |
| QA-037 | Bus | The driver gets off on the wrong side, and getting off moves the bus. | 24 Dec | [8002938](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/8002938), [e64dd7e](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/e64dd7e) | v2 | fixed |
| QA-038 | Bus | The driver's view is half blocked. | 24 Dec | [8002938](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/8002938), [e64dd7e](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/e64dd7e) | v2 | fixed |
| QA-039 | Bus | Traffic ends up inside the driven bus. | 24 Dec | [b8c5e1c](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/b8c5e1c) | v2 | fixed |
| QA-040 | Bus | After you get off, the camera stays far away or sits inside the bus. | 24 Dec | [fd78df3](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/fd78df3), [a89d914](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/a89d914) | v2 | fixed |
| QA-041 | Trains | The train stops on another track than the platform where you start. | 24 Dec | [daa35ea](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/daa35ea) | v2 | fixed |
| QA-042 | Trains | Station stairs run through the roof, and you can pass through ceilings. | 24 Dec | [daa35ea](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/daa35ea) | v2 | fixed |
| QA-043 | Tools | The wrong map build is pushed (1e29ffd), still with the old stations. | 24 Dec | [38eb799](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/38eb799) | v2 | fixed |
| QA-044 | Trains | "Bring the train" does nothing when another train is close ahead. | 24 Dec | [0d4c42d](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0d4c42d) | v2 | fixed |
| QA-045 | Map | A motorbike can squeeze past the orange barrier at Jalan Gading Utara and go lawan arah. | 24 Dec | [30c7341](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/30c7341), [b099e4d](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/b099e4d) | v2 | fixed |
| QA-046 | Traffic | Motorbikes ride through red at the Graha Raya light to make way. | 24 Dec | [3f3a22b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/3f3a22b) | v2 | fixed |
| QA-047 | Sound | The idling scooter gets louder and softer every 3 seconds. | 24 Dec | [fbe9ced](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/fbe9ced) | v2 | fixed |
| QA-048 | Crashes | People around a crash are invisible from 168 to 210 m away. | 24 Dec | [ba6fdae](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/ba6fdae) | v2 | fixed-untested-in-Studio (2 Jan: people at that distance not checked) |
| QA-049 | UI | On a phone you cannot see that the menu scrolls. | 24 Dec | [523cacd](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/523cacd) | v2 | fixed |
| QA-050 | UI | The Ciledug skip place is too close to the Graha Raya junction. | 24 Dec | [430fd4f](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/430fd4f) | v2 | fixed (seen 2 Jan: the skip point is 67 m past the junction) |
| QA-051 | Map | Junction corners at the start of the commute have stepped edges. | 24 Dec | [8e9bd2b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/8e9bd2b) | v2 | fixed |
| QA-052 | UI | The turn into Jl. Dr. Sutomo shows "Unnamed road". | 24 Dec | [8e9bd2b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/8e9bd2b) | v2 | fixed |
| QA-053 | Map | The second ride to BINUS Alam Sutera goes through Kampung Kosong instead of Jalan Kyai Maja. | 24 Dec | [4c8eb5d](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/4c8eb5d) | v2 | fixed |
| QA-054 | UI | The street name on the screen keeps jumping along Jalan Kyai Maja. | 24 Dec | [4cd2594](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/4cd2594), [5855327](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/5855327) | v2 | fixed |
| QA-055 | Traffic | NPC traffic drives in Sektor 1D. | 24 Dec | [7f0855f](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/7f0855f) | v2 | fixed |
| QA-056 | Crashes | A motorbike rides through a bystander at a crash. | 24 Dec | [3b8562f](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/3b8562f) | v2 | fixed |
| QA-057 | Sound | NPC horns never reach the players. | 24 Dec | [28a5d51](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/28a5d51) | v2 | fixed |
| QA-058 | Multiplayer | The other player appears about 3 m too far back in a moving train and slides off their bus seat. | 24 Dec | [789f2d1](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/789f2d1) | v2 | fixed |
| QA-059 | Map | A painted line runs through the guard post of Sektor 1D. | 24 Dec | [9f7e62d](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/9f7e62d) | v2 | fixed |
| QA-060 | Bus | The S61 does not slow down for speed bumps on the player's screen. | 24 Dec | [f6c47ad](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/f6c47ad), [5fed44b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/5fed44b) | v2 | fixed |
| QA-061 | Map | From 30 m the speed bumps look like a thin line, and some have no white bars before them. | 24 Dec | [f81dff7](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/f81dff7) | v2 | fixed |
| QA-062 | Map | The red panel on CBD Ciledug hides half of its sign. | 24 Dec | [4904f72](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/4904f72) | v2 | fixed (seen 2 Jan: the name board stands clear and reads in full) |
| QA-063 | Map | The Springwood tower sign cannot be read up close, and a tree covers part of it. | 24 Dec | [5855327](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/5855327), [d8bd87c](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/d8bd87c), [8c27a16](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/8c27a16) | v2 | fixed (seen 2 Jan: the Springwud tower sign reads up close, no tree over it) |
| QA-064 | Bike | First-person view drops from 50 to 30 fps. | 24 Dec | [75df171](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/75df171) | v2 | fixed |
| QA-065 | Bike | The Vario's mirrors have grey corners. | 24 Dec | [662663c](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/662663c) | v2 | fixed |
| QA-066 | Bike | Tall avatars hide the motorbike. | 24 Dec | [38aec2c](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/38aec2c) | v2 | fixed |
| QA-067 | Bike | The bike leans too far in slow turns. | 24 Dec | [b304209](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/b304209) | v2 | fixed |
| QA-068 | Bike | Hands float behind the handlebar and feet hang in the air. | 24 Dec | [3c0fa74](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/3c0fa74) | v2 | fixed |
| QA-069 | Bike | Bulky avatars with short legs do not reach the floorboard. | 25 Dec | [815b7eb](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/815b7eb) | v2 | fixed |
| QA-070 | Crashes | The rider's body stays stiff in a crash. | 25 Dec | [815b7eb](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/815b7eb) | v2 | fixed |
| QA-071 | Traffic | Cars slide sideways through bends. | 24 Dec | [8031897](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/8031897) | v2 | fixed |
| QA-072 | Map | Traffic lights far ahead hang in the air. | 24 Dec | [2c599b4](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/2c599b4) | v2 | fixed (seen 2 Jan: 46 stops over the whole ride, no floating light pole) |
| QA-073 | Map | Glitches, round 1: flicker, sunken lane lines, doubled houses, hidden signs, things in the road. | 24 Dec | [46bba4e](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/46bba4e), [2b0c000](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/2b0c000), [6c92d42](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/6c92d42) | v2 | fixed-untested-in-Studio (2 Jan: nothing found along the commute ride; the rest of what this round fixed was not looked at) |
| QA-074 | Map | Glitches, round 2: the underpass by the Ulujami river is blocked; walls, pillars and trees stand in streets. | 25 Dec | [5c34810](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/5c34810) | v2 | fixed-untested-in-Studio (2 Jan: nothing found along the commute ride; the rest of what this round fixed was not looked at) |
| QA-075 | Map | Glitches, round 3: roads do not follow the slope; white lines, tower posts and hotels flicker. | 25 Dec | [937bff2](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/937bff2), [a26703b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/a26703b) | v2 | fixed-untested-in-Studio (2 Jan: nothing found along the commute ride; the rest of what this round fixed was not looked at) |
| QA-076 | Map | Glitches, round 4: gaps in the S61 road; cars, lamps and hedges hover; trees stand over river banks. | 25 Dec | [6ac7fea](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/6ac7fea), [b7696f4](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/b7696f4) | v2 | fixed-untested-in-Studio (2 Jan: nothing found along the commute ride; the rest of what this round fixed was not looked at) |
| QA-077 | Map | Signs and colours on the new bank fronts at Joglo flicker or are hidden. | 25 Dec | [9de2319](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/9de2319), [0a710f3](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0a710f3), [48d4eac](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/48d4eac) | v2 | fixed (seen 2 Jan: the bank signs at km 23.35 show, judged from stills) |
| QA-078 | Tools | Test rides print "building/gate hits" but do not fail. | 25 Dec | [0ca5b4b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0ca5b4b) | v2 | fixed |
| QA-079 | Bike | The ground behind the sidewalk is still fast, an easy way round a queue. | 25 Dec | [a23a0b4](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/a23a0b4) | v2 | fixed (seen 2 Jan: 18 km/h at full throttle behind the sidewalk) |
| QA-080 | Bike | The mirrors show missing chunks of road. | 25 Dec | [db78160](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/db78160) | v2 | fixed (seen 2 Jan: mirrors at 31 km/h show no missing chunks) |
| QA-081 | Crashes | Vehicles near a crash pass through each other. | 25 Dec | [34aba82](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/34aba82) | v2 | fixed-untested-in-Studio (2 Jan: vehicles near a crash not watched closely) |
| QA-082 | Map | The road beside the Ciledug underpass lacks its second lane, striped kerb and wall. | 25 Dec | [ed8acf5](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/ed8acf5) | v2 | fixed |

## v1: uploaded 23 Dec 2026, 21:43 (`4b3de19`)

The first upload. These bugs were found and fixed before it.

| ID | Area | Bug | Found | Fix commit | Version fixed | Status |
| --- | --- | --- | --- | --- | --- | --- |
| QA-001 | Bike | Sits halfway in the ground, then falls through the map and is deleted. R and Restart do nothing after that. | 22 Dec | [0173fec](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0173fec) | v1 | fixed |
| QA-002 | Bike | Starts locked in place (3 of 8 starts) because the seat loads late. | 23 Dec | [0173fec](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0173fec) | v1 | fixed |
| QA-003 | Map | The Cisadane river, its bridges, Tugu Rotunda and the footbridge at Mall SMS are missing. | 22 Dec | [2867b34](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/2867b34) | v1 | fixed |
| QA-004 | Map | Hole in the road at km 8.87: Studio cuts parts longer than 2048 studs. | 23 Dec | [0b68f7b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0b68f7b) | v1 | fixed |
| QA-005 | Bike | A rider who falls off the map never comes back. | 23 Dec | [0b68f7b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0b68f7b) | v1 | fixed |
| QA-006 | Map | A 30 cm hump across Jalan Bhayangkara Raya, km 8.86. | 23 Dec | [77c37c0](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/77c37c0) | v1 | fixed |
| QA-007 | Map | The edge of a side-street bridge sticks out of the road at km 21.46. | 23 Dec | [9256dfa](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/9256dfa) | v1 | fixed |
| QA-008 | UI | The menu stays open after you choose something. | 23 Dec | [9256dfa](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/9256dfa) | v1 | fixed |
| QA-009 | Map | Landmark names cannot be read from the road. | 23 Dec | [fbceac9](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/fbceac9), [c698d38](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/c698d38) | v1 | fixed |
| QA-010 | Map | The commute takes wrong turns and rides two stretches twice. | 23 Dec | [c6b10fb](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/c6b10fb) | v1 | fixed |
| QA-011 | Trains | The camera inside the train jams, platform boards are wrong, and free memory falls to 302 MB. | 23 Dec | [c926a2f](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/c926a2f) | v1 | fixed |
| QA-012 | Bus | Gaps in the ground and road on the Transjakarta map. | 23 Dec | [417acd5](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/417acd5), [d648520](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/d648520), [d0eb1aa](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/d0eb1aa) | v1 | fixed |
| QA-013 | UI | The status box is too small, so speed, time and distance are cut off. | 23 Dec | [98b0c43](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/98b0c43) | v1 | fixed |
| QA-014 | Map | At high speed the ground loads too late (seen at km 1.58). | 23 Dec | [5fa195a](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/5fa195a) | v1 | fixed |
| QA-015 | Map | Strips and patches of grass between roads and beside dividers. | 23 Dec | [c85ec82](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/c85ec82), [97ea517](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/97ea517), [834480b](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/834480b) | v1 | fixed |
| QA-016 | Map | Invented signs beside the road. | 23 Dec | [d42b0c9](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/d42b0c9) | v1 | fixed (seen 2 Jan: only the 8 toll gate signs are left) |
| QA-017 | Traffic | The big Jalan Panjang junction jams. | 23 Dec | [c3fc9b3](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/c3fc9b3) | v1 | fixed |
| QA-018 | Traffic | Waiting at the Pos Pengumben lights takes too long (over 2 minutes in simulation). | 23 Dec | [4afcb5e](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/4afcb5e) | v1 | fixed |
| QA-019 | Traffic | Motorbikes ride on the divider. | 23 Dec | [fe5de07](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/fe5de07) | v1 | fixed |
| QA-020 | Traffic | Cars cross the middle line and go lawan arah. | 23 Dec | [7fa7b69](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/7fa7b69), [13a2027](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/13a2027) | v1 | fixed |
| QA-021 | Traffic | NPCs honk constantly. | 23 Dec | [7fa7b69](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/7fa7b69), [13a2027](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/13a2027) | v1 | fixed |
| QA-022 | Sound | The player's horn stutters while held. | 23 Dec | [b645855](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/b645855), [e57c661](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/e57c661) | v1 | fixed |
| QA-023 | Crashes | A light bump sounds like an explosion. | 23 Dec | [e1d34d5](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/e1d34d5), [ca57393](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/ca57393), [6ac9f3f](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/6ac9f3f) | v1 | fixed-untested-in-Studio (2 Jan: needs someone to listen) |
| QA-024 | Crashes | Shocked people stretch their arms forward like zombies. | 23 Dec | [6837035](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/6837035), [0f821b2](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0f821b2) | v1 | fixed |
| QA-025 | UI | The menu covers the jump button on small phones. | 23 Dec | [0e16133](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/0e16133) | v1 | fixed |
| QA-026 | Tools | Map builds crash at the end after the brand names change. | 23 Dec | [ebf93ce](https://github.com/H4gen21/Michael-trip-day-roblox-/commit/ebf93ce) | v1 | fixed |
