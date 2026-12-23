-- Cars, motorbikes and traffic lights around the player.
-- Change these numbers to tune the traffic. Speeds are in km/h, times in seconds, shares from 0 to 1.
local CARS = 26
local MOTORBIKES = 40
-- Only here do some riders go against traffic (lawan arah), use the sidewalk or run red lights.
-- Sections of the commute by name, and whole rides whose name holds the word.
local WILD_SECTIONS = { "Joglo", "Pos Pengumben" }
local WILD_RIDES = { "Palmerah" }
-- share: part of all motorbikes, the rest is Normal. patience: how long they follow someone slow before going round.
-- gap: following time. runsRed, wrongWay, sidewalk, sneaks and cuts only count in the areas above.
-- fast: part of them that goes at the speeds in fastKmh. past: part that waits past the stop line at a red light, anywhere.
-- sneaks: part that then inches on and goes through the red when nothing comes. cuts: part that goes to the other side
-- of the road to get past the queue at a light (2.5 times as many while it is red); one car can still pass there. signals: part that uses turn signals.
-- squeeze: metres that are enough on each side to slip between two vehicles; without it they need a clear lane or edge.
-- weaves: part that, on any road without a divider, dips into the oncoming lane to pass a slow queue, ducks back in and
-- does it again a bit later.
local RIDERS = {
	Normal = { kmh = { 28, 46 }, pickup = 2.2, gap = 1.0, patience = 4, runsRed = 0.02, wrongWay = 0, sidewalk = 0, past = 0.45, sneaks = 0.12, cuts = 0.15, signals = 0.8, weaves = 0.06 },
	Ojol = { share = 0.27, kmh = { 32, 54 }, pickup = 2.6, gap = 0.8, patience = 0.7, runsRed = 0.04, wrongWay = 0, sidewalk = 0, past = 0.6, sneaks = 0.25, cuts = 0.3, signals = 0.7, weaves = 0.4, squeeze = 0.1 },
	Reckless = { share = 0.18, kmh = { 52, 75 }, fast = 0.45, fastKmh = { 80, 105 }, pickup = 3.8, gap = 0.35, patience = 0.2, runsRed = 0.4, wrongWay = 0.05, sidewalk = 0.12, past = 0.95, sneaks = 0.9, cuts = 0.6, signals = 0.05, weaves = 0.9, squeeze = 0.05 },
}
local DRIVER = { kmh = { 26, 46 }, pickup = 1.6, gap = 1.3, patience = 5, runsRed = 0, past = 0, sneaks = 0, cuts = 0, signals = 0.95, weaves = 0 }
-- How common each vehicle is
local BIKE_TYPES = { Vario125 = 30, Vario150 = 20, Scoopy2017 = 28, NMAX = 22 }
local CAR_TYPES = { Xpander = 16, Xenia = 17, Pajero = 9, Calya = 15, Ayla = 12, Brio = 12, Carry = 4, CarrySacks = 3, CarryTarpaulin = 3, Angkot = 9 }
local GREEN, YELLOW, ALL_RED = 20, 3, 2
-- At the big crossing, where each side has its turn on its own: longer for the road you ride on, or its queue needs
-- two or three greens
local GREEN_BIG, GREEN_CROSS = 20, 9
-- While you are in the queue there, its green stays on for up to this many seconds more, until you are across
local GREEN_MORE, GREEN_FROM = 22, 110 -- and how far back the queue counts, in metres
local LAST_U_TURN = 185 -- metres before the light of the big crossing: from here riders use the other side
local QUEUE_CUT = 60 -- the same at the other lights in those areas, on roads without a divider
-- Going round you when you stand or crawl in their way: how far ahead they see it (metres at least, or seconds), and
-- after how many seconds a car and a motorbike start to steer
-- Cars never cross the middle line of a two-way road, not even past you or a wreck: they brake, honk and wait.
local ROUND = { least = 16, seconds = 3, car = 0.35, bike = 0.15 }
-- Those dips: seconds on the other side, seconds of rest after each, how many seconds away the nearest oncoming vehicle
-- has to be to start and to stay, how often someone takes a tighter gap than that, and how far over the middle line (m)
-- On these streets every motorbike rides on the other side by choice, as long as nobody comes the other way: goes over when
-- nobody is closer than free seconds, and back in as soon as someone is closer than back seconds.
local EAGER = { roads = { "Dokter Sutomo", "Dr. Sutomo" }, free = 3.5, back = 2.3 }
local WEAVE = { out = { 3, 7 }, rest = { 1.5, 6 }, start = 3, stay = 1.7, tight = 0.15, over = 0.75 }
-- A driver honks when a motorbike slips past with less room than this (metres), this often
local TIGHT, TIGHT_SHARE = 0.25, 0.5
-- U-turns through the openings in the dividers (ReplicatedStorage.UTurns): the part of all vehicles that turns at each one,
-- how many metres before it they signal and move over, speed in the turn, how far they ride before they may turn again (m),
-- and the seconds to the next vehicle they want on the other side: at first, and after waiting a while
local U_TURN = { share = 0.16, from = 90, kmh = 13, again = 400, free = 3.4, pushy = 1.4, wait = 5 }
-- Stretches of the commute, there, with many more cars: from and to in km, and how many cars there are for this only.
-- share: part of them at each U-turn there, so the road stays full up to the light.
local JAMS = { { from = 3.52, to = 4.05, cars = 26, share = 0.04 } } -- Raya Serpong, from the U-turn to the light at Jalan Gading Utara
local ONE_CAR = 2.8 -- metres they leave free for the cars that come the other way
-- Nobody drives onto a crossing that is still full: metres behind the line that count, at the big crossing and elsewhere,
-- and how many slow cars there are too many (a motorbike counts for 0.4 and squeezes on for longer)
local BOX_BIG, BOX, FULL = 62, 28, 2
local BLINKERS = 12 -- turn signals that can be seen at the same time
-- Horns: how they sound is in ReplicatedStorage.Horns
local WRONG_WAY = { 12, 40 } -- seconds a rider stays on the wrong side at most; sooner when it gets crowded there
local HORN_REST = { 20, 40 } -- seconds before the same vehicle can honk again
-- Horns are kept rare everywhere, also when you cut in, block the way or crash: the share of all reasons to honk that
-- someone really honks for. Whoever lets one pass leaves the horn alone for HORN_REST as well.
local HONKS_KEPT = 0.12
local HONKS_APART = 1.2 -- seconds between honks anywhere nearby, so it never becomes one long noise
-- The big junction where everyone waiting honks as soon as it turns green, and where the crossing road honks at you
-- if you run the red: a section of the commute, and which of its lights
local HONK_SECTION, HONK_LIGHT = "Pos Pengumben", 1 -- the crossing with Jalan Panjang
local HONK_SHARE = { Motorbike = 0.18, Car = 0.1 } -- how many join in
local MOST_HORNS = 8 -- sounding at the same time

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Models = require(ReplicatedStorage:WaitForChild("VehicleModels"))
local Crash = require(ReplicatedStorage:WaitForChild("Crash"))
local Horns = require(ReplicatedStorage:WaitForChild("Horns"))
local Engines = require(ReplicatedStorage:WaitForChild("Engines"))
local Openings = require(ReplicatedStorage:WaitForChild("UTurns"))
local Crowds = require(ReplicatedStorage:WaitForChild("Crowds")) -- how crowded each stretch is
local player = Players.LocalPlayer
local M = Route.StudsPerMetre
local KMH = M / 3.6
local BRAKE = 7 * M
local NEAR, FAR, GONE = 350, 600, 700 -- studs along the road from the player
local DETAIL = 200 -- studs: closer than this a vehicle has all its parts, further away only the big ones
local SOLID = 90 -- studs: only this close can the player bump into a vehicle
-- Work that is spread over frames, because a lot of it in one frame shows as a hitch
local SPAWN_TRIES, DETAIL_CHANGES = 4, 2

local folder = Instance.new("Folder")
folder.Name = "Traffic"
folder.Parent = workspace

