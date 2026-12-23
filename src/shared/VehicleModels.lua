-- The looks of all vehicles and riders, as plain data. Nothing here makes parts: BikeServer and Traffic do that.
--
-- VehicleModels[id] = { Name, Kind, Seat, Width, Length, Height, Paints, Parts }
-- Sizes and places are in studs at true scale (1 stud = 0.28 m). The origin is on the ground, midway between
-- the wheels. Forward is -Z and up is +Y. A part goes at CFrame.new(x, y, z) * CFrame.Angles(rx, ry, rz), in degrees.
-- Part fields: Name, Shape ("Block", "Cylinder", "Ball" or "Wedge"), sx, sy, sz, r, g, b, x, y, z, rx, ry, rz and, if set:
--   Slot      "paint", "accent", "seat", "wheel", "sleeve" or "shoulder": takes that colour of another entry in Paints; r, g, b already hold
--             the first one
--   Fine      small detail for the player's own bike, left out in traffic
--   Core      still drawn when the vehicle is far away
--   Material, Transparency
-- Shapes follow the real vehicles, without logos or badges. Names shown to players are only written in Name.

local STUDS = 1 / 0.28

local WHITE, BLACK, DARK, GREY, SILVER = { 236, 236, 234 }, { 26, 26, 29 }, { 44, 45, 49 }, { 98, 100, 105 }, { 176, 179, 184 }
local TYRE, GLASS, LAMP, RED, AMBER = { 24, 24, 25 }, { 38, 45, 54 }, { 244, 246, 240 }, { 190, 28, 30 }, { 236, 140, 40 }
local BROWN, GOLD = { 84, 48, 40 }, { 190, 150, 80 }

-- Collects parts. Sizes and places are given in metres here; flags is a string such as "paint core".
local function kit(paints)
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
		table.insert(parts, p)
	end
	-- The same part on both sides
	local function pair(name, shape, sx, sy, sz, color, x, y, z, rx, ry, rz, flags)
		add(name, shape, sx, sy, sz, color, x, y, z, rx, ry, rz, flags)
		add(name, shape, sx, sy, sz, color, -x, y, z, rx, -(ry or 0), -(rz or 0), flags)
	end
	return parts, add, pair
end

