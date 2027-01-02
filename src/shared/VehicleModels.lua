-- The looks of all vehicles and riders, as plain data. Nothing here makes parts: BikeServer and Traffic do that.
--
-- VehicleModels[id] = { Name, Kind, Seat, Width, Length, Height, Paints, Parts }
-- Sizes and places are in studs at true scale (1 stud = 0.28 m). The origin is on the ground, midway between
-- the wheels. Forward is -Z and up is +Y. A part goes at CFrame.new(x, y, z) * CFrame.Angles(rx, ry, rz), in degrees.
-- Part fields: Name, Shape ("Block", "Cylinder", "Ball", "Wedge" or "Egg", a ball stretched to its size), sx, sy, sz, r, g, b, x, y, z, rx, ry, rz and, if set:
--   Slot      "paint", "accent", "seat", "wheel", "sleeve" or "shoulder": takes that colour of another entry in Paints; r, g, b already hold
--             the first one
--   Fine      small detail for the player's own bike, left out in traffic
--   Core      still drawn when the vehicle is far away
--   Material, Transparency, Shine (how much it mirrors the sky)
-- Shapes follow the real vehicles, without logos or badges. Names shown to players are only written in Name.

local STUDS = 1 / 0.28

local WHITE, BLACK, DARK, GREY, SILVER = { 236, 236, 234 }, { 26, 26, 29 }, { 44, 45, 49 }, { 98, 100, 105 }, { 176, 179, 184 }
local TYRE, GLASS, LAMP, RED, AMBER = { 24, 24, 25 }, { 38, 45, 54 }, { 244, 246, 240 }, { 190, 28, 30 }, { 236, 140, 40 }
local BROWN, GOLD = { 84, 48, 40 }, { 190, 150, 80 }

-- Collects parts. Sizes and places are given in metres here; flags is a string such as "paint core".
-- shiny: gloss paint and glass, for the cars
local function kit(paints, shiny)
	local parts = {}
	local function add(name, shape, sx, sy, sz, color, x, y, z, rx, ry, rz, flags)
		flags = flags or ""
		local slot
		for _, name in ipairs({ "paint", "accent", "seat", "wheel", "sleeve", "shoulder" }) do if flags:find(name) then slot = name end end
		local c = slot and paints[1][slot] or color
		local p = {
			Name = name, Shape = shape, sx = sx * STUDS, sy = sy * STUDS, sz = sz * STUDS,
			r = c[1], g = c[2], b = c[3], x = x * STUDS, y = y * STUDS, z = z * STUDS,
			rx = rx or 0, ry = ry or 0, rz = rz or 0, Slot = slot,
		}
		if flags:find("fine") then p.Fine = true end
		if flags:find("core") then p.Core = true end
		if flags:find("neon") then p.Material = "Neon" end
		if flags:find("clear") then p.Transparency = 0.55 end
		if shiny then p.Shine = slot == "paint" and 0.07 or color == GLASS and 0.16 or color == SILVER and 0.2 or nil end
		table.insert(parts, p)
	end
	-- The same part on both sides
	local function pair(name, shape, sx, sy, sz, color, x, y, z, rx, ry, rz, flags)
		add(name, shape, sx, sy, sz, color, x, y, z, rx, ry, rz, flags)
		add(name, shape, sx, sy, sz, color, -x, y, z, rx, -(ry or 0), -(rz or 0), flags)
	end
	-- A block from one point to another on the right side, and its mirror image on the left: pillars, folds and edges.
	-- wide is measured across, thick up and down
	local function beams(name, from, to, wide, thick, color, flags)
		local dx, dy, dz = to[1] - from[1], to[2] - from[2], to[3] - from[3]
		local long = math.sqrt(dx * dx + dy * dy + dz * dz)
		pair(name, "Block", wide, thick, long, color, (from[1] + to[1]) / 2, (from[2] + to[2]) / 2, (from[3] + to[3]) / 2,
			math.deg(math.atan2(-dy, dz)), math.deg(math.asin(dx / long)), 0, flags)
	end
	return parts, add, pair, beams
end

local function finish(name, kind, width, length, height, seat, paints, parts)
	-- The lamps of a car are seen from far away
	for _, p in ipairs(parts) do if kind == "Car" and (p.Name == "Tail light" or p.Name == "Headlight") then p.Core = true end end
	return {
		Name = name, Kind = kind, Width = width * STUDS, Length = length * STUDS, Height = height * STUDS,
		Seat = seat and { x = seat[1] * STUDS, y = seat[2] * STUDS, z = seat[3] * STUDS } or nil,
		Paints = paints, Parts = parts,
	}
end

-- Motorbikes ---------------------------------------------------------------

-- Wheels with spokes, brake disc, engine, exhaust and number plate: the same idea on every scooter
-- long, exhaust: length of the muffler and colour of its heat shield
local function running(add, half, front, rear, fat, long, exhaust, twin)
	add("Wheel", "Cylinder", fat * 0.9, front * 0.95, front * 0.95, TYRE, 0, front / 2, -half, 0, 0, 0, "core")
	add("Wheel", "Cylinder", fat, rear * 0.95, rear * 0.95, TYRE, 0, rear / 2, half, 0, 0, 0, "core")
	add("Wheel tread", "Cylinder", fat * 0.5, front, front, TYRE, 0, front / 2, -half, 0, 0, 0, "fine")
	add("Wheel tread", "Cylinder", fat * 0.55, rear, rear, TYRE, 0, rear / 2, half, 0, 0, 0, "fine")
	for _, w in ipairs({ { front, -half, fat * 0.9 }, { rear, half, fat } }) do
		local size, z, wide = w[1], w[2], w[3]
		add("Rim", "Cylinder", wide + 0.012, size * 0.72, size * 0.72, { 40, 41, 44 }, 0, size / 2, z, 0, 0, 0, "fine")
		for i = 0, 2 do add("Spoke", "Block", wide + 0.02, size * 0.68, 0.032, nil, 0, size / 2, z, i * 60, 0, 0, "wheel fine") end
		add("Hub", "Cylinder", wide + 0.03, size * 0.26, size * 0.26, nil, 0, size / 2, z, 0, 0, 0, "wheel")
	end
	add("Brake disc", "Cylinder", 0.012, 0.19, 0.19, SILVER, -fat / 2 - 0.02, front / 2, -half, 0, 0, 0, "fine")
	add("Engine", "Block", 0.13, 0.17, 0.52, GREY, -fat / 2 - 0.075, 0.29, half - 0.18, 4, 0, 0)
	add("Engine cover", "Cylinder", 0.15, 0.2, 0.2, DARK, -fat / 2 - 0.08, 0.29, half - 0.38, 0, 0, 0, "fine")
	add("Exhaust", "Cylinder", long, 0.12, 0.12, { 34, 34, 36 }, fat / 2 + 0.1, 0.33, half + 0.02, 0, 90, -12)
	add("Exhaust end", "Cylinder", long + 0.012, 0.045, 0.045, { 12, 12, 13 }, fat / 2 + 0.1, 0.33, half + 0.02, 0, 90, -12, "fine")
	add("Exhaust pipe", "Cylinder", 0.42, 0.04, 0.04, DARK, fat / 2 + 0.06, 0.25, half - 0.36, 0, 90, -4, "fine")
	add("Exhaust cover", "Block", 0.02, 0.08, long * 0.7, exhaust, fat / 2 + 0.158, 0.335, half + 0.02, -12, 0, 0, "fine")
	for side = -1, twin and 1 or -1, 2 do
		add("Rear shock", "Cylinder", 0.28, 0.05, 0.05, twin and GOLD or DARK, side * (fat / 2 + 0.045), 0.46, half - 0.02, 0, 90, -70, "fine")
	end
end

local function plates(add, y, z)
	add("Number plate", "Block", 0.25, 0.1, 0.012, WHITE, 0, y, z, -18, 0, 0)
end

local function bars(add, pair, y, z, round)
	add("Handlebar", "Cylinder", 0.66, 0.03, 0.03, DARK, 0, y, z + 0.03)
	pair("Grip", "Cylinder", 0.13, 0.036, 0.036, BLACK, 0.285, y, z + 0.03, 0, 0, 0, "fine")
	pair("Brake lever", "Block", 0.15, 0.012, 0.014, SILVER, 0.27, y, z - 0.03, 0, -8, 0, "fine")
	pair("Mirror stem", "Cylinder", 0.17, 0.014, 0.014, BLACK, 0.225, y + 0.09, z, 0, 0, 60, "fine")
	if round then
		pair("Mirror", "Cylinder", 0.02, 0.115, 0.115, BLACK, 0.27, y + 0.19, z, 0, 90, 0, "fine")
		pair("Mirror glass", "Cylinder", 0.022, 0.095, 0.095, SILVER, 0.27, y + 0.19, z + 0.002, 0, 90, 0, "fine")
	else
		pair("Mirror", "Block", 0.13, 0.08, 0.025, BLACK, 0.285, y + 0.18, z, 0, 0, 12, "fine")
		pair("Mirror glass", "Block", 0.11, 0.06, 0.027, SILVER, 0.285, y + 0.18, z + 0.002, 0, 0, 12, "fine")
	end
end

