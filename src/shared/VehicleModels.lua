-- The looks of all vehicles and riders, as plain data. Nothing here makes parts: BikeServer and Traffic do that.
--
-- VehicleModels[id] = { Name, Kind, Seat, Width, Length, Height, Paints, Parts }
-- Sizes and places are in studs at true scale (1 stud = 0.28 m). The origin is on the ground, midway between
-- the wheels. Forward is -Z and up is +Y. A part goes at CFrame.new(x, y, z) * CFrame.Angles(rx, ry, rz), in degrees.
-- Part fields: Name, Shape ("Block", "Cylinder", "Ball" or "Wedge"), sx, sy, sz, r, g, b, x, y, z, rx, ry, rz and, if set:
--   Slot      "paint" or "accent": takes that colour of another entry in Paints; r, g, b already hold the first one
--   Fine      small detail for the player's own bike, left out in traffic
--   Core      still drawn when the vehicle is far away
--   Material, Transparency
-- Shapes follow the real vehicles, without logos or badges. Names shown to players are only written in Name.

local STUDS = 1 / 0.28

local WHITE, BLACK, DARK, GREY, SILVER = { 236, 236, 234 }, { 26, 26, 29 }, { 44, 45, 49 }, { 98, 100, 105 }, { 176, 179, 184 }
local TYRE, GLASS, LAMP, RED, AMBER = { 24, 24, 25 }, { 38, 45, 54 }, { 244, 246, 240 }, { 190, 28, 30 }, { 236, 140, 40 }
local BROWN = { 96, 58, 38 }

-- Collects parts. Sizes and places are given in metres here; flags is a string such as "paint core".
local function kit(paints)
	local parts = {}
	local function add(name, shape, sx, sy, sz, color, x, y, z, rx, ry, rz, flags)
		flags = flags or ""
		local slot = flags:find("paint") and "paint" or flags:find("accent") and "accent" or nil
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
local function running(add, pair, half, front, rear, fat, exhaust)
	add("Wheel", "Cylinder", fat * 0.9, front, front, TYRE, 0, front / 2, -half, 0, 0, 0, "core")
	add("Wheel", "Cylinder", fat, rear, rear, TYRE, 0, rear / 2, half, 0, 0, 0, "core")
	for _, w in ipairs({ { front, -half, fat * 0.9 }, { rear, half, fat } }) do
		local size, z, wide = w[1], w[2], w[3]
		add("Rim", "Cylinder", wide + 0.012, size * 0.72, size * 0.72, { 66, 68, 72 }, 0, size / 2, z)
		for i = 0, 2 do add("Spoke", "Block", wide + 0.02, size * 0.68, 0.035, SILVER, 0, size / 2, z, i * 60, 0, 0, "fine") end
	end
	add("Brake disc", "Cylinder", 0.012, 0.19, 0.19, SILVER, -fat / 2 - 0.02, front / 2, -half, 0, 0, 0, "fine")
	add("Engine", "Block", 0.13, 0.17, 0.52, GREY, -fat / 2 - 0.075, 0.29, half - 0.18, 4, 0, 0)
	add("Engine cover", "Cylinder", 0.15, 0.2, 0.2, DARK, -fat / 2 - 0.08, 0.29, half - 0.38, 0, 0, 0, "fine")
	add("Exhaust", "Cylinder", 0.44, 0.11, 0.11, DARK, fat / 2 + 0.1, 0.32, half + 0.02, 0, 90, 8)
	add("Exhaust cover", "Block", 0.02, 0.075, 0.3, exhaust, fat / 2 + 0.155, 0.325, half + 0.02, 8, 0, 0, "fine")
	pair("Rear shock", "Cylinder", 0.26, 0.05, 0.05, RED, 0.1, 0.46, half - 0.02, 0, 90, -70, "fine")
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

