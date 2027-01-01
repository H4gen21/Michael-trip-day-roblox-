# Cars to drive, a racing camera and the Beat

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Done. Tested in Studio on PC 2 in a cut-out of the map, by one player.

## What changed

- Six cars to drive, each in six colours: Ekspander (Xpander), Zenia (Xenia), Kalya (Calya), Brivo (Brio), Aila (Ayla) and Pajeru Sport (Pajero Sport). They are the cars of the traffic: store models for the first four, built from parts for the last two.
- The camera follows from behind and above, as in racing games. It swings round a little later than the car, moves back and widens with speed, and comes closer when a wall is in the way. V changes to the driver's eyes, C looks back, the right mouse button, a finger or the right thumbstick looks around, and the mouse wheel sets the distance.
- From the driver's seat there is a dashboard with a working speedometer, a steering wheel that turns and hands on it. The driver sits on the right.
- The wheels of the cars roll and steer, for everyone who sees them.
- A car steers with its front wheels, slides its weight a little in bends and under the brakes, and is as quick as the real one (VehicleSpecs). Backwards it does 25 km/h.
- In a crash the car keeps the speed its weight leaves it. Nobody flies out.
- Three other players can sit in the car: get in at a door, jump to get out.
- One more motorbike: the Bit Karbu, the Honda Beat with a carburettor, built from parts in six colours. 0 to 60 km/h in 7.6 s.
- The dent after a crash (QA-108): the brown block is gone. On the store models the bent and darkened panels show the hit; cars built from parts keep a flat dark patch.
- The tools for QA-107: the plain NMAX that the checks use has a speedometer screen, and `check_view.py` and `check_pose.py` leave out the cars, which have their own camera. The footboard of that plain NMAX is now called "Floor", which `check_pose.py` looks for (QA-109). The plain NMAX and ZX-25R have higher footboards, and the handlebar of the plain ZX-25R is closer, so that riders reach them (QA-110).
- The ZX-25R has footpegs under the rider's feet (QA-111). The store model has none, so the feet seemed to hang in the air.

## Tested in Studio

- In the garage: the Ekspander and the Brivo, with their colours and numbers.
- On the road: Ekspander, Zenia, Kalya, Brivo and Pajeru Sport. Driving, braking, reverse, bends, getting out at the driver's door and back in.
- Both cameras, and the speedometer through the steering wheel.
- From car to Bit Karbu and back to a car with B. The Bit Karbu from outside and in first person.
- Driving into traffic: the other car bends and is pushed aside, the driver stays seated. A building stops the car.
- No script errors.

## Not tested

- Driving the Aila, a race in a car, passengers with two real players, the sounds by ear, phones and gamepads, and the full map.
- The Python checks: PC 2 has no Python. PC 1 ran `check_view.py` and `check.py` afterwards, and both passed. `check_pose.py` still has to run with the fix of QA-110.

## What it affects

New: `CarView.lua` (camera, dashboard, wheels) and `Driving.lua` (how a car moves). Changed: `Bikes.lua`, `BikeClient`, `BikeServer`, `TrafficServer`, `BusDrive.lua`, `Crash.lua`, `CrashParts.lua`, `CrashServer.lua`, `HeldHorn.lua`, `Horns.lua`, `Engines.lua`, `VehicleModels.lua` and `VehicleSpecs.lua`.