-- Honda Scoopy 2017: round and retro. One upright egg-shaped lamp on the front shield with a signal like an ear on
-- each side, a separate rounded pod for the handlebar, teardrop body, egg tail lamp, small fat 12 inch wheels.
-- Outside in one colour, inside (behind the shield, under the seat) in another. 1.85 m long, seat at 0.745 m.
local function scoopy()
	local paints = {
		{ Name = "Matte brown", paint = { 88, 82, 76 }, accent = { 60, 42, 36 }, seat = BROWN, wheel = { 190, 192, 195 } },
		{ Name = "Red", paint = { 200, 24, 30 }, accent = { 26, 26, 28 }, seat = BLACK, wheel = DARK },
		{ Name = "Cream", paint = { 232, 222, 200 }, accent = { 120, 122, 128 }, seat = BLACK, wheel = DARK },
		{ Name = "White and green", paint = { 240, 240, 236 }, accent = { 140, 180, 40 }, seat = BLACK, wheel = DARK },
		{ Name = "White and blue", paint = { 240, 240, 236 }, accent = { 30, 150, 215 }, seat = BLACK, wheel = DARK },
		{ Name = "Black", paint = { 22, 22, 25 }, accent = { 40, 34, 32 }, seat = BROWN, wheel = { 190, 192, 195 } },
		{ Name = "White", paint = { 240, 240, 236 }, accent = { 26, 26, 28 }, seat = BLACK, wheel = DARK },
	}
	local parts, add, pair = kit(paints)
	running(add, 0.628, 0.485, 0.505, 0.115, 0.4, BLACK)
	-- Mudguard like the peak of a helmet, reaching past the wheel in front
	add("Front fender", "Egg", 0.17, 0.25, 0.58, nil, 0, 0.44, -0.69, -4, 0, 0, "paint")
	add("Front fender edge", "Egg", 0.174, 0.03, 0.54, nil, 0, 0.405, -0.69, -4, 0, 0, "accent fine")
	pair("Fork", "Cylinder", 0.36, 0.045, 0.045, SILVER, 0.092, 0.37, -0.575, 22, 0, 90, "fine")
	-- Front shield: a smooth column that leans back, round to the sides and narrower at the floor
	add("Front", "Egg", 0.44, 0.76, 0.25, nil, 0, 0.7, -0.475, 24, 0, 0, "paint core")
	add("Front top", "Egg", 0.36, 0.2, 0.22, nil, 0, 0.92, -0.375, 24, 0, 0, "paint fine")
	add("Front foot", "Egg", 0.34, 0.34, 0.2, nil, 0, 0.5, -0.515, 24, 0, 0, "paint fine")
	add("Leg shield", "Block", 0.38, 0.52, 0.05, nil, 0, 0.67, -0.35, 24, 0, 0, "accent")
	add("Leg shield edge", "Cylinder", 0.36, 0.03, 0.03, nil, 0, 0.905, -0.25, 0, 0, 0, "accent fine")
	add("Pocket", "Block", 0.15, 0.13, 0.03, BLACK, 0.09, 0.79, -0.285, 24, 0, 0, "fine")
	add("Pocket lid", "Block", 0.15, 0.13, 0.035, nil, -0.09, 0.79, -0.285, 24, 0, 0, "accent fine")
	add("Key hole", "Cylinder", 0.03, 0.035, 0.035, SILVER, 0.04, 0.89, -0.245, 24, 90, 0, "fine")
	add("Hook", "Block", 0.02, 0.05, 0.05, SILVER, 0, 0.68, -0.32, 24, 0, 0, "fine")
	-- The egg: one upright oval lamp in chrome with a round projector in it, and signals like ears
	add("Lamp ring", "Egg", 0.215, 0.275, 0.1, SILVER, 0, 0.775, -0.535, 24, 0, 0)
	add("Headlight", "Egg", 0.185, 0.245, 0.11, LAMP, 0, 0.775, -0.548, 24, 0, 0, "neon")
	add("Lamp inside", "Egg", 0.155, 0.212, 0.122, { 196, 202, 206 }, 0, 0.772, -0.55, 24, 0, 0, "fine")
	add("Projector", "Cylinder", 0.03, 0.075, 0.075, { 232, 236, 238 }, 0, 0.785, -0.603, 24, 90, 0, "fine")
	add("Projector", "Ball", 0.055, 0.055, 0.055, { 120, 128, 136 }, 0, 0.785, -0.597, 0, 0, 0, "fine")
	pair("Signal", "Egg", 0.12, 0.085, 0.06, AMBER, 0.135, 0.785, -0.51, 24, -38, -14)
	add("Front plate", "Block", 0.25, 0.1, 0.012, WHITE, 0, 0.565, -0.665, 14, 0, 0, "fine")
	-- Handlebar pod, apart from the shield: a round cowl with an upright panel that holds the dial and a small screen
	add("Neck", "Cylinder", 0.14, 0.07, 0.07, BLACK, 0, 0.955, -0.355, 0, 0, 80, "fine")
	add("Handlebar pod", "Egg", 0.34, 0.2, 0.25, nil, 0, 1.0, -0.375, 12, 0, 0, "paint")
	pair("Handlebar pod end", "Egg", 0.16, 0.1, 0.11, nil, 0.135, 0.995, -0.335, 0, 14, 0, "paint fine")
	add("Pod panel", "Block", 0.15, 0.025, 0.2, nil, 0, 1.063, -0.31, 45, 0, 0, "paint fine")
	add("Pod panel", "Cylinder", 0.025, 0.15, 0.15, nil, 0, 1.091, -0.354, 135, 90, 0, "paint fine")
	add("Dial ring", "Cylinder", 0.016, 0.132, 0.132, SILVER, 0, 1.1, -0.342, 135, 90, 0, "fine")
	add("Dial", "Cylinder", 0.018, 0.12, 0.12, { 214, 216, 218 }, 0, 1.101, -0.341, 135, 90, 0, "fine")
	add("Screen", "Block", 0.105, 0.012, 0.04, { 30, 34, 36 }, 0, 1.049, -0.268, 45, 0, 0, "fine")
	bars(add, pair, 0.99, -0.335, true)
	-- Flat floor that curves up at both ends
	add("Floor", "Block", 0.34, 0.05, 0.42, DARK, 0, 0.32, -0.15, 0, 0, 0)
	add("Floor curve", "Block", 0.33, 0.045, 0.16, DARK, 0, 0.365, -0.395, 42, 0, 0, "fine")
	add("Floor curve", "Block", 0.3, 0.045, 0.12, DARK, 0, 0.36, 0.085, -48, 0, 0, "fine")
	pair("Floor side", "Cylinder", 0.5, 0.09, 0.09, nil, 0.145, 0.28, -0.14, 0, 90, 0, "accent fine")
	add("Under floor", "Block", 0.28, 0.09, 0.5, nil, 0, 0.27, -0.14, 0, 0, 0, "accent fine")
	-- Teardrop body: fat in front, thin at the tail
	add("Body", "Egg", 0.38, 0.42, 1.0, nil, 0, 0.545, 0.42, -5, 0, 0, "paint core")
	add("Body front", "Egg", 0.355, 0.4, 0.46, nil, 0, 0.51, 0.18, 0, 0, 0, "paint")
	add("Tail", "Egg", 0.27, 0.23, 0.5, nil, 0, 0.625, 0.7, -6, 0, 0, "paint")
	pair("Side trim", "Block", 0.012, 0.018, 0.46, SILVER, 0.18, 0.47, 0.36, -9, 3, 0, "fine")
	add("Under body", "Block", 0.24, 0.16, 0.5, nil, 0, 0.4, 0.3, -6, 0, 0, "accent fine")
	-- Long cushion, a little higher at the back
	add("Seat", "Block", 0.26, 0.085, 0.58, nil, 0, 0.695, 0.36, -2, 0, 0, "seat core")
	add("Seat cushion", "Egg", 0.31, 0.2, 0.66, nil, 0, 0.655, 0.25, 0, 0, 0, "seat")
	add("Seat back", "Egg", 0.285, 0.2, 0.62, nil, 0, 0.685, 0.48, -4, 0, 0, "seat")
	add("Seat front", "Cylinder", 0.24, 0.085, 0.085, nil, 0, 0.685, 0.07, 0, 0, 0, "seat fine")
	add("Seat end", "Cylinder", 0.24, 0.085, 0.085, nil, 0, 0.705, 0.65, 0, 0, 0, "seat fine")
	pair("Grab rail", "Cylinder", 0.26, 0.026, 0.026, SILVER, 0.12, 0.745, 0.76, 0, 90, -6, "fine")
	add("Grab rail end", "Cylinder", 0.26, 0.026, 0.026, SILVER, 0, 0.76, 0.885, 0, 0, 0, "fine")
	-- Tail lamp like an egg, wide at the top, in a clear edge
	add("Tail light edge", "Egg", 0.17, 0.165, 0.08, { 214, 206, 206 }, 0, 0.612, 0.93, -8, 0, 0, "fine")
	add("Tail light", "Egg", 0.115, 0.14, 0.09, RED, 0, 0.61, 0.936, -8, 0, 0)
	pair("Rear signal", "Egg", 0.05, 0.075, 0.06, AMBER, 0.082, 0.62, 0.915, 0, 0, 0, "fine")
	add("Rear fender", "Block", 0.13, 0.26, 0.03, BLACK, 0, 0.44, 0.9, -24, 0, 0, "fine")
	plates(add, 0.45, 0.945)
	add("Reflector", "Block", 0.07, 0.03, 0.014, RED, 0, 0.35, 0.97, -18, 0, 0, "fine")
	return finish("Skupi", "Motorbike", 0.69, 1.847, 1.06, { 0, 0.745, 0.22 }, paints, parts)
end