-- Honda Scoopy 2017: round and retro, two colours, one round lamp in the front with an oval signal on each side,
-- brown seat, small 12 inch wheels. 1.84 m long, seat at 0.74 m.
local function scoopy()
	local paints = {
		{ Name = "Cream", paint = { 233, 221, 190 }, accent = { 104, 62, 40 } },
		{ Name = "Red", paint = { 186, 28, 32 }, accent = { 32, 32, 35 } },
		{ Name = "White and blue", paint = { 238, 239, 238 }, accent = { 92, 160, 200 } },
		{ Name = "White and green", paint = { 238, 239, 238 }, accent = { 122, 184, 158 } },
		{ Name = "Matte brown", paint = { 94, 66, 50 }, accent = { 46, 38, 34 } },
		{ Name = "Black", paint = { 30, 30, 33 }, accent = { 120, 28, 32 } },
	}
	local parts, add, pair = kit(paints)
	running(add, pair, 0.62, 0.47, 0.48, 0.1, SILVER)
	add("Front fender", "Block", 0.15, 0.06, 0.24, nil, 0, 0.48, -0.64, 0, 0, 0, "paint")
	add("Front fender", "Block", 0.148, 0.06, 0.18, nil, 0, 0.434, -0.828, -30, 0, 0, "paint fine")
	add("Front fender", "Block", 0.148, 0.06, 0.18, nil, 0, 0.434, -0.452, 30, 0, 0, "paint fine")
	pair("Fork", "Block", 0.035, 0.36, 0.045, GREY, 0.07, 0.37, -0.57, 22, 0, 0, "fine")
	-- Front shield: a rounded middle with softer sides
	add("Front", "Block", 0.2, 0.5, 0.12, nil, 0, 0.73, -0.488, 20, 0, 0, "paint core")
	pair("Front side", "Cylinder", 0.49, 0.19, 0.19, nil, 0.105, 0.72, -0.45, 20, 0, 90, "paint")
	pair("Front wing", "Cylinder", 0.44, 0.09, 0.09, nil, 0.175, 0.69, -0.42, 20, 0, 90, "paint fine")
	add("Front lower", "Cylinder", 0.24, 0.14, 0.14, nil, 0, 0.5, -0.56, 0, 0, 0, "paint fine")
	add("Leg shield", "Block", 0.42, 0.52, 0.035, nil, 0, 0.68, -0.37, 20, 0, 0, "accent")
	add("Glove box", "Block", 0.3, 0.14, 0.05, DARK, 0, 0.77, -0.35, 20, 0, 0, "fine")
	add("Lamp ring", "Cylinder", 0.06, 0.2, 0.2, SILVER, 0, 0.77, -0.545, 20, 90, 0, "fine")
	add("Headlight", "Cylinder", 0.075, 0.155, 0.155, LAMP, 0, 0.77, -0.55, 20, 90, 0, "neon")
	pair("Signal", "Ball", 0.085, 0.085, 0.085, AMBER, 0.15, 0.76, -0.51, 0, 0, 0)
	pair("Signal ring", "Cylinder", 0.03, 0.11, 0.11, SILVER, 0.15, 0.758, -0.5, 20, 90, 0, "fine")
	add("Front trim", "Block", 0.1, 0.022, 0.02, SILVER, 0, 0.92, -0.485, 20, 0, 0, "fine")
	-- Handlebar cover with a round speedometer
	add("Handlebar cover", "Cylinder", 0.3, 0.15, 0.15, nil, 0, 0.99, -0.38, 0, 0, 0, "paint")
	add("Speedometer", "Cylinder", 0.03, 0.12, 0.12, BLACK, 0, 1.05, -0.345, 0, 90, 55, "fine")
	bars(add, pair, 0.985, -0.37, true)
	add("Floor", "Block", 0.34, 0.05, 0.44, DARK, 0, 0.32, -0.2, 0, 0, 0)
	add("Under floor", "Block", 0.26, 0.09, 0.5, nil, 0, 0.26, -0.18, 0, 0, 0, "accent fine")
	-- Rounded body below the seat
	add("Body", "Block", 0.3, 0.3, 0.62, nil, 0, 0.5, 0.36, 5, 0, 0, "paint core")
	add("Body front", "Cylinder", 0.28, 0.3, 0.3, nil, 0, 0.48, 0.08, 0, 0, 0, "paint fine")
	add("Tail", "Cylinder", 0.27, 0.27, 0.27, nil, 0, 0.56, 0.69, 0, 0, 0, "paint")
	pair("Side trim", "Block", 0.012, 0.035, 0.56, SILVER, 0.155, 0.47, 0.38, 14, 0, 0, "fine")
	pair("Side panel", "Block", 0.014, 0.13, 0.4, nil, 0.152, 0.4, 0.3, 14, 0, 0, "accent fine")
	add("Seat", "Block", 0.27, 0.075, 0.62, BROWN, 0, 0.7, 0.36, 3, 0, 0, "core")
	add("Seat front", "Cylinder", 0.23, 0.085, 0.085, BROWN, 0, 0.678, 0.06, 0, 0, 0, "fine")
	add("Seat back", "Cylinder", 0.24, 0.09, 0.09, BROWN, 0, 0.71, 0.67, 0, 0, 0, "fine")
	pair("Grab rail", "Cylinder", 0.24, 0.026, 0.026, SILVER, 0.13, 0.72, 0.76, 0, 90, 0, "fine")
	add("Grab rail end", "Cylinder", 0.27, 0.026, 0.026, SILVER, 0, 0.74, 0.87, 0, 0, 0, "fine")
	add("Tail light", "Cylinder", 0.04, 0.12, 0.12, RED, 0, 0.6, 0.815, 0, 90, 0)
	pair("Rear signal", "Ball", 0.06, 0.06, 0.06, AMBER, 0.12, 0.57, 0.8, 0, 0, 0, "fine")
	add("Rear fender", "Block", 0.13, 0.26, 0.03, BLACK, 0, 0.42, 0.86, -22, 0, 0, "fine")
	plates(add, 0.43, 0.885)
	return finish("Scoopy 2017", "Motorbike", 0.7, 1.84, 1.07, { 0, 0.74, 0.22 }, paints, parts)