local function finish(name, kind, width, length, height, seat, paints, parts)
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
	add("Wheel", "Cylinder", fat * 0.9, front, front, TYRE, 0, front / 2, -half, 0, 0, 0, "core")
	add("Wheel", "Cylinder", fat, rear, rear, TYRE, 0, rear / 2, half, 0, 0, 0, "core")
	for _, w in ipairs({ { front, -half, fat * 0.9 }, { rear, half, fat } }) do
		local size, z, wide = w[1], w[2], w[3]
		add("Rim", "Cylinder", wide + 0.012, size * 0.72, size * 0.72, { 40, 41, 44 }, 0, size / 2, z, 0, 0, 0, "fine")
		for i = 0, 2 do add("Spoke", "Block", wide + 0.02, size * 0.68, 0.032, nil, 0, size / 2, z, i * 60, 0, 0, "wheel fine") end
		add("Hub", "Cylinder", wide + 0.03, size * 0.26, size * 0.26, nil, 0, size / 2, z, 0, 0, 0, "wheel")
	end
	add("Brake disc", "Cylinder", 0.012, 0.19, 0.19, SILVER, -fat / 2 - 0.02, front / 2, -half, 0, 0, 0, "fine")
	add("Engine", "Block", 0.13, 0.17, 0.52, GREY, -fat / 2 - 0.075, 0.29, half - 0.18, 4, 0, 0)
	add("Engine cover", "Cylinder", 0.15, 0.2, 0.2, DARK, -fat / 2 - 0.08, 0.29, half - 0.38, 0, 0, 0, "fine")
	add("Exhaust", "Cylinder", long, 0.12, 0.12, { 34, 34, 36 }, fat / 2 + 0.1, 0.33, half + 0.02, 0, 90, 12)
	add("Exhaust pipe", "Cylinder", 0.42, 0.04, 0.04, DARK, fat / 2 + 0.06, 0.25, half - 0.36, 0, 90, 4, "fine")
	add("Exhaust cover", "Block", 0.02, 0.08, long * 0.7, exhaust, fat / 2 + 0.158, 0.335, half + 0.02, 12, 0, 0, "fine")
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
	}
	local parts, add, pair = kit(paints)
	running(add, 0.628, 0.485, 0.505, 0.115, 0.4, BLACK)
	-- Mudguard like the peak of a helmet, reaching past the wheel in front
	add("Front fender", "Block", 0.16, 0.06, 0.24, nil, 0, 0.5, -0.65, 0, 0, 0, "paint")
	add("Front fender", "Block", 0.158, 0.06, 0.16, nil, 0, 0.468, -0.83, -24, 0, 0, "paint fine")
	add("Front fender", "Block", 0.156, 0.055, 0.1, nil, 0, 0.408, -0.932, -40, 0, 0, "paint fine")
	add("Front fender", "Block", 0.158, 0.06, 0.18, nil, 0, 0.455, -0.46, 30, 0, 0, "paint fine")
	pair("Fork", "Cylinder", 0.38, 0.045, 0.045, SILVER, 0.085, 0.38, -0.57, 22, 0, 90, "fine")
	-- Front shield: a smooth column that leans back, rounded at the sides and narrower at the floor
	add("Front", "Block", 0.2, 0.52, 0.12, nil, 0, 0.72, -0.49, 24, 0, 0, "paint core")
	pair("Front side", "Cylinder", 0.5, 0.19, 0.19, nil, 0.105, 0.715, -0.455, 24, 0, 86, "paint")
	pair("Front wing", "Cylinder", 0.44, 0.09, 0.09, nil, 0.18, 0.7, -0.42, 24, 0, 84, "paint fine")
	add("Front top", "Cylinder", 0.24, 0.13, 0.13, nil, 0, 0.945, -0.39, 0, 0, 0, "paint fine")
	add("Leg shield", "Block", 0.4, 0.5, 0.035, nil, 0, 0.67, -0.375, 24, 0, 0, "accent")
	pair("Pocket", "Block", 0.15, 0.13, 0.05, BLACK, 0.09, 0.78, -0.31, 24, 0, 0, "fine")
	-- The egg: a round lamp with a smaller one below, in chrome, and the ears
	add("Lamp ring", "Cylinder", 0.05, 0.215, 0.215, SILVER, 0, 0.8, -0.535, 24, 90, 0, "fine")
	add("Lamp ring", "Cylinder", 0.05, 0.17, 0.17, SILVER, 0, 0.745, -0.56, 24, 90, 0, "fine")
	add("Headlight", "Cylinder", 0.065, 0.185, 0.185, LAMP, 0, 0.8, -0.54, 24, 90, 0, "neon")
	add("Headlight", "Cylinder", 0.065, 0.14, 0.14, LAMP, 0, 0.745, -0.565, 24, 90, 0, "neon fine")
	add("Projector", "Cylinder", 0.08, 0.075, 0.075, { 96, 104, 112 }, 0, 0.785, -0.55, 24, 90, 0, "fine")
	pair("Signal", "Block", 0.085, 0.07, 0.04, AMBER, 0.14, 0.79, -0.52, 24, -28, -16)
	pair("Signal tip", "Ball", 0.055, 0.055, 0.055, AMBER, 0.18, 0.778, -0.49, 0, 0, 0, "fine")
	add("Front plate", "Block", 0.25, 0.1, 0.012, WHITE, 0, 0.6, -0.622, 12, 0, 0, "fine")
	-- Handlebar pod, apart from the shield, with a round dial and a small screen
	add("Neck", "Cylinder", 0.14, 0.07, 0.07, BLACK, 0, 0.96, -0.36, 0, 0, 80, "fine")
	add("Handlebar pod", "Cylinder", 0.24, 0.15, 0.15, nil, 0, 1.0, -0.36, 0, 0, 0, "paint")
	pair("Handlebar pod end", "Ball", 0.14, 0.14, 0.14, nil, 0.12, 1.0, -0.36, 0, 0, 0, "paint fine")
	add("Dial", "Cylinder", 0.02, 0.105, 0.105, { 196, 198, 200 }, 0, 1.068, -0.335, 60, 90, 0, "fine")
	add("Dial needle", "Block", 0.008, 0.045, 0.01, RED, 0.008, 1.083, -0.322, -30, 0, 24, "fine")
	add("Screen", "Block", 0.1, 0.035, 0.012, BLACK, 0, 1.03, -0.288, -50, 0, 0, "fine")
	bars(add, pair, 0.99, -0.35, true)
	-- Flat floor that curves up at both ends
	add("Floor", "Block", 0.34, 0.05, 0.42, DARK, 0, 0.32, -0.15, 0, 0, 0)
	add("Floor curve", "Block", 0.34, 0.05, 0.14, DARK, 0, 0.365, -0.39, 42, 0, 0, "fine")
	add("Under floor", "Block", 0.3, 0.09, 0.5, nil, 0, 0.26, -0.14, 0, 0, 0, "accent fine")
	-- Teardrop body: fat in front, thin at the tail
	add("Body", "Block", 0.3, 0.27, 0.56, nil, 0, 0.525, 0.36, 7, 0, 0, "paint core")
	add("Body front", "Cylinder", 0.31, 0.32, 0.32, nil, 0, 0.5, 0.13, 0, 0, 0, "paint")
	add("Body middle", "Cylinder", 0.305, 0.29, 0.29, nil, 0, 0.53, 0.42, 0, 0, 0, "paint fine")
	add("Tail", "Cylinder", 0.27, 0.23, 0.23, nil, 0, 0.595, 0.72, 0, 0, 0, "paint")
	add("Tail tip", "Ball", 0.2, 0.2, 0.2, nil, 0, 0.61, 0.79, 0, 0, 0, "paint fine")
	pair("Side trim", "Block", 0.012, 0.022, 0.56, SILVER, 0.155, 0.41, 0.42, 14, 0, 0, "fine")
	add("Under body", "Block", 0.24, 0.12, 0.5, nil, 0, 0.38, 0.32, 10, 0, 0, "accent fine")
	add("Seat", "Block", 0.27, 0.075, 0.34, nil, 0, 0.705, 0.22, 0, 0, 0, "seat core")
	add("Seat back", "Block", 0.25, 0.085, 0.32, nil, 0, 0.722, 0.53, 3, 0, 0, "seat")
	add("Seat front", "Cylinder", 0.25, 0.1, 0.1, nil, 0, 0.69, 0.05, 0, 0, 0, "seat fine")
	add("Seat end", "Cylinder", 0.23, 0.085, 0.085, nil, 0, 0.73, 0.69, 0, 0, 0, "seat fine")
	pair("Grab rail", "Cylinder", 0.24, 0.026, 0.026, SILVER, 0.13, 0.735, 0.77, 0, 90, -6, "fine")
	add("Grab rail end", "Cylinder", 0.27, 0.026, 0.026, SILVER, 0, 0.75, 0.885, 0, 0, 0, "fine")
	-- Tail lamp like an egg, wide at the top, in a clear edge
	add("Tail light edge", "Cylinder", 0.05, 0.15, 0.15, SILVER, 0, 0.625, 0.865, 0, 90, 0, "fine")
	add("Tail light", "Cylinder", 0.07, 0.115, 0.115, RED, 0, 0.625, 0.865, 0, 90, 0)
	add("Tail light", "Cylinder", 0.07, 0.08, 0.08, RED, 0, 0.58, 0.86, 0, 90, 0, "fine")
	pair("Rear signal", "Ball", 0.06, 0.06, 0.06, AMBER, 0.095, 0.625, 0.86, 0, 0, 0, "fine")
	add("Rear fender", "Block", 0.13, 0.26, 0.03, BLACK, 0, 0.44, 0.9, -24, 0, 0, "fine")
	plates(add, 0.45, 0.93)
	add("Reflector", "Block", 0.07, 0.03, 0.014, RED, 0, 0.35, 0.965, -18, 0, 0, "fine")
	return finish("Scoopy 2017", "Motorbike", 0.69, 1.847, 1.06, { 0, 0.745, 0.22 }, paints, parts)