-- Honda Vario: all wedges, nose down and tail up, black below the painted parts. Two light strips like eyebrows over
-- two wedge lamps that meet in a V, a red V at the tail, two horns to hold on to, thin 14 inch wheels.
-- 1.92 m long, seat at 0.77 m. The 125 and the 150 share the frame; the 125 has stripes.
local function vario(name, paints, stripes)
	local parts, add, pair, beams = kit(paints)
	running(add, 0.64, 0.5, 0.515, 0.1, 0.47, { 122, 124, 128 })
	-- Thin pointed blade close to the tyre
	add("Front fender", "Egg", 0.135, 0.17, 0.62, nil, 0, 0.475, -0.7, -5, 0, 0, "paint")
	add("Front fender", "Wedge", 0.07, 0.05, 0.2, nil, 0, 0.5, -0.92, -14, 0, 0, "paint fine")
	add("Front fender", "Block", 0.115, 0.04, 0.18, BLACK, 0, 0.475, -0.46, 34, 0, 0, "fine")
	pair("Fork", "Cylinder", 0.38, 0.045, 0.045, BLACK, 0.085, 0.4, -0.58, 24, 0, 90, "fine")
	-- Front: a bird's head that points forward and rises to the handlebar, painted above, black below
	add("Front", "Wedge", 0.3, 0.25, 0.29, nil, 0, 0.865, -0.5, 0, 0, 0, "paint core")
	add("Front lower", "Wedge", 0.3, 0.32, 0.27, BLACK, 0, 0.585, -0.49, 0, 0, 180, "core")
	pair("Front face", "Block", 0.17, 0.03, 0.36, nil, 0.083, 0.885, -0.525, -41, 0, -12, "paint")
	beams("Front blade", { 0.15, 0.83, -0.61 }, { 0.19, 0.55, -0.32 }, 0.035, 0.14, nil, "paint")
	beams("Front blade", { 0.165, 0.96, -0.45 }, { 0.185, 0.72, -0.32 }, 0.03, 0.16, nil, "paint fine")
	pair("Front edge", "Block", 0.04, 0.5, 0.07, BLACK, 0.17, 0.66, -0.335, 22, 0, 0, "fine")
	add("Spine", "Block", 0.05, 0.03, 0.3, nil, 0, 0.91, -0.535, -41, 0, 0, "paint fine")
	-- Two bars of light like eyebrows, under them two wedge lamps that meet in a V
	beams("Eyebrow", { 0.035, 0.825, -0.625 }, { 0.15, 0.86, -0.55 }, 0.018, 0.03, LAMP, "neon fine")
	pair("Lamp frame", "Block", 0.2, 0.115, 0.1, BLACK, 0.09, 0.735, -0.59, 0, -30, 14, "fine")
	pair("Headlight", "Block", 0.17, 0.07, 0.1, { 214, 222, 228 }, 0.09, 0.737, -0.6, 0, -30, 14)
	pair("Headlight", "Block", 0.075, 0.04, 0.102, LAMP, 0.055, 0.727, -0.622, 0, -30, 14, "neon fine")
	pair("Signal", "Block", 0.014, 0.085, 0.035, AMBER, 0.182, 0.79, -0.525, 40, -8, 0, "fine")
	add("Front plate", "Block", 0.25, 0.1, 0.012, WHITE, 0, 0.62, -0.565, 38, 0, 0, "fine")
	add("Leg shield", "Block", 0.36, 0.5, 0.035, nil, 0, 0.67, -0.335, 22, 0, 0, "accent fine")
	add("Pocket", "Block", 0.14, 0.12, 0.05, DARK, -0.09, 0.77, -0.295, 22, 0, 0, "fine")
	add("Key", "Cylinder", 0.04, 0.05, 0.05, GREY, 0.09, 0.81, -0.28, 22, 90, 0, "fine")
	-- Low black cover over the handlebar, painted edges in a V, and a wide screen like a visor
	add("Handlebar pod", "Egg", 0.36, 0.13, 0.26, BLACK, 0, 0.99, -0.37, 10, 0, 0)
	pair("Pod wing", "Egg", 0.2, 0.075, 0.1, BLACK, 0.15, 0.99, -0.32, 0, 10, 0, "fine")
	pair("Pod edge", "Block", 0.03, 0.022, 0.24, nil, 0.125, 1.035, -0.365, 24, 24, 0, "paint fine")
	add("Small screen", "Block", 0.17, 0.1, 0.012, GLASS, 0, 1.075, -0.44, 48, 0, 0, "clear fine")
	add("Dash", "Block", 0.25, 0.025, 0.12, BLACK, 0, 1.055, -0.315, 38, 0, 0, "fine")
	pair("Dash corner", "Block", 0.06, 0.024, 0.085, BLACK, 0.125, 1.053, -0.313, 38, 0, 0, "fine")
	add("Dash screen", "Block", 0.21, 0.012, 0.075, { 34, 42, 50 }, 0, 1.066, -0.302, 38, 0, 0, "fine")
	pair("Dash button", "Block", 0.035, 0.012, 0.014, DARK, 0.035, 1.028, -0.262, 38, 0, 0, "fine")
	bars(add, pair, 0.99, -0.33, false)
	add("Floor", "Block", 0.33, 0.05, 0.42, BLACK, 0, 0.34, -0.15, 0, 0, 0)
	add("Floor curve", "Block", 0.32, 0.045, 0.14, BLACK, 0, 0.385, -0.385, 42, 0, 0, "fine")
	pair("Sill", "Block", 0.045, 0.12, 0.6, nil, 0.155, 0.28, -0.1, -4, 0, 0, "accent fine")
	add("Under floor", "Block", 0.28, 0.1, 0.52, BLACK, 0, 0.275, -0.14, 0, 0, 0, "fine")
	-- Body: black below, above it a painted wedge that rises to a point at the tail
	add("Body", "Block", 0.25, 0.3, 0.42, nil, 0, 0.52, 0.2, -6, 0, 0, "accent core")
	add("Body back", "Wedge", 0.23, 0.26, 0.42, nil, 0, 0.6, 0.6, -8, 180, 180, "accent")
	pair("Body side", "Egg", 0.08, 0.32, 0.5, nil, 0.1, 0.49, 0.2, -10, 0, 0, "accent fine")
	pair("Side panel", "Wedge", 0.055, 0.21, 0.92, nil, 0.136, 0.69, 0.45, -16, 184, 0, "paint core")
	pair("Side panel front", "Wedge", 0.05, 0.2, 0.17, nil, 0.133, 0.565, 0.045, -18, 0, 180, "paint")
	pair("Side fold", "Block", 0.012, 0.012, 0.8, nil, 0.152, 0.655, 0.44, -16, 4, 0, "accent fine")
	if stripes then
		pair("Stripe", "Block", 0.012, 0.022, 0.42, nil, 0.166, 0.65, 0.24, -16, 4, 0, "wheel fine")
		pair("Stripe", "Block", 0.012, 0.012, 0.3, nil, 0.165, 0.69, 0.24, -16, 4, 0, "wheel fine")
	end
	add("Tail core", "Block", 0.2, 0.13, 0.52, BLACK, 0, 0.74, 0.5, -10, 0, 0, "fine")
	add("Tail", "Wedge", 0.2, 0.12, 0.4, nil, 0, 0.77, 0.76, -10, 180, 0, "paint")
	add("Tail under", "Block", 0.16, 0.05, 0.4, BLACK, 0, 0.7, 0.72, -18, 0, 0, "fine")
	pair("Tail light", "Block", 0.1, 0.03, 0.055, RED, 0.045, 0.79, 0.95, -6, 24, 12)
	add("Seat", "Block", 0.25, 0.09, 0.5, BLACK, 0, 0.72, 0.2, -3, 0, 0, "core")
	add("Seat cushion", "Egg", 0.29, 0.2, 0.6, BLACK, 0, 0.685, 0.2, 0, 0, 0)
	add("Seat back", "Block", 0.21, 0.08, 0.36, BLACK, 0, 0.8, 0.52, -9, 0, 0)
	add("Seat back top", "Egg", 0.23, 0.13, 0.46, BLACK, 0, 0.8, 0.52, -9, 0, 0, "fine")
	add("Seat front", "Block", 0.21, 0.1, 0.05, BLACK, 0, 0.69, -0.045, -24, 0, 0, "fine")
	pair("Grab rail", "Block", 0.03, 0.04, 0.3, BLACK, 0.115, 0.845, 0.76, -10, 4, 0, "fine")
	add("Rear fender", "Block", 0.1, 0.27, 0.03, BLACK, 0, 0.58, 0.9, -42, 0, 0, "fine")
	pair("Rear signal", "Block", 0.09, 0.03, 0.03, { 226, 196, 150 }, 0.1, 0.55, 0.94, 0, 12, 0, "fine")
	plates(add, 0.46, 1.0)
	add("Reflector", "Block", 0.07, 0.03, 0.014, RED, 0, 0.385, 1.01, -18, 0, 0, "fine")
	return finish(name, "Motorbike", 0.68, 1.92, 1.07, { 0, 0.77, 0.2 }, paints, parts)
end