end

-- Honda Vario: sharp edges, two slanted lamps that meet in a V, tail that points up, 14 inch wheels.
-- 1.92 m long, seat at 0.77 m. The 125 and the 150 share the frame.
local function vario(name, paints, big)
	local parts, add, pair = kit(paints)
	running(add, pair, 0.64, 0.5, 0.515, 0.1, big and SILVER or GREY)
	add("Front fender", "Block", 0.13, 0.045, 0.26, nil, 0, 0.525, -0.68, -6, 0, 0, "paint")
	add("Front fender", "Wedge", 0.125, 0.05, 0.18, nil, 0, 0.485, -0.88, -22, 0, 0, "paint fine")
	add("Front fender", "Block", 0.12, 0.04, 0.2, BLACK, 0, 0.47, -0.47, 32, 0, 0, "fine")
	pair("Fork", "Block", 0.035, 0.36, 0.045, GREY, 0.07, 0.4, -0.58, 24, 0, 0, "fine")
	-- Front: two plates that meet in a ridge
	pair("Front", "Block", 0.21, 0.4, 0.07, nil, 0.09, 0.79, -0.5, 26, -30, 0, "paint core")
	pair("Front wing", "Block", 0.06, 0.46, 0.13, nil, 0.2, 0.7, -0.4, 24, -16, 6, "paint")
	add("Beak", "Wedge", 0.13, 0.12, 0.17, nil, 0, 0.63, -0.6, 18, 0, 0, "paint")
	pair("Headlight", "Block", 0.17, 0.05, 0.03, LAMP, 0.09, 0.8, -0.55, 26, -30, 24, "neon")
	pair("Headlight frame", "Block", 0.2, 0.1, 0.02, BLACK, 0.092, 0.79, -0.54, 26, -30, 24, "fine")
	pair("Signal", "Block", 0.1, 0.03, 0.03, AMBER, 0.155, 0.7, -0.49, 26, -30, 34, "fine")
	add("Leg shield", "Block", 0.38, 0.5, 0.035, nil, 0, 0.68, -0.37, 22, 0, 0, "accent fine")
	add("Glove box", "Block", 0.3, 0.13, 0.05, DARK, 0, 0.76, -0.33, 22, 0, 0, "fine")
	add("Handlebar cover", "Wedge", 0.3, 0.13, 0.2, nil, 0, 0.99, -0.42, 0, 0, 0, "paint")
	add("Handlebar inside", "Block", 0.28, 0.1, 0.08, BLACK, 0, 0.98, -0.3, 0, 0, 0, "fine")
	add("Speedometer", "Block", 0.15, 0.012, 0.09, { 60, 84, 110 }, 0, 1.045, -0.31, -28, 0, 0, "fine")
	bars(add, pair, 0.99, -0.34, false)
	add("Floor", "Block", 0.32, 0.05, 0.42, BLACK, 0, 0.34, -0.17, 0, 0, 0)
	pair("Floor side", "Block", 0.03, 0.09, 0.5, nil, 0.16, 0.31, -0.17, 0, 0, 0, "paint fine")
	add("Under floor", "Block", 0.24, 0.09, 0.48, BLACK, 0, 0.27, -0.16, 0, 0, 0, "fine")
	-- Body: dark below, a painted panel that rises to the tail
	add("Body", "Block", 0.25, 0.3, 0.5, nil, 0, 0.52, 0.25, 0, 0, 0, "accent core")
	pair("Side panel", "Block", 0.05, 0.17, 0.62, nil, 0.135, 0.585, 0.38, 13, 3, 0, "paint core")
	pair("Side panel edge", "Wedge", 0.045, 0.14, 0.17, nil, 0.132, 0.53, 0.05, 0, 0, 0, "paint fine")
	pair("Side stripe", "Block", 0.012, 0.03, 0.4, nil, 0.162, 0.545, 0.36, 16, 3, 0, "accent fine")
	add("Tail", "Wedge", 0.22, 0.14, 0.36, nil, 0, 0.7, 0.78, -10, 180, 0, "paint")
	add("Tail light", "Block", 0.17, 0.06, 0.05, RED, 0, 0.69, 0.92, 20, 0, 0)
	pair("Rear signal", "Block", 0.07, 0.03, 0.05, AMBER, 0.11, 0.66, 0.89, 0, 25, -15, "fine")
	add("Seat", "Block", 0.26, 0.07, 0.38, BLACK, 0, 0.735, 0.2, 0, 0, 0, "core")
	add("Seat back", "Block", 0.23, 0.08, 0.36, BLACK, 0, 0.785, 0.53, 6, 0, 0)
	pair("Grab rail", "Block", 0.03, 0.035, 0.26, big and SILVER or DARK, 0.12, 0.79, 0.76, 6, 6, 0, "fine")
	add("Rear fender", "Block", 0.12, 0.3, 0.03, BLACK, 0, 0.47, 0.91, -30, 0, 0, "fine")
	plates(add, 0.47, 0.935)
	return finish(name, "Motorbike", 0.68, 1.92, 1.07, { 0, 0.77, 0.2 }, paints, parts)
