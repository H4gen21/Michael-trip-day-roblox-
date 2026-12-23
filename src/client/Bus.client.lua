-- Runs the Transjakarta buses (S61 and 9E) on each player's own screen.
-- Every bus follows the timetable in BusData, so where it is depends only on the time of day.
local BRING_SECONDS = 10 -- "Bring" and "Skip to" let the bus arrive this many seconds from now
local TERMINAL_WAIT = 60 -- seconds a bus stands at Flavor Bliss with open doors, before it leaves and after it arrives
local DETAIL_METRES, SIMPLE_METRES = 90, 700 -- how far away a bus is drawn with doors and seats, and as plain boxes
local CARS, CAR_GAP, CAR_METRES = 26, 75, 330 -- cars on the road: how many at most, metres between them, how far they are drawn

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Bus = require(ReplicatedStorage:WaitForChild("BusData"))
local event = ReplicatedStorage:WaitForChild("BusEvent")
local player = Players.LocalPlayer
local M = Bus.StudsPerMetre
local DAY = 86400

-- Courses ----------------------------------------------------------------------------------------
-- Index of the last entry in a rising list that is not above v, never the very last one
local function find(list, v)
	local lo, hi = 1, #list - 1
	while lo < hi do
		local mid = math.floor((lo + hi + 1) / 2)
		if list[mid] <= v then lo = mid else hi = mid - 1 end
	end
	return lo