-- Honda Beat, the first one with a carburettor (2008 to 2012): small and light, painted from the nose to the tail. One wide lamp
-- across the front shield with a signal at each end, a painted cover over the handlebar with a round dial, thin 14 inch wheels,
-- a body that rises to a short tail. 1.86 m long, seat at 0.74 m.
local function beat()
	local paints = {
		{ Name = "Red", paint = { 204, 22, 30 }, accent = { 30, 30, 33 }, wheel = { 176, 179, 184 } },
		{ Name = "Blue", paint = { 24, 78, 176 }, accent = { 30, 30, 33 }, wheel = { 176, 179, 184 } },
		{ Name = "White", paint = { 238, 238, 236 }, accent = { 52, 54, 59 }, wheel = { 176, 179, 184 } },
		{ Name = "Black", paint = { 24, 24, 27 }, accent = { 58, 60, 64 }, wheel = { 176, 179, 184 } },
		{ Name = "Green", paint = { 96, 178, 36 }, accent = { 30, 30, 33 }, wheel = { 176, 179, 184 } },
		{ Name = "Pink", paint = { 232, 96, 150 }, accent = { 30, 30, 33 }, wheel = { 176, 179, 184 } },
	}
	local parts, add, pair, beams = kit(paints)
	running(add, 0.62, 0.5, 0.51, 0.09, 0.42, { 150, 152, 156 })
	add("Front fender", "Egg", 0.14, 0.2, 0.58, nil, 0, 0.465, -0.675, -5, 0, 0, "paint")
	add("Front fender", "Block", 0.11, 0.04, 0.17, BLACK, 0, 0.47, -0.45, 34, 0, 0, "fine")
	pair("Fork", "Cylinder", 0.36, 0.045, 0.045, SILVER, 0.08, 0.4, -0.56, 24, 0, 90, "fine")
	-- The shield: wide at the lamp, narrow at the floor
	add("Front", "Egg", 0.38, 0.62, 0.24, nil, 0, 0.71, -0.44, 24, 0, 0, "paint core")
	add("Front nose", "Egg", 0.3, 0.2, 0.24, nil, 0, 0.66, -0.52, 30, 0, 0, "paint")
	beams("Front blade", { 0.17, 0.87, -0.43 }, { 0.17, 0.52, -0.33 }, 0.035, 0.15, nil, "paint")
	beams("Front blade", { 0.11, 0.57, -0.55 }, { 0.16, 0.42, -0.38 }, 0.05, 0.1, nil, "accent fine")
	-- One lamp across it, with the signals as its ends
	add("Lamp frame", "Egg", 0.35, 0.16, 0.14, BLACK, 0, 0.805, -0.495, 28, 0, 0, "fine")
	pair("Headlight", "Block", 0.125, 0.085, 0.06, { 226, 232, 236 }, 0.06, 0.805, -0.548, 28, -14, 8)
	pair("Headlight", "Block", 0.06, 0.045, 0.064, LAMP, 0.042, 0.803, -0.552, 28, -14, 8, "neon fine")
	pair("Signal", "Egg", 0.1, 0.075, 0.07, AMBER, 0.15, 0.83, -0.505, 28, -40, 14)
	add("Front plate", "Block", 0.25, 0.1, 0.012, WHITE, 0, 0.66, -0.655, 16, 0, 0, "fine")
	add("Leg shield", "Block", 0.35, 0.5, 0.035, nil, 0, 0.66, -0.335, 22, 0, 0, "accent")
	add("Pocket", "Block", 0.26, 0.1, 0.05, BLACK, 0, 0.79, -0.285, 22, 0, 0, "fine")
	add("Key hole", "Cylinder", 0.03, 0.035, 0.035, SILVER, 0.09, 0.88, -0.25, 22, 90, 0, "fine")
	add("Hook", "Block", 0.02, 0.05, 0.05, SILVER, 0, 0.68, -0.31, 22, 0, 0, "fine")
	-- Painted cover over the handlebar with one dial
	add("Neck", "Cylinder", 0.12, 0.07, 0.07, BLACK, 0, 0.92, -0.36, 0, 0, 80, "fine")
	add("Handlebar pod", "Egg", 0.34, 0.15, 0.25, nil, 0, 0.985, -0.37, 14, 0, 0, "paint")
	pair("Pod wing", "Egg", 0.18, 0.085, 0.11, nil, 0.14, 0.985, -0.33, 0, 12, 0, "paint fine")
	add("Dash", "Egg", 0.22, 0.06, 0.14, BLACK, 0, 1.03, -0.32, 36, 0, 0, "fine")
	add("Dial ring", "Cylinder", 0.014, 0.112, 0.112, SILVER, 0, 1.058, -0.312, 126, 90, 0, "fine")
	add("Dial", "Cylinder", 0.018, 0.1, 0.1, { 36, 38, 42 }, 0, 1.059, -0.311, 126, 90, 0, "fine")
	bars(add, pair, 0.985, -0.33, false)
	add("Floor", "Block", 0.32, 0.05, 0.42, BLACK, 0, 0.325, -0.15, 0, 0, 0)
	add("Floor curve", "Block", 0.31, 0.045, 0.14, BLACK, 0, 0.37, -0.385, 42, 0, 0, "fine")
	pair("Sill", "Block", 0.04, 0.1, 0.56, nil, 0.15, 0.28, -0.12, -3, 0, 0, "accent fine")
	add("Under floor", "Block", 0.27, 0.1, 0.5, BLACK, 0, 0.26, -0.14, 0, 0, 0, "fine")
	-- The body
	add("Body", "Block", 0.23, 0.28, 0.4, nil, 0, 0.5, 0.2, -6, 0, 0, "accent core")
	add("Body back", "Wedge", 0.21, 0.24, 0.4, nil, 0, 0.575, 0.58, -8, 180, 180, "accent")
	pair("Body side", "Egg", 0.1, 0.34, 0.5, nil, 0.095, 0.5, 0.2, -10, 0, 0, "paint")
	pair("Side panel", "Egg", 0.1, 0.19, 0.86, nil, 0.1, 0.645, 0.43, -13, 4, 0, "paint core")
	pair("Side trim", "Block", 0.012, 0.03, 0.5, nil, 0.146, 0.585, 0.33, -15, 3, 0, "accent fine")
	add("Tail", "Egg", 0.2, 0.15, 0.46, nil, 0, 0.745, 0.7, -12, 0, 0, "paint")
	add("Tail under", "Block", 0.15, 0.05, 0.36, BLACK, 0, 0.67, 0.68, -18, 0, 0, "fine")
	add("Tail light", "Egg", 0.15, 0.085, 0.09, RED, 0, 0.765, 0.89, -8, 0, 0)
	pair("Rear signal", "Egg", 0.07, 0.065, 0.07, AMBER, 0.088, 0.752, 0.865, -8, 24, 0, "fine")
	add("Seat", "Block", 0.24, 0.08, 0.54, BLACK, 0, 0.695, 0.24, -3, 0, 0, "core")
	add("Seat cushion", "Egg", 0.28, 0.19, 0.62, BLACK, 0, 0.66, 0.21, 0, 0, 0)
	add("Seat back", "Egg", 0.25, 0.17, 0.5, BLACK, 0, 0.72, 0.5, -7, 0, 0)
	add("Seat front", "Block", 0.2, 0.09, 0.05, BLACK, 0, 0.665, -0.03, -24, 0, 0, "fine")
	pair("Grab rail", "Cylinder", 0.28, 0.026, 0.026, SILVER, 0.11, 0.8, 0.71, 0, 90, -8, "fine")
	add("Grab rail end", "Cylinder", 0.24, 0.026, 0.026, SILVER, 0, 0.82, 0.845, 0, 0, 0, "fine")
	add("Rear fender", "Block", 0.1, 0.27, 0.03, BLACK, 0, 0.55, 0.86, -38, 0, 0, "fine")
	plates(add, 0.45, 0.955)
	add("Reflector", "Block", 0.07, 0.03, 0.014, RED, 0, 0.375, 0.965, -18, 0, 0, "fine")
	return finish("Bit Karbu", "Motorbike", 0.68, 1.86, 1.06, { 0, 0.74, 0.2 }, paints, parts)
end

-- Yamaha NMAX: long and wide, a high tunnel instead of a flat floor, windscreen, wide seat in two steps, fat 13 inch tyres.
local function nmax()
	local paints = {
		{ Name = "Matte black", paint = { 38, 39, 41 }, accent = { 24, 24, 26 }, wheel = GOLD },
		{ Name = "Matte blue", paint = { 30, 58, 100 }, accent = { 28, 29, 32 }, wheel = DARK },
		{ Name = "Red", paint = { 165, 18, 28 }, accent = { 28, 28, 31 }, wheel = DARK },
		{ Name = "White", paint = { 236, 238, 240 }, accent = { 34, 34, 37 }, wheel = DARK },
		{ Name = "Grey green", paint = { 120, 128, 128 }, accent = { 30, 31, 33 }, wheel = GOLD },
	}
	local parts, add, pair = kit(paints)
	running(add, 0.67, 0.485, 0.51, 0.14, 0.5, DARK, true)
	add("Front fender", "Egg", 0.18, 0.19, 0.62, nil, 0, 0.45, -0.72, -4, 0, 0, "paint")
	pair("Fork", "Block", 0.04, 0.36, 0.045, GREY, 0.105, 0.4, -0.6, 24, 0, 0, "fine")
	-- A bulky nose that leans back
	add("Front", "Egg", 0.5, 0.64, 0.34, nil, 0, 0.73, -0.48, 26, 0, 0, "paint core")
	pair("Front wing", "Block", 0.05, 0.52, 0.18, nil, 0.232, 0.68, -0.38, 26, -10, 5, "paint")
	add("Front beak", "Egg", 0.3, 0.14, 0.24, nil, 0, 0.87, -0.55, 34, 0, 0, "paint fine")
	add("Front middle", "Block", 0.22, 0.24, 0.05, BLACK, 0, 0.64, -0.6, 24, 0, 0, "fine")
	pair("Lamp frame", "Block", 0.24, 0.12, 0.05, BLACK, 0.115, 0.79, -0.61, 28, -28, 14, "fine")
	pair("Headlight", "Block", 0.2, 0.055, 0.05, { 214, 222, 228 }, 0.112, 0.8, -0.62, 28, -28, 14)
	pair("Light strip", "Block", 0.2, 0.016, 0.055, LAMP, 0.118, 0.755, -0.625, 28, -28, 14, "neon fine")
	pair("Light strip", "Block", 0.018, 0.07, 0.05, LAMP, 0.21, 0.795, -0.57, 28, -28, 14, "neon fine")
	pair("Signal", "Egg", 0.045, 0.14, 0.05, AMBER, 0.215, 0.54, -0.505, 24, -12, 5, "fine")
	add("Windscreen", "Block", 0.32, 0.26, 0.015, GLASS, 0, 1.1, -0.45, 38, 0, 0, "clear")
	add("Dashboard", "Egg", 0.38, 0.13, 0.24, BLACK, 0, 1.0, -0.37, 0, 0, 0, "fine")
	add("Dash screen", "Block", 0.16, 0.01, 0.075, { 34, 42, 50 }, 0, 1.068, -0.33, 34, 0, 0, "fine")
	add("Leg shield", "Block", 0.46, 0.52, 0.06, nil, 0, 0.7, -0.33, 24, 0, 0, "accent fine")
	bars(add, pair, 1.03, -0.32, false)
	add("Tunnel", "Egg", 0.24, 0.34, 0.7, nil, 0, 0.48, -0.12, -6, 0, 0, "accent")
	pair("Side sweep", "Wedge", 0.03, 0.2, 0.62, nil, 0.228, 0.43, -0.2, 8, 0, 0, "paint fine")
	add("Floor", "Block", 0.46, 0.05, 0.6, DARK, 0, 0.345, -0.2)
	pair("Floor side", "Block", 0.03, 0.1, 0.62, nil, 0.23, 0.31, -0.18, 0, 0, 0, "paint fine")
	add("Body", "Egg", 0.38, 0.5, 0.84, nil, 0, 0.51, 0.34, -6, 0, 0, "accent core")
	pair("Side panel", "Wedge", 0.06, 0.26, 1.0, nil, 0.15, 0.67, 0.46, -11, 184, 0, "paint core")
	pair("Side panel front", "Wedge", 0.055, 0.25, 0.2, nil, 0.155, 0.55, 0.0, -11, 0, 180, "paint fine")
	pair("Side fold", "Block", 0.014, 0.014, 0.8, GREY, 0.178, 0.61, 0.42, -11, 4, 0, "fine")
	add("Tail core", "Block", 0.25, 0.15, 0.6, nil, 0, 0.7, 0.55, -8, 0, 0, "accent")
	add("Tail", "Wedge", 0.24, 0.13, 0.36, nil, 0, 0.745, 0.83, -6, 180, 0, "paint")
	pair("Tail light", "Block", 0.14, 0.05, 0.06, RED, 0.062, 0.745, 0.985, -4, 16, 12)
	add("Seat", "Block", 0.31, 0.09, 0.56, BLACK, 0, 0.72, 0.25, -2, 0, 0, "core")
	add("Seat cushion", "Egg", 0.37, 0.24, 0.7, BLACK, 0, 0.67, 0.22, 0, 0, 0)
	add("Seat back", "Block", 0.27, 0.1, 0.4, BLACK, 0, 0.81, 0.6, -5, 0, 0)
	add("Seat back top", "Egg", 0.31, 0.17, 0.54, BLACK, 0, 0.81, 0.6, -5, 0, 0, "fine")
	pair("Grab rail", "Block", 0.035, 0.04, 0.3, GREY, 0.15, 0.83, 0.84, -5, 6, 0, "fine")
	add("Rear fender", "Block", 0.13, 0.3, 0.03, BLACK, 0, 0.47, 0.96, -30, 0, 0, "fine")
	plates(add, 0.47, 0.985)
	return finish("N-Maks 155", "Motorbike", 0.74, 1.94, 1.16, { 0, 0.77, 0.24 }, paints, parts)