end

-- Yamaha NMAX: long and wide, a high tunnel instead of a flat floor, windscreen, wide seat in two steps, fat 13 inch tyres.
local function nmax()
	local paints = {
		{ Name = "Matte black", paint = { 40, 41, 44 }, accent = { 24, 24, 26 } },
		{ Name = "Matte blue", paint = { 44, 62, 92 }, accent = { 28, 29, 32 } },
		{ Name = "Red", paint = { 150, 26, 32 }, accent = { 28, 28, 31 } },
		{ Name = "White", paint = { 232, 233, 233 }, accent = { 34, 34, 37 } },
	}
	local parts, add, pair = kit(paints)
	running(add, pair, 0.67, 0.49, 0.51, 0.135, SILVER)
	add("Front fender", "Block", 0.17, 0.05, 0.3, nil, 0, 0.52, -0.7, -6, 0, 0, "paint")
	add("Front fender", "Wedge", 0.165, 0.06, 0.18, nil, 0, 0.475, -0.92, -24, 0, 0, "paint fine")
	pair("Fork", "Block", 0.04, 0.36, 0.045, GREY, 0.09, 0.4, -0.6, 24, 0, 0, "fine")
	pair("Front", "Block", 0.25, 0.42, 0.1, nil, 0.11, 0.8, -0.53, 30, -24, 0, "paint core")
	pair("Front wing", "Block", 0.07, 0.5, 0.2, nil, 0.24, 0.68, -0.4, 24, -12, 5, "paint")
	pair("Headlight", "Block", 0.2, 0.08, 0.03, LAMP, 0.12, 0.8, -0.59, 30, -24, 14, "neon")
	pair("Lamp frame", "Block", 0.23, 0.13, 0.02, BLACK, 0.12, 0.79, -0.58, 30, -24, 14, "fine")
	add("Windscreen", "Block", 0.34, 0.26, 0.015, GLASS, 0, 1.1, -0.45, 38, 0, 0, "clear")
	add("Dashboard", "Block", 0.34, 0.09, 0.16, BLACK, 0, 1.0, -0.36, 0, 0, 0, "fine")
	add("Leg shield", "Block", 0.46, 0.5, 0.04, nil, 0, 0.7, -0.36, 24, 0, 0, "accent fine")
	bars(add, pair, 1.03, -0.32, false)
	add("Tunnel", "Block", 0.2, 0.26, 0.5, nil, 0, 0.5, -0.12, -6, 0, 0, "accent")
	add("Foot board", "Block", 0.46, 0.05, 0.6, DARK, 0, 0.33, -0.2)
	pair("Floor side", "Block", 0.03, 0.1, 0.62, nil, 0.23, 0.31, -0.18, 0, 0, 0, "paint fine")
	add("Body", "Block", 0.3, 0.32, 0.56, nil, 0, 0.52, 0.32, 0, 0, 0, "accent core")
	pair("Side panel", "Block", 0.05, 0.2, 0.74, nil, 0.16, 0.58, 0.42, 12, 3, 0, "paint core")
	add("Tail", "Wedge", 0.26, 0.15, 0.36, nil, 0, 0.7, 0.83, -8, 180, 0, "paint")
	add("Tail light", "Block", 0.22, 0.06, 0.05, RED, 0, 0.69, 0.96, 20, 0, 0)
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
	return parts, add, pair, front, rear