end

-- Honda Vario: all wedges, nose down and tail up, black below the painted parts. Two light strips like eyebrows over
-- two wedge lamps that meet in a V, a red V at the tail, two horns to hold on to, thin 14 inch wheels.
-- 1.92 m long, seat at 0.77 m. The 125 and the 150 share the frame; the 125 has stripes.
local function vario(name, paints, stripes)
	local parts, add, pair = kit(paints)
	running(add, 0.64, 0.5, 0.515, 0.1, 0.47, { 122, 124, 128 })
	-- Thin pointed blade close to the tyre
	add("Front fender", "Block", 0.12, 0.04, 0.24, nil, 0, 0.525, -0.68, -8, 0, 0, "paint")
	add("Front fender", "Wedge", 0.115, 0.045, 0.14, nil, 0, 0.495, -0.86, -24, 0, 0, "paint fine")
	add("Front fender", "Block", 0.12, 0.04, 0.18, BLACK, 0, 0.475, -0.48, 32, 0, 0, "fine")
	pair("Fork", "Cylinder", 0.36, 0.045, 0.045, BLACK, 0.075, 0.4, -0.58, 24, 0, 90, "fine")
	-- Front: a wedge that points forward, painted above, black below
	pair("Front", "Block", 0.2, 0.3, 0.07, nil, 0.088, 0.85, -0.475, 34, -32, 0, "paint core")
	pair("Front lower", "Block", 0.17, 0.26, 0.07, BLACK, 0.075, 0.64, -0.5, -8, -32, 0)
	pair("Front blade", "Block", 0.05, 0.17, 0.3, nil, 0.168, 0.76, -0.4, 34, -14, 0, "paint")
	pair("Front edge", "Block", 0.05, 0.36, 0.09, BLACK, 0.185, 0.6, -0.36, 22, -12, 0, "fine")
	add("Spine", "Wedge", 0.07, 0.07, 0.24, nil, 0, 0.93, -0.5, 26, 0, 0, "paint fine")
	pair("Eyebrow", "Block", 0.15, 0.022, 0.03, LAMP, 0.098, 0.87, -0.512, 34, -32, 26, "neon fine")
	pair("Lamp frame", "Block", 0.2, 0.1, 0.03, BLACK, 0.092, 0.775, -0.54, 20, -32, 18, "fine")
	pair("Headlight", "Block", 0.16, 0.055, 0.035, LAMP, 0.09, 0.775, -0.553, 20, -32, 18, "neon")
	pair("Signal", "Block", 0.018, 0.1, 0.04, AMBER, 0.205, 0.8, -0.44, 34, -12, -14, "fine")
	add("Leg shield", "Block", 0.38, 0.5, 0.035, nil, 0, 0.67, -0.35, 22, 0, 0, "accent fine")
	add("Pocket", "Block", 0.14, 0.12, 0.05, DARK, -0.09, 0.76, -0.31, 22, 0, 0, "fine")
	add("Key", "Cylinder", 0.04, 0.05, 0.05, GREY, 0.09, 0.8, -0.3, 22, 90, 0, "fine")
	-- Low black pod with painted edges in a V and a long dark screen
	add("Handlebar pod", "Wedge", 0.28, 0.12, 0.18, BLACK, 0, 0.985, -0.4, 0, 0, 0)
	pair("Pod edge", "Block", 0.035, 0.03, 0.2, nil, 0.13, 1.0, -0.38, 26, 16, 0, "paint fine")
	add("Small screen", "Block", 0.16, 0.09, 0.012, GLASS, 0, 1.06, -0.41, 42, 0, 0, "fine")
	add("Dash", "Block", 0.24, 0.02, 0.12, BLACK, 0, 1.04, -0.305, -30, 0, 0, "fine")
	add("Dash screen", "Block", 0.17, 0.012, 0.055, { 92, 122, 146 }, 0, 1.053, -0.303, -30, 0, 0, "fine")
	bars(add, pair, 0.99, -0.33, false)
	add("Floor", "Block", 0.33, 0.05, 0.4, BLACK, 0, 0.34, -0.15, 0, 0, 0)
	add("Under floor", "Block", 0.3, 0.1, 0.52, BLACK, 0, 0.275, -0.14, 0, 0, 0, "fine")
	-- Body: black below, above it a painted wedge that rises to a point at the tail
	add("Body", "Block", 0.25, 0.29, 0.5, nil, 0, 0.5, 0.26, 6, 0, 0, "accent core")
	pair("Side panel", "Block", 0.05, 0.16, 0.6, nil, 0.135, 0.605, 0.36, 18, 3, 0, "paint core")
	pair("Side panel front", "Block", 0.045, 0.1, 0.2, nil, 0.133, 0.535, 0.06, 38, 3, 0, "paint fine")
	if stripes then
		pair("Stripe", "Block", 0.012, 0.022, 0.42, nil, 0.163, 0.575, 0.34, 18, 3, 0, "wheel fine")
		pair("Stripe", "Block", 0.012, 0.014, 0.3, nil, 0.163, 0.62, 0.42, 18, 3, 0, "wheel fine")
	end
	add("Tail", "Wedge", 0.21, 0.13, 0.36, nil, 0, 0.73, 0.76, -16, 180, 0, "paint")
	pair("Tail light", "Block", 0.1, 0.035, 0.06, RED, 0.042, 0.752, 0.915, 16, 24, 14)
	add("Seat", "Block", 0.26, 0.07, 0.36, BLACK, 0, 0.735, 0.19, 0, 0, 0, "core")
	add("Seat back", "Block", 0.22, 0.08, 0.36, BLACK, 0, 0.8, 0.52, 8, 0, 0)
	add("Seat front", "Block", 0.22, 0.1, 0.05, BLACK, 0, 0.7, 0.01, -24, 0, 0, "fine")
	pair("Grab rail", "Block", 0.035, 0.045, 0.28, BLACK, 0.125, 0.82, 0.76, 12, 4, 0, "fine")
	add("Rear fender", "Block", 0.1, 0.27, 0.03, BLACK, 0, 0.58, 0.9, -42, 0, 0, "fine")
	pair("Rear signal", "Block", 0.09, 0.03, 0.03, { 226, 196, 150 }, 0.1, 0.55, 0.94, 0, 12, 0, "fine")
	plates(add, 0.46, 1.0)
	add("Reflector", "Block", 0.07, 0.03, 0.014, RED, 0, 0.385, 1.01, -18, 0, 0, "fine")
	return finish(name, "Motorbike", 0.68, 1.92, 1.07, { 0, 0.77, 0.2 }, paints, parts)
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
	add("Front fender", "Block", 0.17, 0.05, 0.3, nil, 0, 0.52, -0.7, -6, 0, 0, "paint")
	add("Front fender", "Wedge", 0.165, 0.06, 0.18, nil, 0, 0.475, -0.92, -24, 0, 0, "paint fine")
	pair("Fork", "Block", 0.04, 0.36, 0.045, GREY, 0.09, 0.4, -0.6, 24, 0, 0, "fine")
	pair("Front", "Block", 0.25, 0.42, 0.1, nil, 0.11, 0.8, -0.53, 30, -24, 0, "paint core")
	pair("Front wing", "Block", 0.07, 0.5, 0.2, nil, 0.24, 0.68, -0.4, 24, -12, 5, "paint")
	pair("Headlight", "Block", 0.22, 0.075, 0.03, LAMP, 0.115, 0.81, -0.59, 30, -24, 14, "neon")
	pair("Light strip", "Block", 0.03, 0.08, 0.03, LAMP, 0.205, 0.745, -0.568, 30, -24, 14, "neon fine")
	pair("Signal", "Block", 0.035, 0.13, 0.05, AMBER, 0.24, 0.55, -0.5, 24, -12, 5, "fine")
	add("Front middle", "Block", 0.2, 0.2, 0.05, BLACK, 0, 0.66, -0.58, 24, 0, 0, "fine")
	pair("Lamp frame", "Block", 0.23, 0.13, 0.02, BLACK, 0.12, 0.79, -0.58, 30, -24, 14, "fine")
	add("Windscreen", "Block", 0.34, 0.26, 0.015, GLASS, 0, 1.1, -0.45, 38, 0, 0, "clear")
	add("Dashboard", "Block", 0.34, 0.09, 0.16, BLACK, 0, 1.0, -0.36, 0, 0, 0, "fine")
	add("Leg shield", "Block", 0.46, 0.5, 0.04, nil, 0, 0.7, -0.36, 24, 0, 0, "accent fine")
	bars(add, pair, 1.03, -0.32, false)
	add("Tunnel", "Block", 0.2, 0.26, 0.5, nil, 0, 0.5, -0.12, -6, 0, 0, "accent")
	pair("Side sweep", "Block", 0.03, 0.17, 0.46, nil, 0.23, 0.42, -0.2, -24, 0, 0, "paint fine")
	add("Foot board", "Block", 0.46, 0.05, 0.6, DARK, 0, 0.33, -0.2)
	pair("Floor side", "Block", 0.03, 0.1, 0.62, nil, 0.23, 0.31, -0.18, 0, 0, 0, "paint fine")
	add("Body", "Block", 0.3, 0.32, 0.56, nil, 0, 0.52, 0.32, 0, 0, 0, "accent core")
	pair("Side panel", "Block", 0.05, 0.2, 0.74, nil, 0.16, 0.58, 0.42, 12, 3, 0, "paint core")
	add("Tail", "Wedge", 0.26, 0.15, 0.36, nil, 0, 0.7, 0.83, -8, 180, 0, "paint")
	pair("Tail light", "Block", 0.14, 0.05, 0.06, RED, 0.062, 0.71, 0.965, 20, 16, 12)
	add("Seat", "Block", 0.33, 0.08, 0.42, BLACK, 0, 0.735, 0.22, 0, 0, 0, "core")
	add("Seat back", "Block", 0.29, 0.1, 0.42, BLACK, 0, 0.81, 0.6, 5, 0, 0)
	pair("Grab rail", "Block", 0.035, 0.04, 0.3, GREY, 0.15, 0.81, 0.84, 5, 6, 0, "fine")
	add("Rear fender", "Block", 0.13, 0.3, 0.03, BLACK, 0, 0.47, 0.96, -30, 0, 0, "fine")
	plates(add, 0.47, 0.985)
	return finish("NMAX", "Motorbike", 0.74, 1.94, 1.16, { 0, 0.77, 0.24 }, paints, parts)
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
-- nose = length of the bonnet; screen = how far the windscreen runs back; back = how far the rear window leans
local function car(d, paints)
	local parts, add, pair = kit(paints)
	local front, rear = -d.L / 2, d.L / 2
	local axle = d.axle or 0 -- the wheels sit a little forward or back of the middle
	add("Body", "Block", d.W, d.belt - d.low - 0.14, d.L - 0.08, nil, 0, (d.belt - 0.14 + d.low) / 2, 0, 0, 0, 0, "paint core")
	add("Shoulder", "Block", d.W - 0.03, 0.14, d.L - d.nose - 0.1, nil, 0, d.belt - 0.07, d.nose / 2 - 0.01, 0, 0, 0, "paint core")
	add("Bonnet", "Wedge", d.W - 0.06, 0.14, d.nose, nil, 0, d.belt - 0.07, front + 0.05 + d.nose / 2, 0, 0, 0, "paint core")
	local top = d.H - 0.07
	local a, b = front + d.nose + d.screen - 0.05, rear - 0.08 - d.back
	add("Windows", "Block", d.W - 0.14, top - d.belt, b - a, GLASS, 0, (top + d.belt) / 2, (a + b) / 2, 0, 0, 0, "core")
	add("Windscreen", "Wedge", d.W - 0.16, top - d.belt, d.screen, GLASS, 0, (top + d.belt) / 2, a - d.screen / 2, 0, 0, 0, "core")
	add("Rear window", "Wedge", d.W - 0.16, top - d.belt, d.back, GLASS, 0, (top + d.belt) / 2, b + d.back / 2, 0, 180, 0)
	add("Roof", "Block", d.W - 0.12, 0.07, b - a + 0.1, nil, 0, d.H - 0.035, (a + b) / 2, 0, 0, 0, "paint core")
	for _, z in ipairs(d.pillars) do add("Pillar", "Block", d.W - 0.12, top - d.belt, 0.09, nil, 0, (top + d.belt) / 2, a + (b - a) * z, 0, 0, 0, "paint") end
	for _, z in ipairs({ axle - d.base / 2, axle + d.base / 2 }) do
		add("Wheels", "Cylinder", d.W + 0.02, d.wheel, d.wheel, TYRE, 0, d.wheel / 2, z, 0, 0, 0, "core")
		add("Rims", "Cylinder", d.W + 0.035, d.wheel * 0.62, d.wheel * 0.62, SILVER, 0, d.wheel / 2, z)
	end
	add("Bumpers", "Block", d.W - 0.04, 0.2, d.L, DARK, 0, d.low + 0.1, 0)
	pair("Door mirror", "Block", 0.16, 0.13, 0.1, nil, d.W / 2 + 0.05, d.belt + 0.06, a - d.screen * 0.55, 0, 0, 0, "paint")
	add("Rear plate", "Block", 0.43, 0.14, 0.02, WHITE, 0, d.low + 0.32, rear - 0.03)
	-- Window line that climbs at the back
	if d.kick then add("Window kick", "Wedge", d.W - 0.125, d.kick, 0.8, nil, 0, d.belt + d.kick / 2, b - 0.4, 0, 0, 0, "paint") end
	return parts, add, pair, front, rear