end

-- Cars ---------------------------------------------------------------------

local CAR_PAINTS = {
	{ Name = "White", paint = { 238, 238, 237 }, accent = BLACK },
	{ Name = "White", paint = { 240, 240, 238 }, accent = BLACK }, -- twice: the most common colour
	{ Name = "Black", paint = { 30, 31, 34 }, accent = BLACK },
	{ Name = "Silver", paint = { 172, 175, 180 }, accent = BLACK },
	{ Name = "Grey", paint = { 92, 95, 101 }, accent = BLACK },
}
local function paintsWith(more)
	local o = { table.unpack(CAR_PAINTS) }
	for _, p in ipairs(more) do table.insert(o, { Name = p[1], paint = p[2], accent = BLACK }) end
	return o
end

-- Body, windows, roof and wheels from a few measures (metres):
-- L, W, H size; base = wheelbase; wheel = tyre size; low = gap below the body; belt = lower edge of the windows;
-- nose = length of the bonnet; screen = how far the windscreen runs back; back = how far the rear window leans;
-- cut = how far the corners of the nose are cut off, seen from above; lean = how far the side windows lean in;
-- post = the colour of the pillars between the windows, black if left out; trim = plain wheel covers instead of spokes
local function car(d, paints)
	local parts, add, pair, beams = kit(paints, true)
	local front, rear = -d.L / 2, d.L / 2
	local axle = d.axle or 0 -- the wheels sit a little forward or back of the middle
	local cut, deep, lean = d.cut or 0.3, 0.26, d.lean or 0.15
	local tall, middle = d.belt - 0.13 - d.low, (d.belt - 0.13 + d.low) / 2
	-- Lower body: full width in the middle, corners cut off in front and a little at the back
	add("Body", "Block", d.W, tall, d.L - deep - 0.27, nil, 0, middle, (deep - 0.19) / 2, 0, 0, 0, "paint core")
	add("Nose", "Block", d.W - 2 * cut, tall, deep, nil, 0, middle, front + 0.04 + deep / 2, 0, 0, 0, "paint core")
	pair("Nose corner", "Wedge", tall, cut, deep, nil, d.W / 2 - cut / 2, middle, front + 0.04 + deep / 2, 0, 0, -90, "paint")
	add("Back", "Block", d.W - 0.18, tall, 0.2, nil, 0, middle, rear - 0.13, 0, 0, 0, "paint core")
	pair("Back corner", "Wedge", tall, 0.09, 0.2, nil, d.W / 2 - 0.045, middle, rear - 0.13, 0, 180, 90, "paint")
	add("Shoulder", "Block", d.W - 0.05, 0.13, d.L - d.nose - 0.22, nil, 0, d.belt - 0.065, d.nose / 2 - 0.06, 0, 0, 0, "paint core")
	add("Bonnet", "Wedge", d.W - 0.34, 0.13, d.nose, nil, 0, d.belt - 0.065, front + 0.05 + d.nose / 2, 0, 0, 0, "paint core")
	-- Windows that lean in on all sides, posts along their edges
	local top, half = d.H - 0.06, d.W / 2 - 0.05
	local narrow = half - lean
	local a, b = front + d.nose + d.screen - 0.05, rear - 0.1 - d.back
	local mid, high = (top + d.belt) / 2, top - d.belt
	add("Windows", "Block", 2 * narrow, high, b - a, GLASS, 0, mid, (a + b) / 2, 0, 0, 0, "core")
	pair("Side windows", "Wedge", b - a + 0.1, high, lean, GLASS, half - lean / 2, mid, (a + b) / 2, 0, -90, 0, "core")
	add("Windscreen", "Wedge", 2 * narrow + lean, high, d.screen, GLASS, 0, mid, a - d.screen / 2, 0, 0, 0, "core")
	add("Rear window", "Wedge", 2 * narrow + lean, high, d.back, GLASS, 0, mid, b + d.back / 2, 0, 180, 0)
	add("Roof", "Block", 2 * narrow + 0.05, 0.07, b - a + 0.12, nil, 0, d.H - 0.035, (a + b) / 2, 0, 0, 0, "paint core")
	beams("Front post", { half - 0.02, d.belt - 0.02, a - d.screen + 0.05 }, { narrow, top + 0.02, a + 0.02 }, 0.1, 0.07, nil, "paint")
	beams("Back post", { half - 0.03, d.belt - 0.02, b + d.back - 0.02 }, { narrow, top + 0.02, b - 0.02 }, 0.12, 0.1, d.post or BLACK, d.post == nil and "" or "paint")
	for _, z in ipairs(d.pillars) do
		z = a + (b - a) * z
		beams("Post", { half + 0.004, d.belt, z }, { narrow + 0.004, top, z + 0.02 }, 0.02, 0.08, BLACK)
	end
	if d.kick then -- the window line climbs at the back
		pair("Window kick", "Wedge", 0.03, d.kick, 0.85, nil, half - 0.008 - lean * d.kick / high / 2, d.belt + d.kick / 2, b - 0.42, 0, 0, 0, "paint")
	end
	-- Wheels in dark arches
	for _, z in ipairs({ axle - d.base / 2, axle + d.base / 2 }) do
		add("Wheel arch", "Cylinder", d.W + 0.008, d.wheel + 0.12, d.wheel + 0.12, { 20, 20, 21 }, 0, d.wheel / 2 + 0.065, z)
		add("Wheels", "Cylinder", d.W + 0.02, d.wheel, d.wheel, TYRE, 0, d.wheel / 2, z, 0, 0, 0, "core")
		add("Rims", "Cylinder", d.W + 0.03, d.wheel * 0.68, d.wheel * 0.68, d.trim and SILVER or { 58, 60, 64 }, 0, d.wheel / 2, z)
		if d.trim then
			add("Hub", "Cylinder", d.W + 0.045, d.wheel * 0.24, d.wheel * 0.24, GREY, 0, d.wheel / 2, z)
		else
			for i = 0, 2 do add("Spoke", "Block", d.W + 0.045, d.wheel * 0.64, 0.055, SILVER, 0, d.wheel / 2, z, i * 60, 0, 0) end
		end
	end
	add("Sills", "Block", d.W - 0.03, 0.1, d.base - d.wheel - 0.14, DARK, 0, d.low + 0.02, axle)
	add("Bumpers", "Block", d.W - 2 * cut - 0.04, 0.13, d.L - 0.02, DARK, 0, d.low + 0.07, 0)
	-- Doors: the gaps between them and the handles
	local gap = { 74, 76, 80 }
	for i, z in ipairs({ a - 0.32, a + (b - a) * d.pillars[1] + 0.03, a + (b - a) * (d.pillars[2] or 0.93) }) do
		add("Door gap", "Block", d.W + 0.004, tall - 0.12, 0.014, gap, 0, middle + 0.05, z)
		if i > 1 then add("Door handles", "Block", d.W + 0.035, 0.03, 0.15, nil, 0, d.belt - 0.2, z - 0.13, 0, 0, 0, "paint") end
	end
	pair("Door mirror", "Egg", 0.2, 0.15, 0.13, nil, d.W / 2 + 0.05, d.belt + 0.05, a - d.screen * 0.5, 0, 0, 0, "paint")
	add("Front plate", "Block", 0.43, 0.13, 0.02, WHITE, 0, d.low + 0.2, front + 0.005)
	add("Rear plate", "Block", 0.43, 0.13, 0.02, WHITE, 0, d.low + 0.32, rear - 0.02)
	return parts, add, pair, front, rear, beams
end