end

-- Mitsubishi Xpander: thin lamps high at the bonnet edge, the big lamps low in the bumper, chrome bars in between
local function xpander()
	local paints = paintsWith({ { "Red", { 140, 28, 34 } }, { "Bronze", { 96, 78, 64 } } })
	local d = { L = 4.595, W = 1.75, H = 1.73, base = 2.775, wheel = 0.66, low = 0.24, belt = 1.0, nose = 0.8, screen = 0.75, back = 0.3, pillars = { 0.36, 0.72 }, axle = 0.02 }
	local parts, add, pair, f, r = car(d, paints)
	pair("Day light", "Block", 0.5, 0.055, 0.05, LAMP, 0.58, 0.83, f + 0.03, 0, -6, 0)
	add("Grille", "Block", 1.0, 0.3, 0.04, BLACK, 0, 0.67, f + 0.03)
	pair("Headlight", "Block", 0.24, 0.24, 0.05, LAMP, 0.7, 0.58, f + 0.03, 0, -8, 0)
	pair("Chrome bar", "Block", 0.06, 0.4, 0.05, SILVER, 0.52, 0.62, f + 0.02, 0, 0, -22)
	pair("Tail light", "Block", 0.2, 0.34, 0.06, RED, 0.74, 0.92, r - 0.05)
	pair("Tail light", "Block", 0.34, 0.09, 0.06, RED, 0.6, 0.8, r - 0.05)
	return finish("Xpander", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Daihatsu Xenia: slim lamps joined by a wide dark grille, lamps at the back joined by a dark strip
local function xenia()
	local paints = paintsWith({ { "Red", { 146, 30, 34 } }, { "Blue", { 40, 62, 104 } } })
	local d = { L = 4.395, W = 1.73, H = 1.69, base = 2.75, wheel = 0.63, low = 0.22, belt = 0.98, nose = 0.78, screen = 0.72, back = 0.24, pillars = { 0.36, 0.74 }, axle = 0.02 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 1.05, 0.3, 0.04, BLACK, 0, 0.58, f + 0.03)
	add("Grille top", "Block", 1.2, 0.05, 0.05, SILVER, 0, 0.76, f + 0.03)
	pair("Headlight", "Block", 0.38, 0.12, 0.06, LAMP, 0.66, 0.77, f + 0.04, 0, -8, 6)
	pair("Fog light", "Block", 0.14, 0.12, 0.05, BLACK, 0.72, 0.42, f + 0.02)
	add("Rear strip", "Block", 1.0, 0.08, 0.05, BLACK, 0, 0.92, r - 0.04)
	pair("Tail light", "Block", 0.36, 0.17, 0.06, RED, 0.68, 0.92, r - 0.05)
	return finish("Xenia", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Mitsubishi Pajero Sport: tall, high off the road, big wheels, chrome front, long tail lights that run down the back
local function pajero()
	local paints = paintsWith({ { "Dark brown", { 66, 52, 44 } } })
	local d = { L = 4.825, W = 1.815, H = 1.8, base = 2.8, wheel = 0.77, low = 0.34, belt = 1.14, nose = 1.1, screen = 0.66, back = 0.34, pillars = { 0.38, 0.76 }, axle = -0.06 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 0.96, 0.26, 0.04, BLACK, 0, 0.9, f + 0.03)
	add("Grille bar", "Block", 0.9, 0.04, 0.06, SILVER, 0, 0.92, f + 0.03)
	pair("Headlight", "Block", 0.36, 0.13, 0.06, LAMP, 0.7, 0.96, f + 0.04, 0, -8, 4)
	pair("Chrome bar", "Block", 0.08, 0.46, 0.06, SILVER, 0.6, 0.7, f + 0.02, 0, 0, 16)
	pair("Tail light", "Block", 0.13, 0.68, 0.06, RED, 0.8, 0.88, r - 0.05, 0, 0, 4)
	pair("Roof rail", "Block", 0.05, 0.05, 2.0, SILVER, 0.72, 1.825, 0.5)
	add("Side step", "Block", 1.9, 0.05, 1.7, DARK, 0, 0.36, -0.06)
	return finish("Pajero Sport", "Car", d.W, d.L, 1.835, nil, paints, parts)
end

-- Toyota Calya: small three-row car, big lamps swept back, one wide chrome line, upright lamps at the back
local function calya()
	local paints = paintsWith({ { "Orange", { 196, 92, 40 } }, { "Red", { 150, 30, 34 } }, { "Light brown", { 150, 132, 110 } } })
	local d = { L = 4.11, W = 1.655, H = 1.6, base = 2.525, wheel = 0.57, low = 0.2, belt = 0.94, nose = 0.66, screen = 0.72, back = 0.2, pillars = { 0.36, 0.74 }, axle = 0.02 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 0.86, 0.3, 0.04, BLACK, 0, 0.42, f + 0.02)
	add("Chrome line", "Block", 1.2, 0.05, 0.05, SILVER, 0, 0.7, f + 0.03)
	pair("Headlight", "Block", 0.34, 0.2, 0.1, LAMP, 0.63, 0.73, f + 0.07, 0, -14, 12)
	pair("Tail light", "Block", 0.16, 0.36, 0.06, RED, 0.7, 0.92, r - 0.05)
	return finish("Calya", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- The small five-door hatchbacks (LCGC)
local function ayla()
	local paints = paintsWith({ { "Yellow", { 224, 178, 40 } }, { "Red", { 178, 32, 36 } }, { "Orange", { 206, 92, 38 } } })
	local d = { L = 3.76, W = 1.665, H = 1.505, base = 2.525, wheel = 0.58, low = 0.2, belt = 0.92, nose = 0.7, screen = 0.72, back = 0.26, pillars = { 0.5 }, axle = 0 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 1.05, 0.34, 0.04, BLACK, 0, 0.46, f + 0.02)
	pair("Headlight", "Block", 0.36, 0.12, 0.1, LAMP, 0.62, 0.74, f + 0.07, 0, -14, 10)
	pair("Tail light", "Block", 0.28, 0.17, 0.06, RED, 0.66, 0.86, r - 0.05)
	return finish("Ayla", "Car", d.W, d.L, d.H, nil, paints, parts)
end
local function brio()
	local paints = paintsWith({ { "Yellow", { 206, 214, 48 } }, { "Red", { 184, 30, 36 } }, { "Orange", { 226, 100, 36 } } })
	local d = { L = 3.815, W = 1.68, H = 1.485, base = 2.405, wheel = 0.57, low = 0.19, belt = 0.92, nose = 0.78, screen = 0.76, back = 0.36, pillars = { 0.55 }, axle = -0.06 }
	local parts, add, pair, f, r = car(d, paints)
	add("Grille", "Block", 0.9, 0.12, 0.05, BLACK, 0, 0.72, f + 0.03)
	add("Chrome line", "Block", 1.0, 0.035, 0.06, SILVER, 0, 0.785, f + 0.04)
	add("Air intake", "Block", 1.0, 0.16, 0.04, BLACK, 0, 0.36, f + 0.01)
	pair("Headlight", "Block", 0.34, 0.16, 0.1, LAMP, 0.64, 0.73, f + 0.07, 0, -14, 8)
	pair("Tail light", "Block", 0.2, 0.26, 0.06, RED, 0.7, 0.86, r - 0.05)
	return finish("Brio", "Car", d.W, d.L, d.H, nil, paints, parts)
end

-- Suzuki Carry pickup: flat face, short nose, two seats and an open flat bed. Some carry a load.
local function carry(load)
	local paints = {
		{ Name = "White", paint = { 236, 236, 234 }, accent = { 224, 224, 222 } },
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
	add("Bumper", "Block", W - 0.02, 0.24, 0.1, DARK, 0, 0.42, f + 0.04)
	add("Grille", "Block", 0.9, 0.12, 0.04, BLACK, 0, 0.74, f + 0.04)
	pair("Headlight", "Block", 0.3, 0.24, 0.06, LAMP, 0.64, 0.8, f + 0.05, 0, -8, 0)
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
-- Slot is "paint" for the jacket and "accent" for the helmet.
local SKIN, HAIR, TROUSERS = { 158, 112, 82 }, { 24, 20, 18 }, { 42, 46, 60 }
local function rider(kind, paints)
	local parts, add, pair = kit(paints)
	local helmet = kind ~= "Reckless"
	add("Torso", "Block", 0.4, 0.54, 0.24, nil, 0, 1.08, 0.19, helmet and -6 or -14, 0, 0, "paint core")
	pair("Arm", "Block", 0.1, 0.1, 0.58, nil, 0.235, 1.1, -0.1, -20, 5, 0, "paint")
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
		{ Name = "Blue", paint = { 66, 96, 140 }, accent = { 0, 142, 62 } },
		{ Name = "White", paint = { 214, 212, 206 }, accent = { 0, 142, 62 } },
		{ Name = "Maroon", paint = { 122, 48, 56 }, accent = { 0, 142, 62 } },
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

return {
	Scoopy2017 = scoopy(),
	Vario125 = vario("Vario 125 2022", {
		{ Name = "Red", paint = { 184, 26, 32 }, accent = { 26, 26, 29 } },
		{ Name = "Matte black", paint = { 38, 39, 42 }, accent = { 22, 22, 24 } },
		{ Name = "Matte blue", paint = { 40, 66, 112 }, accent = { 26, 26, 29 } },
		{ Name = "Matte white", paint = { 226, 227, 226 }, accent = { 30, 30, 33 } },
		{ Name = "Black", paint = { 24, 24, 27 }, accent = { 50, 51, 55 } },
	}, false),
	Vario150 = vario("Vario 150", {
		{ Name = "Matte black", paint = { 46, 46, 48 }, accent = { 26, 26, 28 } },
		{ Name = "Matte red", paint = { 132, 26, 32 }, accent = { 26, 26, 29 } },
		{ Name = "White", paint = { 236, 236, 235 }, accent = { 30, 30, 33 } },
		{ Name = "Matte brown", paint = { 92, 72, 58 }, accent = { 30, 28, 27 } },
	}, true),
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
		Ojol = rider("Ojol", { outfit({ 0, 142, 62 }, { 0, 142, 62 }), outfit({ 0, 128, 56 }, { 24, 26, 26 }), outfit({ 0, 142, 62 }, { 0, 120, 52 }) }),
		Reckless = rider("Reckless", {
			outfit({ 226, 224, 218 }, SKIN), outfit({ 30, 30, 34 }, SKIN), outfit({ 186, 62, 44 }, SKIN), outfit({ 74, 104, 82 }, SKIN), outfit({ 214, 170, 60 }, SKIN),
		}),
		Passenger = passenger(),
		Box = box(),
	},
}