local paths = Route.Paths
for _, path in ipairs(paths) do
	path.along = { 0 }
	for i = 2, #path.points do
		local a, b = path.points[i - 1], path.points[i]
		path.along[i] = path.along[i - 1] + math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
	end
	path.length = path.along[#path.points]
end

local function pointAt(path, s)
	s = math.clamp(s, 0, path.length)
	local lo, hi = 1, #path.points - 1
	while lo < hi do
		local mid = math.ceil((lo + hi) / 2)
		if path.along[mid] <= s then lo = mid else hi = mid - 1 end
	end
	local a, b = path.points[lo], path.points[lo + 1]
	local len = path.along[lo + 1] - path.along[lo]
	local t = len > 0 and (s - path.along[lo]) / len or 0
	return a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t, a.hw, a.two, a.y + (b.y - a.y) * t, a.wild, a.crowd, a.eager, a.keep
end

-- Position beside the path, with the direction smoothed so vehicles do not snap round bends
-- Returns x, z, the direction (dx, dz), the height of the road and its slope
local function pose(path, s, side)
	local x, z, _, _, y = pointAt(path, s)
	local x1, z1, _, _, y1 = pointAt(path, s - 5)
	local x2, z2, _, _, y2 = pointAt(path, s + 5)
	local slope = (y2 - y1) / 10
	x1, z1 = pointAt(path, s - 9)
	x2, z2 = pointAt(path, s + 9)
	local dx, dz = x2 - x1, z2 - z1
	local n = math.max(math.sqrt(dx * dx + dz * dz), 0.001)
	dx, dz = dx / n, dz / n
	return x - dz * side, z + dx * side, dx, dz, y, slope
end

-- Closest spot on a path: distance along it, distance from it, segment. from and to limit the search.
local function project(path, x, z, from, to)
	local best, bs, at = math.huge, 0, 1
	for i = math.max(from or 1, 1), math.min(to or math.huge, #path.points - 1) do
		local a, b = path.points[i], path.points[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local len2 = dx * dx + dz * dz
		if len2 > 0 then
			local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / len2, 0, 1)
			local d = (x - a.x - dx * t) ^ 2 + (z - a.z - dz * t) ^ 2
			if d < best then best, bs, at = d, path.along[i] + math.sqrt(len2) * t, i end
		end
	end
	return bs, math.sqrt(best), at
end

-- Where people ride wild: each point of the traffic paths takes the answer of the closest point of the rides
local function markWild()
	local CELL = 200
	local cells = {}
	local function put(points, isWild)
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local n = math.max(1, math.ceil(math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2) / 50))
			for k = 0, n - 1 do
				local x, z = a.x + (b.x - a.x) * k / n, a.z + (b.z - a.z) * k / n
				local key = math.floor(x / CELL) * 100000 + math.floor(z / CELL)
				cells[key] = cells[key] or {}
				table.insert(cells[key], { x, z, isWild(i) })
			end
		end
	end
	local function named(text, words)
		for _, w in ipairs(words) do if string.find(text or "", w, 1, true) then return true end end
		return false
	end
	local sections = Route.Sections or {}
	put(Route.Points, function(i)
		local name = Route.Name
		for _, section in ipairs(sections) do if section.point <= i then name = section.name end end
		return named(name, WILD_SECTIONS)
	end, true)
	for _, ride in ipairs(Route.Rides or {}) do
		local wild = named(ride.name, WILD_RIDES)
		put(ride.points, function() return wild end)
	end
	local function wildAt(x, z)
		local best, found = math.huge, false
		for cx = -2, 2 do
			for cz = -2, 2 do
				for _, p in ipairs(cells[(math.floor(x / CELL) + cx) * 100000 + math.floor(z / CELL) + cz] or {}) do
					local d = (p[1] - x) ^ 2 + (p[2] - z) ^ 2
					if d < best then best, found = d, p[3] end
				end
			end
		end
		return found
	end
	for _, path in ipairs(paths) do
		for _, p in ipairs(path.points) do p.wild = wildAt(p.x, p.z) end
	end
	for _, path in ipairs(paths) do
		for _, stop in ipairs(path.stops) do
			local _, _, _, _, _, wild = pointAt(path, stop.s)
			stop.wild = wild
		end
	end
end
markWild()
-- Lights that only stand there: nobody on this path has to wait for them
for _, path in ipairs(paths) do
	path.shown = {}
	for i = #path.stops, 1, -1 do
		local stop = path.stops[i]
		stop.pole = stop.s -- the pole stays here when the stop line moves back
		if stop.free then table.insert(path.shown, table.remove(path.stops, i)) end
	end
end

-- How crowded it is, for each point of the traffic paths. The first path is the commute, there; the second the way back.
for index, path in ipairs(paths) do
	for i, p in ipairs(path.points) do
		p.crowd = Crowds.Other
		local s, away = project(paths[1], p.x, p.z)
		if Route.Sections and #Route.Sections > 1 and path.ride and (index <= 2 or away < 40 * M) then
			local a, b = path.points[math.max(i - 1, 1)], path.points[math.min(i + 1, #path.points)]
			local _, _, dx, dz = pose(paths[1], s, 0)
			local there = index == 1 or index ~= 2 and dx * (b.x - a.x) + dz * (b.z - a.z) > 0
			for _, stretch in ipairs(Crowds.Commute) do
				if s >= stretch.from * 1000 * M and s < stretch.to * 1000 * M then p.crowd = there and stretch.there or stretch.back end
			end
		end
	end
end

-- The streets of EAGER, found by the names along the rides
do
	local lines = {}
	local function collect(points)
		for i = 1, #points - 1 do
			for _, name in ipairs(EAGER.roads) do
				if string.find(points[i].name or "", name, 1, true) then table.insert(lines, { points = { points[i], points[i + 1] }, along = { 0 } }) end
			end
		end
	end
	collect(Route.Points)
	for _, ride in ipairs(Route.Rides or {}) do collect(ride.points) end
	for _, path in ipairs(lines[1] and paths or {}) do
		for i = 1, path.ride and #path.points - 1 or 0 do
			local a, b = path.points[i], path.points[i + 1]
			for _, line in ipairs(a.two and lines or {}) do
				local _, away = project(line, (a.x + b.x) / 2, (a.z + b.z) / 2)
				if away < 5 * M then a.eager = true break end
			end
		end
	end
end

-- Around the spots where a one-way road becomes a two-way one or the other way round, cars already keep to the left half:
-- keep is half the width of the two-way road, for points up to 45 m before it and 25 m after it
for _, path in ipairs(paths) do
	for i, p in ipairs(path.points) do
		if p.two then
			for way = -1, 1, 2 do
				local k = i + way
				while path.points[k] and not path.points[k].two and math.abs(path.along[k + (way < 0 and 1 or 0)] - path.along[i]) < (way < 0 and 45 or 25) * M do
					path.points[k].keep = math.min(path.points[k].keep or math.huge, p.hw)
					k = k + way
				end
			end
		end
	end
end

-- Where a crossing road starts or ends on a ride, vehicles change over from one path to the other
for index, path in ipairs(paths) do
	path.leave = path.leave or {}
	if path.cross then
		local function on(s) -- the ride going the same way at this spot
			local x, z, dx, dz = pose(path, s, 0)
			for i, ride in ipairs(paths) do
				if ride.ride then
					local at, away = project(ride, x, z)
					local _, _, ex, ez = pose(ride, at, 0)
					if away < 1.5 * M and dx * ex + dz * ez > 0.9 then return i, at end
				end
			end
		end
		local from, at = on(0)
		if from then
			path.fed = true
			paths[from].leave = paths[from].leave or {}
			table.insert(paths[from].leave, { index = index, s = at })
		end
		path.last = path.length - 11 * M -- the last bit already lies on the ride
		path.into, path.intoAt = on(path.last)
	end
end
-- A shortcut that runs into the start of a crossing road hands its riders over there, so they wait for the light as well
for _, path in ipairs(paths) do
	for i, cross in ipairs(path.small and paths or {}) do
		if cross.cross then
			local x, z, dx, dz = pose(cross, 1 * M, 0)
			local at, away = project(path, x, z)
			local _, _, ex, ez = pose(path, at, 0)
			if away < 1.5 * M and dx * ex + dz * ez > 0.9 then path.last, path.into, path.intoAt = at, i, 1 * M end
		end
	end
end

-- U-turns: a short one-way path through each opening, from the lane at the divider to the other road. They are not in
-- paths, because nobody appears on them; their numbers go on after those of the paths.
local turns, NONE, BUCKET = {}, {}, 100
local onPath, here = {}, {}
for i = 1, #paths do onPath[i] = {} end
local jams = {}
if #(Route.Sections or {}) > 1 then
	for _, jam in ipairs(JAMS) do table.insert(jams, { from = jam.from * 1000 * M, to = jam.to * 1000 * M, cars = jam.cars, share = jam.share }) end
end
local function jamAt(index, s)
	for _, jam in ipairs(index == 1 and jams or NONE) do if s >= jam.from and s < jam.to then return jam end end
end
-- points: x, z, y. from, side: where it leaves the road; to, exit: where it joins the other one
local function addTurn(points, from, s, side, to, at, exit, share)
	local path = { points = {}, along = { 0 }, stops = {}, shown = {}, zones = {}, leave = {}, cross = true, turn = true, fed = true }
	for i, p in ipairs(points) do
		path.points[i] = { x = p[1], z = p[2], y = p[3], hw = 1.4, two = false, wild = false, crowd = Crowds.Other }
		if i > 1 then path.along[i] = path.along[i - 1] + math.sqrt((p[1] - points[i - 1][1]) ^ 2 + (p[2] - points[i - 1][2]) ^ 2) end
	end
	path.length = path.along[#points]
	path.last, path.into, path.intoAt, path.exit = path.length - 1, to, at, exit
	table.insert(turns, path)
	local index = #paths + #turns
	onPath[index], here[index] = {}, { s = 0, away = 0, at = 1 }
	local way = { index = index, path = path, s = s, side = side, from = math.max(s - U_TURN.from * M, 1), share = share }
	local ride = paths[from]
	ride.turnsAt = ride.turnsAt or {}
	local bucket = math.floor(way.from / BUCKET)
	ride.turnsAt[bucket] = ride.turnsAt[bucket] or {}
	table.insert(ride.turnsAt[bucket], way)
	return path
end
-- The rides on both sides of a spot that go opposite ways
local function sidesOf(x, z)
	local near = {}
	for i, path in ipairs(paths) do
		if path.ride then
			-- a ride can pass here twice, there and back
			local step, s = 1, -math.huge
			while step < #path.points do
				local a = path.points[step]
				if math.abs(a.x - x) + math.abs(a.z - z) < 150 * M and path.along[step] > s + 60 * M then
					local last = step
					while last < #path.points and path.along[last] < path.along[step] + 250 * M do last = last + 1 end
					local at, away = project(path, x, z, step, last)
					if away < 16 * M and at > s + 60 * M then
						local px, pz, dx, dz, y = pose(path, at, 0)
						local _, _, hw, two = pointAt(path, at)
						if not two then table.insert(near, { index = i, s = at, away = away, dx = dx, dz = dz, y = y, hw = hw, right = (z - pz) * dx - (x - px) * dz }) end
						s = at
					end
				end
				step = step + 1
			end
		end
	end
	table.sort(near, function(a, b) return a.away < b.away end)
	for i, a in ipairs(near) do
		for k = i + 1, #near do
			local b = near[k]
			-- the opening is to the right of both, because everyone keeps left
			if a.dx * b.dx + a.dz * b.dz < -0.9 and a.right > 0 and b.right > 0 then return a, b end
		end
	end
end
local function layTurn(opening)
	local ox, oz = paths[1].points[1].x, paths[1].points[1].z
	if opening.line then
		local points = {}
		for i, p in ipairs(opening.line) do
			local x, z = ox + p[1] * M, oz + p[2] * M
			points[i] = { x, z }
		end
		local function on(p, q) -- the ride there that goes the way of the line, and the place across it
			for i, path in ipairs(paths) do
				if path.ride then
					local s, away = project(path, p[1], p[2])
					local x, z, dx, dz, y = pose(path, s, 0)
					if away < 5 * M and dx * (q[1] - p[1]) + dz * (q[2] - p[2]) > 0 then return i, s, ((p[2] - z) * dx - (p[1] - x) * dz) / M, y end
				end
			end
		end
		local n = #points
		local from, s, side, y = on(points[1], points[2])
		local to, at, exit, y2 = on(points[n], { 2 * points[n][1] - points[n - 1][1], 2 * points[n][2] - points[n - 1][2] })
		if not from or not to then return end
		for i, p in ipairs(points) do p[3] = y + (y2 - y) * (i - 1) / (n - 1) end
		addTurn(points, from, s, side, to, at - 1 * M, exit, opening.share)
		return
	end
	local a, b = sidesOf(ox + opening.x * M, oz + opening.z * M)
	if not a then return end
	local pair = {}
	for i = 1, 2 do
		local apart = (a.right + b.right) / M
		local out = a.hw - opening.inset -- the lane at the divider
		-- wide enough for a car: into the lane at the divider, or further to the kerb where the roads are close together
		local exit = math.clamp(apart - out - 8.5, 1.2 - b.hw, b.hw - opening.inset)
		local wide = apart - out - exit
		local r = math.min(wide / 2, 6)
		local shift = opening.shift -- each way keeps to its own half of the opening
		local s = a.s - (r + shift) * M
		local x, z = pose(paths[a.index], a.s, out * M)
		local points = {}
		local function put(forward, right)
			table.insert(points, { x + (a.dx * forward - a.dz * right) * M, z + (a.dz * forward + a.dx * right) * M, a.y + (b.y - a.y) * right / wide })
		end
		for k = 0, 5 do local t = k * math.pi / 10 put(r * math.sin(t) - r - shift, r - r * math.cos(t)) end
		for k = wide > 2 * r + 0.1 and 0 or 1, 5 do local t = k * math.pi / 10 put(r * math.cos(t) - r - shift, wide - r + r * math.sin(t)) end
		put(-r - shift - 4, wide)
		local last = points[#points]
		local at = project(paths[b.index], last[1], last[2], 1)
		if math.abs(at - b.s) < 60 * M then pair[i] = addTurn(points, a.index, s, out, b.index, at - 1, exit) end
		a, b = b, a
	end
	if opening.shift < 1.2 and pair[1] and pair[2] then pair[1].facing, pair[2].facing = #paths + #turns, #paths + #turns - 1 end
end

-- The lights of the junction where everyone honks
local busy
local function markBusy()
	local start
	for _, section in ipairs(Route.Sections or {}) do
		if section.name == HONK_SECTION then start = Route.Points[section.point] end
	end
	if not start then return end
	local from, count = project(paths[1], start.x, start.z), 0
	for _, stop in ipairs(paths[1].stops) do
		if stop.s > from then
			count = count + 1
			if count == HONK_LIGHT then
				local x, z = pointAt(paths[1], stop.s)
				busy = { x = x, z = z }
			end
		end
	end
	if not busy then return end
	local arms = {}
	for _, path in ipairs(paths) do
		for _, stop in ipairs(path.stops) do
			local x, z = pointAt(path, stop.s)
			if (x - busy.x) ^ 2 + (z - busy.z) ^ 2 < (60 * M) ^ 2 then
				stop.busy, path.busy = true, true
				table.insert(arms, stop)
				-- Where the road gets narrow just before the light, everyone waits before that, side by side
				local _, _, hw = pointAt(path, stop.s)
				for back = 2, 40 do
					local _, _, wide = pointAt(path, stop.s - back * M)
					if wide > hw + 0.5 then
						stop.s = stop.s - (back + 3) * M
						break
					end
				end
			end
		end
	end
	-- The middle of the crossing: a bit ahead of each line, on average
	local mx, mz = 0, 0
	for _, path in ipairs(paths) do
		for _, stop in ipairs(path.stops) do
			if stop.busy then
				local x, z = pointAt(path, stop.s + 22 * M)
				mx, mz = mx + x / #arms, mz + z / #arms
			end
		end
	end
	for _, stop in ipairs(arms) do stop.x, stop.z = mx, mz end
	-- One side after the other
	local cycle = 0
	for _, path in ipairs(paths) do
		for _, stop in ipairs(path.stops) do
			if stop.busy then
				stop.start, stop.green = cycle, path.ride and GREEN_BIG or GREEN_CROSS
				cycle = cycle + stop.green + YELLOW + ALL_RED
			end
		end
	end
	for _, stop in ipairs(arms) do stop.cycle = cycle end
	busy.arms, busy.more = arms, 0
end
markBusy()

-- The other side of the road before a light, for those who cut the queue. A zone has, for every 5 m, the places nearest
-- to and furthest from their own side where they still leave room for one car.
for index, path in ipairs(paths) do
	path.zones = {}
	for _, stop in ipairs(path.ride and path.stops or {}) do
		local x, z, _, two = pointAt(path, stop.s)
		_, _, _, two = pointAt(path, stop.s - 5 * M)
		local main = stop.busy and index == 1
		if stop.wild and (main or two) then
			local zone = { stop = stop, from = math.max(stop.s - (main and LAST_U_TURN or QUEUE_CUT) * M, 0), to = stop.s + (main and 45 or 8) * M, near = {}, far = {} }
			zone.start = zone.from
			for step = 0, math.floor((zone.to - zone.from) / (5 * M)) + 1 do
				local s = zone.from + step * 5 * M
				local dx, dz, wide
				x, z, dx, dz = pose(path, s, 0)
				_, _, wide, two = pointAt(path, s)
				if two then
					zone.near[step], zone.far[step] = 0.6, math.max(wide - ONE_CAR, 0.6)
				elseif main then
					for i, other in ipairs(paths) do
						if i ~= index and other.ride and not zone.near[step] then
							local at, away = project(other, x, z)
							local ox, oz, ex, ez = pose(other, at, 0)
							local side = ((oz - z) * dx - (ox - x) * dz) / M
							_, _, wide, two = pointAt(other, at)
							if away < 25 * M and side > -0.5 and dx * ex + dz * ez < -0.8 then
								if two then
									zone.near[step], zone.far[step] = 0.6, math.max(wide - ONE_CAR, 0.6)
								else
									zone.near[step] = side - wide + 1.2
									zone.far[step] = math.max(side + wide - ONE_CAR, zone.near[step])
								end
							end
						end
					end
				end
			end
			-- they get over through the opening of the last U-turn, not through the divider
			for _, o in ipairs(main and not two and Openings or NONE) do
				if o.x then
					local s, away = project(path, path.points[1].x + o.x * M, path.points[1].z + o.z * M)
					if away < 12 * M and s > zone.from - 25 * M and s < stop.s - 60 * M and (not zone.open or s < zone.middle) then
						local _, _, wide = pointAt(path, s)
						zone.middle, zone.edge = s, wide - o.inset
						zone.open, zone.shut = s - (o.gap / 2 - 1) * M, s + (o.gap / 2 - 5) * M
						zone.from = s - 40 * M
					end
				end
			end
			table.insert(path.zones, zone)
		end
	end
end
-- Sideways place of someone who cuts the queue, or nil where there is no other side
local function cutSide(v, s)
	local zone = v.zone
	if zone.open and v.side and v.side < zone.edge + 0.3 then
		if s < zone.open then return zone.edge end
		if s > zone.shut then return end -- too late
	elseif zone.open and not v.side and s < zone.shut then -- it appears here, still on its own side
		return zone.edge
	end
	local step = math.floor((s - zone.start) / (5 * M) + 0.5)
	local near = zone.near[step]
	return near and s <= zone.to and near + (zone.far[step] - near) * v.cutAt
end

-- Traffic lights -----------------------------------------------------------
local HALF = GREEN + YELLOW + ALL_RED
for _, path in ipairs(paths) do
	for _, list in ipairs({ path.stops, path.shown }) do
		for _, stop in ipairs(list) do
			if not stop.cycle then stop.start, stop.green, stop.cycle = stop.phase * HALF, GREEN, 2 * HALF end
		end
	end
end
local function lightColor(stop, now)
	local t = (now - stop.start) % stop.cycle
	if t < stop.green then return "Green" elseif t < stop.green + YELLOW then return "Yellow" end
	return "Red"
end
local function block(name, size, color, parent, class)
	local p = Instance.new(class or "Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
	return p
end
local LIT = { Red = Color3.fromRGB(255, 50, 40), Yellow = Color3.fromRGB(255, 200, 40), Green = Color3.fromRGB(60, 230, 90) }
local DARK = Color3.fromRGB(45, 45, 45)
local lights = {}
local clock = 0 -- seconds since the start, for the lights
-- The pole stands left of the road, or where the map says (stop.at, metres to the right of the path). With stop.arm the
-- lamps hang over the middle of the lanes. Junctions that were looked up list all their poles (stop.poles): each with its
-- own place, metres past the stop line, and a low pole or how far its arm reaches to the right. They change together.
local function lightAt(path, stop)
	local function pole(s, at, reach, low)
		local x, z, dx, dz, y = pose(path, s, at * M)
		local face = CFrame.new(x, y, z) * CFrame.Angles(0, math.atan2(-dx, -dz), 0)
		local gray = Color3.fromRGB(70, 70, 74)
		local head = face
		if reach then
			block("Pole", Vector3.new(0.7, 22, 0.7), gray, folder).CFrame = face * CFrame.new(0, 11, 0)
			block("Arm", Vector3.new(math.abs(reach) * M, 0.4, 0.4), gray, folder).CFrame = face * CFrame.new(reach * M / 2, 21.6, 0)
			head = face * CFrame.new(reach * M, 3, 0) -- 4.8 m free below the lamps
		else
			local high = low and 7.5 or 15
			block("Pole", Vector3.new(0.6, high, 0.6), gray, folder).CFrame = face * CFrame.new(0, high / 2, 0)
			if low then head = face * CFrame.new(0, -7.5, 0) end
		end
		block("Head", Vector3.new(2, 5.4, 1), Color3.fromRGB(25, 25, 28), folder).CFrame = head * CFrame.new(0, 17, 0)
		local lamps = {}
		for i, name in ipairs({ "Red", "Yellow", "Green" }) do
			local lamp = block(name, Vector3.new(1.3, 1.3, 0.3), DARK, folder)
			lamp.CFrame = head * CFrame.new(0, 20.4 - i * 1.7, 0.6)
			lamps[name] = lamp
		end
		table.insert(lights, { stop = stop, lamps = lamps })
	end
	if stop.poles then
		for _, p in ipairs(stop.poles) do pole(stop.pole + p.ahead * M, p.at, p.reach, p.low) end
		return
	end
	local _, _, hw, two = pointAt(path, stop.pole)
	local at = stop.at or -(hw + 1.7)
	pole(stop.at and stop.pole or stop.s, at, stop.arm and (two and -hw / 2 or 0) - at or nil)
end
for _, path in ipairs(paths) do
	for _, stop in ipairs(path.shown) do lightAt(path, stop) end
	for _, stop in ipairs(path.stops) do
		lightAt(path, stop)
		local _, _, hw, two = pointAt(path, stop.s)
		local lx, lz, dx, dz, y, slope = pose(path, stop.s, 0)
		block("Stop line", Vector3.new((two and hw or 2 * hw) * M, 0.05, 1.4), Color3.fromRGB(240, 240, 240), folder).CFrame =
			CFrame.new(lx, y + 0.37, lz) * CFrame.Angles(0, math.atan2(-dx, -dz), 0) * CFrame.Angles(math.atan(slope), 0, 0) * CFrame.new(two and -hw * M / 2 or 0, 0, 0)
	end
end

-- Vehicles -----------------------------------------------------------------
local function between(range) return range[1] + math.random() * (range[2] - range[1]) end
local function draw(weights) -- a random key, by weight; sorted so that a seed always gives the same
	local keys, total = {}, 0
	for k, w in pairs(weights) do
		table.insert(keys, k)
		total = total + w
	end
	table.sort(keys)
	local r = math.random() * total
	for _, k in ipairs(keys) do
		r = r - weights[k]
		if r <= 0 then return k end
	end
	return keys[#keys]
end

local vehicles = {}
-- Adds the parts of a model to a vehicle. Small parts are left out and only big ones cast a shadow, to stay light.
local function dress(v, model, shift)
	local paint = model.Paints[math.random(#model.Paints)]
	local PARKED = v.parked
	for _, d in ipairs(model.Parts) do
		if not d.Fine then
			local c = d.Slot and paint[d.Slot] or { d.r, d.g, d.b }
			local p = block(d.Name, Vector3.new(d.sx, d.sy, d.sz), Color3.fromRGB(c[1], c[2], c[3]), folder, d.Shape == "Wedge" and "WedgePart" or "Part")
			if d.Shape == "Ball" or d.Shape == "Cylinder" then p.Shape = Enum.PartType[d.Shape] end
			if d.Material then p.Material = Enum.Material[d.Material] end
			p.Transparency = d.Transparency or 0
			p.CastShadow = d.Core == true
			p.CFrame = PARKED
			local at = CFrame.new(d.x, d.y + (shift or 0), d.z) * CFrame.Angles(math.rad(d.rx), math.rad(d.ry), math.rad(d.rz))
			table.insert(d.Core and v.big or v.small, p)
			table.insert(d.Core and v.bigAt or v.smallAt, at)
		end
	end
end
local function newVehicle(kind, rider)
	local v = { kind = kind, big = {}, bigAt = {}, small = {}, smallAt = {}, active = false }
	v.parked = CFrame.new(#vehicles * 40, 2000, 0) -- out of sight, each in a place of its own
	local bike = kind == "Motorbike"
	v.type = draw(bike and BIKE_TYPES or CAR_TYPES)
	local model = Models[v.type]
	v.width, v.long = model.Width / M, model.Length / M
	dress(v, model)
	if bike then
		v.rider, v.habit = rider, RIDERS[rider]
		v.people = { big = #v.big, small = #v.small } -- the parts after these are people, who fall off in a crash
		dress(v, Models.Riders[v.rider == "Ojol" and math.random() < 0.45 and "OjolBand" or v.rider])
		if v.rider == "Ojol" then
			local r = math.random()
			if r < 0.35 then dress(v, Models.Riders.Passenger) elseif r < 0.6 then dress(v, Models.Riders.Box) end
		end
	else
		v.habit = DRIVER
	end
	-- One plain hidden box is all the player can bump into. Its flat sides start low, so a wheel cannot climb it.
	local tall = (bike and 1.6 or model.Height / M) - 0.1
	local solid = block("Solid", Vector3.new(bike and 0.6 or v.width, tall, v.long * (bike and 0.85 or 1)) * M, Color3.fromRGB(0, 0, 0), folder)
	solid.Transparency = 1
	solid.CastShadow = false
	solid.CFrame = v.parked
	solid.CanCollide = true
	v.solid = solid
	v.solidAt = CFrame.new(0, (tall / 2 + 0.1) * M, 0)
	v.horn = Horns[v.type] and v.type or kind
	v.rest = 0
	v.phase = math.random() * 100
	v.rank = (#vehicles * 0.618) % 1 -- on a quiet road only those with a low number come out
	table.insert(vehicles, v)
end
for _ = 1, CARS do newVehicle("Car") end
for _ = 1, jams[1] and jams[1].cars or 0 do -- only for the stretches of JAMS; the same cars serve all of them
	newVehicle("Car")
	vehicles[#vehicles].extra = true
end
local ojol = math.floor(MOTORBIKES * RIDERS.Ojol.share + 0.5)
local reckless = math.floor(MOTORBIKES * RIDERS.Reckless.share + 0.5)
for i = 1, MOTORBIKES do newVehicle("Motorbike", i <= ojol and "Ojol" or i <= ojol + reckless and "Reckless" or "Normal") end

-- Sideways position in metres from the middle of the path; negative is left, the side Indonesia rides on.
-- place runs from 0, the kerb, to 1, the middle line or the far side of a one-way road.
-- On a two-way road two rows of cars fit side by side in 4.7 m, tighter than elsewhere
local function lanes(hw, two) return math.max(1, math.floor(two and hw / 2.35 or 2 * hw / 2.75)) end
-- The half width and kind of road a car goes by; see keep
local function roadFor(v, hw, two, keep)
	if keep and v.kind == "Car" and not two then return math.min(hw, keep), true end
	return hw, two
end
local function sideFor(v, hw, two, place)
	place = place or v.place
	if v.manner == "sidewalk" then return -(hw + 1.1) end
	-- Keeps to the kerb on the wrong side of the road; only those who ride the right way take the sidewalk, on their left
	if v.manner == "lawan arah" then return -(hw - 0.4) end
	if v.manner == "cutting" then
		local side = cutSide(v, v.s)
		if side then return side end
	end
	if v.kind == "Car" then
		local n = lanes(hw, two)
		if n == 1 then return two and -(hw / 2 + 0.2) or 0 end
		local lane = math.min(math.floor(place * n), n - 1)
		return -hw + (lane + 0.5) * (two and hw or 2 * hw) / n
	end
	local left, right = -(hw - 0.45), two and -0.45 or hw - 0.8 -- not too close to the divider
	return left + (right - left) * place
end

-- Whether this one goes to the other side of the road here, to get past the queue
local function cutQueue(v, zone, s)
	if v.cutDice >= v.habit.cuts * (lightColor(zone.stop, clock) == "Green" and 1 or 2.5) then return end
	v.zone = zone
	if cutSide(v, s) then v.manner, v.lane = "cutting", nil end
end
local nearJam -- the stretch of JAMS you are on or close to
local nearBusy = false -- more vehicles on the crossing road there
local function spawnVehicle(v, here, filling)
	-- A direction of a ride, or a crossing road or shortcut, close to the player
	local main, close = {}, {}
	for i, path in ipairs(paths) do
		if not path.fed and here[i].away < (path.ride and 300 or path.busy and 1400 or 700) and (v.kind == "Motorbike" or not path.small) then table.insert(path.ride and main or close, i) end
	end
	local jam = v.kind == "Car" and nearJam or nil
	local from = #main > 0 and (#close == 0 or math.random() < (nearBusy and 0.7 or 0.85)) and main or close
	if #from == 0 then return end
	local index = from[math.random(#from)]
	if jam and (v.extra or math.random() < 0.5) then index = 1 else jam = nil end
	local path, me = paths[index], here[index]
	local s
	v.manner, v.dir = "normal", 1
	if path.cross then
		s = 0
		-- further on when you are too far away to see it appear, so the road is not empty when you get there
		local further = math.random() * path.length * 0.7
		local x, z = pointAt(path, further)
		if (x - me.x) ^ 2 + (z - me.z) ^ 2 > NEAR ^ 2 then s = further end
	else
		local gap = (filling and 70 or NEAR) + math.random() * (FAR - (filling and 70 or NEAR))
		s = me.s + (math.random() < 0.65 and gap or -gap)
	end
	if s < 0 or s > path.length or jam and (s < jam.from or s > jam.to) then return end
	local _, _, hw, two, _, wild, crowd, _, keep = pointAt(path, s)
	hw, two = roadFor(v, hw, two, keep)
	if not jam and v.rank > Crowds.Share[crowd] then return end
	if v.kind == "Motorbike" and wild and not path.cross and not path.small then
		local m = math.random()
		local wrong = v.habit.wrongWay * Crowds.WrongWay[crowd] -- they stay away from crowded roads
		if m < wrong then v.manner, v.dir = "lawan arah", -1
		elseif m < wrong + v.habit.sidewalk then v.manner = "sidewalk" end
	end
	-- Motorbikes mostly keep to the kerb, the reckless ones to the middle
	v.place = math.random()
	if v.kind == "Motorbike" and math.random() < (v.rider == "Reckless" and 0.2 or 0.65) then v.place = v.place * 0.3 end
	v.home = v.place
	v.cutDice, v.cutAt = math.random(), math.random()
	v.side = nil
	if v.manner == "normal" then
		for _, zone in ipairs(path.zones) do
			if s > zone.from and s < zone.stop.s then cutQueue(v, zone, s) end
		end
	end
	v.s = s
	v.runsRed = v.manner == "sidewalk" or math.random() < v.habit.runsRed
	v.side = sideFor(v, hw, two)
	v.goal = v.side
	for _, o in ipairs(vehicles) do
		if o.active and o.path == path and math.abs(o.s - s) < 9 * M and math.abs(o.side - v.side) < (o.width + v.width) / 2 + 0.1 then return end
	end
	v.path, v.index, v.s = path, index, s
	Crash.mend(v)
	v.want = between(math.random() < (v.habit.fast or 0) and v.habit.fastKmh or v.habit.kmh) * KMH
	v.past = math.random() < v.habit.past and 1 + math.random() * 4 or 0 -- metres past the stop line where they wait
	v.sneaks, v.signals = math.random() < v.habit.sneaks, math.random() < v.habit.signals
	v.over, v.inch, v.blocked, v.through, v.lane, v.signal, v.startled = 0, 0, 0, nil, nil, 0, 0
	v.pushed, v.turning, v.signalLeft, v.swerve, v.annoyed, v.back, v.waited = false, 0, nil, nil, 0, false, 0
	v.wrongLeft, v.crossing = between(WRONG_WAY), false
	v.around, v.stopped, v.hindered, v.slide, v.tight, v.away = nil, 0, 0, 1, nil, 0
	v.keepLeft, v.keepRight = -math.huge, math.huge
	v.uturn, v.turnWait, v.rested = nil, 0, math.huge
	v.weaves, v.weave, v.weaveRest = math.random() < v.habit.weaves, nil, between(WEAVE.rest)
	if v.manner == "sidewalk" or v.manner == "lawan arah" then v.want = math.min(v.want * 0.5, 22 * KMH) elseif path.small then v.want = v.want * 0.6 end
	v.speed, v.stuck, v.held, v.waiting, v.active = v.want * 0.7, 0, 0, false, true
	v.bend, v.think, v.lean, v.flip, v.yaw, v.x = math.huge, math.random() * 0.4, 0, 0, nil, nil
	v.nextMood, v.moodEnds, v.mood = 8 + math.random() * 40, 0, 1
end

-- How a driver feels like driving right now, as a factor on the speed they like. Nobody holds one speed: it drifts
-- slowly, and now and then someone eases off for a few seconds (looking for an address, a phone), an angkot stops
-- for passengers, or a reckless rider opens the throttle.
local function mood(v, dt)
	v.phase = v.phase + dt
	v.nextMood = v.nextMood - dt
	if v.nextMood < 0 then
		v.nextMood = 25 + math.random() * 45
		v.moodEnds = 3 + math.random() * 4
		v.mood = v.rider == "Reckless" and 1.25 or v.type == "Angkot" and 0 or 0.45 + math.random() * 0.25
	end
	if v.moodEnds > 0 then v.moodEnds = v.moodEnds - dt else v.mood = 1 end
	return v.mood * (1 + 0.11 * math.sin(v.phase / 1.9) + 0.09 * math.sin(v.phase / 0.77 + 2))
end

-- Free road ahead of a vehicle if it rode at this sideways position, in studs, and the speed of whoever ends it.
-- Someone right beside counts as no room at all.
local function roomAt(v, side, others, me, mySpeed)
	local room, theirs = 60 * M, v.speed
	local function see(s, at, width, long, speed)
		if math.abs(at - side) < (width + v.width) / 2 + 0.05 then
			local gap = (s - v.s) * v.dir
			local reach = (long + v.long) / 2 * M
			if math.abs(gap) < reach + 0.5 * M then
				room, theirs = 0, 0
			elseif gap > 0 and gap - reach < room then
				room, theirs = gap - reach, speed
			end
		end
	end
	for _, o in ipairs(others) do
		if o ~= v then
			see(o.s, o.side, o.width, o.long, o.dir == v.dir and o.speed or 0)
			if math.abs(o.goal - o.side) > 0.3 then see(o.s, o.goal, o.width, o.long, o.dir == v.dir and o.speed or 0) end
		end
	end
	if me.side then see(me.s, me.side, me.width, me.long, mySpeed) end
	return room, theirs
end

-- Moves over to another place on the road, after signalling for a moment if this driver does that
local function change(v, place, side)
	v.held = 0
	if v.signals and math.abs(side - v.side) > 0.8 then
		v.lane, v.laneSide, v.laneIn, v.signal = place, side, v.kind == "Car" and 1.1 + math.random() * 0.6 or 0.6, side > v.side and 1 or -1
	else
		v.place = place
	end
end
-- Goes round a slow vehicle: another lane for a car, any gap wide enough for a motorbike (lane splitting)
local function chooseGap(v, hw, two, others, me, mySpeed)
	if v.manner ~= "normal" or v.lane then return end
	local tries
	if v.kind == "Car" then
		local n = lanes(hw, two)
		if n == 1 then return end
		tries = {}
		for lane = 0, n - 1 do table.insert(tries, (lane + 0.5) / n) end
	else
		tries = { 0, 0.17, 0.33, 0.5, 0.67, 0.83, 1 }
		if v.habit.squeeze then -- right along those ahead, on either side
			local left, right = sideFor(v, hw, two, 0), sideFor(v, hw, two, 1)
			for _, o in ipairs(others) do
				local gap = (o.s - v.s) * v.dir
				if o ~= v and o.active and gap > 0 and gap < 18 * M and right > left then
					for way = -1, 1, 2 do
						local place = (o.side + way * ((o.width + v.width) / 2 + v.habit.squeeze) - left) / (right - left)
						if place > 0 and place < 1 then table.insert(tries, place) end
					end
				end
			end
		end
	end
	local now = sideFor(v, hw, two)
	local room, theirs = roomAt(v, now, others, me, mySpeed)
	if room < math.max(v.speed * 1.6, 7 * M) and theirs < v.want * 0.8 then
		if v.held < v.habit.patience then return end
		local best, bestScore = nil, room + theirs + 4 * M
		for _, place in ipairs(tries) do
			local side = sideFor(v, hw, two, place)
			local r, t = roomAt(v, side, others, me, mySpeed)
			local score = r + t - math.abs(side - v.side) * M
			if r > 1.5 * M and score > bestScore then best, bestScore = place, score end
		end
		if best then change(v, best, sideFor(v, hw, two, best)) end
	elseif v.place ~= v.home and roomAt(v, sideFor(v, hw, two, v.home), others, me, mySpeed) > 25 * M then
		change(v, v.home, sideFor(v, hw, two, v.home))
	end
end

-- How large the player is, in metres: a motorbike with its rider, or the bus they drive
local you = { width = 0.8, long = 2 }
-- Seconds until v would meet someone who comes the other way at this sideways place, or anywhere on the road if side is nil
local function oncoming(v, side, pos, velocity)
	local soonest = math.huge
	local function see(x, z, vx, vz, width, long)
		local f = (x - v.x) * v.dx + (z - v.z) * v.dz
		if f < 0 or f > 90 * M then return end
		local toward = -(vx * v.dx + vz * v.dz)
		local at = ((z - v.z) * v.dx - (x - v.x) * v.dz) / M + v.side
		if toward > -0.5 * M and math.abs(at - (side or at)) < (width + v.width) / 2 + 0.2 then
			soonest = math.min(soonest, math.max(f - (2 + (long or 2) / 2) * M, 0) / math.max(toward + v.speed, 4 * M))
		end
	end
	for _, o in ipairs(vehicles) do
		if o.active and o.x and o.path ~= v.path and (o.dx * v.dx + o.dz * v.dz) * o.dir < -0.5 then see(o.x, o.z, o.dx * o.dir * o.speed, o.dz * o.dir * o.speed, o.width) end
	end
	see(pos.X, pos.Z, velocity.X, velocity.Z, you.width, you.long)
	return soonest
end
-- Lawan arah as most do it: stuck behind a queue, over the middle line, past a few, and back in
local function weave(v, hw, two, others, pos, velocity, eager)
	local ahead, light = false, false -- someone to pass, and a red light close by
	for _, o in ipairs(others) do
		local gap = o.s - v.s
		if o ~= v and o.active and o.dir == 1 and gap > 0 and gap < 22 * M and o.speed < v.want * 0.8 then ahead = true break end
	end
	for _, stop in ipairs(v.path.stops) do
		local gap = stop.s - v.s
		if gap > 0 and gap < 22 * M then light = true end
	end
	local _, _, _, still = pointAt(v.path, v.s + 25 * M)
	local can = two and still and (eager or v.weaves and ahead) and not light and v.manner == "normal" and not v.swerve and not v.crossing
	local time = can and oncoming(v, not eager and WEAVE.over or nil, pos, velocity) or 0
	if v.weave then
		if not can or v.weaveLeft < 0 or time < (eager and EAGER.back or v.nerve * 0.55) then
			v.weave, v.weaveRest, v.place, v.lane = nil, between(WEAVE.rest), 0.9 + math.random() * 0.1, nil -- back in, between the cars and the middle line
		end
	elseif can and (eager or v.weaveRest < 0 and v.held > 0.6) then
		v.nerve = math.random() < WEAVE.tight and WEAVE.stay or WEAVE.start
		local over = eager and math.max(hw * (0.3 + 0.3 * v.rank), WEAVE.over) or WEAVE.over
		if time > (eager and EAGER.free or v.nerve) and roomAt(v, over, others, {}, 0) > 6 * M then
			v.weave, v.weaveLeft, v.weaveTo, v.lane = true, eager and math.huge or between(WEAVE.out), over, nil
			v.dips = (v.dips or 0) + 1
		end
	end
end

-- Wrecks, loose parts and people on the road after a crash (Crash.obstacles): which sideways place leads past them.
-- Returns that place, how far the first one in the way is (m), and how far it still has to move over to be clear of it;
-- without a place when there is no room, and nothing at all when nothing is in the way.
local hurdles = Crash.obstacles or {}
local found = {}
local function wayRound(v, hw, two, others, pos, velocity)
	local count, first = 0, math.huge
	for _, o in ipairs(hurdles) do
		local x, z = (o.x - v.x) / M, (o.z - v.z) / M
		local f = (x * v.dx + z * v.dz) * v.dir
		if f > -8 and f < 45 and math.abs(o.y - v.y) < 4 * M then
			local a, along = z * v.dx - x * v.dz, math.min(math.abs(o.dx * v.dx + o.dz * v.dz), 1)
			local across = math.sqrt(1 - along * along)
			local long, wide = (o.long * along + o.width * across) / 2, (o.long * across + o.width * along) / 2
			if o.what == "person" or o.what == "ambulance" then long, wide = long + 0.4, wide + 0.25 end -- they move
			if f + long > -v.long / 2 and math.abs(a) < 2 * hw + 4 then
				count = count + 1
				local h = found[count] or {}
				found[count] = h
				h.near, h.left, h.right = f - long - v.long / 2, v.side + a - wide, v.side + a + wide
				-- also what came to lie or stepped in right at its nose: then it stands until that is gone
				if (h.near > -0.5 or f > v.long * 0.2) and h.left < v.side + v.width / 2 + 0.15 and h.right > v.side - v.width / 2 - 0.15 then first = math.min(first, h.near) end
			end
		end
	end
	v.keepLeft, v.keepRight = -math.huge, math.huge -- not sideways into what is right beside
	if count == 0 then return nil end
	local beside = false
	for i = 1, count do
		local h = found[i]
		if h.near < 0.4 then
			beside = true
			if h.left + h.right > 2 * v.side then v.keepRight = math.min(v.keepRight, h.left - v.width / 2 - 0.05) else v.keepLeft = math.max(v.keepLeft, h.right + v.width / 2 + 0.05) end
		end
	end
	local reach = math.min(first, 30) + 9 -- has to be clear of all of them up to here
	local low = v.width / 2 - hw - (v.kind == "Motorbike" and 1 or 0.4)
	local high = two and v.kind == "Car" and -v.width / 2 or hw - v.width / 2 - (two and 0 or 0.3)
	local best, least
	local function try(side)
		if side < low or side > high then return end
		for i = 1, count do
			local h = found[i]
			if h.near < reach and h.left < side + v.width / 2 + 0.2 and h.right > side - v.width / 2 - 0.2 then return end
		end
		local cost = math.abs(side - v.side) + (v.around and math.abs(side - v.around) or 0)
		if two and side + v.width / 2 > 0.2 and not (beside and v.around and math.abs(side - v.side) < 0.6) then
			if oncoming(v, side, pos, velocity) < (v.stopped > 3 and 1 or 2.5) then return end -- after a while they take their turn
			cost = cost + 2
		end
		if roomAt(v, side, others, {}, 0) <= 0 then cost = cost + 2.5 end
		if not least or cost < least then best, least = side, cost end
	end
	try(v.side)
	if first < math.huge or v.around then
		for i = 1, count do
			try(found[i].left - v.width / 2 - 0.35)
			try(found[i].right + v.width / 2 + 0.35)
		end
	end
	local move = 0
	if best then
		for i = 1, count do
			local h = found[i]
			if h.near < first + 1 and h.near > -v.long then
				if best > v.side then move = math.max(move, h.right + 0.1 - (v.side - v.width / 2)) else move = math.max(move, v.side + v.width / 2 - h.left + 0.1) end
			end
		end
	end
	return best, first, math.min(move, best and math.abs(best - v.side) or 0)
end

-- Fastest comfortable speed for the bend ahead
local function bendSpeed(v, dx, dz)
	local look = math.max(v.speed * 1.1, 6 * M)
	local _, _, x2, z2 = pose(v.path, math.clamp(v.s + look * v.dir, 0, v.path.length), 0)
	local turn = math.acos(math.clamp(dx * x2 + dz * z2, -1, 1))
	-- Signals before a sharp turn
	local _, _, x3, z3 = pose(v.path, math.clamp(v.s + 28 * M * v.dir, 0, v.path.length), 0)
	v.turning = v.signals and dx * x3 + dz * z3 < 0.75 and (dx * z3 - dz * x3 > 0 and 1 or -1) * v.dir or 0
	if turn < 0.12 then return math.huge end
	return math.max(math.sqrt((v.rider == "Reckless" and 4.5 or 2.6) * M * look / turn), 9 * KMH)
end

-- Honking: pressed by a driver who is about to hit something in front, unless they honked a moment ago
local quiet = 0
local loud, sounding = 0, 0 -- horns sounding in the last frame, and so far in this one
-- Whether this one keeps quiet this time
local function holdsBack(v)
	if math.random() < HONKS_KEPT then return false end
	v.rest = between(HORN_REST)
	return true
end
local function honk(v, away, atPlayer)
	if v.rest > 0 or v.blast or away > Horns.Reach or (quiet > 0 and not (atPlayer and quiet < HONKS_APART - 0.3)) then return end
	if holdsBack(v) then return end
	quiet = HONKS_APART
	v.rest = between(HORN_REST)
	v.blast, v.blasts, v.blastLeft = 0, Horns[v.horn].blasts, 0.1 + math.random() * 0.2 -- the time to react
	v.honks = (v.honks or 0) + 1
end
-- Honking away, for the junction: short and long, and everyone in their own rhythm
local SPAM = {
	{ 0.1, 0.07, 0.1, 0.07, 0.1, 0.07, 0.3 },
	{ 0.12, 0.1, 0.12, 0.5, 0.12, 0.1, 0.12 },
	{ 0.5, 0.15, 0.8 },
	{ 0.15, 0.1, 0.15, 0.1, 0.6 },
	{ 0.25, 0.3, 0.25, 0.3, 0.25, 0.3, 0.4 },
	{ 0.08, 0.06, 0.08, 0.06, 0.08, 0.06, 0.08, 0.4, 0.5 },
}
local function spam(v, within)
	if v.blast or math.random() > HONK_SHARE[v.kind] then return end
	v.rest = between(HORN_REST)
	v.blast, v.blasts, v.blastLeft = 0, SPAM[math.random(#SPAM)], math.random() * within
	v.spams = (v.spams or 0) + 1
end
local function soundHorn(v, dt)
	v.rest = v.rest - dt
	if not v.blast then return end
	v.blastLeft = v.blastLeft - dt
	if v.blastLeft <= 0 then
		if not v.speaker then
			local jitter = 0.99 + math.random() * 0.02
			v.speaker = Horns.voices(v.horn)
			for _, voice in ipairs(v.speaker) do
				voice.PlaybackSpeed = voice.PlaybackSpeed * jitter
				voice.Parent = v.big[1]
			end
		end
		v.blast = v.blast + 1
		local length = v.blasts[v.blast]
		local on = length ~= nil and v.blast % 2 == 1 and math.max(loud, sounding) < MOST_HORNS
		if v.speaker[1].Playing ~= on then
			for _, voice in ipairs(v.speaker) do voice.Playing = on end
		end
		if length then v.blastLeft = length else v.blast = nil end
	end
	if v.speaker and v.speaker[1].Playing then sounding = sounding + 1 end
end
-- After a crash some of those close by honk long and angrily
Crash.traffic(vehicles, function(v)
	if v.blast or v.rest > 0 or holdsBack(v) then return end
	v.rest = between(HORN_REST)
	v.blast, v.blasts, v.blastLeft = 0, SPAM[math.random(#SPAM)], 0.3 + math.random() * 0.5
end, pose, pointAt)
-- Would v hit this if nobody braked hard? gap in studs to it, closing speed, sideways distance now and how fast that
-- changes (studs), and how far apart the two have to pass
local function nearMiss(gap, closing, aside, drift, room)
	if closing < 4 * M or gap < 0 then return false end
	local time = gap / closing
	return time < 1.5 and closing * closing / (2 * math.max(gap, 1)) > 4.5 * M and math.abs(aside + drift * time) < room
end

-- Turn signals: a few orange lights that go to whichever vehicles near you are signalling
local blinkers = {}
for i = 1, BLINKERS do
	local p = block("Turn signal", Vector3.new(0.45, 0.45, 1), Color3.fromRGB(255, 150, 20), folder)
	p.Material = Enum.Material.Neon
	p.CastShadow = false
	p.CFrame = CFrame.new(i * 5, 2100, 0)
	blinkers[i] = { part = p, home = p.CFrame, away = true }
end

-- Riders who wait past the line or use the wrong side: everyone else has to look out for them
local inTheWay, wayCount = {}, 0
-- Is anyone from another road about to come past here?
local function clear(v)
	for _, o in ipairs(vehicles) do
		if o.active and o.x and o.path ~= v.path and o.speed > 1.5 * M then
			local x, z = v.x + v.dx * 5 * M - o.x, v.z + v.dz * 5 * M - o.z
			local forward = (x * o.dx + z * o.dz) * o.dir
			if forward > -4 * M and forward < o.speed * 3 + 4 * M and math.abs(z * o.dx - x * o.dz) < 6 * M then return false end
		end
	end
	return true
end

-- Is there room to make this U-turn now: in the opening, and on the other side?
local function turnFree(v, way)
	for _, o in ipairs(onPath[way.index]) do if o.active and o.s < 9 * M then return false end end
	local turn = way.path
	if turn.facing and onPath[turn.facing][1] then return false end -- no room for two
	local pushing = v.turnWait > U_TURN.wait
	local seconds, least = pushing and U_TURN.pushy or U_TURN.free, (pushing and 2 or 5) * M
	local function inWay(s, side, speed, long)
		local gap = turn.intoAt - s
		return side > turn.exit - 2.2 and gap > -(long / 2 + v.long) * M and gap - long / 2 * M < math.max(speed, 0) * seconds + least
	end
	for _, o in ipairs(onPath[turn.into]) do
		if o ~= v and o.active and inWay(o.s, o.side, o.speed, o.long) then return false end
	end
	local me = here[turn.into]
	return not (me.side and inWay(me.s, me.side, me.speed or 0, me.long))
end

-- In a bus or a train the traffic cannot push the player about, and it makes way for the bus.
local function passenger() return player:GetAttribute("OnBus") or player:GetAttribute("OnTrain") or false end
local function setSolid()
	local solid = not passenger()
	for _, v in ipairs(vehicles) do v.solid.CanCollide = solid end
end
player:GetAttributeChangedSignal("OnBus"):Connect(setSolid)
player:GetAttributeChangedSignal("OnTrain"):Connect(setSolid)

local first = true
-- A rider on the wrong side goes back to the proper lane, if it is open: no divider in between and no one just there.
-- Returns the path, how far along it, and the place across it.
local function properLane(v)
	for i, path in ipairs(paths) do
		if i ~= v.index and path.ride then
			local s, away = project(path, v.x, v.z)
			local x, z, dx, dz = pose(path, s, 0)
			if away < 25 * M and (dx * v.dx + dz * v.dz) * v.dir > 0.9 and s > 15 * M and s < path.length - 40 * M then
				local side = ((v.z - z) * dx - (v.x - x) * dz) / M
				local _, _, hw = pointAt(path, s)
				for _, o in ipairs(onPath[i]) do
					local gap = o.s - s
					if o.active and gap > -math.max(o.speed * 1.5, 6 * M) and gap < 12 * M then return end
				end
				-- looks across where it starts and where it will arrive
				for k = 0, 2 do
					local ax, az, _, _, y = pose(path, s + k * 6 * M, side * M)
					local bx, bz = pose(path, s + k * 6 * M, (0.6 - hw) * M)
					if workspace:Raycast(Vector3.new(ax, y + 0.2 * M, az), Vector3.new(bx - ax, 0, bz - az)) then return end
				end
				return i, s, side
			end
		end
	end
end
local lastWay = 0
local angry, angryPhase = -100, 0 -- when you last ran the red at the big junction, and which light
local turn, frame, laid = 0, 0, 0
local parts, frames = {}, {}
local soundEngines = Engines.traffic()
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	clock = clock + dt
	frame = frame + 1
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local pos = hrp.Position
	local velocity = hrp.AssemblyLinearVelocity or Vector3.new(0, 0, 0)
	-- In the bus the player sits at the front: everyone looks at the whole bus instead
	local seat = character:FindFirstChild("Humanoid") and character.Humanoid.SeatPart
	local bus = seat and seat.Parent and seat.Parent:FindFirstChild("Body")
	local busX, busZ = 0, 0 -- the way it faces
	if bus then
		pos = bus.Position
		local look = bus.CFrame.LookVector
		local flat = math.max(math.sqrt(look.X ^ 2 + look.Z ^ 2), 0.001)
		busX, busZ = look.X / flat, look.Z / flat
	end
	you.width, you.long = bus and 2.6 or 0.8, bus and 12 or 2
	-- Half its length and half its width as seen along a road in direction (dx, dz), in metres
	local function extent(dx, dz)
		if not bus then return 1, 0.5 end
		local along = math.min(math.abs(busX * dx + busZ * dz), 1)
		local crooked = math.sqrt(1 - along * along)
		return 6.1 * along + 1.3 * crooked, 1.3 * along + 6.1 * crooked
	end

	if busy and here[1] and here[1].s then
		for i, path in ipairs(paths) do
			for _, stop in ipairs(path.ride and path.stops or {}) do
				local t = stop.busy and (clock - stop.start) % stop.cycle
				if t and t < 2 then busy.more = 0 end
				local me = here[i]
				local gap = me and me.away < 12 * M and (stop.s - me.s) / M or -1
				if t and t < stop.green and t > stop.green - 0.3 and gap > -4 and gap < GREEN_FROM and busy.more < GREEN_MORE
					and (me.speed or 0) > -1 * M then
					busy.more = busy.more + dt
					for _, arm in ipairs(busy.arms) do arm.start = arm.start + dt end
				end
			end
		end
	end
	for _, l in ipairs(lights) do
		local now = lightColor(l.stop, clock)
		if l.now ~= now then
			if now == "Green" and l.now and l.stop.busy then l.stop.turned = clock end
			l.now = now
			for name, lamp in pairs(l.lamps) do
				lamp.Color = name == now and LIT[name] or DARK
				lamp.Material = name == now and Enum.Material.Neon or Enum.Material.SmoothPlastic
			end
		end
	end

	-- One path per frame is looked up from end to end, the near ones every frame around the last spot
	turn = turn % #paths + 1
	for i, path in ipairs(paths) do
		local me = here[i]
		if not me or me.away < 1500 or i == turn then
			local s, away, at
			if me and i ~= turn then s, away, at = project(path, pos.X, pos.Z, me.at - 12, me.at + 12) else s, away, at = project(path, pos.X, pos.Z) end
			-- You run the red at the big junction: whoever has green there lets you know
			if me and away < 12 * M and s > me.s and s - me.s < 8 * M then
				for _, stop in ipairs(path.stops) do
					if stop.busy and me.s < stop.s and s >= stop.s and lightColor(stop, clock) == "Red" and not passenger() then
						angry, angryPhase = clock, stop.phase
					end
				end
			end
			here[i] = me or {}
			here[i].s, here[i].away, here[i].at, here[i].side, here[i].speed = s, away, at, nil, nil
			here[i].x, here[i].z = pos.X, pos.Z
			here[i].width, here[i].long = you.width, you.long
			if away < 12 * M then
				local x, z, dx, dz, y = pose(path, s, 0)
				if math.abs(pos.Y - y) < 4 * M then
					here[i].side = ((pos.Z - z) * dx - (pos.X - x) * dz) / M
					here[i].speed = velocity.X * dx + velocity.Z * dz
					if bus then
						local long, wide = extent(dx, dz)
						here[i].width, here[i].long = 2 * wide, 2 * long
					end
				end
			end
		end
	end

	-- The U-turns are laid out one by one, because each has to find its roads
	if laid < #Openings and #(Route.Sections or {}) > 1 then
		laid = laid + 1
		layTurn(Openings[laid])
	end
	for i = 1, #paths + #turns do
		local list = onPath[i]
		for k = #list, 1, -1 do list[k] = nil end
	end
	for _, v in ipairs(vehicles) do
		if v.active then table.insert(onPath[v.index], v) end
	end

	for i, path in ipairs(paths) do
		if here[i].away < 700 then
			for _, stop in ipairs(path.stops) do
				-- how full the crossing behind this light is, with those on the same road and with those from the others
				local inside, box = 0, (stop.busy and BOX_BIG or BOX) * M
				if math.abs(stop.s - here[i].s) < 900 or path.cross then
					for _, o in ipairs(onPath[i]) do
						if o.active and o.dir == 1 and o.s > stop.s + 5 * M and o.s < stop.s + box and o.speed < 1 * M then
							inside = inside + (o.kind == "Car" and 1 or 0.4)
						end
					end
					if stop.x then
						for _, o in ipairs(vehicles) do
							if o.active and o.x and o.index ~= i and o.speed < 1.5 * M and (o.x - stop.x) ^ 2 + (o.z - stop.z) ^ 2 < (13 * M) ^ 2 then
								inside = inside + (o.kind == "Car" and 1 or 0.4)
							end
						end
					end
				end
				stop.inside = inside
			end
		end
	end

	quiet = quiet - dt
	lastWay, wayCount = wayCount, 0
	local blinking = 0
	loud, sounding = sounding, 0
	nearJam = nil
	for _, jam in ipairs(here[1].away < 300 and jams or NONE) do
		if here[1].s > jam.from - FAR and here[1].s < jam.to + FAR then nearJam = jam end
	end
	nearBusy = busy and (pos.X - busy.x) ^ 2 + (pos.Z - busy.z) ^ 2 < (400 * M) ^ 2
	local riding = passenger()
	local count, tries, changes = 0, first and math.huge or SPAWN_TRIES, first and math.huge or DETAIL_CHANGES
	local function move(p, cf)
		count = count + 1
		parts[count], frames[count] = p, cf
	end
	local function park(v, list)
		for _, p in ipairs(list) do move(p, v.parked) end
	end
	for number, v in ipairs(vehicles) do
		if not v.active and tries > 0 and (nearJam or not v.extra) and (first or (frame + number) % 4 == 0) then
			tries = tries - 1
			for _ = 1, first and 12 or 2 do
				spawnVehicle(v, here, first)
				if v.active then break end
			end
			if v.active then table.insert(onPath[v.index], v) end
		end
		if v.crash then -- a wreck is moved by Crash, and the others still see it in their way
			soundHorn(v, dt)
		elseif v.active then
			local path, me, others = v.path, here[v.index], onPath[v.index]
			local habit = v.habit
			if not v.x then
				v.x, v.z, v.dx, v.dz, v.y = pose(path, v.s, v.side * M)
			end
			local _, _, hw, divided, _, _, crowd, eager, keep = pointAt(path, v.s)
			divided = not divided
			local two
			hw, two = roadFor(v, hw, not divided, keep)
			eager = eager and v.kind == "Motorbike"
			local merging
			if path.into and path.last - v.s < 50 * M then
				local _, _, wide = pointAt(paths[path.into], path.intoAt + 3 * M)
				merging = math.min(hw, wide)
			end

			-- Free road ahead, in studs, and how fast whoever is there goes
			local free, ahead, waiting = math.huge, 0, false
			local danger, atPlayer = false, false
			local leftmost, rightmost = -math.huge, math.huge -- as far as v can move sideways past those beside it
			for _, o in ipairs(others) do
				if o ~= v and o.active and math.abs(o.s - v.s) < (o.long + v.long) / 2 * M + 0.3 * M then
					local apart = (o.width + v.width) / 2 + 0.05
					if o.kind == "Car" and v.kind == "Motorbike" and v.tight ~= o and not o.crash and math.abs(o.side - v.side) - apart < TIGHT - 0.05 and v.speed - o.speed > 2 * M then
						v.tight = o
						v.slips = (v.slips or 0) + 1
						if o.away and math.random() < TIGHT_SHARE then honk(o, o.away, false) end
					end
					if o.side > v.side then rightmost = math.min(rightmost, o.side - apart) else leftmost = math.max(leftmost, o.side + apart) end
				end
				-- Also gives way to whoever is ahead where the road narrows and both lanes become one
				if o ~= v and o.active and o.dir == v.dir and not (o.crash and Crash.obstacles) and math.min(math.abs(o.side - v.side), math.abs(o.goal - v.goal)) < (o.width + v.width) / 2 then
					local gap = (o.s - v.s) * v.dir
					if gap > 0 then
						if not v.blast and gap < 40 * M and nearMiss(gap - (o.long + v.long) / 2 * M, v.speed - o.speed, (o.side - v.side) * M, 0, (o.width + v.width) / 2 * M) then danger = true end
						gap = gap - (o.long + v.long) / 2 * M - 1.2 * M
						if gap < free then free, ahead, waiting = gap, o.speed, o.waiting and gap < 15 * M end
					end
				elseif o ~= v and o.active and o.dir ~= v.dir and v.dir == 1 and o.s > v.s then -- someone against traffic
					if nearMiss(o.s - v.s - (o.long + v.long) / 2 * M, v.speed + o.speed, (o.side - v.side) * M, 0, ((o.width + v.width) / 2 + 0.15) * M) then danger = true end
				end
			end
			-- Someone standing in the middle of the crossing or coming at you on your side: round them if there is room,
			-- else brake and honk
			local dodge
			for i = 1, lastWay do
				local o = inTheWay[i]
				if o ~= v and o.active and o.x and (o.path ~= path or o.dir ~= v.dir) then
					local ox, oz = o.x - v.x, o.z - v.z
					local ahead_ = (ox * v.dx + oz * v.dz) * v.dir
					if ahead_ > -(v.long + o.long) / 2 * M and ahead_ < 30 * M and math.abs(o.y - v.y) < 3 * M then
						local side = (oz * v.dx - ox * v.dz) / M -- of o, seen from v; positive is right
						local along = math.abs(o.dx * v.dx + o.dz * v.dz)
						local room = (v.width + o.width * along + o.long * (1 - along)) / 2 + 0.15
						if math.abs(side) < room + 0.4 then
							local left, right = v.side + side - room - 0.4, v.side + side + room + 0.4
							local facing = (o.dx * v.dx + o.dz * v.dz) * o.dir * v.dir < 0
							-- whoever comes towards you on a two-way road: both keep left, unless they ride at your kerb
							if facing and two then dodge = v.side + side > -hw * 0.6 and left or right
							else dodge = (side > 0 or facing and left > v.width / 2 - hw - 0.3) and left or right end
						end
						if ahead_ > 0 and math.abs(side) < room and v.blocked < 5 then -- or squeezes past in the end, so nothing locks up
							local gap = ahead_ - (v.long + o.long * along) / 2 * M - 0.6 * M
							if gap < free then free, ahead, waiting = gap, 0, false end
							if gap < v.speed * 1.2 + 2 * M then danger = true end
							if v.speed < 1 * M then v.blocked = v.blocked + dt end
							if v.blocked > 2.5 then o.pushed = true end -- they get out of the way
						end
					end
				end
			end
			-- Close to where its road runs into a ride: those already there are ahead too
			if path.into and path.last - v.s < 40 * M then
				for _, o in ipairs(onPath[path.into]) do
					if o.active and o.dir == 1 and math.abs(o.side - v.side - (path.exit or 0)) < (o.width + v.width) / 2 then
						local gap = o.s - path.intoAt + path.last - v.s
						if gap > 0 then
							gap = gap - (o.long + v.long) / 2 * M - 1.2 * M
							if gap < free then free, ahead, waiting = gap, o.speed, o.waiting and gap < 15 * M end
						end
					end
				end
			end
			local px, pz = pos.X - v.x, pos.Z - v.z
			local forward = (px * v.dx + pz * v.dz) * v.dir
			local across = math.abs(pz * v.dx - px * v.dz)
			local level = math.abs(pos.Y - v.y) < 4 * M
			local away = math.sqrt(px * px + pz * pz)
			v.away = away
			-- You are right beside: never moves over into you
			local yourLeft, yourRight = -math.huge, math.huge
			local yourLong, yourWide = extent(v.dx, v.dz) -- half of each; 1 and 0.5 on a motorbike
			local alongside = level and not riding and math.abs(forward) < (v.long / 2 + yourLong + 0.2) * M
			if alongside and across < (v.width / 2 + yourWide + 2.5) * M then
				local aside = (pz * v.dx - px * v.dz) / M
				local apart = v.width / 2 + yourWide + 0.1
				if aside > 0 then yourRight = v.side + aside - apart else yourLeft = v.side + aside + apart end
			end
			if forward > 0 and level and not riding and v.rest <= 0 then
				local aside, drift = pz * v.dx - px * v.dz, velocity.Z * v.dx - velocity.X * v.dz
				local closing = v.speed - (velocity.X * v.dx + velocity.Z * v.dz) * v.dir
				atPlayer = nearMiss(forward - (v.long / 2 + yourLong) * M, closing, aside, drift, (v.width / 2 + yourWide + 0.2) * M)
			end
			if danger or atPlayer then honk(v, away, atPlayer) end
			if nearBusy and away < Horns.Reach then
				for _, stop in ipairs(path.stops) do
					if stop.busy and v.dir == 1 then
						local gap = stop.s - v.s
						if stop.turned and clock - stop.turned < dt * 1.5 and gap > 0 and gap < 70 * M and v.speed < 3 * M then spam(v, 1.8) end
						-- not all in the same moment: whoever comes up in the next seconds joins in
						if clock - angry < 4 and stop.phase ~= angryPhase and math.abs(gap) < 80 * M and v.angry ~= angry then
							v.angry = angry
							spam(v, 1.2)
						end
					end
				end
			end
			soundHorn(v, dt)
			local close = level and across < 2.4 * M and math.abs(forward) < 12 * M
			-- slip: how fast v may go to be beside you by the time it gets to you. near: the room left before it would hit you
			local yours = (velocity.X * v.dx + velocity.Z * v.dz) * v.dir -- your speed in their direction
			local touch = (v.width / 2 + yourWide) * M -- closer than this sideways, v can't pass
			local slip, near, calm = math.huge, nil, math.huge
			if alongside and across < touch and forward < (v.long * 0.35 + yourLong - 1) * M then
				slip = 5 * KMH -- against each other already: rolls on slowly, so neither gets stuck
			elseif forward > 0 and level and across < touch then
				local gap = forward - (v.long / 2 + yourLong + 0.1) * M
				if v.swerve and v.hindered < 0.3 then
					near = gap
					slip = math.max(yours, 0) + math.max(gap, 0) / ((touch - across) / (v.slide * M) * 1.2 + 0.1)
				elseif gap < free then
					free, ahead, waiting = gap, math.max(yours, 0), false
				end
			elseif level and not riding and math.abs(forward) < (v.long / 2 + yourLong + 1) * M and across < touch + 0.8 * M and yours < 5 * M then
				slip = (v.kind == "Car" and 20 or 32) * KMH -- squeezes past you
			end
			local past = false -- stands past the stop line
			if v.dir == 1 then
				for _, stop in ipairs(path.stops) do
					local line = stop.s - v.s - v.long / 2 * M
					local gap = line + (v.past + v.over) * M
					if v.pushed and line < 0 and gap > -1 then v.through, v.pushed = stop, false end
					if gap > -1 and line < 300 and v.through ~= stop and not (v.runsRed and stop.wild) then
						local green = lightColor(stop, clock) == "Green"
						local full = (stop.inside or 0) >= (v.kind == "Car" and FULL or 2 * FULL) and line > -1 * M
						if green and not full then
							v.over = 0
							if line < 0 then v.through = stop end
						elseif gap >= v.speed * v.speed / (2 * BRAKE) - 4 then
							if gap < free then free, ahead, waiting = gap, 0, gap < 60 end
							past = line < 0
							-- Inches on, a bit every few seconds, and goes when nothing comes
							if v.sneaks and stop.wild and not green and gap < 1.5 * M and v.speed < 1 * M then
								v.inch = v.inch - dt
								if v.inch < 0 then
									v.inch = 1.2 + math.random() * 2.2
									if v.past + v.over > 5 and clear(v) then v.through = stop
									elseif v.past + v.over < 11 then v.over = v.over + 0.5 + math.random() * 0.9 end
								end
							end
						end
					end
				end
			end
			local way, toTurn = v.uturn, nil
			if way then
				local left = way.s - v.s
				if left < 45 * M and divided then toTurn = way.side end
				local gap = left - v.long / 2 * M
				if gap < 25 * M and gap > v.speed * v.speed / (2 * BRAKE) - 4 then
					local a, b = way.path.points[6], way.path.points[7]
					if gap < 5 * M and v.turnWait == 0 and way.path.along[7] and not way.share and workspace:Raycast(Vector3.new(a.x, a.y + 0.2 * M, a.z), Vector3.new(b.x - a.x, 0, b.z - a.z)) then
						way = nil -- no opening here any more
					elseif not turnFree(v, way) then
						if gap < free then free, ahead, waiting = gap, 0, true end
						if gap < 3 * M then v.turnWait = v.turnWait + dt end
						if v.turnWait > 40 then way = nil end
					end
				end
				if not way then v.uturn, v.place, v.signal, toTurn = nil, v.home, 0, nil end
			end
			if (past or path.turn or v.manner == "lawan arah" or v.manner == "cutting" or two and v.kind == "Motorbike" and v.side > -0.1 or two and math.max(v.swerve or -9, v.around or -9) + v.width / 2 > 0.2) and v.x and away < 260 * M then
				wayCount = wayCount + 1
				inTheWay[wayCount] = v
			end
			-- You stand or crawl in front of someone who could go on, or come at them on their side: they honk and go round
			-- you, over the middle if need be
			local facing = yours < -1.5 * M
			local blocking = level and not riding and forward > 0 and forward < (v.long / 2 + yourLong - 1) * M + math.max(ROUND.least * M, (v.speed - yours) * ROUND.seconds) and across < touch + 0.2 * M
				and yours < math.min(v.want * 0.5, 5 * M) and v.manner ~= "cutting" and v.manner ~= "sidewalk"
			local you = v.side + (pz * v.dx - px * v.dz) / M
			if blocking and not v.swerve then
				for _, stop in ipairs(path.stops) do
					local gap = (stop.s - v.s) * v.dir
					if gap > 0 and gap - forward < 20 * M and lightColor(stop, clock) ~= "Green" then blocking = false end -- waiting for the light
				end
				v.annoyed = blocking and v.annoyed + dt or 0
				v.waited = blocking and v.waited + dt or 0
				if v.annoyed > (facing and 0.1 or v.kind == "Car" and ROUND.car or ROUND.bike) then
					if forward < 18 * M then honk(v, away, true) end
					-- a motorbike may also use the edge of the sidewalk on its left, where people ride like that
					local edge = v.kind == "Motorbike" and v.dir == 1 and select(6, pointAt(path, v.s)) and 1.1 or 0.5
					local most
					for way = -1, 1, 2 do
						for _, gap in ipairs({ 0.45, 0.15 }) do
							local side = you + way * (touch / M + gap)
							if side > v.width / 2 - hw - edge and side < (two and v.kind == "Car" and -v.width / 2 or hw - v.width / 2 + (two and 0.4 or -0.2)) then
								local room = math.min(roomAt(v, side, others, {}, 0), 40 * M)
								-- on the side of those who come the other way only when it is free
								if two and side + v.width / 2 > 0.3 then
									if room < 3 * M then room = nil end
									for _, o in ipairs(vehicles) do
										if room and o.active and o.x and o.path ~= path then
											local x, z = o.x - v.x, o.z - v.z
											local f = x * v.dx + z * v.dz
											if f > -4 * M and f < (v.waited > 2 and 15 or 25) * M and math.abs((z * v.dx - x * v.dz) / M + v.side - side) < (v.width + o.width) / 2 + 0.3 and o.dx * v.dx + o.dz * v.dz < 0 then room = nil end
										end
									end
								end
								-- Someone right beside: heads there all the same, and those behind them let v in
								local score = room and room - math.abs(side - v.side) * 4 * M
								if score and (not most or score > most) then
									most = score
									v.way, v.berth = way, gap
									v.swerve, v.swerveLeft, v.hindered, v.slide = side, 9, 0, 1
								end
								if score then break end
							end
						end
					end
					if not v.swerve then v.annoyed = v.annoyed - 0.25 end
				end
			elseif v.swerve then
				v.swerveLeft = v.swerveLeft - dt
				v.waited = 0
				-- You move too: keeps clear of where you are now. Tries again when others leave no room there.
				if across < touch + 0.6 * M and forward > 0 then
					local edge = v.kind == "Motorbike" and 1.1 or 0.5
					v.swerve = math.clamp(you + v.way * (touch / M + v.berth), v.width / 2 - hw - edge, math.max(two and v.kind == "Car" and -v.width / 2 or hw - v.width / 2 + (two and 0.4 or -0.2), v.width / 2 - hw))
				end
				if v.swerveLeft < 0 or v.hindered > 1.2 or forward < -(v.long / 2 + yourLong + 0.5) * M or forward > 60 * M then v.swerve = nil end
			else
				v.annoyed = 0
			end
			-- You push into the place this driver is signalling for, or right in front of them: they brake and honk
			if level and not riding and forward > -(v.long / 2 + yourLong - 1) * M and forward < v.speed * 0.9 + (yourLong + 3) * M then
				local aside = (pz * v.dx - px * v.dz) * v.dir / M
				local toward = -(velocity.Z * v.dx - velocity.X * v.dz) * v.dir / M * (aside > 0 and 1 or -1)
				local wanted = v.lane and math.abs(aside - (v.laneSide - v.side)) < v.width / 2 + yourWide + 0.4
				local beside = math.abs(aside) < v.width / 2 + yourWide + 1.1
				if wanted and v.speed > 2 * M or beside and toward > 0.8 and v.speed > 3 * M and forward > (v.long / 2 + yourLong - 1) * M then
					if v.startled <= 0 then honk(v, away, true) end
					v.startled = 0.9
					if v.lane then v.laneIn = math.max(v.laneIn, 1.2) end -- lets you in first
				end
			end
			-- After a crash: round what lies there, or stop before it
			if hurdles[1] then
				local side, first, move = wayRound(v, hw, two, others, pos, velocity)
				if first then
					if side and (math.abs(side - v.side) > 0.05 or v.around) then
						if not v.around then v.hindered, v.slide = 0, 1 end
						v.around = side
					elseif not side then v.around = nil end
					v.stopped = v.speed < 1.5 * M and first < 12 and v.stopped + dt or math.max(v.stopped - dt * 0.5, 0)
					if first < 30 then calm = (v.kind == "Car" and 18 or 26) * KMH end
					if first < math.huge then
						local gap = (first - 0.5) * M
						if side and v.hindered < 0.3 then
							near = math.min(near or math.huge, gap)
							slip = math.min(slip, math.max(gap, 0) / (move / v.slide * 1.2 + 0.1))
						elseif gap < free then free, ahead, waiting = gap, 0, false end
					end
				else v.around = nil end
			else
				v.around = nil
				if not Crash.obstacles then
					local wreck = Crash.ahead(v)
					if wreck < free then free, ahead, waiting = wreck, 0, false end
				end
			end
			v.waiting = waiting
			if v.speed > 1.5 * M then v.blocked = 0 end
			-- The lane change it was signalling for
			if v.lane then
				v.laneIn = v.laneIn - dt
				if v.laneIn <= 0 then v.place, v.lane, v.signalLeft = v.lane, nil, 1.2 end
			elseif v.signalLeft then
				v.signalLeft = v.signalLeft - dt
				if v.signalLeft < 0 then v.signal, v.signalLeft = 0, nil end
			end

			v.wrongLeft = v.wrongLeft - dt
			if v.weave then v.weaveLeft = v.weaveLeft - dt else v.weaveRest = v.weaveRest - dt end
			-- A few times a second: look at the bend ahead and for a way round
			v.held = (free < math.max(v.speed * 1.6, 7 * M) and ahead < v.want * 0.8) and v.held + dt or 0
			v.think = v.think - dt
			if v.think < 0 then
				v.think = 0.3 + math.random() * 0.2
				v.bend = bendSpeed(v, v.dx, v.dz)
				if (v.weaves or v.weave or eager) and not v.uturn then
					weave(v, hw, two, others, pos, velocity, eager)
					if v.weave then v.think = 0.15 end
				end
				if not v.weave and not v.uturn and not path.turn then chooseGap(v, hw, two, others, me, me.speed or 0) end
				if v.manner == "lawan arah" then
					local crowd = 0
					for _, o in ipairs(others) do
						local gap = v.s - o.s
						if o.active and o.dir == 1 and gap > 0 and gap < 40 * M then crowd = crowd + 1 end
					end
					if crowd >= 3 or v.wrongLeft < 0 then
						local on, at, side = properLane(v)
						if on then
							v.index, v.path, v.s, v.side, v.dir, v.manner = on, paths[on], at, side, 1, "normal"
							v.place, v.home, v.crossing, v.back, v.swerve = 0.1, 0.1, true, true, nil
							v.returns = (v.returns or 0) + 1
							path, me, others = v.path, here[on], onPath[on]
							_, _, hw, two = pointAt(path, at)
						end
					end
				end
			end

			-- Speed: heads for the speed this driver likes here and now, and keeps a following distance that grows
			-- with speed (the "intelligent driver model")
			local width = two and hw or 2 * hw
			local like = math.max(math.min(v.want * math.clamp(0.72 + width * 0.06, 0.8, 1.3) * mood(v, dt) * Crowds.Speed[crowd], v.bend, (v.crossing and 12 or v.manner == "cutting" and 18 or 108) * KMH), 0.1)
			like = math.max(math.min(like, Crash.look(v, dt), slip, calm, v.weave and 42 * KMH or math.huge), 0.1) -- slows down to look at a crash
			if v.uturn then like = math.min(like, math.sqrt((U_TURN.kmh * KMH) ^ 2 + 3.2 * M * math.max(v.uturn.s - v.s, 0))) elseif path.turn then like = math.min(like, U_TURN.kmh * KMH) end
			-- Wants back in but someone is right beside: drops back until there is a gap
			if two and not v.weave and not v.swerve and v.dir == 1 and v.manner == "normal" and v.kind == "Motorbike" and v.side > -0.15 and leftmost > v.side - 0.1 then like = math.min(like, 7 * KMH) end
			local pickup, brake = habit.pickup * M, 3 * M
			if nearBusy and v.speed < 7 * M then pickup = pickup * 1.6 end -- nobody dawdles at a green that short
			local change
			if v.speed > like then change = -math.min((v.speed - like) * 1.5, brake) else change = pickup * (1 - (v.speed / like) ^ 4) end
			if free < 80 * M then
				local distance = 0.6 * M + math.max(v.speed * habit.gap + v.speed * (v.speed - ahead) / (2 * math.sqrt(pickup * brake)), 0)
				change = change - pickup * (distance / math.max(free, 0.3)) ^ 2
			end
			if v.startled > 0 then
				v.startled = v.startled - dt
				change = math.min(change, -5.5 * M)
			end
			if v.halt then -- just got bumped: stops for a moment
				change = -BRAKE
				v.halt = v.halt > dt and v.halt - dt or nil
			end
			v.speed = math.max(v.speed + math.max(change, -BRAKE * 1.6) * dt, 0)
			-- Whatever happens, able to stop before what is ahead
			v.speed = math.min(v.speed, math.sqrt(2 * BRAKE * 1.4 * math.max(free, 0)) + ahead)
			if free < math.huge then v.speed = math.min(v.speed, math.max(free, 0) / dt) end
			if near then v.speed = math.min(v.speed, math.sqrt(2 * BRAKE * 1.4 * math.max(near, 0)) + (v.around and 0 or math.max(yours, 0)), math.max(near, 0) / dt) end
			local before = v.s
			v.s = v.s + v.speed * v.dir * dt
			-- Changes over to or from a crossing road
			if v.manner == "normal" and v.dir == 1 then
				for _, zone in ipairs(path.zones) do
					if before < zone.from and v.s >= zone.from then cutQueue(v, zone, v.s) end
				end
			elseif v.manner == "cutting" and not cutSide(v, v.s) then
				v.manner, v.back = "normal", true -- squeezes back in where there is room
			end
			if v.manner == "cutting" or v.manner == "sidewalk" then v.swerve = nil end
			local on, at
			if path.into and v.s >= path.last then on, at = path.into, path.intoAt + v.s - path.last end
			if v.dir == 1 and v.manner == "normal" then
				for _, way in ipairs(path.leave) do
					if before < way.s and v.s >= way.s and math.random() < 0.5 and (v.kind ~= "Car" or v.side < -v.width / 2 or not select(4, pointAt(paths[way.index], 0))) then on, at = way.index, v.s - way.s end
				end
			end
			v.rested = v.rested + v.speed * dt
			if on and path.turn then -- on the other road now
				v.side = v.side + path.exit
				local _, _, wide = pointAt(paths[on], at)
				v.place = math.clamp((v.side + wide) / (2 * wide), 0.05, 0.95)
				v.home, v.rested, v.signal = v.place, 0, 0
				v.uturns = (v.uturns or 0) + 1
			end
			if v.uturn and not on and v.s >= v.uturn.s then
				if v.manner == "normal" and math.abs(v.side - v.uturn.side) < 0.8 then
					on, at = v.uturn.index, v.s - v.uturn.s
					v.side = v.side - v.uturn.side
					v.weave, v.swerve, v.around, v.lane, v.signalLeft = nil, nil, nil, nil, nil
				else
					v.place, v.signal = v.home, 0 -- did not get over in time: rides on
				end
				v.uturn = nil
			elseif on then
				v.uturn = nil
			elseif path.turnsAt and v.dir == 1 and v.manner == "normal" and not v.uturn then
				for _, w in ipairs(path.turnsAt[math.floor(v.s / BUCKET)] or NONE) do
					if before < w.from and v.s >= w.from and (v.rested > U_TURN.again * M or w.share) then
						local jam = jamAt(v.index, w.s)
						if math.random() < (w.share or jam and jam.share or U_TURN.share) then
							v.uturn, v.turnWait, v.place, v.lane, v.signal, v.signalLeft = w, 0, 1, nil, 1, nil
							break
						end
					end
				end
			end
			if on then
				v.index, v.path, v.s = on, paths[on] or turns[on - #paths], at
				path, me = v.path, here[on]
				_, _, hw, two, _, _, _, _, keep = pointAt(path, at)
				hw, two = roadFor(v, hw, two, keep)
			end
			v.stuck = (v.speed < 1 and not waiting and v.mood > 0) and v.stuck + dt or 0

			-- Sideways, no faster than a real vehicle could
			local _, _, nextHw, nextTwo, _, wildAhead, _, _, nextKeep = pointAt(path, v.s + 15 * M * v.dir)
			nextHw, nextTwo = roadFor(v, nextHw, nextTwo, nextKeep)
			if v.manner == "lawan arah" and not wildAhead then
				v.manner, v.dir, v.flip, v.place, v.home = "normal", 1, math.pi, 0, 0 -- turns round where the calm part begins
			elseif v.manner == "sidewalk" and not wildAhead then
				v.manner, v.place, v.home = "normal", 0, 0
			end
			if merging and v.path == path and path.into then hw, nextHw = merging, merging end
			v.goal = v.around or v.swerve or v.weave and v.weaveTo or sideFor(v, nextHw, nextTwo)
			if toTurn and not v.around and not v.swerve then v.goal = toTurn end
			local to = (v.weave and v.weaveTo or toTurn or sideFor(v, hw, two)) - v.side
			if v.swerve then -- not further than the road is wide here
				local edge = v.kind == "Motorbike" and v.dir == 1 and wildAhead and 1.1 or 0.5
				to = math.clamp(v.swerve, v.width / 2 - math.min(hw, nextHw) - edge, math.max((two or nextTwo) and v.kind == "Car" and -v.width / 2 or math.min(hw, nextHw) - v.width / 2 + (two and nextTwo and 0.4 or -0.2), v.width / 2 - math.min(hw, nextHw))) - v.side
			end
			if dodge and v.manner == "normal" then to = math.clamp(dodge, -(hw - v.width / 2), two and -v.width / 2 or hw - v.width / 2) - v.side end
			if v.around then to = v.around - v.side end
			local most, quick = nil, 2.5
			local pace = v.speed / M
			if v.crossing then most = 3.2
			elseif v.swerve or dodge or v.around or v.weave or two and v.side > 0 then
				quick = 5
				if v.kind == "Car" then most = math.clamp(pace * 0.45, 1, 2.6) else most = math.clamp(pace * 0.5, 1.5, 3.4) end
			elseif v.kind == "Car" then most = math.min(pace * 0.2, 1.2)
			elseif v.manner == "cutting" then most = math.min(pace * 0.6, 4)
			else most = math.min(0.35 + pace * 0.25, v.rider == "Reckless" and 2.6 or 1.6) end
			local step = math.clamp(to * math.min(dt * quick, 1), -most * dt, most * dt)
			local meant = math.abs(step)
			if math.abs(v.side) <= hw - v.width / 2 + 0.1 then v.back = false end
			if v.manner == "normal" and not v.back and not v.swerve and not v.around and math.abs(v.side) > hw - v.width / 2 + 0.1 then
				step = math.clamp(to * math.min(dt * 2.5, 1), -4 * dt, 4 * dt) -- the road got narrower
			elseif step > 0 then
				step = math.clamp(rightmost - v.side, 0, step)
			else
				step = math.clamp(leftmost - v.side, step, 0)
			end
			if hurdles[1] then
				if step > 0 then step = math.clamp(v.keepRight - v.side, 0, step) else step = math.clamp(v.keepLeft - v.side, step, 0) end
			end
			if step > 0 then step = math.clamp(yourRight - v.side, 0, step) else step = math.clamp(yourLeft - v.side, step, 0) end
			-- Back from the other side of the road, but not through a divider: rides on to where it ends
			if v.back and step ~= 0 then
				local ax, az, _, _, ay = pose(path, v.s, v.side * M)
				local bx, bz = pose(path, v.s, (v.side + (step > 0 and 1 or -1) * (v.width / 2 + 0.5)) * M)
				if workspace:Raycast(Vector3.new(ax, ay + 0.2 * M, az), Vector3.new(bx - ax, 0, bz - az)) then step = 0 end
			end
			v.side = v.side + step
			if v.swerve or v.around then
				v.slide = most
				v.hindered = meant > 0.3 * dt and math.abs(step) < meant * 0.2 and v.hindered + dt or 0
			end
			if v.crossing then
				if math.abs(v.side) <= hw - v.width / 2 + 0.1 then v.crossing = false
				elseif math.abs(step) < 1 * dt then v.speed = math.min(v.speed, 1 * M) end -- no room there yet: waits in the opening
			end

			local gone = v.s < 0 or v.s > path.length or close and player:GetAttribute("OnBus") == true
			local far = path.turn and away or math.abs(v.s - me.s)
			-- a vehicle that cannot get past you gives up after a while, so a queue never locks up
			if not path.cross and (far > GONE or me.away > 900 or v.stuck > (far > 250 and 45 or 20)) then gone = true end
			if path.turn and v.stuck > 25 then gone = true end
			if gone then
				v.active = false
			else
				local x, z, dx, dz, y, slope = pose(path, v.s, v.side * M)
				v.x, v.y, v.z, v.dx, v.dz = x, y, z, dx, dz
				-- Points a little to the side it moves to; a motorbike also leans into turns
				v.flip = v.flip * math.max(1 - 4 * dt, 0)
				local yaw = math.atan2(-dx * v.dir, -dz * v.dir) - math.atan(math.clamp(step / dt * M * v.dir / math.max(v.speed, 3 * M), -0.35, 0.35)) + v.flip
				local swing = v.yaw and (yaw - v.yaw + math.pi) % (2 * math.pi) - math.pi or 0
				v.yaw = yaw
				if v.kind == "Motorbike" then
					v.lean = v.lean + (math.clamp(swing / dt * v.speed / (9.8 * M), -0.5, 0.5) - v.lean) * math.min(dt * 5, 1)
				end
				-- Far vehicles move every other frame and only have their big parts
				local detailed = far < DETAIL
				if v.detailed and far < DETAIL + 25 then detailed = true end
				if detailed ~= (v.detailed or false) then
					if changes > 0 then changes = changes - 1 else detailed = v.detailed or false end
				end
				if detailed or (frame + number) % 2 == 0 or not v.shown then
					local lift = v.side < -hw - 0.2 and 0.45 or 0.35
					local cf = CFrame.new(x, y + lift, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.atan(slope) * v.dir, 0, v.lean)
					for i, p in ipairs(v.big) do move(p, cf * v.bigAt[i]) end
					if detailed then
						for i, p in ipairs(v.small) do move(p, cf * v.smallAt[i]) end
					elseif v.detailed ~= false then
						park(v, v.small)
					end
					local solid = away < SOLID
					if solid then move(v.solid, cf * v.solidAt) elseif v.solidOut ~= false then move(v.solid, v.parked) end
					v.detailed, v.shown, v.solidOut = detailed, true, solid
					local signal = v.signal ~= 0 and v.signal or v.turning or 0
					if signal ~= 0 and away < 160 and blinking < BLINKERS and (clock + v.phase) % 0.7 < 0.4 then
						blinking = blinking + 1
						local b = blinkers[blinking]
						-- on a car as long as the car, so it shows at both ends; on a motorbike a small light at the back
						local car = v.kind == "Car"
						if b.v ~= v then b.v, b.part.Size = v, car and Vector3.new(0.6, 0.4, (v.long - 0.06) * M) or Vector3.new(0.3, 0.3, 0.3) end
						b.away = false
						move(b.part, cf * CFrame.new(signal * (car and v.width / 2 - 0.22 or 0.17) * M, 0.72 * M, car and 0 or v.long * 0.45 * M))
					end
				end
			end
		end
		if not v.active and v.shown ~= false then
			park(v, v.big)
			park(v, v.small)
			move(v.solid, v.parked)
			for _, voice in ipairs(v.speaker or {}) do voice.Playing = false end
			v.blasts = nil
			v.shown, v.detailed, v.solidOut, v.blast = false, false, false, nil
		end
	end
	for i = blinking + 1, BLINKERS do
		local b = blinkers[i]
		if not b.away then
			b.away = true
			move(b.part, b.home)
		end
	end
	soundEngines(dt, vehicles, pos.X, pos.Z, M)
	first = false
	for i = #parts, count + 1, -1 do parts[i], frames[i] = nil, nil end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end)