-- Mitsubishi Xpander: thin lamps high at the bonnet edge, the big lamps low in the bumper, chrome brackets in between
local function xpander()
	local paints = paintsWith({ { "Red", { 150, 20, 26 } }, { "Bronze", { 96, 84, 70 } } })
	local d = { L = 4.595, W = 1.75, H = 1.75, kick = 0.12, base = 2.775, wheel = 0.66, low = 0.24, belt = 1.0, nose = 0.85, screen = 0.78, back = 0.3, pillars = { 0.36, 0.72 }, axle = 0.02 }
	local parts, add, pair, f, r, beams = car(d, paints)
	pair("Day light", "Block", 0.42, 0.045, 0.05, LAMP, 0.62, 0.85, f + 0.067, 0, -41, 0)
	add("Grille", "Block", 1.0, 0.36, 0.05, BLACK, 0, 0.68, f + 0.03)
	for _, y in ipairs({ 0.61, 0.76 }) do add("Grille bar", "Block", 0.92, 0.025, 0.06, GREY, 0, y, f + 0.025) end
	pair("Lamp pocket", "Block", 0.28, 0.3, 0.05, BLACK, 0.72, 0.55, f + 0.166, 0, -41, 0)
	pair("Headlight", "Block", 0.22, 0.2, 0.06, { 214, 222, 228 }, 0.72, 0.57, f + 0.166, 0, -41, 0)
	beams("Chrome bar", { 0.6, 0.83, f + 0.06 }, { 0.5, 0.62, f + 0.02 }, 0.075, 0.05, SILVER)
	beams("Chrome bar", { 0.5, 0.63, f + 0.02 }, { 0.62, 0.38, f + 0.06 }, 0.075, 0.05, SILVER)
	pair("Tail light", "Block", 0.1, 0.4, 0.1, RED, 0.765, 1.02, r - 0.1, 0, 12, 0)
	pair("Tail light", "Block", 0.36, 0.09, 0.06, RED, 0.6, 0.84, r - 0.05)
	add("Rear guard", "Block", 1.0, 0.09, 0.03, SILVER, 0, 0.36, r - 0.005)
	return finish("Ekspander", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Daihatsu Xenia: slim lamps joined by a wide dark grille, lamps at the back joined by a dark strip
local function xenia()
	local paints = paintsWith({ { "Red brown", { 110, 40, 34 } }, { "Silver", { 178, 182, 186 } } })
	local d = { L = 4.395, W = 1.73, H = 1.69, base = 2.75, wheel = 0.63, low = 0.22, belt = 0.98, nose = 0.82, screen = 0.75, back = 0.24, pillars = { 0.36, 0.74 }, axle = 0.02, trim = true }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 1.05, 0.3, 0.05, BLACK, 0, 0.5, f + 0.03)
	add("Grille side", "Block", 0.8, 0.12, 0.05, BLACK, 0, 0.31, f + 0.03)
	add("Grille top", "Block", 1.2, 0.07, 0.05, BLACK, 0, 0.77, f + 0.03)
	pair("Headlight", "Block", 0.36, 0.1, 0.06, { 214, 222, 228 }, 0.68, 0.79, f + 0.140, 0, -41, 5)
	pair("Day light", "Block", 0.34, 0.02, 0.065, LAMP, 0.68, 0.745, f + 0.128, 0, -41, 5)
	pair("Fog light", "Block", 0.07, 0.28, 0.05, BLACK, 0.715, 0.48, f + 0.170, 0, -41, 0)
	add("Rear strip", "Block", 1.0, 0.07, 0.05, BLACK, 0, 0.9, r - 0.04)
	pair("Tail light", "Block", 0.36, 0.15, 0.08, RED, 0.68, 0.9, r - 0.06, 0, 8, 0)
	return finish("Zenia", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Mitsubishi Pajero Sport: tall, high off the road, big wheels, chrome front, long tail lights that run down the back
local function pajero()
	local paints = paintsWith({ { "Pearl white", { 240, 240, 238 } }, { "Grey brown", { 88, 84, 80 } } })
	local d = { L = 4.825, W = 1.815, H = 1.8, kick = 0.3, base = 2.8, wheel = 0.77, low = 0.34, belt = 1.14, nose = 1.15, screen = 0.68, back = 0.34, pillars = { 0.38, 0.76 }, axle = -0.06 }
	local parts, add, pair, f, r, beams = car(d, paints)
	add("Grille", "Block", 1.0, 0.3, 0.05, BLACK, 0, 0.88, f + 0.03)
	add("Grille bar", "Block", 1.04, 0.05, 0.06, SILVER, 0, 0.98, f + 0.03)
	add("Grille bar", "Block", 0.96, 0.04, 0.06, SILVER, 0, 0.87, f + 0.03)
	add("Lower grille", "Block", 0.9, 0.22, 0.05, BLACK, 0, 0.58, f + 0.03)
	pair("Headlight", "Block", 0.36, 0.12, 0.06, { 214, 222, 228 }, 0.71, 0.97, f + 0.129, 0, -41, 3)
	pair("Day light", "Block", 0.34, 0.02, 0.065, LAMP, 0.71, 0.915, f + 0.117, 0, -41, 3)
	pair("Fog light", "Block", 0.15, 0.26, 0.05, { 200, 206, 210 }, 0.757, 0.62, f + 0.170, 0, -41, 0)
	beams("Chrome bar", { 0.57, 0.94, f + 0.03 }, { 0.62, 0.44, f + 0.05 }, 0.08, 0.05, SILVER)
	pair("Tail light", "Block", 0.2, 0.17, 0.1, RED, 0.76, 1.1, r - 0.09, 0, 10, 6)
	pair("Tail light", "Block", 0.07, 0.6, 0.06, RED, 0.79, 0.76, r - 0.04, 0, 0, 4)
	add("Rear bar", "Block", 0.9, 0.05, 0.04, SILVER, 0, 0.9, r - 0.02)
	pair("Roof rail", "Block", 0.05, 0.05, 2.0, SILVER, 0.64, 1.825, 0.5)
	add("Side step", "Block", 1.93, 0.05, 1.7, DARK, 0, 0.36, -0.06)
	return finish("Pajeru Sport", "Car", d.W, d.L, 1.835, nil, paints, parts)
end

-- Toyota Calya: small three-row car, big lamps swept back, one wide chrome line, upright lamps at the back
local function calya()
	local paints = paintsWith({ { "Orange", { 214, 90, 30 } }, { "Red", { 180, 26, 30 } }, { "Bronze", { 100, 86, 74 } } })
	local d = { L = 4.11, W = 1.655, H = 1.6, base = 2.525, wheel = 0.57, low = 0.2, belt = 0.94, nose = 0.72, screen = 0.76, back = 0.22, pillars = { 0.36, 0.74 }, axle = 0.02, trim = true }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 1.1, 0.3, 0.05, BLACK, 0, 0.47, f + 0.03)
	add("Chrome line", "Block", 1.1, 0.045, 0.05, SILVER, 0, 0.7, f + 0.03)
	add("Chrome line", "Block", 0.9, 0.03, 0.06, SILVER, 0, 0.64, f + 0.03)
	pair("Headlight", "Block", 0.38, 0.17, 0.08, { 214, 222, 228 }, 0.65, 0.73, f + 0.146, 0, -41, 10)
	pair("Headlight", "Block", 0.1, 0.1, 0.085, LAMP, 0.6, 0.71, f + 0.091, 0, -41, 10)
	add("Rear strip", "Block", 0.9, 0.05, 0.05, SILVER, 0, 0.82, r - 0.04)
	pair("Tail light", "Block", 0.17, 0.24, 0.09, RED, 0.7, 0.86, r - 0.07, 0, 10, 0)
	pair("Tail light", "Wedge", 0.06, 0.2, 0.2, RED, 0.53, 0.84, r - 0.045, 0, 90, 0)
	return finish("Kalya", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- The small five-door hatchbacks (LCGC)
local function ayla()
	local paints = paintsWith({ { "Yellow", { 226, 196, 30 } }, { "Red", { 186, 22, 28 } }, { "Orange", { 220, 96, 28 } } })
	local d = { L = 3.76, W = 1.665, H = 1.505, base = 2.525, wheel = 0.58, low = 0.2, belt = 0.92, nose = 0.74, screen = 0.74, back = 0.28, pillars = { 0.5 }, axle = 0 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 1.1, 0.34, 0.05, BLACK, 0, 0.45, f + 0.03)
	add("Grille top", "Block", 1.05, 0.04, 0.05, BLACK, 0, 0.72, f + 0.03)
	pair("Headlight", "Block", 0.38, 0.11, 0.08, { 214, 222, 228 }, 0.64, 0.74, f + 0.133, 0, -41, 8)
	pair("Day light", "Block", 0.34, 0.02, 0.085, LAMP, 0.64, 0.69, f + 0.121, 0, -41, 8)
	pair("Fog light", "Wedge", 0.05, 0.22, 0.14, BLACK, 0.682, 0.42, f + 0.170, 0, -41, 0)
	pair("Tail light", "Block", 0.3, 0.16, 0.08, RED, 0.65, 0.84, r - 0.06, 0, 10, 0)
	return finish("Aila", "Car", d.W, d.L, d.H, nil, paints, parts)
end
local function brio()
	local paints = paintsWith({ { "Lime", { 200, 214, 40 } }, { "Lime", { 200, 214, 40 } }, { "Red", { 190, 20, 28 } }, { "Orange", { 226, 84, 28 } } })
	local d = { L = 3.815, W = 1.68, H = 1.485, kick = 0.24, base = 2.405, wheel = 0.57, low = 0.19, belt = 0.92, nose = 0.8, screen = 0.78, back = 0.34, pillars = { 0.55 }, axle = -0.06 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 1.0, 0.24, 0.05, BLACK, 0, 0.53, f + 0.03)
	add("Chrome line", "Block", 1.1, 0.07, 0.06, SILVER, 0, 0.73, f + 0.035)
	pair("Bumper pocket", "Block", 0.2, 0.16, 0.05, BLACK, 0.69, 0.42, f + 0.170, 0, -41, 18)
	pair("Headlight", "Block", 0.36, 0.14, 0.08, { 214, 222, 228 }, 0.67, 0.74, f + 0.153, 0, -41, 7)
	pair("Headlight", "Block", 0.1, 0.09, 0.085, LAMP, 0.61, 0.725, f + 0.089, 0, -41, 7)
	pair("Tail light", "Block", 0.09, 0.32, 0.1, RED, 0.745, 0.84, r - 0.08, 0, 10, 0)
	pair("Tail light", "Block", 0.24, 0.07, 0.07, RED, 0.66, 0.97, r - 0.055)
	pair("Tail light", "Block", 0.2, 0.06, 0.06, RED, 0.66, 0.71, r - 0.05)
	add("Spoiler", "Block", 1.1, 0.04, 0.2, nil, 0, 1.45, r - 0.42, 0, 0, 0, "paint")
	return finish("Brivo", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Suzuki Carry pickup: flat face, short nose, two seats and an open flat bed. Some carry a load.
local function carry(load)
	local paints = {
		{ Name = "White", paint = { 236, 236, 234 }, accent = { 226, 226, 224 } },
		{ Name = "Black", paint = { 34, 35, 38 }, accent = { 44, 45, 48 } },
		{ Name = "Silver", paint = { 150, 153, 158 }, accent = { 140, 143, 148 } },
	}
	local parts, add, pair, beams = kit(paints, true)
	local W, L = 1.675, 4.195
	local f, r = -L / 2, L / 2
	add("Cab", "Block", W, 0.68, 1.32, nil, 0, 0.67, f + 0.89, 0, 0, 0, "paint core")
	add("Nose", "Block", W - 0.3, 0.68, 0.18, nil, 0, 0.67, f + 0.14, 0, 0, 0, "paint core")
	pair("Nose corner", "Wedge", 0.68, 0.15, 0.18, nil, W / 2 - 0.075, 0.67, f + 0.14, 0, 0, -90, "paint")
	beams("Front post", { W / 2 - 0.05, 1.14, f + 0.43 }, { W / 2 - 0.08, 1.8, f + 0.93 }, 0.06, 0.07, nil, "paint")
	add("Door gap", "Block", W + 0.004, 0.6, 0.014, { 74, 76, 80 }, 0, 0.75, f + 0.56)
	add("Door gap", "Block", W + 0.004, 0.6, 0.014, { 74, 76, 80 }, 0, 0.75, f + 1.42)
	add("Door handles", "Block", W + 0.035, 0.035, 0.15, BLACK, 0, 0.98, f + 1.28)
	add("Front plate", "Block", 0.43, 0.13, 0.02, WHITE, 0, 0.47, f - 0.015)
	add("Wheel arch", "Cylinder", W + 0.008, 0.7, 0.7, { 20, 20, 21 }, 0, 0.35, f + 0.75)
	add("Bonnet", "Wedge", W - 0.04, 0.16, 0.42, nil, 0, 1.08, f + 0.27, 0, 0, 0, "paint")
	add("Shoulder", "Block", W - 0.02, 0.16, 1.07, nil, 0, 1.08, f + 1.015, 0, 0, 0, "paint core")
	add("Windscreen", "Wedge", W - 0.14, 0.64, 0.5, GLASS, 0, 1.47, f + 0.66, 0, 0, 0, "core")
	add("Windows", "Block", W - 0.12, 0.64, 0.56, GLASS, 0, 1.47, f + 1.18, 0, 0, 0, "core")
	add("Cab back", "Block", W - 0.08, 0.72, 0.1, nil, 0, 1.47, f + 1.5, 0, 0, 0, "paint")
	add("Roof", "Block", W - 0.1, 0.08, 0.72, nil, 0, 1.83, f + 1.18, 0, 0, 0, "paint core")
	add("Bumper", "Block", W - 0.26, 0.28, 0.1, DARK, 0, 0.44, f + 0.04)
	add("Guard frame", "Block", W - 0.2, 0.05, 0.05, SILVER, 0, 1.55, f + 1.6)
	add("Grille", "Block", 0.96, 0.14, 0.04, BLACK, 0, 0.8, f + 0.04)
	pair("Headlight", "Block", 0.24, 0.2, 0.06, { 214, 222, 228 }, 0.57, 0.8, f + 0.055, 0, -8, 0)
	pair("Signal", "Block", 0.1, 0.2, 0.06, AMBER, 0.735, 0.8, f + 0.11, 0, -50, 0)
	pair("Door mirror", "Block", 0.16, 0.2, 0.08, BLACK, W / 2 + 0.06, 1.3, f + 0.5)
	-- Open bed with low sides
	add("Frame", "Block", 0.9, 0.18, 2.6, BLACK, 0, 0.5, r - 1.35)
	add("Bed", "Block", W, 0.08, 2.5, nil, 0, 0.72, r - 1.27, 0, 0, 0, "accent core")
	pair("Bed side", "Block", 0.04, 0.34, 2.5, nil, W / 2 - 0.02, 0.92, r - 1.27, 0, 0, 0, "accent core")
	add("Tail gate", "Block", W, 0.34, 0.04, nil, 0, 0.92, r - 0.03, 0, 0, 0, "accent")
	pair("Tail light", "Block", 0.2, 0.12, 0.05, RED, 0.68, 0.6, r - 0.04)
	add("Rear plate", "Block", 0.43, 0.14, 0.02, WHITE, 0, 0.58, r - 0.02)
	for _, z in ipairs({ f + 0.75, f + 0.75 + 2.205 }) do
		add("Wheels", "Cylinder", W - 0.02 + (z < 0 and 0.04 or 0), 0.58, 0.58, TYRE, 0, 0.29, z, 0, 0, 0, "core")
		add("Rims", "Cylinder", W + (z < 0 and 0.035 or 0), 0.36, 0.36, SILVER, 0, 0.29, z)
		add("Hub", "Cylinder", W + (z < 0 and 0.045 or 0.01), 0.13, 0.13, GREY, 0, 0.29, z)
	end
	if load == "sacks" then
		add("Load", "Block", 1.45, 0.55, 2.2, { 206, 196, 170 }, 0, 1.03, r - 1.27, 0, 0, 0, "core")
		add("Load", "Block", 1.1, 0.35, 1.6, { 190, 178, 150 }, 0.05, 1.45, r - 1.3)
	elseif load == "tarpaulin" then
		add("Load", "Block", 1.5, 0.95, 2.3, { 40, 92, 150 }, 0, 1.23, r - 1.27, 0, 0, 0, "core")
		add("Load", "Block", 1.1, 0.14, 2.1, { 36, 84, 138 }, 0, 1.76, r - 1.27)
	end
	return finish("Carry pickup", "Car", W, L, 1.87, nil, paints, parts)
end

-- Angkot: the small public minivan, sliding door open on the left
local function angkot()
	local paints = {
		{ Name = "White and blue", paint = { 232, 233, 234 }, accent = { 44, 108, 180 } },
		{ Name = "Light blue", paint = { 78, 160, 206 }, accent = { 60, 130, 176 } },
		{ Name = "Red", paint = { 186, 40, 38 }, accent = { 150, 30, 30 } },
	}
	local parts, add, pair, beams = kit(paints, true)
	local W, L = 1.57, 3.72
	local f, r = -L / 2, L / 2
	add("Body", "Block", W, 0.72, L - 0.3, nil, 0, 0.64, 0.1, 0, 0, 0, "paint core")
	add("Nose", "Block", W - 0.32, 0.72, 0.2, nil, 0, 0.64, f + 0.15, 0, 0, 0, "paint core")
	pair("Nose corner", "Wedge", 0.72, 0.16, 0.2, nil, W / 2 - 0.08, 0.64, f + 0.15, 0, 0, -90, "paint")
	add("Stripe", "Block", W + 0.01, 0.2, L - 0.32, nil, 0, 0.8, 0.1, 0, 0, 0, "accent core")
	add("Windscreen", "Wedge", W - 0.24, 0.76, 0.5, GLASS, 0, 1.38, f + 0.4, 0, 0, 0, "core")
	add("Windows", "Block", W - 0.32, 0.76, L - 0.8, GLASS, 0, 1.38, 0.3, 0, 0, 0, "core")
	pair("Side windows", "Wedge", L - 0.8, 0.76, 0.12, GLASS, W / 2 - 0.1, 1.38, 0.3, 0, -90, 0, "core")
	add("Roof", "Block", W - 0.26, 0.1, L - 0.76, nil, 0, 1.81, 0.28, 0, 0, 0, "paint core")
	beams("Front post", { W / 2 - 0.05, 0.98, f + 0.17 }, { W / 2 - 0.16, 1.78, f + 0.67 }, 0.08, 0.07, nil, "paint")
	for _, z in ipairs({ -0.5, 0.45, 1.68 }) do beams("Pillar", { W / 2 - 0.032, 1.0, z }, { W / 2 - 0.152, 1.77, z + 0.01 }, 0.02, 0.1, nil, "paint") end
	add("Open door", "Block", 0.04, 0.72, 0.8, { 18, 19, 22 }, -W / 2 + 0.01, 0.72, 0)
	add("Door gap", "Block", W + 0.014, 0.62, 0.014, { 74, 76, 80 }, 0, 0.7, -0.47)
	add("Grille", "Block", 0.7, 0.13, 0.03, BLACK, 0, 0.8, f + 0.045)
	add("Bumpers", "Block", W - 0.32, 0.18, L, DARK, 0, 0.38, 0)
	pair("Headlight", "Block", 0.24, 0.17, 0.06, { 214, 222, 228 }, 0.5, 0.8, f + 0.055)
	pair("Signal", "Block", 0.12, 0.15, 0.05, AMBER, 0.69, 0.8, f + 0.13, 0, -51, 0)
	pair("Tail light", "Block", 0.14, 0.34, 0.06, RED, 0.68, 0.84, r - 0.04)
	pair("Door mirror", "Block", 0.12, 0.17, 0.05, BLACK, W / 2 + 0.05, 1.15, f + 0.35)
	add("Front plate", "Block", 0.43, 0.13, 0.02, WHITE, 0, 0.55, f + 0.035)
	add("Rear plate", "Block", 0.43, 0.14, 0.02, WHITE, 0, 0.62, r - 0.03)
	for _, z in ipairs({ -1.0, 1.05 }) do
		add("Wheel arch", "Cylinder", W + 0.008, 0.68, 0.68, { 20, 20, 21 }, 0, 0.345, z)
		add("Wheels", "Cylinder", W + 0.02, 0.56, 0.56, TYRE, 0, 0.28, z, 0, 0, 0, "core")
		add("Rims", "Cylinder", W + 0.035, 0.36, 0.36, SILVER, 0, 0.28, z)
		add("Hub", "Cylinder", W + 0.045, 0.13, 0.13, GREY, 0, 0.28, z)
	end
	return finish("Angkot", "Car", W, L, 1.86, nil, paints, parts)
end

-- Riders -------------------------------------------------------------------
-- Placed like the bikes: the origin is on the ground between the wheels, the rider sits on a seat 0.77 m high.
-- Slot is "paint" for the jacket and "accent" for the helmet; ojol jackets also have "sleeve" and "shoulder".
local SKIN, HAIR, TROUSERS = { 158, 112, 82 }, { 24, 20, 18 }, { 42, 46, 60 }
local function rider(kind, paints, ojol)
	local parts, add, pair = kit(paints)
	local helmet = kind ~= "Reckless"
	add("Torso", "Block", 0.4, 0.54, 0.24, nil, 0, 1.08, 0.19, helmet and -6 or -14, 0, 0, "paint core")
	pair("Arm", "Block", 0.1, 0.1, 0.58, nil, 0.235, 1.1, -0.1, -20, 5, 0, ojol and "sleeve" or "paint")
	if ojol then add("Shoulders", "Block", 0.415, 0.13, 0.255, nil, 0, 1.3, 0.165, -6, 0, 0, "shoulder") end
	if ojol == "stripes" then pair("Helmet stripe", "Block", 0.022, 0.03, 0.13, WHITE, 0.03, 1.635, 0.11, 24, 0, 0) end
	add("Thighs", "Block", 0.38, 0.15, 0.46, TROUSERS, 0, 0.79, 0)
	pair("Shin", "Block", 0.11, 0.46, 0.13, TROUSERS, 0.13, 0.56, -0.2, 6, 0, 0)
	local z = helmet and 0.15 or 0.08
	if helmet then
		add("Helmet", "Ball", 0.3, 0.3, 0.3, nil, 0, 1.5, z, 0, 0, 0, "accent core")
		add("Visor", "Block", 0.2, 0.1, 0.05, { 20, 22, 26 }, 0, 1.49, z - 0.135)
	else
		add("Head", "Ball", 0.23, 0.23, 0.23, SKIN, 0, 1.46, z, 0, 0, 0, "core")
		add("Hair", "Ball", 0.24, 0.24, 0.24, HAIR, 0, 1.492, z + 0.025, 0, 0, 0, "core")
	end
	return { Name = kind, Paints = paints, Parts = parts }
end
local function passenger()
	local paints = {
		{ Name = "Blue", paint = { 66, 96, 140 }, accent = { 20, 150, 60 } },
		{ Name = "White", paint = { 214, 212, 206 }, accent = { 20, 150, 60 } },
		{ Name = "Maroon", paint = { 122, 48, 56 }, accent = { 20, 150, 60 } },
	}
	local parts, add, pair = kit(paints)
	add("Passenger", "Block", 0.38, 0.52, 0.22, nil, 0, 1.12, 0.56, 0, 0, 0, "paint core")
	add("Passenger helmet", "Ball", 0.3, 0.3, 0.3, nil, 0, 1.53, 0.55, 0, 0, 0, "accent core")
	add("Passenger legs", "Block", 0.46, 0.14, 0.42, { 60, 58, 60 }, 0, 0.79, 0.4, -14, 0, 0)
	return { Name = "Passenger", Paints = paints, Parts = parts }
end
local function box()
	local paints = { { Name = "Green", paint = { 0, 128, 56 }, accent = BLACK } }
	local parts, add = kit(paints)
	add("Delivery box", "Block", 0.42, 0.4, 0.4, nil, 0, 1.06, 0.62, 0, 0, 0, "paint core")
	return { Name = "Delivery box", Paints = paints, Parts = parts }
end

-- Yamaha XSR 155 and Kawasaki ZX-25R. Players see the store models in VehicleMeshSets; these plain ones are only for when those do
-- not load. tank, nose, tail: how high they are; front: a fairing instead of a round lamp
local function geared(name, paints, half, seat, grip, fairing)
	local parts, add, pair = kit(paints)
	running(add, half, 0.6, 0.62, 0.13, 0.5, DARK, true)
	add("Front fender", "Egg", 0.15, 0.16, 0.56, nil, 0, 0.56, -half, -4, 0, 0, fairing and "paint" or "accent")
	pair("Fork", "Cylinder", 0.66, 0.05, 0.05, GOLD, 0.1, 0.62, -half + 0.14, 25, 0, 90)
	add("Frame", "Block", 0.22, 0.4, 0.62, DARK, 0, 0.5, -0.05, 0, 0, 0, "core")
	add("Tank", "Egg", 0.34, 0.34, 0.66, nil, 0, seat + 0.1, -0.1, -8, 0, 0, "paint core")
	add("Seat", "Egg", 0.28, 0.16, 0.9, BLACK, 0, seat - 0.08, 0.45, 6, 0, 0, "core")
	add("Tail light", "Block", 0.14, 0.05, 0.05, RED, 0, seat, 0.92)
	if fairing then
		add("Front", "Egg", 0.44, 0.6, 0.62, nil, 0, 0.78, -0.58, 20, 0, 0, "paint core")
		pair("Side panel", "Wedge", 0.05, 0.42, 0.7, nil, 0.2, 0.5, -0.25, 0, 180, 0, "paint core")
		pair("Headlight", "Block", 0.15, 0.05, 0.05, LAMP, 0.1, 0.8, -0.9, 20, -20, 10)
		add("Windscreen", "Block", 0.28, 0.24, 0.015, GLASS, 0, 1.06, -0.66, 48, 0, 0, "clear")
	else
		add("Headlight", "Cylinder", 0.12, 0.19, 0.19, LAMP, 0, 0.86, -0.56, 0, 90, 0)
	end
	if fairing then
		add("Dash screen", "Block", 0.12, 0.01, 0.07, { 34, 42, 50 }, 0, grip + 0.03, -0.42, 40, 0, 0, "fine")
	else -- a round meter
		add("Dash screen", "Cylinder", 0.018, 0.11, 0.11, { 14, 16, 20 }, 0, grip + 0.03, -0.42, 130, 90, 0, "fine")
	end
	pair("Signal", "Egg", 0.05, 0.05, 0.05, AMBER, 0.19, 0.7, -0.5, 0, 0, 0, "fine")
	pair("Rear signal", "Egg", 0.05, 0.05, 0.05, AMBER, 0.14, 0.68, 0.9, 0, 0, 0, "fine")
	add("Floor", "Block", 0.34, 0.05, 0.3, DARK, 0, fairing and 0.355 or 0.27, fairing and 0.26 or 0.1) -- a sport bike has its pegs high
	bars(add, pair, grip, -0.24, true)
	return finish(name, "Motorbike", 0.8, 2, 1.1, { 0, seat, 0.3 }, paints, parts)
end

local function outfit(jacket, helmet) return { Name = "Outfit", paint = jacket, accent = helmet } end
local function uniform(jacket, sleeve, shoulder, helmet) return { Name = "Uniform", paint = jacket, sleeve = sleeve, shoulder = shoulder, accent = helmet } end

return {
	-- Makes a block look like a ball stretched to its size: the shape "Egg"
	round = function(p)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end,
	Scoopy2017 = scoopy(),
	Beat = beat(),
	Vario125 = vario("Varia 125", {
		{ Name = "Matte blue", paint = { 34, 50, 88 }, accent = { 24, 24, 27 }, wheel = GOLD },
		{ Name = "Matte black", paint = { 45, 46, 48 }, accent = { 22, 22, 24 }, wheel = GOLD },
		{ Name = "Red", paint = { 200, 20, 28 }, accent = { 24, 24, 27 }, wheel = DARK },
		{ Name = "Matte white", paint = { 235, 236, 238 }, accent = { 28, 28, 31 }, wheel = DARK },
		{ Name = "Black", paint = { 20, 20, 22 }, accent = { 30, 30, 32 }, wheel = { 120, 30, 34 } },
	}, true),
	Vario150 = vario("Vario 150", {
		{ Name = "Matte black", paint = { 42, 43, 45 }, accent = { 22, 22, 24 }, wheel = GOLD },
		{ Name = "Matte brown", paint = { 92, 72, 60 }, accent = { 26, 25, 25 }, wheel = GOLD },
		{ Name = "Matte silver", paint = { 140, 143, 146 }, accent = { 26, 26, 29 }, wheel = DARK },
		{ Name = "White", paint = { 238, 238, 238 }, accent = { 28, 28, 31 }, wheel = DARK },
		{ Name = "Red", paint = { 185, 20, 30 }, accent = { 26, 26, 29 }, wheel = DARK },
	}, false),
	NMAX = nmax(),
	XSR155 = geared("XSE 155", {
		-- dark: everything on it, also the engine, the fork and the metal
		{ Name = "Black", paint = { 17, 17, 18 }, accent = { 17, 17, 18 }, wheel = DARK, dark = { 21, 21, 23 } },
		{ Name = "Matte silver", paint = { 150, 153, 158 }, accent = { 26, 26, 28 }, wheel = DARK },
		{ Name = "Matte blue", paint = { 34, 58, 92 }, accent = { 206, 210, 214 }, wheel = DARK },
		{ Name = "Matte green", paint = { 62, 74, 58 }, accent = { 20, 20, 22 }, wheel = DARK },
		{ Name = "White and red", paint = { 236, 236, 234 }, accent = { 196, 24, 32 }, wheel = GOLD },
	}, 0.665, 0.73, 0.99, false),
	ZX25R = geared("NX-25R", {
		{ Name = "Green", paint = { 31, 128, 29 }, accent = BLACK, wheel = DARK },
		{ Name = "Black", paint = { 24, 24, 27 }, accent = BLACK, wheel = DARK },
		{ Name = "Red", paint = { 186, 22, 28 }, accent = BLACK, wheel = DARK },
		{ Name = "White", paint = { 236, 237, 240 }, accent = BLACK, wheel = DARK },
		{ Name = "Matte grey", paint = { 92, 96, 102 }, accent = BLACK, wheel = DARK },
	}, 0.69, 0.785, 1.03, true),
	Xpander = xpander(),
	Xenia = xenia(),
	Pajero = pajero(),
	Calya = calya(),
	Ayla = ayla(),
	Brio = brio(),
	Carry = carry(),
	CarrySacks = carry("sacks"),
	CarryTarpaulin = carry("tarpaulin"),
	Angkot = angkot(),
	Riders = {
		Normal = rider("Normal", {
			outfit({ 52, 54, 60 }, { 26, 26, 28 }), outfit({ 40, 58, 98 }, { 232, 232, 230 }), outfit({ 92, 62, 46 }, { 150, 30, 34 }),
			outfit({ 128, 130, 134 }, { 44, 60, 96 }), outfit({ 196, 190, 178 }, { 26, 26, 28 }), outfit({ 112, 34, 42 }, { 200, 200, 198 }),
		}),
-- Two kinds of ojol jacket, by colour only: green with black shoulders and sleeves, and darker green with a grey
		-- band over the shoulders and two white stripes on the helmet. Some wear a helmet of their own.
		Ojol = rider("Ojol", {
			uniform({ 70, 185, 50 }, BLACK, BLACK, { 20, 150, 60 }), uniform({ 70, 185, 50 }, BLACK, BLACK, { 20, 150, 60 }),
			uniform({ 70, 185, 50 }, BLACK, BLACK, BLACK), uniform({ 235, 200, 30 }, { 235, 200, 30 }, BLACK, { 235, 200, 30 }),
		}, "plain"),
		OjolBand = rider("Ojol", { uniform({ 0, 150, 85 }, { 0, 150, 85 }, { 150, 154, 156 }, { 20, 160, 80 }) }, "stripes"),
		Reckless = rider("Reckless", {
			outfit({ 226, 224, 218 }, SKIN), outfit({ 30, 30, 34 }, SKIN), outfit({ 186, 62, 44 }, SKIN), outfit({ 74, 104, 82 }, SKIN), outfit({ 214, 170, 60 }, SKIN),
		}),
		Passenger = passenger(),
		Box = box(),
	},
}
