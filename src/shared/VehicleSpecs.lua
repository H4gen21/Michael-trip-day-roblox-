-- What the real vehicles can do. The one table for the player's motorbikes and for the traffic: change the numbers here.
-- The ids are those of VehicleModels. All in metres, seconds and km/h.
--
-- top:     real top speed in km/h, not what the speedometer shows (that reads 5 to 10% too high)
-- launch:  hardest acceleration, from standing still, in m/s2
-- power:   what is left of the engine at the wheels, in watts per kilo. launch and power are fitted to the times in `tested`
-- tested:  seconds from 0 to that many km/h, as measured by the source
-- brakes:  a hard stop in m/s2. easy braking is about a third of it
-- axles:   metres between the wheels, radius: metres of the tightest circle, at the outer front wheel
-- guess:   which of the numbers no source was found for
--
-- `axles` and `radius` were not looked up for any of them: they are close to the factory's, from memory.
-- `brakes` of the motorbikes are those of the real ones; the player's brake BOOST times as hard, as ran asked (2 January 2027).
-- From measured stops from 60 km/h, d metres: v * v / 2d.
--   XSR155: 16.27 m (https://www.autocarindia.com/auto-features/yamaha-xsr-155-performance-tested-and-explained-439961)
--   ZX25R: no test found. Large sports bikes stop from 60 mph in about 120 feet (https://www.cycleworld.com/full-stop/)
--   The scooters: between the Aerox 155, 20.32 m (https://bikedekho.com/compare/activa-125-vs-aerox-155), the Activa 125, 2.27 s
--   (https://bikeindia.in/bs-vi-compliant-honda-activa-125-road-test-review-silent-swish) and the 5.2 to 7.7 m/s2 of riders in
--   tests (https://pubmed.ncbi.nlm.nih.gov/37348453/). Which of them brakes better is a guess.
-- Those of the cars and the buses are guesses.
local OTO, GRID, HEAD = "https://otomotifnet.gridoto.com/read/", "https://www.gridoto.com/read/", "https://www.headlightmag.com/"
local Specs = {
	-- Between the tests of the older one (7.6 s to 60, 17.6 to 80) and the newer one (7.5 and 14.8); top speed 95 in both
	Scoopy2017 = { top = 95, launch = 3.7, power = 23.2, tested = { [60] = 7.5, [80] = 15.5 }, brakes = 6.8, axles = 1.24, radius = 1.8, guess = "80 km/h time",
		source = { OTO .. "231043609", OTO .. "232496398" } },
	-- The one with a carburettor. A blog's stopwatch, no proper test; the later injection one did 6.5 s to 60, 12.2 to 80 and 97 km/h
	Beat = { top = 95, launch = 3.6, power = 23, tested = { [60] = 7.6 }, brakes = 6.6, axles = 1.24, radius = 1.8, guess = "top, launch",
		source = { "http://variasimotorterbaru.blogspot.com/2014/03/komparasi-yamaha-mio-vs-honda-beat.html", OTO .. "231131932" } },
	-- 113 km/h on the speedometer
	Vario125 = { top = 104, launch = 3.6, power = 33.2, tested = { [60] = 5.8, [100] = 24.2 }, brakes = 7.2, axles = 1.28, radius = 1.9, guess = "top, from the speedometer",
		source = { GRID .. "223620763" } },
	Vario150 = { top = 108, launch = 5.2, power = 35.1, tested = { [60] = 4.9, [80] = 8.9, [100] = 19.4 }, brakes = 7.2, axles = 1.28, radius = 1.9,
		source = { OTO .. "232414428" } },
	NMAX = { top = 117, launch = 3.3, power = 38, tested = { [60] = 5.5, [80] = 9.6, [100] = 16.1 }, brakes = 7.6, axles = 1.34, radius = 2,
		source = { OTO .. "232597508" } },
	XSR155 = { top = 131, launch = 5.1, power = 48.5, tested = { [60] = 3.9, [80] = 6.5, [100] = 10.8 }, brakes = 8.5, axles = 1.33, radius = 2.1,
		source = { GRID .. "222076907" } },
	-- 181 to 186 km/h in two tests, 192 on the speedometer
	ZX25R = { top = 186, launch = 6.8, power = 93.5, tested = { [60] = 2.5, [100] = 5.4 }, brakes = 9.8, axles = 1.38, radius = 2.6,
		source = { "https://www.gridoto.com/amp/224072784/", GRID .. "222245643" } },
	-- The four-speed automatic; 170 km/h on the speedometer
	Xpander = { top = 160, launch = 2.9, power = 35.8, tested = { [100] = 14.1 }, brakes = 8.5, axles = 2.78, radius = 5.2, guess = "launch; top, from the speedometer",
		source = { HEAD .. "preview-acce-fuel-mitsubishi-xpander-thai/" } },
	Xenia = { top = 158, launch = 3.2, power = 33.2, tested = { [60] = 5.9, [100] = 14.6 }, brakes = 8.5, axles = 2.66, radius = 4.7, guess = "top",
		source = { OTO .. "231118912" } },
	-- Pajero Sport; 175 km/h on the speedometer
	Pajero = { top = 165, launch = 3.8, power = 45.5, tested = { [100] = 10.9 }, brakes = 8, axles = 2.8, radius = 5.6, guess = "launch; top, from the speedometer",
		source = { OTO .. "232719086", HEAD .. "2024-09-11-acceleration-fuel-consumption-mitsubishi-pajero-sport-euro5/" } },
	-- The automatic
	Calya = { top = 150, launch = 2.6, power = 34.8, tested = { [60] = 6.6, [100] = 15.2 }, brakes = 8, axles = 2.53, radius = 4.7, guess = "top",
		source = { OTO .. "231134654" } },
	-- The 1.2
	Ayla = { top = 150, launch = 2.9, power = 36.2, tested = { [100] = 14.3 }, brakes = 8, axles = 2.46, radius = 4.7, guess = "top, launch",
		source = { "https://www.carmudi.co.id/journal/daihatsu-ayla-turbo-dengan-sesama-city-car-menang-di-kertas-memble-di-aspal/" } },
	-- The factory limits its speed
	Brio = { top = 145, launch = 3.2, power = 46.3, tested = { [100] = 11.9 }, brakes = 8.5, axles = 2.41, radius = 4.6, guess = "launch",
		source = { "https://www.carmudi.co.id/journal/daihatsu-ayla-turbo-dengan-sesama-city-car-menang-di-kertas-memble-di-aspal/" } },
	-- No test found for the rest: guessed from their engines and weight
	Carry = { top = 130, launch = 2.6, power = 30.6, brakes = 7, axles = 2.21, radius = 4.4, guess = "all" },
	CarrySacks = { top = 110, launch = 2.3, power = 21.1, brakes = 6, axles = 2.21, radius = 4.4, guess = "all" },
	CarryTarpaulin = { top = 110, launch = 2.3, power = 21.1, brakes = 6, axles = 2.21, radius = 4.4, guess = "all" },
	Angkot = { top = 110, launch = 2.6, power = 19.6, brakes = 6.5, axles = 1.97, radius = 4.3, guess = "all" },
	Bus = { top = 115, launch = 1.98, power = 15.5, brakes = 5.5, axles = 6, radius = 11, guess = "all" },
	BusElectric = { top = 115, launch = 2.15, power = 19.6, brakes = 5.5, axles = 6, radius = 11, guess = "all but the top speed",
		source = { "https://californiahvip.org/wp-content/uploads/2020/09/MY20-K9M-ZE-200115.pdf" } }, -- a similar 12 m bus
}

local VehicleSpecs = { Of = Specs }
local BOOST = 1.2 -- how much harder the player's motorbike brakes than the real one
local BOOSTED = { Scoopy2017 = true, Beat = true, Vario125 = true, Vario150 = true, NMAX = true, XSR155 = true, ZX25R = true }

-- The numbers of a vehicle; for an id that is not in the table those of an ordinary car
function VehicleSpecs.of(id) return Specs[id] or Specs.Xenia end

-- How hard the player's vehicle brakes, in m/s2
function VehicleSpecs.stop(id) return VehicleSpecs.of(id).brakes * (BOOSTED[id] and BOOST or 1) end

-- The most it can speed up at this speed with the throttle fully open, in m/s2: 0 at its top speed
function VehicleSpecs.pull(id, kmh)
	local s = VehicleSpecs.of(id)
	kmh = math.max(kmh, 0)
	if kmh >= s.top then return 0 end
	return math.min(s.launch, s.power / math.max(kmh / 3.6, 0.1) * (1 - (kmh / (s.top + 1)) ^ 3))
end

return VehicleSpecs