end
local function newTrack(flat, step)
	local t = { x = {}, y = {}, z = {}, s = {}, time = {}, speed = {} }
	for i = 1, #flat, step do
		local n = #t.x + 1
		t.x[n], t.y[n], t.z[n] = flat[i], flat[i + 1], flat[i + 2]
		if step == 6 then
			t.s[n], t.time[n], t.speed[n] = flat[i + 3], flat[i + 4], flat[i + 5]
		else
			t.s[n] = n == 1 and 0 or t.s[n - 1] + math.sqrt((t.x[n] - t.x[n - 1]) ^ 2 + (t.y[n] - t.y[n - 1]) ^ 2 + (t.z[n] - t.z[n - 1]) ^ 2)
		end
	end
	t.length = t.s[#t.s]
	return t
end
local function at(t, s)
	local i = find(t.s, s)
	local w = (s - t.s[i]) / (t.s[i + 1] - t.s[i])
	return Vector3.new(t.x[i] + (t.x[i + 1] - t.x[i]) * w, t.y[i] + (t.y[i + 1] - t.y[i]) * w, t.z[i] + (t.z[i + 1] - t.z[i]) * w)
end
-- Distance along the course and speed after so many seconds of driving
local function driven(t, seconds)
	seconds = math.clamp(seconds, t.time[1], t.time[#t.time])
	local i = find(t.time, seconds)
	local span, since = t.time[i + 1] - t.time[i], seconds - t.time[i]
	-- the change of speed is even between two points; scaled so that the bus ends exactly on the next one
	local v0, v1 = t.speed[i], t.speed[i + 1]
	local mean = (v0 + v1) / 2
	local f = since / span
	if mean > 0 then f = (v0 * since + (v1 - v0) * since * since / (2 * span)) / (mean * span) end
	return t.s[i] + (t.s[i + 1] - t.s[i]) * f, v0 + (v1 - v0) * since / span
end

-- Timetable --------------------------------------------------------------------------------------
-- Times of a trip count from the moment on the timetable at its first stop on this map.
local lines = {}
for _, l in ipairs(Bus.Lines) do
	local line = { id = l.id, route = l.route, to = l.to, first = l.first, last = l.last, headway = l.headway, ends = l.ends, track = newTrack(l.track, 6), stops = l.stops, arrive = {}, leave = {} }
	local time = line.track.time
	local zero, waited = time[l.stops[1].point], 0
	for i, stop in ipairs(l.stops) do
		line.arrive[i] = time[stop.point] - zero + waited
		if i == 1 and l.starts then
			line.arrive[1], line.leave[1] = -TERMINAL_WAIT, 0
		else
			local dwell = i == #l.stops and l.ends and TERMINAL_WAIT or Bus.Dwell
			line.leave[i] = line.arrive[i] + dwell
			waited = waited + dwell
		end
		stop.s = line.track.s[stop.point]
	end
	line.zero = zero
	line.enter = l.starts and -TERMINAL_WAIT or time[1] - zero
	line.exit = l.ends and line.leave[#l.stops] or time[#time] - zero + waited
	lines[#lines + 1] = line
	lines[l.id] = line
end
-- How far this player has skipped ahead. The trains and the buses share it, so both always show the same time of day.
local function ahead() return player:GetAttribute("SkipAhead") or 0 end
local function skipAhead(seconds) player:SetAttribute("SkipAhead", ahead() + math.max(0, seconds)) end
local function clock()
	return Bus.Start + workspace:GetServerTimeNow() - (workspace:GetAttribute("BusClockStart") or 0) + ahead()
end
-- Where the bus is that was due at its first stop at the given time
local function state(line, due, now)
	local t = now - due
	if t < line.enter or t > line.exit then return nil end
	local o = { line = line, due = due, t = t, speed = 0, doors = 0 }
	local waited = 0
	for i, stop in ipairs(line.stops) do
		if t < line.arrive[i] then
			o.next = i
			break
		end
		if t <= line.leave[i] then
			o.at, o.next, o.s, o.right = i, i, stop.s, stop.right
			o.doors = math.clamp(math.min((t - line.arrive[i] - 0.8) / 1.2, (line.leave[i] - t - 2) / 1.2), 0, 1)
			o.closes = line.leave[i] - t - 2
			return o
		end
		waited = line.leave[i] - (line.track.time[stop.point] - line.zero)
	end
	o.s, o.speed = driven(line.track, t + line.zero - waited)
	return o
end
local function buses(now)
	local out = {}
	for _, line in ipairs(lines) do
		for day = math.floor(now / DAY) - 1, math.floor(now / DAY) do
			local base = day * DAY + line.first
			local trips = math.floor((line.last - line.first) / line.headway)
			for k = math.max(0, math.floor((now - base - line.exit) / line.headway)), math.min(trips, math.ceil((now - base - line.enter) / line.headway)) do
				local o = state(line, base + k * line.headway, now)
				if o then out[#out + 1] = o end
			end
		end
	end
	return out
end
-- Seconds until the next bus of a line stands at its stop number i, or less than 0 while one is there with open doors
local function nextArrival(line, i, now)
	local best
	for day = math.floor(now / DAY) - 1, math.floor(now / DAY) + 1 do
		local base = day * DAY + line.first
		local k = math.max(0, math.ceil((now + 4 - base - line.leave[i]) / line.headway))
		if base + k * line.headway <= day * DAY + line.last then
			local wait = base + k * line.headway + line.arrive[i] - now
			if not best or wait < best then best = wait end
		end
	end
	return best
end
local function busFrame(o)
	local reach = 3.1 * M
	local s = math.clamp(o.s, reach, o.line.track.length - reach)
	local a, b = at(o.line.track, s + reach), at(o.line.track, s - reach)
	local p = (a + b) / 2
	return CFrame.lookAt(p, p + (a - b))
end

-- Buses ------------------------------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = "Buses"
folder.Parent = workspace
local PARKED = CFrame.new(0, 9000, 0)
local rgb = Color3.fromRGB
-- The bus is a 12 m high-floor city bus in white and dark blue, the kind that runs on corridor 9.
local WHITE, NAVY, SKY, BLACK = rgb(238, 241, 243), rgb(22, 48, 112), rgb(56, 142, 206), rgb(26, 29, 34)
local DARK, WINDOW, GRAY, INSIDE = rgb(44, 48, 54), rgb(52, 66, 76), rgb(186, 192, 196), rgb(214, 217, 214)
local FLOOR_COLOR, SEAT, PINK, RAIL, LIGHT = rgb(112, 118, 124), rgb(34, 84, 158), rgb(222, 92, 146), rgb(240, 190, 36), rgb(255, 252, 240)
local RED, AMBER, PLATE = rgb(196, 34, 36), rgb(240, 146, 40), rgb(236, 196, 40)
local NEON = Enum.Material.Neon
-- Sizes and positions in metres, measured from the road: x to the right, y up, z towards the back.
-- o: solid, clear (transparency), material, round (cylinder along x), wedge, turn (a CFrame that turns the part),
-- side and slide (a door leaf), sign (text that changes with the bus), label (text that doesn't)
local shape = {}
local function add(w, h, l, x, y, z, color, o)
	local d = table.clone(o or {})
	d.size, d.offset, d.color = Vector3.new(w, h, l) * M, Vector3.new(x, y, z) * M, color
	shape[#shape + 1] = d
end
local SOLID, GLASS = { solid = true }, { solid = true, clear = 0.45 }
local ALONG, UPRIGHT = CFrame.Angles(0, math.pi / 2, 0), CFrame.Angles(math.pi / 2, math.pi / 2, 0) -- for cylinders
local F = Bus.Floor
local HALF, TOP = 1.25, F + 2.2
local NOSE = -5.84 -- where the sides end and the rounded corners of the front begin
local SILL, HEAD = F + 0.72, F + 1.9 -- bottom and top of the side windows
-- floor, with a well for the steps of the left door
add(2.5, 0.12, 9.5, 0, F - 0.06, 1.25, FLOOR_COLOR, SOLID)
add(2.4, 0.12, 0.94, 0, F - 0.06, -5.37, FLOOR_COLOR, SOLID)
add(1.6, 0.12, 1.4, 0.45, F - 0.06, -4.2, FLOOR_COLOR, SOLID)
add(0.45, 0.14, 1.4, -1.025, F * 0.38 - 0.07, -4.2, RAIL, SOLID)
add(0.45, 0.14, 1.4, -0.575, F * 0.69 - 0.07, -4.2, RAIL, SOLID)
add(2.2, 0.4, 11, 0, F - 0.42, 0, DARK)
-- roof with rounded edges, air conditioner, light and air duct
add(2.16, 0.14, 11.8, 0, TOP + 0.07, 0.06, WHITE, SOLID)
add(1.8, 0.2, 3.2, 0, TOP + 0.24, 0.6, WHITE)
add(0.34, 0.04, 9.5, 0, TOP - 0.02, 0.6, LIGHT, { material = NEON })
-- sides: a list of { from, to } between the doors
local function wall(side, from, to)
	local z, l, x = (from + to) / 2, to - from, side * (HALF - 0.04)
	add(0.08, SILL - 0.35, l, x, (SILL + 0.35) / 2, z, WHITE, SOLID)
	add(0.1, 0.42, l, x, 0.56, z, NAVY)
	if l > 0.5 then add(0.06, HEAD - SILL, l, x, (SILL + HEAD) / 2, z, WINDOW, GLASS) else add(0.08, HEAD - SILL, l, x, (SILL + HEAD) / 2, z, BLACK, SOLID) end
end
local function door(side, centre, width, bottom)
	for _, leaf in ipairs({ -1, 1 }) do
		add(0.06, HEAD - bottom, width / 2 - 0.02, side * (HALF - 0.02), (HEAD + bottom) / 2, centre + leaf * width / 4, rgb(120, 142, 154), { solid = true, clear = 0.4, side = side, slide = leaf * (width / 2 - 0.04) * M })
	end
	-- the body goes on under a door that is level with the platforms
	if bottom > 0.5 then add(0.1, bottom - 0.37, width, side * (HALF - 0.04), (bottom + 0.33) / 2, centre, NAVY) end
end
wall(-1, NOSE, -4.9)
wall(-1, -3.5, 5.96)
wall(1, NOSE, -5)
wall(1, -3.4, -0.6)
wall(1, 1.4, 5.96)
door(-1, -4.2, 1.4, 0.3)
door(1, -4.2, 1.6, F - 0.1)
door(1, 0.4, 2, F - 0.1)
for _, side in ipairs({ -1, 1 }) do
	local x = side * HALF
	add(0.08, TOP - 0.04 - HEAD, 11.8, x - side * 0.04, (TOP - 0.04 + HEAD) / 2, 0.06, WHITE, SOLID)
	add(11.8, 0.36, 0.36, x - side * 0.18, TOP - 0.04, 0.06, WHITE, { round = true, turn = ALONG })
	add(0.01, 0.24, 2.6, x + side * 0.004, (TOP - 0.04 + HEAD) / 2, 3.2, WHITE, { label = "transjakarta", face = side < 0 and "Left" or "Right", ink = NAVY })
	-- the colours climb towards the back, on both sides below the windows
	add(0.03, SILL - 0.77, 3.7, x, (SILL + 0.77) / 2, 4.11, SKY, { wedge = true })
	add(0.04, SILL - 0.77, 2.6, x, (SILL + 0.77) / 2, 4.66, NAVY, { wedge = true })
	-- window posts
	for _, z in ipairs(side < 0 and { -1.9, -0.2, 1.5, 3.2, 4.9 } or { -2, 3.1, 4.8 }) do add(0.07, HEAD - SILL, 0.1, x - side * 0.03, (SILL + HEAD) / 2, z, BLACK) end
	-- wheels
	for _, z in ipairs({ -2.6, 3.4 }) do
		add(0.3, 1, 1, x - side * 0.115, 0.5, z, DARK, { round = true })
		add(0.04, 0.54, 0.54, x + side * 0.025, 0.5, z, GRAY, { round = true })
	end
	-- corners of the front
	add(F - 0.05, 0.36, 0.36, side * 1.07, (F + 0.65) / 2, -5.82, NAVY, { round = true, turn = UPRIGHT })
	add(TOP - F - 0.35, 0.36, 0.36, side * 1.07, (TOP + F + 0.35) / 2, -5.82, BLACK, { round = true, turn = UPRIGHT })
	-- lamps and mirrors
	add(0.05, 0.22, 0.22, side * 0.92, 0.88, -6, LIGHT, { round = true, turn = ALONG, material = NEON })
	add(0.05, 0.16, 0.16, side * 0.68, 0.88, -6, AMBER, { round = true, turn = ALONG })
	add(0.06, 0.06, 0.36, side * 1.24, TOP - 0.12, -6.08, BLACK)
	add(0.2, 0.42, 0.1, side * 1.28, TOP - 0.36, -6.24, BLACK)
	-- lights at the back
	add(0.16, 0.6, 0.06, side * 1.12, 1.25, 6.01, RED, { material = NEON })
end
-- front
add(2.16, F - 0.05, 0.1, 0, (F + 0.65) / 2, -5.95, WHITE, SOLID)
add(2.16, 0.36, 0.12, 0, 0.5, -5.95, NAVY)
add(2.16, 0.3, 0.12, 0, 0.88, -5.95, BLACK)
add(2.16, 1.7, 0.06, 0, F + 1.17, -5.97, WINDOW, { solid = true, clear = 0.45 })
add(2.16, 0.36, 0.08, 0, TOP - 0.18, -5.95, BLACK, SOLID)
add(1.8, 0.28, 0.04, 0, TOP - 0.21, -5.99, BLACK, { sign = "front" })
add(2.3, 0.3, 0.3, 0, TOP - 0.01, -5.84, WHITE, { round = true })
add(0.5, 0.17, 0.02, 0, 0.5, -6.02, PLATE)
-- back
add(2.5, TOP - 0.36, 0.1, 0, TOP / 2 + 0.18, 5.95, WHITE, SOLID)
add(2.52, SILL - 0.35, 0.08, 0, (SILL + 0.35) / 2, 5.97, NAVY)
add(2, 0.9, 0.05, 0, F + 1.3, 6.01, BLACK)
add(1.5, 0.5, 0.05, 0, 1.05, 6.01, DARK)
add(1.1, 0.28, 0.05, 0, TOP - 0.2, 6.01, BLACK, { sign = "back" })
add(0.5, 0.17, 0.02, 0, 0.6, 6.03, PLATE)
-- signs inside and beside the door
add(1.5, 0.26, 0.08, 0, TOP - 0.17, -4.95, BLACK, { sign = "inside" })
add(0.04, 0.28, 1.7, -HALF + 0.01, HEAD - 0.16, -2.75, BLACK, { sign = "side" })
add(0.02, 0.2, 1.7, 1.15, HEAD + 0.09, -2, PINK, { label = "AREA KHUSUS WANITA", face = "Left", ink = LIGHT })
-- driver's place
add(0.06, 1, 1.05, 0.2, F + 0.5, -5.4, INSIDE, SOLID)
add(1.4, 0.8, 0.06, 0.5, F + 1.4, -4.92, WINDOW, { clear = 0.6 })
add(2.2, 0.62, 0.3, 0, F + 0.31, -5.76, DARK, SOLID)
add(0.5, 0.45, 0.42, 0.75, F + 0.22, -5.12, DARK, SOLID)
add(0.5, 0.65, 0.08, 0.75, F + 0.75, -4.96, DARK)
add(0.03, 0.44, 0.44, 0.75, F + 0.78, -5.55, BLACK, { round = true, turn = CFrame.Angles(-0.6, math.pi / 2, 0) })
-- seats: benches along the sides in front, rows to the front at the back
local function bench(side, from, to, color)
	add(0.44, 0.1, to - from, side * 0.98, F + 0.42, (from + to) / 2, color, SOLID)
	add(0.3, 0.38, to - from - 0.1, side * 1.04, F + 0.19, (from + to) / 2, GRAY, SOLID)
	add(0.07, 0.5, to - from, side * 1.17, F + 0.72, (from + to) / 2, color)
end
bench(-1, -3, 1.6, SEAT)
bench(1, -3, -1.16, PINK)
for _, z in ipairs({ 2.3, 3.1, 3.9, 4.7 }) do
	for _, side in ipairs({ -1, 1 }) do
		add(0.82, 0.44, 0.44, side * 0.8, F + 0.22, z, SEAT, SOLID)
		add(0.82, 0.62, 0.08, side * 0.8, F + 0.74, z + 0.24, SEAT)
	end
end
add(2.3, 0.45, 0.5, 0, F + 0.225, 5.6, SEAT, SOLID)
add(2.3, 0.6, 0.08, 0, F + 0.74, 5.86, SEAT)
-- rails, straps, poles and the card reader at the left door
for _, side in ipairs({ -1, 1 }) do
	add(0.04, 0.04, 8.2, side * 0.55, F + 1.88, 0.9, RAIL)
	for _, z in ipairs({ -2.2, -0.2, 2.6 }) do add(0.03, 0.26, 0.09, side * 0.55, F + 1.74, z, GRAY) end
end
for _, p in ipairs({ { 0.55, -3.2 }, { -0.7, -3.2 }, { 0.55, -0.85 }, { 0.55, 1.75 }, { -0.55, 1.85 } }) do add(0.045, 2.18, 0.045, p[1], F + 1.09, p[2], RAIL) end
add(0.16, 0.3, 0.12, -0.7, F + 1.05, -3.3, DARK)

local simple = {
	{ size = Vector3.new(2.5, TOP - 0.2, 12) * M, offset = Vector3.new(0, TOP / 2 + 0.2, 0) * M, color = WHITE },
	{ size = Vector3.new(2.54, HEAD - SILL, 12.04) * M, offset = Vector3.new(0, (SILL + HEAD) / 2, 0) * M, color = WINDOW },
	{ size = Vector3.new(2.56, 0.42, 12.06) * M, offset = Vector3.new(0, 0.56, 0) * M, color = NAVY },
	{ size = Vector3.new(2.3, 0.4, 9) * M, offset = Vector3.new(0, 0.3, 0) * M, color = DARK },
	{ size = Vector3.new(1.8, 0.3, 3.2) * M, offset = Vector3.new(0, TOP + 0.24, 0.6) * M, color = WHITE },
	{ size = Vector3.new(2.55, SILL - 0.7, 2) * M, offset = Vector3.new(0, (SILL + 0.7) / 2, 5.02) * M, color = NAVY },
}
local function write(part, face, color)
	local g = Instance.new("SurfaceGui")
	g.Face, g.SizingMode, g.PixelsPerStud, g.MaxDistance = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 40, 300
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency, l.TextScaled = UDim2.new(1, 0, 1, 0), 1, true
	l.TextColor3, l.Font, l.Text = color, Enum.Font.GothamBold, ""
	l.Parent = g
	g.Parent = part
	return l
end
local SIGNS = { front = Enum.NormalId.Front, side = Enum.NormalId.Left, inside = Enum.NormalId.Back, back = Enum.NormalId.Back }
local function make(list, name)
	local set = { parts = {}, list = list, signs = {} }
	for i, d in ipairs(list) do
		local p = Instance.new(d.wedge and "WedgePart" or "Part")
		p.Name = name
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, d.solid or false, false, d.solid or false, false
		p.Size, p.Color, p.Transparency = d.size, d.color, d.clear or 0
		p.Material = d.material or Enum.Material.SmoothPlastic
		if d.round then p.Shape = Enum.PartType.Cylinder end
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CFrame = PARKED
		if d.sign then set.signs[d.sign] = write(p, SIGNS[d.sign], rgb(255, 176, 60)) end
		if d.label then write(p, Enum.NormalId[d.face], d.ink).Text = d.label end
		p.Parent = folder
		set.parts[i] = p
	end
	return set
end
local function newPool(list, size, name)
	local pool = { free = {}, used = {}, made = 0 }
	function pool.get(key)
		local set = pool.used[key]
		if not set then
			set = table.remove(pool.free)
			if not set and pool.made < size then
				set = make(list, name)
				pool.made = pool.made + 1
			end
			pool.used[key] = set
		end
		if set then set.seen = true end
		return set
	end
	return pool
end
local carShape = {
	{ size = Vector3.new(1.75, 0.75, 4.3) * M, offset = Vector3.new(0, 0.62, 0) * M, color = WHITE, solid = false },
	{ size = Vector3.new(1.6, 0.6, 2.5) * M, offset = Vector3.new(0, 1.28, 0.25) * M, color = DARK, solid = false },
	{ size = Vector3.new(1.78, 0.32, 3.6) * M, offset = Vector3.new(0, 0.2, 0) * M, color = DARK, solid = false },
}
local detailPool, simplePool, carPool = newPool(shape, 3, "Bus"), newPool(simple, 8, "Bus"), newPool(carShape, CARS, "Car")
local moveParts, moveFrames = {}, {}
local function put(set, frame, doors, doorSide)
	for i, d in ipairs(set.list) do
		local spot = d.offset
		if d.slide and d.side == doorSide and doors > 0 then spot = spot + Vector3.new(d.side * 0.05 * M, 0, d.slide * doors) end
		moveParts[#moveParts + 1] = set.parts[i]
		moveFrames[#moveFrames + 1] = frame * (d.turn and CFrame.new(spot) * d.turn or CFrame.new(spot))
	end
end
local function tidy(pool)
	for key, set in pairs(pool.used) do
		if set.seen then
			set.seen = false
		else
			for _, p in ipairs(set.parts) do
				moveParts[#moveParts + 1] = p
				moveFrames[#moveFrames + 1] = PARKED
			end
			pool.used[key] = nil
			pool.free[#pool.free + 1] = set
		end
	end
end

-- Cars on the toll road and beside it --------------------------------------------------------------
local PAINT = { rgb(236, 236, 234), rgb(30, 32, 36), rgb(150, 154, 160), rgb(122, 26, 30), rgb(208, 210, 212), rgb(48, 66, 96), rgb(196, 180, 150) }
local lanes, laneSpot = {}, nil
for i, l in ipairs(Bus.Lanes) do lanes[i] = { track = newTrack(l.points, 3), speed = l.speed, near = nil } end
local function moveCars(camera, time)
	if not laneSpot or (laneSpot - camera).Magnitude > 40 * M then
		laneSpot = camera
		for _, lane in ipairs(lanes) do
			local best, t = (CAR_METRES * M) ^ 2, lane.track
			lane.near = nil
			for i = 1, #t.x do
				local d = (t.x[i] - camera.X) ^ 2 + (t.z[i] - camera.Z) ^ 2
				if d < best then best, lane.near = d, t.s[i] end
			end
		end
	end
	local gap, shown = CAR_GAP * M, 0
	for n, lane in ipairs(lanes) do
		if lane.near then
			local t, run = lane.track, time * lane.speed
			for i = math.ceil((lane.near - CAR_METRES * M - run) / gap), math.floor((lane.near + CAR_METRES * M - run) / gap) do
				-- every car keeps its number, so its colour and its place in the gap never change
				local mix = (i * 7919 + n * 104729) % 1000
				local s = run + i * gap + (mix / 1000 - 0.5) * gap * 0.6
				if mix % 5 > 0 and s > 3 * M and s < t.length - 3 * M and shown < CARS then
					local set = carPool.get(n .. "/" .. i)
					if set then
						shown = shown + 1
						local paint = PAINT[mix % #PAINT + 1]
						if set.paint ~= paint then
							set.paint = paint
							set.parts[1].Color = paint
						end
						local a, b = at(t, s + 1.4 * M), at(t, s - 1.4 * M)
						local p = (a + b) / 2
						put(set, CFrame.lookAt(p, p + (a - b)), 0)
					end
				end
			end
		end
	end
end

-- Screen -----------------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "BusHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local function widget(class, parent, position, size, textSize)
	local l = Instance.new(class)
	l.Position, l.Size = position, size
	l.BackgroundColor3, l.BackgroundTransparency = rgb(20, 24, 30), 0.25
	l.TextColor3, l.Font, l.TextSize = rgb(255, 255, 255), Enum.Font.GothamBold, textSize
	l.Parent = parent
	return l
end
local status = widget("TextLabel", gui, UDim2.new(0.5, -210, 1, -142), UDim2.new(0, 420, 0, 78), 16)
local actions, choices = {}, {}
for i = 1, 2 do
	local b = widget("TextButton", gui, UDim2.new(0.5, i == 1 and -210 or 3, 1, -58), UDim2.new(0, 207, 0, 30), 14)
	b.Activated:Connect(function() if choices[i] then choices[i]() end end)
	actions[i] = b
end
-- beside the button for the stations, when the trains are in the same map
local LEFT = ReplicatedStorage:FindFirstChild("RailData") and 146 or 10
local menu = widget("TextButton", gui, UDim2.new(0, LEFT, 0.5, -170), UDim2.new(0, 200, 0, 28), 14)
menu.Text = "Stops"
local list = Instance.new("ScrollingFrame")
list.Position, list.Size = UDim2.new(0, LEFT, 0.5, -138), UDim2.new(0, 212, 0, 300)
list.CanvasSize = UDim2.new(0, 0, 0, #Bus.Places * 26)
list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness, list.Visible = 1, 0, 8, false
list.Parent = gui
-- which lines stop at each place, and as which of their stops
local calls = {}
for i in ipairs(Bus.Places) do calls[i] = {} end
for _, line in ipairs(lines) do
	for i, stop in ipairs(line.stops) do
		local here = calls[stop.place]
		here[#here + 1] = { line = line, stop = i }
	end
end
local named = {}
for _, place in ipairs(Bus.Places) do named[place.name] = (named[place.name] or 0) + 1 end
for i, place in ipairs(Bus.Places) do
	local b = widget("TextButton", list, UDim2.new(0, 0, 0, (i - 1) * 26), UDim2.new(0, 200, 0, 24), 12)
	b.Text = place.name .. (named[place.name] > 1 and " (to " .. calls[i][1].line.to .. ")" or "")
	b.Activated:Connect(function()
		list.Visible = false
		event:FireServer(i)
	end)
end
menu.Activated:Connect(function() list.Visible = not list.Visible end)

local CHANGES = {
	s61e = { Petamburan = "Change here for the 9E to Stasiun Palmerah" },
	["9ek"] = { ["Kemanggisan Arah Utara"] = "Change here for the S61 to Alam Sutera" },
	["9ep"] = { ["St. Palmerah 1"] = "Get off here for Stasiun Palmerah" },
}
local function minutes(t)
	t = math.max(0, math.floor(t))
	if t >= 3600 then return string.format("%d:%02d:%02d", math.floor(t / 3600), math.floor(t / 60) % 60, t % 60) end
	return string.format("%d:%02d", math.floor(t / 60), t % 60)
end
local function timeOfDay(now) return string.format("%02d:%02d", math.floor(now / 3600) % 24, math.floor(now / 60) % 60) end
local riding -- { key, frame, o } of the bus the player stands in
local seated = false -- on the motorbike: the panel stays away
local function show(text, ...)
	local buttons = { ... }
	status.Text, status.Visible = text or "", text ~= nil
	for i, b in ipairs(actions) do
		local choice = buttons[i]
		choices[i] = choice and choice[2]
		b.Visible = choice ~= nil
		if choice then b.Text = choice[1] end
	end
end
local skip = skipAhead
-- Has the server send the ground at a spot first, then runs the skip. Goes on after 3 seconds if no answer comes.
local waiting
local function skipTo(spot, go)
	if waiting then return end
	local mine = function()
		waiting = nil
		go()
	end
	waiting = mine
	event:FireServer(spot)
	task.delay(3, function() if waiting == mine then mine() end end)
end
event.OnClientEvent:Connect(function() if waiting then waiting() end end)
local function showStatus(now, position)
	if riding then
		local o = state(riding.o.line, riding.o.due, now)
		if not o then return end
		local line = o.line
		local text = string.format("%s to %s   %s WIB\n", line.route, line.to, timeOfDay(now))
		local stop = line.stops[o.next]
		local hint = stop and CHANGES[line.id] and CHANGES[line.id][stop.name]
		if o.at then
			local last = o.at == #line.stops
			text = text .. stop.name .. (last and line.ends and ", last stop" or ", doors close in " .. minutes(o.closes))
			if last and not line.ends then hint = (hint or "Get off here") .. ". The bus leaves the map after this stop." end
			show(text .. (hint and "\n" .. hint or ""), not (last and line.ends) and { "Leave now", function()
				local q = state(line, o.due, clock())
				if q and q.at == o.at then skip(q.closes - 1) end
			end } or nil)
		elseif stop then
			show(text .. string.format("Next: %s in %s   %d km/h", stop.name, minutes(line.arrive[o.next] - o.t), math.floor(o.speed / M * 3.6 + 0.5)) .. (hint and "\n" .. hint or ""), { waiting and "Loading the road ahead" or "Skip to the next stop", function()
				-- the bus turns up where it is some seconds before the stop
				local before = state(line, 0, line.arrive[o.next] - BRING_SECONDS)
				if not before then return end
				skipTo(at(line.track, before.s), function()
					local q = state(line, o.due, clock())
					if q and not q.at and q.next == o.next then skip(line.arrive[q.next] - q.t - BRING_SECONDS) end
				end)
			end })
		else
			show(text .. "The bus leaves the map here")
		end
		return
	end
	local place, best = nil, 60 * M
	for i, p in ipairs(seated and {} or Bus.Places) do
		local d = (Vector3.new(p.x, p.y, p.z) - position).Magnitude
		if d < best then place, best = i, d end
	end
	if not place then
		show(nil)
		return
	end
	local text, buttons = Bus.Places[place].name .. "   " .. timeOfDay(now) .. " WIB", {}
	for _, call in ipairs(calls[place]) do
		local line = call.line
		if not (line.ends and call.stop == #line.stops) then
			local wait = nextArrival(line, call.stop, now)
			text = text .. string.format("\n%s to %s: %s", line.route, line.to, wait <= 0 and "at the stop" or minutes(wait))
			if wait > BRING_SECONDS then
				buttons[#buttons + 1] = { "Bring the " .. line.route, function()
					local again = nextArrival(line, call.stop, clock())
					if again and not riding then skip(again - BRING_SECONDS) end
				end }
			end
		end
	end
	show(text, buttons[1], buttons[2])
end

-- Every frame ------------------------------------------------------------------------------------
local poses, sinceStatus, leaving = {}, 1, false
local function inside(frame, p)
	local l = frame:PointToObjectSpace(p)
	return math.abs(l.X) < HALF * M and math.abs(l.Z) < 6 * M and l.Y > 1.05 * M and l.Y < (TOP + 0.3) * M
end
RunService.PreSimulation:Connect(function(dt)
	local now = clock()
	local character = player.Character
	local body = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChild("Humanoid")
	local camera = workspace.CurrentCamera.CFrame.Position
	local here = body and body.Position or camera
	seated = humanoid ~= nil and humanoid.SeatPart ~= nil

	-- The bus the player stands in was found with the positions of the last frame.
	local was = riding
	riding = nil
	if body and humanoid and humanoid.Health > 0 and not humanoid.SeatPart then
		for key, pose in pairs(poses) do
			if inside(pose.frame, here) then
				riding = { key = key, frame = pose.frame, o = pose.o }
				break
			end
		end
	end
	if (riding ~= nil) ~= (was ~= nil) then player:SetAttribute("OnBus", riding ~= nil) end

	local near, found = {}, false
	for _, o in ipairs(buses(now)) do
		local key = o.line.id .. "/" .. o.due
		local mine = riding ~= nil and riding.key == key
		if mine or (at(o.line.track, o.s) - camera).Magnitude < SIMPLE_METRES * M then
			local n = { o = o, key = key, frame = busFrame(o) }
			near[#near + 1] = n
			if mine then
				-- carry the player along
				found = true
				if (n.frame.Position - riding.frame.Position).Magnitude > 0.0005 then
					-- same place in the bus and turned with it, but always upright: tipping with the slope makes people hop
					local spot = (n.frame * CFrame.new(riding.frame:PointToObjectSpace(body.Position))).Position
					local a, b = riding.frame.LookVector, n.frame.LookVector
					local turn = math.atan2(-b.X, -b.Z) - math.atan2(-a.X, -a.Z)
					body.CFrame = CFrame.new(spot) * CFrame.Angles(0, turn, 0) * CFrame.new(body.Position):Inverse() * body.CFrame
				end
			end
		end
	end
	if riding and not found and not leaving then
		-- the bus left the map, so put the player back at its last stop
		leaving = true
		local stops = riding.o.line.stops
		event:FireServer(stops[#stops].place)
		task.delay(3, function() leaving = false end)
	end

	-- Nearest buses first, measured from where the player is now.
	if body then here = body.Position end
	for _, n in ipairs(near) do n.away = (n.frame.Position - here).Magnitude end
	table.sort(near, function(a, b) return a.away < b.away end)
	moveParts, moveFrames, poses = {}, {}, {}
	for _, n in ipairs(near) do
		local set = n.away < DETAIL_METRES * M and detailPool.get(n.key)
		if set then
			local o = n.o
			put(set, n.frame, o.doors, o.at and (o.right and 1 or -1))
			poses[n.key] = n
			local title = o.line.route .. "  " .. o.line.to:upper()
			local stop = o.line.stops[o.next]
			local inner = stop and (o.at and stop.name or "Next: " .. stop.name) or title
			if set.title ~= title then
				set.title = title
				set.signs.front.Text, set.signs.side.Text, set.signs.back.Text = title, title, o.line.route
			end
			if set.inner ~= inner then
				set.inner = inner
				set.signs.inside.Text = inner
			end
		else
			set = simplePool.get(n.key)
			if set then put(set, n.frame, 0) end
		end
	end
	moveCars(here, now - ahead())
	tidy(detailPool)
	tidy(simplePool)
	tidy(carPool)
	if #moveParts > 0 then workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged) end
	sinceStatus = sinceStatus + dt
	if sinceStatus > 0.25 then
		sinceStatus = 0
		showStatus(now, here)
		Lighting.ClockTime = now / 3600 % 24 -- the sun follows the timetable
	end
end)

-- Names of buildings and places
for _, s in ipairs(Bus.Labels) do
	local p = Instance.new("Part")
	p.Name = "Label"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size, p.Position = Vector3.new(1, 1, 1), Vector3.new(s.x, s.y, s.z)
	p.Parent = folder
	local b = Instance.new("BillboardGui")
	b.Size, b.MaxDistance = UDim2.new(0, 220, 0, 30), 420
	b.Parent = p
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency, l.Text = UDim2.new(1, 0, 1, 0), 1, s.text
	l.TextColor3, l.TextStrokeTransparency = rgb(255, 225, 140), 0.3
	l.Font, l.TextSize = Enum.Font.GothamBold, 16
	l.Parent = b
end