end

-- Mitsubishi Xpander: thin lamps high at the bonnet edge, the big lamps low in the bumper, chrome bars in between
local function xpander()
	local paints = paintsWith({ { "Red", { 150, 20, 26 } }, { "Bronze", { 96, 84, 70 } } })
	local d = { L = 4.595, W = 1.75, H = 1.75, kick = 0.1, base = 2.775, wheel = 0.66, low = 0.24, belt = 1.0, nose = 0.8, screen = 0.75, back = 0.3, pillars = { 0.36, 0.72 }, axle = 0.02 }
	local parts, add, pair, f, r = car(d, paints)
	pair("Day light", "Block", 0.5, 0.055, 0.05, LAMP, 0.58, 0.83, f + 0.03, 0, -6, 0)
	add("Grille", "Block", 0.96, 0.32, 0.04, BLACK, 0, 0.66, f + 0.03)
	pair("Headlight", "Block", 0.24, 0.24, 0.05, LAMP, 0.7, 0.58, f + 0.03, 0, -8, 0)
	pair("Chrome bar", "Block", 0.075, 0.24, 0.06, SILVER, 0.53, 0.73, f + 0.02, 0, 0, -26)
	pair("Chrome bar", "Block", 0.075, 0.22, 0.06, SILVER, 0.53, 0.52, f + 0.02, 0, 0, 28)
	pair("Tail light", "Block", 0.12, 0.44, 0.08, RED, 0.76, 1.0, r - 0.07)
	pair("Tail light", "Block", 0.34, 0.09, 0.06, RED, 0.6, 0.8, r - 0.05)
	return finish("Xpander", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Daihatsu Xenia: slim lamps joined by a wide dark grille, lamps at the back joined by a dark strip
local function xenia()
	local paints = paintsWith({ { "Red brown", { 110, 40, 34 } }, { "Silver", { 178, 182, 186 } } })
	local d = { L = 4.395, W = 1.73, H = 1.69, base = 2.75, wheel = 0.63, low = 0.22, belt = 0.98, nose = 0.78, screen = 0.72, back = 0.24, pillars = { 0.36, 0.74 }, axle = 0.02 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 0.95, 0.32, 0.04, BLACK, 0, 0.5, f + 0.02)
	add("Grille top", "Block", 1.2, 0.08, 0.05, BLACK, 0, 0.77, f + 0.03)
	pair("Headlight", "Block", 0.38, 0.1, 0.06, LAMP, 0.66, 0.78, f + 0.04, 0, -8, 6)
	pair("Fog light", "Block", 0.09, 0.28, 0.05, BLACK, 0.73, 0.48, f + 0.02, 0, 0, -10)
	add("Rear strip", "Block", 1.0, 0.08, 0.05, BLACK, 0, 0.92, r - 0.04)
	pair("Tail light", "Block", 0.36, 0.17, 0.06, RED, 0.68, 0.92, r - 0.05)
	return finish("Xenia", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Mitsubishi Pajero Sport: tall, high off the road, big wheels, chrome front, long tail lights that run down the back
local function pajero()
	local paints = paintsWith({ { "Pearl white", { 240, 240, 238 } }, { "Grey brown", { 88, 84, 80 } } })
	local d = { L = 4.825, W = 1.815, H = 1.8, kick = 0.3, base = 2.8, wheel = 0.77, low = 0.34, belt = 1.14, nose = 1.1, screen = 0.66, back = 0.34, pillars = { 0.38, 0.76 }, axle = -0.06 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 0.96, 0.26, 0.04, BLACK, 0, 0.9, f + 0.03)
	add("Grille bar", "Block", 1.0, 0.045, 0.06, SILVER, 0, 0.98, f + 0.03)
	add("Grille bar", "Block", 0.9, 0.04, 0.06, SILVER, 0, 0.88, f + 0.03)
	pair("Headlight", "Block", 0.36, 0.13, 0.06, LAMP, 0.7, 0.96, f + 0.04, 0, -8, 4)
	pair("Chrome bar", "Block", 0.08, 0.46, 0.06, SILVER, 0.6, 0.7, f + 0.02, 0, 0, 16)
	pair("Tail light", "Block", 0.24, 0.17, 0.08, RED, 0.75, 1.13, r - 0.07, 0, 0, 8)
	pair("Tail light", "Block", 0.075, 0.62, 0.06, RED, 0.8, 0.8, r - 0.05, 0, 0, 4)
	pair("Roof rail", "Block", 0.05, 0.05, 2.0, SILVER, 0.72, 1.825, 0.5)
	add("Side step", "Block", 1.9, 0.05, 1.7, DARK, 0, 0.36, -0.06)
	return finish("Pajero Sport", "Car", d.W, d.L, 1.835, nil, paints, parts)
end

-- Toyota Calya: small three-row car, big lamps swept back, one wide chrome line, upright lamps at the back
local function calya()
	local paints = paintsWith({ { "Orange", { 214, 90, 30 } }, { "Red", { 180, 26, 30 } }, { "Bronze", { 100, 86, 74 } } })
	local d = { L = 4.11, W = 1.655, H = 1.6, base = 2.525, wheel = 0.57, low = 0.2, belt = 0.94, nose = 0.66, screen = 0.72, back = 0.2, pillars = { 0.36, 0.74 }, axle = 0.02 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 1.1, 0.36, 0.04, BLACK, 0, 0.44, f + 0.02)
	add("Chrome line", "Block", 1.2, 0.05, 0.05, SILVER, 0, 0.7, f + 0.03)
	pair("Headlight", "Block", 0.34, 0.2, 0.1, LAMP, 0.63, 0.73, f + 0.07, 0, -14, 12)
	add("Rear strip", "Block", 0.9, 0.05, 0.05, SILVER, 0, 0.82, r - 0.04)
	pair("Tail light", "Block", 0.17, 0.24, 0.07, RED, 0.72, 0.88, r - 0.06)
	pair("Tail light", "Wedge", 0.06, 0.2, 0.2, RED, 0.54, 0.86, r - 0.05, 0, 90, 0)
	return finish("Calya", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- The small five-door hatchbacks (LCGC)
local function ayla()
	local paints = paintsWith({ { "Yellow", { 226, 196, 30 } }, { "Red", { 186, 22, 28 } }, { "Orange", { 220, 96, 28 } } })
	local d = { L = 3.76, W = 1.665, H = 1.505, base = 2.525, wheel = 0.58, low = 0.2, belt = 0.92, nose = 0.7, screen = 0.72, back = 0.26, pillars = { 0.5 }, axle = 0 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 1.1, 0.4, 0.04, BLACK, 0, 0.46, f + 0.02)
	pair("Headlight", "Block", 0.36, 0.12, 0.1, LAMP, 0.62, 0.74, f + 0.07, 0, -14, 10)
	pair("Tail light", "Block", 0.28, 0.17, 0.06, RED, 0.66, 0.86, r - 0.05)
	return finish("Ayla", "Car", d.W, d.L, d.H, nil, paints, parts)
end
local function brio()
	local paints = paintsWith({ { "Lime", { 200, 214, 40 } }, { "Lime", { 200, 214, 40 } }, { "Red", { 190, 20, 28 } }, { "Orange", { 226, 84, 28 } } })
	local d = { L = 3.815, W = 1.68, H = 1.485, kick = 0.24, base = 2.405, wheel = 0.57, low = 0.19, belt = 0.92, nose = 0.78, screen = 0.76, back = 0.36, pillars = { 0.55 }, axle = -0.06 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 0.94, 0.3, 0.04, BLACK, 0, 0.56, f + 0.03)
	add("Chrome line", "Block", 1.05, 0.07, 0.06, SILVER, 0, 0.75, f + 0.04)
	pair("Bumper pocket", "Block", 0.2, 0.14, 0.04, BLACK, 0.68, 0.46, f + 0.02, 0, 0, 24)
	pair("Headlight", "Block", 0.34, 0.16, 0.1, LAMP, 0.64, 0.73, f + 0.07, 0, -14, 8)
	pair("Tail light", "Block", 0.09, 0.32, 0.07, RED, 0.77, 0.86, r - 0.05)
	pair("Tail light", "Block", 0.24, 0.07, 0.07, RED, 0.68, 1.0, r - 0.06)
	pair("Tail light", "Block", 0.2, 0.06, 0.06, RED, 0.7, 0.73, r - 0.05)
	return finish("Brio", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Suzuki Carry pickup: flat face, short nose, two seats and an open flat bed. Some carry a load.
local function carry(load)
	local paints = {
		{ Name = "White", paint = { 236, 236, 234 }, accent = { 226, 226, 224 } },
		{ Name = "Black", paint = { 34, 35, 38 }, accent = { 44, 45, 48 } },
		{ Name = "Silver", paint = { 150, 153, 158 }, accent = { 140, 143, 148 } },
	}
	local parts, add, pair = kit(paints)
	local W, L = 1.675, 4.195
	local f, r = -L / 2, L / 2
	add("Cab", "Block", W, 0.68, 1.5, nil, 0, 0.67, f + 0.8, 0, 0, 0, "paint core")
	add("Bonnet", "Wedge", W - 0.04, 0.16, 0.42, nil, 0, 1.08, f + 0.27, 0, 0, 0, "paint")
	add("Shoulder", "Block", W - 0.02, 0.16, 1.07, nil, 0, 1.08, f + 1.015, 0, 0, 0, "paint core")
	add("Windscreen", "Wedge", W - 0.14, 0.64, 0.5, GLASS, 0, 1.47, f + 0.66, 0, 0, 0, "core")
	add("Windows", "Block", W - 0.12, 0.64, 0.56, GLASS, 0, 1.47, f + 1.18, 0, 0, 0, "core")
	add("Cab back", "Block", W - 0.08, 0.72, 0.1, nil, 0, 1.47, f + 1.5, 0, 0, 0, "paint")
	add("Roof", "Block", W - 0.1, 0.08, 0.72, nil, 0, 1.83, f + 1.18, 0, 0, 0, "paint core")
	add("Bumper", "Block", W - 0.02, 0.3, 0.1, DARK, 0, 0.44, f + 0.04)
	add("Guard frame", "Block", W - 0.2, 0.05, 0.05, SILVER, 0, 1.55, f + 1.6)
	pair("Guard frame", "Block", 0.05, 0.8, 0.05, SILVER, 0.72, 1.16, f + 1.6)
	add("Grille", "Block", 0.96, 0.14, 0.04, BLACK, 0, 0.8, f + 0.04)
	pair("Headlight", "Block", 0.24, 0.22, 0.06, LAMP, 0.6, 0.8, f + 0.05, 0, -8, 0)
	pair("Signal", "Block", 0.07, 0.22, 0.07, AMBER, 0.76, 0.8, f + 0.07, 0, -8, 0)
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
		add("Rims", "Cylinder", W + (z < 0 and 0.035 or 0), 0.34, 0.34, SILVER, 0, 0.29, z)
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
	local parts, add, pair = kit(paints)
	local W, L = 1.57, 3.72
	local f, r = -L / 2, L / 2
	add("Body", "Block", W, 0.72, L - 0.08, nil, 0, 0.64, 0, 0, 0, 0, "paint core")
	add("Stripe", "Block", W + 0.01, 0.2, L - 0.06, nil, 0, 0.8, 0, 0, 0, 0, "accent")
	add("Windscreen", "Wedge", W - 0.12, 0.76, 0.5, GLASS, 0, 1.38, f + 0.4, 0, 0, 0, "core")
	add("Windows", "Block", W - 0.08, 0.76, L - 0.8, GLASS, 0, 1.38, 0.3, 0, 0, 0, "core")
	add("Roof", "Block", W - 0.06, 0.1, L - 0.76, nil, 0, 1.81, 0.28, 0, 0, 0, "paint core")
	for _, z in ipairs({ -0.5, 0.45, 1.7 }) do add("Pillar", "Block", W - 0.06, 0.76, 0.1, nil, 0, 1.38, z, 0, 0, 0, "paint") end
	add("Open door", "Block", 0.04, 1.2, 0.8, { 18, 19, 22 }, -W / 2 + 0.01, 1.04, 0)
	add("Bumpers", "Block", W - 0.02, 0.18, L, DARK, 0, 0.38, 0)
	pair("Headlight", "Block", 0.26, 0.17, 0.06, LAMP, 0.6, 0.78, f + 0.04)
	pair("Tail light", "Block", 0.14, 0.34, 0.06, RED, 0.68, 0.84, r - 0.04)
	add("Rear plate", "Block", 0.43, 0.14, 0.02, WHITE, 0, 0.62, r - 0.03)
	for _, z in ipairs({ -1.0, 1.05 }) do
		add("Wheels", "Cylinder", W + 0.02, 0.56, 0.56, TYRE, 0, 0.28, z, 0, 0, 0, "core")
		add("Rims", "Cylinder", W + 0.035, 0.33, 0.33, SILVER, 0, 0.28, z)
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
	pair("Thigh", "Block", 0.14, 0.15, 0.46, TROUSERS, 0.12, 0.79, 0.0, 0, -4, 0)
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
	pair("Passenger leg", "Block", 0.12, 0.14, 0.42, { 60, 58, 60 }, 0.18, 0.79, 0.4, -14, -4, 0)
	return { Name = "Passenger", Paints = paints, Parts = parts }
end
local function box()
	local paints = { { Name = "Green", paint = { 0, 128, 56 }, accent = BLACK } }
	local parts, add = kit(paints)
	add("Delivery box", "Block", 0.42, 0.4, 0.4, nil, 0, 1.06, 0.62, 0, 0, 0, "paint core")
	return { Name = "Delivery box", Paints = paints, Parts = parts }
end

local function outfit(jacket, helmet) return { Name = "Outfit", paint = jacket, accent = helmet } end
local function uniform(jacket, sleeve, shoulder, helmet) return { Name = "Uniform", paint = jacket, sleeve = sleeve, shoulder = shoulder, accent = helmet } end

return {
	Scoopy2017 = scoopy(),
	Vario125 = vario("Vario 125 2022", {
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
