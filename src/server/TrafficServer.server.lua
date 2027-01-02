-- The traffic: cars, motorbikes, what their drivers do, and the lights they wait for. It all runs here on the server, so
-- every player meets the same vehicles in the same places. Traffic.client.lua only draws them on each player's screen.
-- Change these numbers to tune the traffic. Speeds are in km/h, times in seconds, shares from 0 to 1.
local CARS = 26
local MOTORBIKES = 40
-- That many come out round every player. Players who are close together share theirs. With more groups of players than
-- this at once everyone gets fewer, or the server could not keep up.
local FULL_FOR = 8
local STEP, SEND = 1 / 20, 1 / 10 -- seconds between two steps of the traffic, and between two messages to each player
-- Only here do some riders go against traffic (lawan arah) or run red lights. The sidewalk is only for the stretches that
-- Sidewalks calls easy, all of them in Joglo.
-- Sections of the commute by name, and whole rides whose name holds the word.
local WILD_SECTIONS = { "Joglo", "Pos Pengumben" }
local WILD_RIDES = { "Palmerah" }
-- share: part of all motorbikes, the rest is Normal. patience: how long they follow someone slow before going round.
-- throttle: the part of what their vehicle really can (VehicleSpecs) that they use to speed up. pickup: how strongly they react
-- to whoever is in front, in m/s2. gap: following time. runsRed, wrongWay, sneaks and cuts only count in the areas above.
-- sidewalk: part that takes the sidewalk past a queue, on the easy stretches.
-- fast: part of them that goes at the speeds in fastKmh. past: part that waits past the stop line at a red light, anywhere.
-- sneaks: part that then inches on and goes through the red when nothing comes. cuts: part that goes to the other side
-- of the road to get past the queue at a light (2.5 times as many while it is red); one car can still pass there. signals: part that uses turn signals.
-- squeeze: metres that are enough on each side to slip between two vehicles; without it they need a clear lane or edge.
-- weaves: part that, on any road without a divider, dips into the oncoming lane to pass a slow queue, ducks back in and
-- does it again a bit later.
local RIDERS = {
	Normal = { kmh = { 28, 46 }, throttle = 0.55, pickup = 2.2, gap = 1.4, patience = 4, runsRed = 0.02, wrongWay = 0, sidewalk = 0.08, past = 0.45, sneaks = 0.12, cuts = 0.15, signals = 0.8, weaves = 0.06 },
	Ojol = { share = 0.27, kmh = { 32, 54 }, throttle = 0.65, pickup = 2.6, gap = 1.2, patience = 0.7, runsRed = 0.04, wrongWay = 0, sidewalk = 0.3, past = 0.6, sneaks = 0.25, cuts = 0.3, signals = 0.7, weaves = 0.4, squeeze = 0.1 },
	Reckless = { share = 0.18, kmh = { 52, 75 }, fast = 0.45, fastKmh = { 80, 105 }, throttle = 0.9, pickup = 3.8, gap = 0.9, patience = 0.2, runsRed = 0.4, wrongWay = 0.05, sidewalk = 0.5, past = 0.95, sneaks = 0.9, cuts = 0.6, signals = 0.05, weaves = 0.9, squeeze = 0.05 },
}
local DRIVER = { kmh = { 26, 46 }, throttle = 0.55, pickup = 1.6, gap = 1.6, patience = 5, runsRed = 0, past = 0, sneaks = 0, cuts = 0, signals = 0.95, weaves = 0 }
-- While you are in the queue there, its green stays on for up to this many seconds more, until you are across
local GREEN_MORE, GREEN_FROM = 22, 110 -- and how far back the queue counts, in metres
local LAST_U_TURN = 185 -- metres before the light of the big crossing: from here riders use the other side
local QUEUE_CUT = 60 -- the same at the other lights in those areas, on roads without a divider
-- Going round you when you stand or crawl in their way: how far ahead they see it (metres at least, or seconds), and
-- after how many seconds a car and a motorbike start to steer
-- Cars never cross the middle line of a two-way road, not even past you or a wreck: they brake, honk and wait.
local ROUND = { least = 16, seconds = 3, car = 0.35, bike = 0.15 }
-- The streets without traffic at the start: part of their names, how far along the commute they can be (metres), and how
-- many of the first U-turn openings to look at for the place where the traffic turns round
local CALM = { streets = "Kelapa Kopyor", within = 1500, openings = 6 }
-- Those dips: seconds on the other side, seconds of rest after each, how many seconds away the nearest oncoming vehicle
-- has to be to start and to stay, how often someone takes a tighter gap than that, and how far over the middle line (m)
-- On these streets every motorbike rides on the other side by choice, as long as nobody comes the other way: goes over when
-- nobody is closer than free seconds, and back in as soon as someone is closer than back seconds.
local EAGER = { roads = { "Dokter Sutomo", "Dr. Sutomo" }, free = 4.5, back = 3 }
local WEAVE = { out = { 3, 7 }, rest = { 1.5, 6 }, start = 4, stay = 2.5, tight = 0.05, over = 0.75 }
-- How careful everyone is. brakes: how early they brake for someone slower, in m/s2 (lower is earlier). sees: they brake
-- for you when you would be in front of them within this many seconds, the way you are moving. behind: seconds that whoever
-- comes from behind needs to have left before they move over in front of them. room: metres they keep beside you.
local CARE = { brakes = 2, sees = 0.9, behind = 1.6, room = 0.45 }
-- Speed bumps: km/h over a bump, each driver their own; over rumble strips the part of the speed they like. brakes: m/s2
local BUMP = { Car = { 10, 15 }, Motorbike = { 15, 20 }, tall = { 4, 7 }, rumble = 0.75, brakes = 1.6 }
-- A driver honks when a motorbike slips past with less room than this (metres), this often
local TIGHT, TIGHT_SHARE = 0.25, 0.5
-- U-turns through the openings in the dividers (ReplicatedStorage.UTurns): the part of all vehicles that turns at each one,
-- the speed in the turn, how far they ride before they may turn again (m),
-- and the seconds to the next vehicle they want on the other side: at first, and after waiting a while
local U_TURN = { share = 0.16, kmh = 13, again = 400, free = 3.4, pushy = 1.4, wait = 5 }
-- Stretches of the commute, there, with many more cars: from and to in km, and how many cars there are for this only.
-- share: part of them at each U-turn there, so the road stays full up to the light.
-- Stretches that ran marked on the feedback map as much more crowded than the rest (2026-12-25). Kms are as on the game screen, along the
-- commute towards BINUS. cars and bikes: how many times as many as on a normal road (1 = no change). share: the part of the vehicles that
-- turns round at each U-turn there, where it should differ from U_TURN.share. Every extra vehicle is one more in each player's set, that
-- is only used on its stretch, so a big number costs memory: lower it if a PC struggles near these roads.
local JAMS = {
	{ from = 1.1, to = 1.85, cars = 5, bikes = 5 }, -- Jalan Boulevard Gading Serpong and Jalan Gading Serpong
	{ from = 3.2, to = 3.8, cars = 5, bikes = 5, share = 0.04 }, -- Raya Serpong, from the U-turn to the light at Jalan Gading Utara
	{ from = 5.2, to = 5.6, cars = 5, bikes = 5 }, -- Raya Serpong before Bundaran Alam Sutera
	{ from = 5.6, to = 5.75, cars = 2, bikes = 5 }, -- the roundabout itself
	{ from = 16.4, to = 18.8, cars = 1.5, bikes = 3 }, -- Cokroaminoto, Dr. Sutomo, start of Joglo Raya
	{ from = 18.8, to = 20.7, cars = 2, bikes = 5 }, -- Joglo Raya
	{ from = 20.7, to = 21.2, cars = 1.5, bikes = 3 },
}
local BUSY_SHARE = 0.7 -- the normal share of CARS and MOTORBIKES that is out on a normal road (Crowds.Share, level 2): what the multiples count from
-- Angkots that wait for passengers (ngetem): when one passes such a spot, it stops for a while. Kms as on the game screen.
local NGETEM = { at = { 5.45, 16.62, 16.7, 17.0 }, seconds = { 20, 45 }, share = 1 }
-- Bends: how hard they let themselves be pulled sideways, in m/s2 (lower is slower through the bend), how hard they brake
-- before it, and how far ahead they look (m)
local BENDS = { Car = 2.2, Motorbike = 2.8, Reckless = 4.2, brakes = 1.6, sees = 70 }
local WALK, WALK_KMH = 1.1, 22 -- on the sidewalk: metres past the edge of the road, and how fast they go there at most
local ONE_CAR = 2.8 -- metres they leave free for the cars that come the other way
-- Nobody drives onto a crossing that is still full: metres behind the line that count, at the big crossing and elsewhere,
-- and how many slow cars there are too many (a motorbike counts for 0.4 and squeezes on for longer)
local BOX_BIG, BOX, FULL = 62, 28, 2
-- Horns: how they sound is in ReplicatedStorage.Horns
local WRONG_WAY = { 12, 40 } -- seconds a rider stays on the wrong side at most; sooner when it gets crowded there
local HORN_REST = { 20, 40 } -- seconds before the same vehicle can honk again
-- Horns are kept rare everywhere, also when you cut in, block the way or crash: the share of all reasons to honk that
-- someone really honks for. Whoever lets one pass leaves the horn alone for HORN_REST as well.
local HONKS_KEPT = 0.12
local HONKS_APART = 1.2 -- seconds between honks anywhere nearby, so it never becomes one long noise
-- At the big crossing everyone waiting honks as soon as it turns green, and the crossing road honks at you if you run the red
local HONK_SHARE = { Motorbike = 0.18, Car = 0.1 } -- how many join in

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Roads = require(ReplicatedStorage:WaitForChild("Roads"))
local Vehicles = require(ReplicatedStorage:WaitForChild("Vehicles"))
local Crash = require(ReplicatedStorage:WaitForChild("CrashServer"))
local Specs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Sidewalks = require(ReplicatedStorage:WaitForChild("Sidewalks"))
local Horns = require(ReplicatedStorage:WaitForChild("Horns"))
local Openings = require(ReplicatedStorage:WaitForChild("UTurns"))
local Crowds = require(ReplicatedStorage:WaitForChild("Crowds")) -- how crowded each stretch is
local paths, turns, busy, BUCKET = Roads.paths, Roads.turns, Roads.busy, Roads.BUCKET
local pointAt, pose, bendAt, project, lightColor = Roads.pointAt, Roads.pose, Roads.bendAt, Roads.project, Roads.lightColor
local M = Route.StudsPerMetre
local KMH = M / 3.6
local BRAKE = 7 * M
local NEAR, FAR, GONE = 380, 820, 920 -- studs along the road from a player
local AHEAD = 640 -- studs (179 m, past Traffic.client DRAWN=620): where a player is heading, nothing appears closer than this. Elsewhere not closer than NEAR
-- Nothing appears where a player could be within this many seconds: how fast they go now, and how much faster they could
-- get, at the pace they speed up with and never less than least (m/s2), up to top (km/h). far: studs past that place where they
-- still appear. cleared: who is put down somewhere else gets this many metres free of traffic at once.
-- jump: metres further than they could have ridden, from where on they count as put down somewhere else. late: seconds that
-- news of someone who rides can be late; then they seem to jump, but those in front of them must stay, to be hit.
local REACH = { seconds = 6, least = 4, top = 200, far = 180, cleared = 20, jump = 12, late = 1.5 }
local SEEN = 900 -- studs: a player is told about everything closer than this
local SPAWN_TRIES = 8 -- for each player in one step, because many at once show as a hitch
local NONE = {}

-- What the players' sides hear: the event for what has to arrive, the other one for where everything is right now
workspace:SetAttribute("TrafficStart", workspace:GetServerTimeNow())
local event = Instance.new("RemoteEvent")
event.Name = "TrafficEvent"
event.Parent = ReplicatedStorage
local snapshot = Instance.new("UnreliableRemoteEvent")
snapshot.Name = "TrafficSnapshot"
snapshot.Parent = ReplicatedStorage

local clock = 0 -- seconds since the start, for the lights
local vehicles = {}
local watch = {} -- the players who are in the world, with what the traffic has to know about each of them
local function between(range) return range[1] + math.random() * (range[2] - range[1]) end
-- Tells every player within reach of a spot, except one
local function tell(x, z, reach, except, ...)
	for _, p in ipairs(watch) do
		if p.player ~= except and (p.pos.X - x) ^ 2 + (p.pos.Z - z) ^ 2 < reach * reach then event:FireClient(p.player, ...) end
	end
end

local jams = {}
if #(Route.Sections or NONE) > 1 then
	for _, jam in ipairs(JAMS) do
		table.insert(jams, {
			from = jam.from * 1000 * M, to = jam.to * 1000 * M, share = jam.share,
			Car = math.floor((jam.cars - 1) * CARS * BUSY_SHARE + 0.5), Motorbike = math.floor((jam.bikes - 1) * MOTORBIKES * BUSY_SHARE + 0.5),
		})
	end
end
local extraCars, extraBikes = 0, 0 -- how many extra of each every set holds: the most any stretch needs
for _, jam in ipairs(jams) do extraCars, extraBikes = math.max(extraCars, jam.Car), math.max(extraBikes, jam.Motorbike) end
local function jamAt(index, s)
	for _, jam in ipairs(index == 1 and jams or NONE) do if s >= jam.from and s < jam.to then return jam end end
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
			local _, _, _, _, _, wild = pointAt(path, stop.pole)
			stop.wild = wild
		end
	end
end
markWild()
-- Where the sidewalk on the left is one that people really ride on
for _, path in ipairs(paths) do
	for i, p in ipairs(path.points) do
		if p.wild and path.ride and path.along[i + 1] then
			local x, z, _, _, y = pose(path, (path.along[i] + path.along[i + 1]) / 2, -(p.hw + WALK) * M)
			p.walk = Sidewalks.at(x, z, y, 1.2 * M) == "easy"
		end
	end
end
-- How crowded it is, for each point of the traffic paths. The first path is the commute, there; the second the way back.
-- Looking up where a point is along the whole commute takes long, so only where it is needed, and with pauses: a script that
-- works too long without one is stopped by Roblox, and then there is no traffic at all.
local worked = os.clock()
local along = Route.Sections and #Route.Sections > 1
for index, path in ipairs(paths) do
	for i, p in ipairs(path.points) do
		p.crowd = Crowds.Other
		local s, away = path.along[i], 0
		if along and path.ride and index > 1 then
			if os.clock() - worked > 0.5 then
				task.wait()
				worked = os.clock()
			end
			s, away = project(paths[1], p.x, p.z)
		end
		if along and path.ride and (index <= 2 or away < 40 * M) then
			local a, b = path.points[math.max(i - 1, 1)], path.points[math.min(i + 1, #path.points)]
			local _, _, dx, dz = pose(paths[1], s, 0)
			local there = index == 1 or index ~= 2 and dx * (b.x - a.x) + dz * (b.z - a.z) > 0
			for _, stretch in ipairs(Crowds.Commute) do
				if s >= stretch.from * 1000 * M and s < stretch.to * 1000 * M then p.crowd = there and stretch.there or stretch.back end
			end
		end
	end
end

-- No traffic in the housing area where the commute starts. Everyone who comes from the city turns round at the last U-turn
-- opening before it, and nobody appears beyond that. Found by the names of the streets, so the start can move within the area.
do
	local ride, back = paths[1], paths[2]
	local last
	for _, p in ipairs(Route.Points) do
		local s = p.name and string.find(p.name, CALM.streets, 1, true) and project(ride, p.x, p.z)
		if s and s < CALM.within * M then last = math.max(last or 0, s) end
	end
	if last and back and back.ride and Roads.hasTurns then
		-- the openings are listed along the commute, so the first few are enough
		for number = 1, math.min(CALM.openings, #Openings) do Roads.lay(number) end
		local x, z = pointAt(ride, last)
		local home = project(back, x, z)
		local turn
		for _, bucket in pairs(back.turnsAt or NONE) do
			for _, way in ipairs(bucket) do
				if way.path.into == 1 and way.s < home and (not turn or way.s > turn.s) then turn = way end
			end
		end
		if turn then
			turn.share, turn.always = 1, true
			ride.calmTo, back.calmFrom = turn.path.intoAt, turn.s
			back.noneFrom = turn.from -- who appears later than this no longer sees the turn coming
			-- and nobody turns into the area
			for _, path in ipairs(paths) do
				for _, bucket in pairs(path.turnsAt or NONE) do
					for _, way in ipairs(bucket) do
						if way.path.into == 2 and way.path.intoAt > turn.from then way.share = 0 end
					end
				end
			end
		end
	end
end
-- Whether this place on a path is in that area; margin: also the last bit before it, where nobody may appear
local function noTraffic(path, s, margin)
	return path.calmTo and s < path.calmTo or path.calmFrom and s > (margin and path.noneFrom or path.calmFrom + 5 * M) or false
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

-- The other side of the road before a light, for those who cut the queue. A zone has, for every 5 m, the places nearest
-- to and furthest from their own side where they still leave room for one car.
for index, path in ipairs(paths) do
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
					local s, away = project(path, (Route.Origin or path.points[1]).x + o.x * M, (Route.Origin or path.points[1]).z + o.z * M)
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


-- Vehicles -----------------------------------------------------------------
-- Each player brings a set of vehicles, that come out round them. Whoever joins takes over the set of someone who left.
local sets = {}
local function newVehicle(set, kind, rider, extra)
	local v = Vehicles.describe(Vehicles.newLook(kind, rider))
	v.id, v.life, v.extra = #vehicles + 1, 0, extra
	v.habit = rider and RIDERS[rider] or DRIVER
	v.rest = 0
	v.phase = math.random() * 100
	v.rank = (#set * 0.618) % 1 -- on a quiet road only those with a low number come out
	table.insert(vehicles, v)
	table.insert(set, v)
end
local function fleet(set) -- for the players' sides: the looks of these, and the number of the first
	local looks = {}
	for i, v in ipairs(set) do looks[i] = v.look end
	return set[1].id, looks
end
local ready = {} -- players whose side listens
local function takeSet(p)
	for _, set in ipairs(sets) do
		if not set.owner then
			set.owner = p
			return set
		end
	end
	local set = { owner = p }
	for _ = 1, CARS do newVehicle(set, "Car") end
	for _ = 1, extraCars do newVehicle(set, "Car", nil, true) end -- only for the stretches of JAMS; the same vehicles serve all of them
	local function riders(count, extra)
		local ojol = math.floor(count * RIDERS.Ojol.share + 0.5)
		local reckless = math.floor(count * RIDERS.Reckless.share + 0.5)
		for i = 1, count do newVehicle(set, "Motorbike", i <= ojol and "Ojol" or i <= ojol + reckless and "Reckless" or "Normal", extra) end
	end
	riders(MOTORBIKES)
	riders(extraBikes, true)
	table.insert(sets, set)
	for player in pairs(ready) do event:FireClient(player, "fleet", fleet(set)) end
	return set
end

-- Who is close, without looking at everyone: lists by stretch of each path, and by square of the map. A list with its
-- neighbours is put together when somebody first asks for it. All start afresh in every step.
local STRETCH, SQUARE = 120 * M, 100 * M
local rows, merged, squares, joined = {}, {}, {}, {}
local function put(lists, key, v)
	local list = lists[key]
	if list then list[#list + 1] = v else lists[key] = { v } end
end
local function rowKey(index, s) return index * 4096 + math.clamp(math.floor(s / STRETCH), -1, 4000) + 2 end
local function squareKey(x, z) return math.floor(x / SQUARE) * 8192 + math.floor(z / SQUARE) end
local function add(v)
	if not v.x then v.x, v.z, v.dx, v.dz, v.y = pose(v.path, v.s, v.side * M) end
	local row, square = rowKey(v.index, v.s), squareKey(v.x, v.z)
	put(rows, row, v)
	put(squares, square, v)
	for i = -1, 1 do
		merged[row + i] = nil
		for k = -1, 1 do joined[square + i * 8192 + k] = nil end
	end
end
local function join(lists, into, key, apart)
	local list = {}
	for i = apart and -1 or 0, apart and 1 or 0 do
		for k = -1, 1 do
			for _, v in ipairs(lists[key + i * (apart or 0) + k] or NONE) do list[#list + 1] = v end
		end
	end
	into[key] = list
	return list
end
-- On this path, up to at least 120 m further on and back
local function near(index, s)
	local key = rowKey(index, s)
	return merged[key] or join(rows, merged, key)
end
-- On any road, at least 100 m around
local function around(x, z)
	local key = squareKey(x, z)
	return joined[key] or join(squares, joined, key, 8192)
end
local onRoad = {} -- for each path the players on it: how far along it, the place across it, their speed and size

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
	if v.manner == "sidewalk" then return -(hw + WALK) end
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

-- Rows of road barriers that stand on a road: for each metre of a path how far right of its middle the row is. Traffic
-- keeps left of it. Worked out once, from the barriers in the map itself, so a row that is moved there counts as it stands.
local WALL = { sees = 40, slant = 0.2, room = 0.35 } -- metres ahead they start to move over, metres aside for each metre on, and metres they leave free
for _, part in ipairs(workspace:FindFirstChild("Landmarks") and workspace.Landmarks:GetChildren() or {}) do
	if part.Name == "Road barrier" then
		local here, half = part.Position, part.CFrame:PointToWorldSpace(Vector3.new(part.Size.X / 2, 0, 0))
		for _, path in ipairs(paths) do
			local middle, away, at = project(path, here.X, here.Z)
			local _, _, hw = pointAt(path, middle)
			if away < (hw + 1) * M and middle > 1 * M and middle < path.length - 1 * M then
				local ends = {}
				for i = -1, 1, 2 do
					local x, z = here.X + (half.X - here.X) * i, here.Z + (half.Z - here.Z) * i
					local s = project(path, x, z, at - 3, at + 3)
					local px, pz, dx, dz, y = pose(path, s, 0)
					if math.abs(y - here.Y) < 4 * M then table.insert(ends, { s = s / M, side = ((z - pz) * dx - (x - px) * dz) / M - part.Size.Z / 2 / M }) end
				end
				local a, b = ends[1], ends[2]
				if b and a.s > b.s then a, b = b, a end
				if b and math.min(a.side, b.side) > -1 then -- further left it would be the kerb side, and nothing stands there
					path.walls = path.walls or { from = math.huge, to = -math.huge }
					for k = math.floor(a.s), math.ceil(b.s) do
						local side = a.side + (b.side - a.side) * math.clamp((k - a.s) / math.max(b.s - a.s, 0.01), 0, 1)
						path.walls[k] = math.min(path.walls[k] or math.huge, side)
					end
					path.walls.from, path.walls.to = math.min(path.walls.from, math.floor(a.s)), math.max(path.walls.to, math.ceil(b.s))
				end
			end
		end
	end
end
-- How far right v may be here to keep left of such a row, and how many metres it has left before it would hit the row
-- where it rides now. Nothing where there is no row.
local function wallFor(v)
	local walls, s = v.path.walls, v.s / M
	if not walls or v.dir ~= 1 or s < walls.from - WALL.sees - v.long or s > walls.to + v.long then return end
	local most, left
	for k = math.floor(s - v.long / 2), math.ceil(s + v.long / 2 + WALL.sees) do
		if walls[k] then
			local side, ahead = walls[k] - v.width / 2 - WALL.room, math.max(k - s - v.long / 2 - 1, 0)
			most = math.min(most or math.huge, side + ahead * WALL.slant)
			if not left and v.side and v.side > side + WALL.room - 0.1 then left = ahead end
		end
	end
	return most, left
end

-- Whether this one goes to the other side of the road here, to get past the queue
local function cutQueue(v, zone, s)
	if v.cutDice >= v.habit.cuts * (lightColor(zone.stop, clock) == "Green" and 1 or 2.5) then return end
	v.zone = zone
	if cutSide(v, s) then v.manner, v.lane = "cutting", nil end
end
-- Fastest speed for the speed bumps and rumble strips ahead, until the back wheels are over them
local function bumpSpeed(v)
	local fastest = math.huge
	local function look(bumps, at) -- at: where the vehicle is, counted along the road these bumps are on
		for _, bump in ipairs(bumps or {}) do
			local gap = (bump.s - at) * v.dir
			if gap > -(v.long / 2 + 1) * M and gap < 120 * M then
				local over = bump.kind == "tall" and v.overTall or bump.kind == "bump" and v.overBump or math.max(v.want * BUMP.rumble, v.overBump)
				local left = math.max(gap - (v.long / 2 + 5) * M, 0) -- until the front wheels are nearly at it: brakes follow a little late
				fastest = math.min(fastest, math.sqrt(over * over + 2 * BUMP.brakes * M * left))
			end
		end
	end
	local path = v.path
	look(path.bumps, v.s)
	if path.into and v.dir == 1 and path.last - v.s < 120 * M then look(paths[path.into].bumps, path.intoAt + v.s - path.last) end
	return fastest
end

local function inSight(index, s) -- whether a vehicle that appeared here would do so too close to someone
	local x, z = pointAt(paths[index], s)
	for _, q in ipairs(watch) do
		local dx, dz = x - q.pos.X, z - q.pos.Z
		local away = math.sqrt(dx * dx + dz * dz)
		if away < q.around then return true end
		-- in front of them: within 70 degrees of where they are going, or in the strip straight ahead
		local front, side = dx * q.headX + dz * q.headZ, math.abs(dz * q.headX - dx * q.headZ)
		if front > 0 and away < q.ahead and (front > away * 0.34 or side < 80) then return true end
		-- further along the road they are on, whichever way it bends
		local me = q.here[index]
		if me and me.side then
			local along = (s - me.s) * ((me.speed or 0) < -2 and -1 or 1)
			if along > 0 and along < q.ahead then return true end
		end
	end
	return false
end
local function spawnVehicle(v, p, filling)
	local here = p.here
	-- A direction of a ride, or a crossing road or shortcut, close to the player
	local main, close = {}, {}
	for i, path in ipairs(paths) do
		if not path.fed and here[i].away < (path.ride and 300 or path.busy and 1400 or 700) and (v.kind == "Motorbike" or not path.small) then table.insert(path.ride and main or close, i) end
	end
	local jam = p.nearJam
	if jam and jam[v.kind] == 0 then jam = nil end -- a stretch with no extra of this kind does not change where they appear
	local from = #main > 0 and (#close == 0 or math.random() < (p.nearBusy and 0.7 or 0.85)) and main or close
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
		if (x - p.pos.X) ^ 2 + (z - p.pos.Z) ^ 2 > NEAR ^ 2 then s = further end
	else
		local forward = math.random() < 0.65
		local lo = forward and p.ahead or p.around
		local gap = lo + math.random() * (math.max(forward and p.far or FAR, lo + REACH.far) - lo)
		s = me.s + (forward and gap or -gap)
	end
	if s < 0 or s > path.length or noTraffic(path, s, true) or jam and (s < jam.from or s > jam.to) then return end
	local _, _, hw, two, _, wild, crowd, _, keep, walk = pointAt(path, s)
	hw, two = roadFor(v, hw, two, keep)
	local share = Crowds.Share[crowd] * p.part
	if not jam and v.rank > share then return end
	-- What came out for other players counts here as well, so a group does not bring a crowd each
	if p.others[v.kind] > 0 and p.own[v.kind] + p.others[v.kind] >= (v.kind == "Car" and CARS or MOTORBIKES) * share + (jam and jam[v.kind] or 0) then return end
	-- Never out of thin air near a player, the one it comes out for or another, on any road, and much further where they are heading
	if inSight(index, s) then return end
	v.walker = v.kind == "Motorbike" and math.random() < v.habit.sidewalk -- takes the sidewalk where that is easy
	if v.kind == "Motorbike" and wild and not path.cross and not path.small then
		local m = math.random()
		local wrong = v.habit.wrongWay * Crowds.WrongWay[crowd] -- they stay away from crowded roads
		if m < wrong then v.manner, v.dir = "lawan arah", -1
		elseif v.walker and walk then v.manner = "sidewalk" end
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
	v.path = path
	v.side = math.min(v.side, wallFor(v) or v.side)
	v.goal = v.side
	for _, o in ipairs(near(index, s)) do
		if o.active and math.abs(o.s - s) < 9 * M and math.abs(o.side - v.side) < (o.width + v.width) / 2 + 0.1 then return end
	end
	v.path, v.index, v.s = path, index, s
	Crash.mend(v)
	v.life = v.life + 1
	v.want = between(math.random() < (v.habit.fast or 0) and v.habit.fastKmh or v.habit.kmh) * KMH
	v.want = math.min(v.want, Specs.of(v.type).top * 0.97 * KMH) -- nobody goes faster than their vehicle can
	v.overBump, v.overTall = between(BUMP[v.kind] or BUMP.Car) * KMH, between(BUMP.tall) * KMH
	v.past = math.random() < v.habit.past and 1 + math.random() * 4 or 0 -- metres past the stop line where they wait
	v.sneaks, v.signals = math.random() < v.habit.sneaks, math.random() < v.habit.signals
	v.over, v.inch, v.blocked, v.through, v.lane, v.signal, v.startled = 0, 0, 0, nil, nil, 0, 0
	v.pushed, v.turning, v.signalLeft, v.swerve, v.annoyed, v.back, v.waited = false, 0, nil, nil, 0, false, 0
	v.wrongLeft, v.crossing = between(WRONG_WAY), false
	v.around, v.stopped, v.hindered, v.slide, v.tight, v.away, v.nearest = nil, 0, 0, 1, nil, 0, p
	v.keepLeft, v.keepRight = -math.huge, math.huge
	v.uturn, v.turnWait, v.rested = nil, 0, math.huge
	v.weaves, v.weave, v.weaveRest = math.random() < v.habit.weaves, nil, between(WEAVE.rest)
	if v.manner == "lawan arah" then v.want = math.min(v.want * 0.5, 22 * KMH) elseif path.small then v.want = v.want * 0.6 end
	v.speed, v.stuck, v.held, v.waiting, v.active = math.min(v.want * 0.7, bumpSpeed(v), v.manner == "sidewalk" and WALK_KMH * KMH or math.huge), 0, 0, false, true
	v.bendPath, v.think, v.lean, v.flip, v.yaw, v.x = nil, math.random() * 0.4, 0, 0, nil, nil
	v.nextMood, v.moodEnds, v.mood = 8 + math.random() * 40, 0, 1
	v.parked, v.seen = nil, nil
end

-- How a driver feels like driving right now, as a factor on the speed they like. Nobody holds one speed: it drifts
-- slowly, and now and then someone eases off for a few seconds (looking for an address, a phone), an angkot stops
-- for passengers, or a reckless rider opens the throttle.
local function ngetem(v, dt) -- an angkot that waits for passengers
	if v.type ~= "Angkot" or v.index ~= 1 or v.dir ~= 1 or not v.s then return false end
	if v.parked then
		v.parked = v.parked - dt
		if v.parked > 0 then return true end
		v.parked = nil
		return false
	end
	for i, km in ipairs(NGETEM.at) do
		local at = km * 1000 * M
		if not (v.seen and v.seen[i]) and v.s > at - 3 * M and v.s < at + 8 * M then
			v.seen = v.seen or {}
			v.seen[i] = true
			if math.random() < NGETEM.share then
				v.parked = between(NGETEM.seconds)
				return true
			end
		end
	end
	return false
end
local function mood(v, dt)
	v.phase = v.phase + dt
	if ngetem(v, dt) then return 0 end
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
-- Someone right beside counts as no room at all. mine: the players on this road, if they count too.
local function roomAt(v, side, others, mine)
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
	for _, me in ipairs(mine or NONE) do see(me.s, me.side, me.width, me.long, me.speed) end
	return room, theirs
end

-- Whether v can move over to this sideways place without making anyone behind it brake hard
local function clearBehind(v, side, others, mine)
	local function fine(s, at, width, long, speed)
		local gap = (v.s - s) * v.dir
		if gap < 0 or math.abs(at - side) > (width + v.width) / 2 + 0.2 or math.abs(at - v.side) < (width + v.width) / 2 then return true end
		return gap - (long + v.long) / 2 * M > math.max((speed - v.speed) * CARE.behind, 0) + 1 * M
	end
	for _, o in ipairs(others) do
		if o ~= v and o.active and o.dir == v.dir and not o.crash and not fine(o.s, o.side, o.width, o.long, o.speed) then return false end
	end
	for _, me in ipairs(mine or NONE) do if not fine(me.s, me.side, me.width, me.long, me.speed * v.dir) then return false end end
	return true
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
local function chooseGap(v, hw, two, others, mine)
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
	local room, theirs = roomAt(v, now, others, mine)
	if room < math.max(v.speed * 1.6, 7 * M) and theirs < v.want * 0.8 then
		if v.held < v.habit.patience then return end
		local best, bestScore = nil, room + theirs + 4 * M
		for _, place in ipairs(tries) do
			local side = sideFor(v, hw, two, place)
			local r, t = roomAt(v, side, others, mine)
			local score = r + t - math.abs(side - v.side) * M
			if r > 1.5 * M and score > bestScore and clearBehind(v, side, others, mine) then best, bestScore = place, score end
		end
		if best then change(v, best, sideFor(v, hw, two, best)) end
	elseif v.place ~= v.home and roomAt(v, sideFor(v, hw, two, v.home), others, mine) > 25 * M and clearBehind(v, sideFor(v, hw, two, v.home), others, mine) then
		change(v, v.home, sideFor(v, hw, two, v.home))
	end
end

-- Seconds until v would meet someone who comes the other way at this sideways place, or anywhere on the road if side is nil
local function oncoming(v, side)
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
	for _, o in ipairs(around(v.x, v.z)) do
		if o.active and o.x and o.path ~= v.path and (o.dx * v.dx + o.dz * v.dz) * o.dir < -0.5 then see(o.x, o.z, o.dx * o.dir * o.speed, o.dz * o.dir * o.speed, o.width) end
	end
	for _, p in ipairs(watch) do
		if not p.riding then see(p.pos.X, p.pos.Z, p.velocity.X, p.velocity.Z, p.width, p.long) end
	end
	return soonest
end
-- Lawan arah as most do it: stuck behind a queue, over the middle line, past a few, and back in
local function weave(v, hw, two, others, eager)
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
	local time = can and oncoming(v, not eager and WEAVE.over or nil) or 0
	if v.weave then
		if not can or v.weaveLeft < 0 or time < (eager and EAGER.back or v.nerve * 0.55) then
			v.weave, v.weaveRest, v.place, v.lane = nil, between(WEAVE.rest), 0.9 + math.random() * 0.1, nil -- back in, between the cars and the middle line
		end
	elseif can and (eager or v.weaveRest < 0 and v.held > 0.6) then
		v.nerve = math.random() < WEAVE.tight and WEAVE.stay or WEAVE.start
		local over = eager and math.max(hw * (0.3 + 0.3 * v.rank), WEAVE.over) or WEAVE.over
		if time > (eager and EAGER.free or v.nerve) and roomAt(v, over, others) > 6 * M then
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
local function wayRound(v, hw, two, others)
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
			if oncoming(v, side) < (v.stopped > 3 and 1 or 2.5) then return end -- after a while they take their turn
			cost = cost + 2
		end
		if roomAt(v, side, others) <= 0 then cost = cost + 2.5 end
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

-- Would it ride into somebody on foot, or push past them, by going from where it is to (x, z)? Not when they stand
-- behind its middle already: then it may drive clear of them; who walks there is gone in a moment. The last check of every step, whatever it had in mind.
local function ontoSomebody(v, x, z, dx, dz)
	for _, o in ipairs(hurdles) do
		if o.what == "person" and math.abs(o.x - x) + math.abs(o.z - z) < 8 * M and math.abs(o.y - v.y) < 4 * M then
			local function from(px, pz, ax, az)
				local mx, mz = (o.x - px) / M, (o.z - pz) / M
				return (mx * ax + mz * az) * v.dir, math.abs(mz * ax - mx * az)
			end
			local ahead, aside = from(x, z, dx, dz)
			if math.abs(ahead) < (v.long + o.long) / 2 and aside < (v.width + o.width) / 2 then
				local wasAhead, wasAside = from(v.x, v.z, v.dx, v.dz)
				if o.walks or wasAhead > 0 and ahead < wasAhead or aside < wasAside - 0.001 then return true end
			end
		end
	end
	return false
end

-- Looks at the bends ahead and remembers the one that asks for the lowest speed now: v.bend, where it is, and the
-- square of the speed for it. bendSpeed is then how fast v may go here to get down to that in time.
local function lookAhead(v)
	local path, s, dir, side = v.path, v.s, v.dir, v.side
	local pull = (BENDS[v.rider or v.kind] or BENDS.Motorbike) * M
	local _, _, dx, dz = pose(path, s, 0)
	local _, _, x3, z3 = pose(path, s + 28 * M * dir, 0)
	-- Signals before a sharp turn
	v.turning = v.signals and dx * x3 + dz * z3 < 0.75 and (dx * z3 - dz * x3 > 0 and 1 or -1) * dir or 0
	v.bendPath, v.bend, v.bendLimit = path, s, math.huge
	local lowest = math.huge
	for ahead = -10 * M, math.min(v.speed * v.speed / (2 * BENDS.brakes * M) + 8 * M, BENDS.sees * M), 2 * M do
		local on, at = path, s + ahead * dir
		if path.into and at > path.last and dir == 1 then on, at = paths[path.into], path.intoAt + at - path.last end
		local bend = bendAt(on, at)
		if math.abs(bend) > 0.002 then
			-- The lane on the inside of the bend is tighter. The speed counts along the middle of the path, and whoever is on
			-- the outside goes further in the same time.
			local middle = 1 / math.abs(bend)
			local radius = math.max(middle - (bend > 0 and side or -side) * M, 4 * M)
			local limit = pull * middle * middle / math.max(radius, middle * 0.7)
			local now = limit + 2 * BENDS.brakes * M * math.max(ahead, 0)
			-- 4 m back: the tail is still in the bend. After one that is too tight to steer through they first have to get straight.
			if now < lowest and (ahead >= -4 * M or radius <= 4 * M) then lowest, v.bend, v.bendLimit = now, at, limit end
			if on ~= path and now == lowest then v.bend = s + ahead * dir end
		end
	end
end
local function bendSpeed(v)
	if v.bendPath ~= v.path then lookAhead(v) end
	return math.sqrt(v.bendLimit + 2 * BENDS.brakes * M * math.max((v.bend - v.s) * v.dir - v.speed * 0.7, 0)) -- a bit early, because they ease into braking
end

-- Honking: pressed by a driver who is about to hit something in front, unless they honked a moment ago. The server
-- decides who honks and how; the players' sides make the sound. v.blast: seconds the horn is still busy.
-- Whether this one keeps quiet this time
local function holdsBack(v)
	if math.random() < HONKS_KEPT then return false end
	v.rest = between(HORN_REST)
	return true
end
local function blow(v, number, wait)
	v.rest = between(HORN_REST)
	v.blast = wait
	for _, length in ipairs(number == 0 and Horns[v.horn].blasts or Horns.Spam[number]) do v.blast = v.blast + length end
	tell(v.x, v.z, Horns.Reach + 60 * M, nil, "honk", v.id, number, wait)
end
local function honk(v, away, p, atPlayer)
	if v.rest > 0 or v.blast or away > Horns.Reach or (p.quiet > 0 and not (atPlayer and p.quiet < HONKS_APART - 0.3)) then return end
	if holdsBack(v) then return end
	p.quiet = HONKS_APART
	blow(v, 0, 0.1 + math.random() * 0.2) -- the time to react
	v.honks = (v.honks or 0) + 1
end
-- Honking away, for the junction: short and long, and everyone in their own rhythm
local function spam(v, within)
	if v.blast or math.random() > HONK_SHARE[v.kind] then return end
	blow(v, math.random(#Horns.Spam), math.random() * within)
	v.spams = (v.spams or 0) + 1
end
local function restHorn(v, dt)
	v.rest = v.rest - dt
	if v.blast then v.blast = v.blast > dt and v.blast - dt or nil end
end
-- After a crash some of those close by honk long and angrily
Crash.traffic(vehicles, function(v)
	if v.blast or v.rest > 0 or not v.x or holdsBack(v) then return end
	blow(v, math.random(#Horns.Spam), 0.3 + math.random() * 0.5)
end, tell)
-- Would v hit this if nobody braked hard? gap in studs to it, closing speed, sideways distance now and how fast that
-- changes (studs), and how far apart the two have to pass
local function nearMiss(gap, closing, aside, drift, room)
	if closing < 4 * M or gap < 0 then return false end
	local time = gap / closing
	return time < 1.5 and closing * closing / (2 * math.max(gap, 1)) > 4.5 * M and math.abs(aside + drift * time) < room
end

-- Riders who wait past the line or use the wrong side: everyone else has to look out for them
local inTheWay, wayCount = {}, 0
-- Is anyone from another road about to come past here?
local function clear(v)
	for _, o in ipairs(around(v.x, v.z)) do
		if o.active and o.x and o.path ~= v.path and o.speed > 1.5 * M then
			local x, z = v.x + v.dx * 5 * M - o.x, v.z + v.dz * 5 * M - o.z
			local forward = (x * o.dx + z * o.dz) * o.dir
			if forward > -4 * M and forward < o.speed * 3 + 4 * M and math.abs(z * o.dx - x * o.dz) < 6 * M then return false end
		end
	end
	return true
end

-- Is there room to make this U-turn now: in the opening, and on the other side?
local function turnBlocked(way)
	local pts = way.path.points
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		if workspace:Raycast(Vector3.new(a.x, a.y + 0.2 * M, a.z), Vector3.new(b.x - a.x, 0, b.z - a.z)) then return true end
	end
	return false
end

local function turnFree(v, way)
	for _, o in ipairs(near(way.index, 0)) do if o.active and o.s < 9 * M then return false end end
	local turn = way.path
	if turn.facing and near(turn.facing, 0)[1] then return false end -- no room for two
	local pushing = v.turnWait > U_TURN.wait
	local seconds, least = pushing and U_TURN.pushy or U_TURN.free, (pushing and 2 or 5) * M
	local function inWay(s, side, speed, long)
		local gap = turn.intoAt - s
		return side > turn.exit - 2.2 and gap > -(long / 2 + v.long) * M and gap - long / 2 * M < math.max(speed, 0) * seconds + least
	end
	for _, o in ipairs(near(turn.into, turn.intoAt)) do
		if o ~= v and o.active and inWay(o.s, o.side, o.speed, o.long) then return false end
	end
	for _, me in ipairs(onRoad[turn.into] or NONE) do
		if inWay(me.s, me.side, me.speed, me.long) then return false end
	end
	return true
end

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
				for _, o in ipairs(near(i, s)) do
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

-- The players ---------------------------------------------------------------
-- Half the length and half the width of what a player rides, as seen along a road in direction (dx, dz), in metres
local function extent(p, dx, dz)
	if not p.bus then return 1, 0.5 end -- p.bus: the hidden box of the bus or the car they drive
	local along = math.min(math.abs(p.busX * dx + p.busZ * dz), 1)
	local crooked = math.sqrt(1 - along * along)
	return p.half * along + p.halfWide * crooked + 0.1, p.halfWide * along + p.half * crooked + 0.05
end
-- How deep vehicle v would stand in the bus of player p, in metres, once it is `on` metres further along
-- and `over` metres to the right of its road. Both boxes are
-- turned the way they stand; below 0 is the room between them.
local function intoBus(p, v, on, over)
	local x = (v.x - p.pos.X) / M + v.dx * v.dir * on - v.dz * over
	local z = (v.z - p.pos.Z) / M + v.dz * v.dir * on + v.dx * over
	local fx, fz, long, wide = v.dx, v.dz, v.long / 2, v.width / 2
	local along, crooked = math.abs(p.busX * fx + p.busZ * fz), math.abs(p.busX * fz - p.busZ * fx)
	return math.min(
		p.half + long * along + wide * crooked - math.abs(x * p.busX + z * p.busZ),
		p.halfWide + long * crooked + wide * along - math.abs(z * p.busX - x * p.busZ),
		long + p.half * along + p.halfWide * crooked - math.abs(x * fx + z * fz),
		wide + p.half * crooked + p.halfWide * along - math.abs(z * fx - x * fz))
end
local everyone = {}
-- Where this player is now. Returns false while they have no character.
local function find(p)
	local character = p.player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	local pos, velocity = hrp.Position, hrp.AssemblyLinearVelocity or Vector3.new(0, 0, 0)
	-- In the bus the player sits at the front: everyone looks at the whole bus instead
	local seat = character:FindFirstChild("Humanoid") and character.Humanoid.SeatPart
	local bus = seat and seat.Parent and (seat.Parent:FindFirstChild("Body") or seat.Parent:FindFirstChild("Shell"))
	if bus then
		pos = bus.Position
		local look = bus.CFrame.LookVector
		local flat = math.max(math.sqrt(look.X ^ 2 + look.Z ^ 2), 0.001)
		p.busX, p.busZ = look.X / flat, look.Z / flat
		local car = bus.Name == "Shell"
		p.half, p.halfWide = car and bus.Size.Z / 2 / M or 6, car and bus.Size.X / 2 / M or 1.25
	end
	-- What arrives here is a moment old: they are a bit further by now
	pos = pos + velocity * (math.clamp(p.player:GetNetworkPing(), 0, 0.2) + 0.03)
	-- Taken somewhere else: everything has to be looked up again, and the road there is filled at once
	local pace, passed = math.sqrt(velocity.X ^ 2 + velocity.Z ^ 2), math.max(clock - (p.foundAt or clock), 0)
	local moved = p.pos and (pos - p.pos).Magnitude or math.huge
	if moved > 150 then p.here, p.fill = {}, 3 end
	local before = p.pace or 0
	p.landed = moved > REACH.jump * M + math.max(2 * passed * math.max(pace, before), REACH.late * math.min(pace, before))
	-- How far they could get, see REACH
	local gains = passed > 0 and not p.landed and (pace - p.pace) / passed or 0
	p.gains = math.clamp((p.gains or 0) + (gains - (p.gains or 0)) * math.min(passed * 3, 1), 0, 12 * M)
	local top = math.max(math.min(pace + math.max(p.gains, REACH.least * M) * REACH.seconds, REACH.top * KMH), pace)
	p.reach = (pace + top) / 2 * REACH.seconds
	p.ahead, p.around = math.max(AHEAD, p.reach), math.max(NEAR, p.reach / 2)
	p.far = math.max(FAR, p.ahead + REACH.far)
	p.pos, p.velocity, p.bus, p.pace, p.foundAt = pos, velocity, bus, pace, clock
	-- Where they are heading: the way they move, or the way they face before they have moved
	local head = velocity.X ^ 2 + velocity.Z ^ 2 > 9 and velocity or not p.headX and hrp.CFrame and hrp.CFrame.LookVector
	local flat = head and math.sqrt(head.X ^ 2 + head.Z ^ 2) or 0
	if flat > 0.001 then p.headX, p.headZ = head.X / flat, head.Z / flat end
	p.headX, p.headZ = p.headX or 0, p.headZ or 0
	p.width, p.long = bus and 2 * p.halfWide + 0.1 or 0.8, bus and 2 * p.half or 2
	p.onBus = p.player:GetAttribute("OnBus") == true
	-- In a bus or a train the traffic does not mind the player
	p.riding = p.onBus or p.player:GetAttribute("OnTrain") == true
	return true
end
-- One path in each step is looked up from end to end, the near ones every time around the last spot
local function locate(p)
	local pos, velocity, here = p.pos, p.velocity, p.here
	p.turn = p.turn % #paths + 1
	for i, path in ipairs(paths) do
		local me = here[i]
		if not me or me.away < 1500 or i == p.turn then
			local s, away, at
			if me and i ~= p.turn then s, away, at = project(path, pos.X, pos.Z, me.at - 12, me.at + 12) else s, away, at = project(path, pos.X, pos.Z) end
			-- Runs the red at the big junction: whoever has green there lets them know
			if me and path.busy and away < 12 * M and s > me.s and s - me.s < 8 * M then
				for _, stop in ipairs(path.stops) do
					if stop.busy and me.s < stop.s and s >= stop.s and lightColor(stop, clock) == "Red" and not p.riding then
						p.angry, p.angryPhase = clock, stop.phase
					end
				end
			end
			me = me or {}
			here[i] = me
			me.s, me.away, me.at, me.side, me.speed = s, away, at, nil, nil
			me.width, me.long = p.width, p.long
			if away < 12 * M then
				local x, z, dx, dz, y = pose(path, s, 0)
				if math.abs(pos.Y - y) < 4 * M then
					me.side = ((pos.Z - z) * dx - (pos.X - x) * dz) / M
					me.speed = velocity.X * dx + velocity.Z * dz
					if p.bus then
						local long, wide = extent(p, dx, dz)
						me.width, me.long = 2 * wide, 2 * long
					end
				end
			end
		end
		me = here[i]
		if me.side then put(onRoad, i, me) end
	end
	p.nearJam = nil
	local nearest = FAR
	for _, jam in ipairs(here[1].away < 300 and jams or NONE) do
		local off = math.max(jam.from - here[1].s, here[1].s - jam.to, 0) -- the stretch closest to the player, not the last in the list
		if off < nearest then p.nearJam, nearest = jam, off end
	end
	p.nearBusy = busy and (pos.X - busy.x) ^ 2 + (pos.Z - busy.z) ^ 2 < (400 * M) ^ 2
end
-- The player a vehicle has to look out for: the closest one, and how far away they are
local function closest(v)
	local best, least = watch[1], math.huge
	for _, p in ipairs(watch) do
		local away = (p.pos.X - v.x) ^ 2 + (p.pos.Z - v.z) ^ 2
		if away < least then best, least = p, away end
	end
	return best, math.sqrt(least)
end
-- How many each player has round them already, of their own set and of others. Also how much of a full crowd everyone gets.
local function count()
	local groups = 0
	for i, p in ipairs(watch) do
		p.own, p.others = { Car = 0, Motorbike = 0 }, { Car = 0, Motorbike = 0 }
		local alone = true
		for k = 1, i - 1 do if (watch[k].pos - p.pos).Magnitude < NEAR then alone = false break end end
		if alone then groups = groups + 1 end
	end
	for _, p in ipairs(watch) do p.part = math.min(FULL_FOR / math.max(groups, 1), 1) end
	if #watch < 2 then return end
	for _, set in ipairs(sets) do
		for _, v in ipairs(set) do
			if v.active and v.x then
				for _, p in ipairs(watch) do
					if (p.pos.X - v.x) ^ 2 + (p.pos.Z - v.z) ^ 2 < FAR * FAR then
						local which = set.owner == p and p.own or p.others
						which[v.kind] = which[v.kind] + 1
					end
				end
			end
		end
	end
end
local function retire(v)
	v.active, v.blast = false, nil
end

local held = 0 -- how long the lights of the big crossing were held back so far
-- While somebody is in the queue there, its green stays on a bit longer
local function holdGreen(dt)
	local more = false
	for i, path in ipairs(paths) do
		for _, stop in ipairs(path.busy and path.ride and path.stops or NONE) do
			local t = stop.busy and (clock - stop.start) % stop.cycle
			if t and t < 2 then busy.more = 0 end
			if t and t < stop.green and t > stop.green - 0.3 and busy.more < GREEN_MORE then
				for _, p in ipairs(watch) do
					local me = p.here[i]
					local gap = me.away < 12 * M and (stop.s - me.s) / M or -1
					if gap > -4 and gap < GREEN_FROM and (me.speed or 0) > -1 * M then more = true end
				end
			end
		end
	end
	if more then
		busy.more, held = busy.more + dt, held + dt
		Roads.hold(held)
		workspace:SetAttribute("LightShift", held)
	end
	for _, stop in ipairs(busy.arms) do
		local now = lightColor(stop, clock)
		if now == "Green" and stop.now and stop.now ~= now then stop.turned = clock end
		stop.now = now
	end
end

local frame, laid = 0, 0
local function step(dt)
	frame = frame + 1
	watch = {}
	for _, p in ipairs(everyone) do if find(p) then table.insert(watch, p) end end
	if not watch[1] then return end
	onRoad = {}
	for _, p in ipairs(watch) do
		locate(p)
		p.quiet = p.quiet - dt
	end
	if busy then holdGreen(dt) end
	-- The U-turns are laid out one by one, because each has to find its roads
	if laid < #Openings and Roads.hasTurns then
		laid = laid + 1
		Roads.lay(laid)
	end
	Crash.step(dt, clock, watch)

	-- In a race lobby without traffic the roads are empty (RaceLobby sets this). What was there goes at once.
	local wanted = false
	for _, p in ipairs(watch) do
		p.empty = p.player:GetAttribute("NoTraffic") == true
		if p.empty then p.fill = 3 else wanted = true end
	end
	for _, set in ipairs(sets) do
		if set.owner and set.owner.empty or not wanted then
			for _, v in ipairs(set) do if v.active and not v.crash then retire(v) end end
		end
	end

	-- Put down somewhere else, at the start, by a skip or by the button back to the road: nobody stands there, and nobody
	-- comes from close by. Further off than REACH.cleared only what no other player sees.
	for _, p in ipairs(watch) do
		for _, v in ipairs(p.landed and vehicles or NONE) do
			if v.active and v.x and not v.crash then
				local away = math.sqrt((v.x - p.pos.X) ^ 2 + (v.z - p.pos.Z) ^ 2)
				local goes = away < REACH.cleared * M or p.fill == 3 and away < p.around
				for _, q in ipairs(goes and away >= REACH.cleared * M and watch or NONE) do
					if q ~= p and (v.x - q.pos.X) ^ 2 + (v.z - q.pos.Z) ^ 2 < AHEAD ^ 2 then goes = false end
				end
				if goes then retire(v) end
			end
		end
	end

	rows, merged, squares, joined = {}, {}, {}, {}
	for _, v in ipairs(vehicles) do if v.active then add(v) end end
	count()
	for _, p in ipairs(watch) do
		if not p.set and not p.empty then p.set = takeSet(p) end
		local tries = p.fill > 0 and math.huge or SPAWN_TRIES
		-- goes on where it stopped the last time, or those at the end of the list would hardly ever come out
		for _ = 1, p.empty and 0 or #p.set do
			if tries < 1 then break end
			p.upNext = (p.upNext or 0) % #p.set + 1
			local v = p.set[p.upNext]
			if not v.active and (p.nearJam or not v.extra) then
				tries = tries - 1
				for _ = 1, p.fill > 0 and 8 or 2 do
					spawnVehicle(v, p, p.fill > 0)
					if v.active then break end
				end
				if v.active then
					add(v)
					p.own[v.kind] = p.own[v.kind] + 1
				end
			end
		end
		if not p.empty then p.fill = p.fill - 1 end
	end

	for i, path in ipairs(paths) do
		for _, stop in ipairs(path.stops) do
			-- how full the crossing behind this light is, with those on the same road and with those from the others
			local inside, box = 0, (stop.busy and BOX_BIG or BOX) * M
			local seen = false
			for _, p in ipairs(watch) do
				local me = p.here[i]
				if me.away < 700 and (path.cross or math.abs(stop.s - me.s) < 900) then seen = true break end
			end
			if seen then
				for _, o in ipairs(near(i, stop.s)) do
					if o.active and o.dir == 1 and o.s > stop.s + 5 * M and o.s < stop.s + box and o.speed < 1 * M then
						inside = inside + (o.kind == "Car" and 1 or 0.4)
					end
				end
				for _, o in ipairs(stop.x and around(stop.x, stop.z) or NONE) do
					if o.active and o.index ~= i and o.speed < 1.5 * M and (o.x - stop.x) ^ 2 + (o.z - stop.z) ^ 2 < (13 * M) ^ 2 then
						inside = inside + (o.kind == "Car" and 1 or 0.4)
					end
				end
			end
			stop.inside = inside
		end
	end

	local lastWay = wayCount
	wayCount = 0
	for number, v in ipairs(vehicles) do
		if v.crash then -- a wreck is moved by Crash, and the others still see it in their way
			restHorn(v, dt)
		elseif v.active then
			local path, others, mine = v.path, near(v.index, v.s), onRoad[v.index]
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
						if o.away and math.random() < TIGHT_SHARE then honk(o, o.away, o.nearest, false) end
					end
					if o.side > v.side then rightmost = math.min(rightmost, o.side - apart) else leftmost = math.max(leftmost, o.side + apart) end
				end
				-- Also gives way to whoever is ahead where the road narrows and both lanes become one
				if o ~= v and o.active and o.dir == v.dir and not o.crash and math.min(math.abs(o.side - v.side), math.abs(o.goal - v.goal)) < (o.width + v.width) / 2 then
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
						-- Along the road, not straight ahead: in a bend that can be someone who waits beside it
						local there = v.s + ahead_ * v.dir
						if ahead_ > 5 * M and there > 0 and there < path.length then
							local mx, mz, mdx, mdz = pose(path, there, 0)
							side = ((o.z - mz) * mdx - (o.x - mx) * mdz) / M - v.side
						end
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
							if v.speed < 1 * M and gap < 4 * M then v.blocked = v.blocked + dt end
							if v.blocked > 2.5 then o.pushed = true end -- they get out of the way
						end
					end
				end
			end
			-- Close to where its road runs into a ride: those already there are ahead too
			if path.into and path.last - v.s < 40 * M then
				for _, o in ipairs(near(path.into, path.intoAt)) do
					if o.active and o.dir == 1 and math.abs(o.side - v.side - (path.exit or 0)) < (o.width + v.width) / 2 then
						local gap = o.s - path.intoAt + path.last - v.s
						if gap > 0 then
							gap = gap - (o.long + v.long) / 2 * M - 1.2 * M
							if gap < free then free, ahead, waiting = gap, o.speed, o.waiting and gap < 15 * M end
						end
					end
				end
			end
			local p, away = closest(v)
			v.away, v.nearest = away, p
			local pos, velocity, riding = p.pos, p.velocity, p.riding
			local px, pz = pos.X - v.x, pos.Z - v.z
			local forward = (px * v.dx + pz * v.dz) * v.dir
			local across = math.abs(pz * v.dx - px * v.dz)
			local level = math.abs(pos.Y - v.y) < 4 * M
			-- You are right beside: never moves over into you
			local yourLeft, yourRight = -math.huge, math.huge
			local yourLong, yourWide = extent(p, v.dx, v.dz) -- half of each; 1 and 0.5 on a motorbike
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
			if danger or atPlayer then honk(v, away, p, atPlayer) end
			if p.nearBusy and away < Horns.Reach then
				for _, stop in ipairs(path.stops) do
					if stop.busy and v.dir == 1 then
						local gap = stop.s - v.s
						if stop.turned and clock - stop.turned < dt * 1.5 and gap > 0 and gap < 70 * M and v.speed < 3 * M then spam(v, 1.8) end
						-- not all in the same moment: whoever comes up in the next seconds joins in
						if clock - p.angry < 4 and stop.phase ~= p.angryPhase and math.abs(gap) < 80 * M and v.angry ~= p.angry then
							v.angry = p.angry
							spam(v, 1.2)
						end
					end
				end
			end
			restHorn(v, dt)
			local close = level and across < 2.4 * M and math.abs(forward) < 12 * M
			-- slip: how fast v may go to be beside you by the time it gets to you. limit: the room left before it would hit you
			local yours = (velocity.X * v.dx + velocity.Z * v.dz) * v.dir -- your speed in their direction
			local touch = (v.width / 2 + yourWide) * M -- closer than this sideways, v can't pass
			local slip, limit, calm = math.huge, nil, math.huge
			-- You are moving over in front of them: they let you in, as if you were there already
			local cutsIn = false
			if level and not riding and forward > (v.long * 0.35 + yourLong - 1) * M and across >= touch and across < touch + 5 * M then
				local aside, drift = pz * v.dx - px * v.dz, velocity.Z * v.dx - velocity.X * v.dz
				local soon = aside + drift * CARE.sees
				cutsIn = aside * drift < 0 and (math.abs(soon) < touch or soon * aside < 0)
			end
			if alongside and across < touch and forward < (v.long * 0.35 + yourLong - 1) * M then
				slip = 5 * KMH -- against each other already: rolls on slowly, so neither gets stuck
			elseif cutsIn and forward < (v.long / 2 + yourLong + 1) * M then
				slip = math.max(yours * 0.8, 8 * KMH) -- still half beside them: drops back
			elseif forward > 0 and level and (across < touch or cutsIn) then
				local gap = forward - (v.long / 2 + yourLong + 0.1) * M
				if v.swerve and v.hindered < 0.3 then
					limit = gap
					slip = math.max(yours, 0) + math.max(gap, 0) / (math.max(touch - across, 0) / (v.slide * M) * 1.2 + 0.1)
				elseif gap < free then
					free, ahead, waiting = gap, math.max(yours, 0), false
				end
			elseif level and not riding and math.abs(forward) < (v.long / 2 + yourLong + 1) * M and across < touch + 0.8 * M and yours < 5 * M then
				slip = (v.kind == "Car" and 20 or 32) * KMH -- squeezes past you
			end
			-- A bus is long and stands across the lane in a bend: nobody drives into its side. Who waits beside one that stands
			-- still may brush past its corner after a while, or the road would stay closed.
			if p.bus and level and v.x and math.abs(forward) < 14 * M and across < 10 * M then
				local pace = v.speed / M
				local soon = intoBus(p, v, 0.4 + pace * pace / 12, 0)
				local stands = velocity.Magnitude < 1 * M
				if soon > (stands and (v.pressed or 0) > 3 and 0.35 or 0.05) and soon > intoBus(p, v, 0, 0) + 0.01 then
					limit = 0
					v.pressed = (v.pressed or 0) + dt
				elseif not stands or across > 8 * M then
					v.pressed = 0
				end
			end
			-- Everyone else who is close: stops behind them and does not move over into them either
			for _, q in ipairs(#watch > 1 and watch or NONE) do
				local qx, qz = q.pos.X - v.x, q.pos.Z - v.z
				if q ~= p and not q.riding and qx * qx + qz * qz < (60 * M) ^ 2 and math.abs(q.pos.Y - v.y) < 4 * M then
					local ahead_, aside = (qx * v.dx + qz * v.dz) * v.dir, (qz * v.dx - qx * v.dz) / M
					local long, wide = extent(q, v.dx, v.dz)
					local apart = v.width / 2 + wide
					if math.abs(ahead_) < (v.long / 2 + long + 0.2) * M and math.abs(aside) < apart + 2.5 then
						if aside > 0 then yourRight = math.min(yourRight, v.side + aside - apart - 0.1) else yourLeft = math.max(yourLeft, v.side + aside + apart + 0.1) end
					end
					if math.abs(aside) < apart and ahead_ > (v.long * 0.35 + long - 1) * M then
						local gap = ahead_ - (v.long / 2 + long + 0.1) * M
						if gap < free then free, ahead, waiting = gap, math.max((q.velocity.X * v.dx + q.velocity.Z * v.dz) * v.dir, 0), false end
					end
				end
			end
			local past = false -- stands past the stop line
			if v.dir == 1 then
				for _, stop in ipairs(path.stops) do
					local line = stop.s - v.s - v.long / 2 * M
					local gap = line + (v.past + v.over) * M
					if v.pushed and line < 0 and gap > -1 then
						v.pushed = false
						if stop.wild then v.through = stop end -- elsewhere nobody runs a red, not even to make way
					end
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
					if gap < 5 * M and v.turnWait == 0 and turnBlocked(way) then
						way = nil -- no opening here any more
					elseif path.walls and gap < 2 * M and v.speed < 1 * M and math.abs(v.side - way.side) > 0.8 then
						way = nil -- did not get over after the row of barriers: rides on, and does not hold up the lane
					elseif not turnFree(v, way) then
						if gap < free then free, ahead, waiting = gap, 0, true end
						if gap < 3 * M then v.turnWait = v.turnWait + dt end
						if v.turnWait > 40 and not way.always then way = nil end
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
					if forward < 18 * M then honk(v, away, p, true) end
					-- a motorbike may also use the edge of the sidewalk on its left, where people ride like that
					local edge = v.kind == "Motorbike" and v.dir == 1 and select(10, pointAt(path, v.s)) and 1.1 or 0.5
					local most
					for way = -1, 1, 2 do
						for _, gap in ipairs({ 0.45, 0.15 }) do
							local side = you + way * (touch / M + gap)
							if side > v.width / 2 - hw - edge and side < (two and v.kind == "Car" and -v.width / 2 or hw - v.width / 2 + (two and 0.4 or -0.2)) then
								local room = math.min(roomAt(v, side, others), 40 * M)
								-- on the side of those who come the other way only when it is free
								if two and side + v.width / 2 > 0.3 then
									if room < 3 * M then room = nil end
									for _, o in ipairs(around(v.x, v.z)) do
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
					v.scare = pos -- who gave them a fright
					if v.startled <= 0 then honk(v, away, p, true) end
					v.startled = 0.9
					if v.lane then v.laneIn = math.max(v.laneIn, 1.2) end -- lets you in first
				end
			end
			-- After a crash: round what lies there, or stop before it
			if hurdles[1] then
				local side, first, move = wayRound(v, hw, two, others)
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
							limit = math.min(limit or math.huge, gap)
							slip = math.min(slip, math.max(gap, 0) / (move / v.slide * 1.2 + 0.1))
						elseif gap < free then free, ahead, waiting = gap, 0, false end
					end
				else v.around = nil end
			else
				v.around = nil
			end
			local wall, wallLeft = wallFor(v)
			local merges = wall and v.speed < 1 * M -- in the queue to get past the row
			v.waiting = waiting or merges
			if v.speed > 1.5 * M then v.blocked = 0 end
			-- The lane change it was signalling for
			if v.lane then
				v.laneIn = v.laneIn - dt
				if v.laneIn <= 0 and clearBehind(v, v.laneSide, others, mine) then v.place, v.lane, v.signalLeft = v.lane, nil, 1.2
				elseif v.laneIn < -5 then v.lane, v.signal = nil, 0 end -- nobody lets them in: stays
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
				lookAhead(v)
				if (v.weaves or v.weave or eager) and not v.uturn then
					weave(v, hw, two, others, eager)
					if v.weave then v.think = 0.15 end
				end
				if not v.weave and not v.uturn and not path.turn then chooseGap(v, hw, two, others, mine) end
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
							path, others = v.path, near(on, at)
							_, _, hw, two = pointAt(path, at)
						end
					end
				end
			end

			-- Speed: heads for the speed this driver likes here and now, and keeps a following distance that grows
			-- with speed (the "intelligent driver model")
			local width = two and hw or 2 * hw
			local like = math.max(math.min(v.want * math.clamp(0.72 + width * 0.06, 0.8, 1.3) * mood(v, dt) * Crowds.Speed[crowd], bendSpeed(v), (v.crossing and 12 or v.manner == "cutting" and 18 or 108) * KMH), 0.1)
			like = math.max(math.min(like, Crash.look(v, dt), slip, calm, v.weave and 42 * KMH or v.manner == "sidewalk" and WALK_KMH * KMH or math.huge), 0.1) -- slows down to look at a crash
			local bumpy = (path.bumps or path.into) and bumpSpeed(v) or math.huge
			like = math.min(like, bumpy)
			if v.uturn then like = math.min(like, math.sqrt((U_TURN.kmh * KMH) ^ 2 + 3.2 * M * math.max(v.uturn.s - v.s, 0))) elseif path.turn then like = math.min(like, U_TURN.kmh * KMH) end
			-- Wants back in but someone is right beside: drops back until there is a gap
			if two and not v.weave and not v.swerve and v.dir == 1 and v.manner == "normal" and v.kind == "Motorbike" and v.side > -0.15 and leftmost > v.side - 0.1 then like = math.min(like, 7 * KMH) end
			local pickup, brake = habit.pickup * M, 3 * M
			if v.speed > bumpy + 1.5 * M then brake = 5 * M end -- came onto this road with a bump right ahead
			-- what this model can really do at this speed, as far as this driver opens the throttle
			local power = Specs.pull(v.type, v.speed / KMH) * M
			local gain = power * habit.throttle
			-- nobody dawdles at a green that short
			if p.nearBusy and v.speed < 7 * M then pickup, gain = pickup * 1.6, math.min(gain * 1.6, power) end
			local change
			if v.speed > like then change = -math.min((v.speed - like) * 1.5, brake) else change = gain * (1 - (v.speed / like) ^ 4) end
			if free < 80 * M then
				local distance = 0.6 * M + math.max(v.speed * habit.gap + v.speed * (v.speed - ahead) / (2 * math.sqrt(pickup * CARE.brakes * M)), 0)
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
			if limit then v.speed = math.min(v.speed, math.sqrt(2 * BRAKE * 1.4 * math.max(limit, 0)) + (v.around and 0 or math.max(yours, 0)), math.max(limit, 0) / dt) end
			if wallLeft and wallLeft > 0 then v.speed = math.min(v.speed, math.sqrt(2 * 3 * M * wallLeft * M), wallLeft * M / dt) end -- not over in time: waits before the row
			local before, sideBefore, pathBefore = v.s, v.side, path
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
				if not turnBlocked(v.uturn) and v.manner == "normal" and math.abs(v.side - v.uturn.side) < 0.8 then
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
						if not turnBlocked(w) and math.random() < (w.share or jam and jam.share or U_TURN.share) then
							v.uturn, v.turnWait, v.place, v.lane, v.signal, v.signalLeft = w, 0, 1, nil, 1, nil
							break
						end
					end
				end
			end
			if on then
				v.index, v.path, v.s = on, paths[on] or turns[on - #paths], at
				path = v.path
				_, _, hw, two, _, _, _, _, keep = pointAt(path, at)
				hw, two = roadFor(v, hw, two, keep)
			end
			v.stuck = (v.speed < 1 and not waiting and v.mood > 0) and v.stuck + dt * (merges and 0.1 or 1) or 0

			-- Sideways, no faster than a real vehicle could
			local _, _, nextHw, nextTwo, _, wildAhead, _, _, nextKeep, walkAhead = pointAt(path, v.s + 15 * M * v.dir)
			nextHw, nextTwo = roadFor(v, nextHw, nextTwo, nextKeep)
			if v.manner == "lawan arah" and not wildAhead then
				v.manner, v.dir, v.flip, v.place, v.home = "normal", 1, math.pi, 0, 0 -- turns round where the calm part begins
			elseif v.manner == "sidewalk" and not walkAhead then
				v.manner, v.place, v.home = "normal", 0, 0
			elseif v.walker and walkAhead and v.held > 1 and v.manner == "normal" and v.dir == 1 and not v.uturn and not v.weave and select(10, pointAt(path, v.s)) then
				v.manner = "sidewalk" -- up the kerb, past the queue
			end
			if merging and v.path == path and path.into then hw, nextHw = merging, merging end
			v.goal = v.around or v.swerve or v.weave and v.weaveTo or sideFor(v, nextHw, nextTwo)
			if toTurn and not v.around and not v.swerve then v.goal = toTurn end
			local to = (v.weave and v.weaveTo or toTurn or sideFor(v, hw, two)) - v.side
			if v.swerve then -- not further than the road is wide here
				local edge = v.kind == "Motorbike" and v.dir == 1 and walkAhead and 1.1 or 0.5
				to = math.clamp(v.swerve, v.width / 2 - math.min(hw, nextHw) - edge, math.max((two or nextTwo) and v.kind == "Car" and -v.width / 2 or math.min(hw, nextHw) - v.width / 2 + (two and nextTwo and 0.4 or -0.2), v.width / 2 - math.min(hw, nextHw))) - v.side
			end
			if dodge and v.manner == "normal" then to = math.clamp(dodge, -(hw - v.width / 2), two and -v.width / 2 or hw - v.width / 2) - v.side end
			if v.around then to = v.around - v.side end
			-- Keeps some room beside you, as far as the lane allows
			if yourRight < math.huge and v.side > yourRight - CARE.room then to = math.min(to, math.max(yourRight - CARE.room, v.width / 2 - hw) - v.side)
			elseif yourLeft > -math.huge and v.side < yourLeft + CARE.room then to = math.max(to, math.min(yourLeft + CARE.room, two and v.side < 0 and -v.width / 2 or hw - v.width / 2) - v.side) end
			if path ~= pathBefore then wall = nil end
			if wall then to, v.goal = math.min(to, wall - v.side), math.min(v.goal, wall) end
			local most, quick = nil, 2.5
			local pace = v.speed / M
			if v.crossing then most = 3.2
			elseif v.swerve or dodge or v.around or v.weave or two and v.side > 0 then
				quick = 5
				if v.kind == "Car" then most = math.clamp(pace * 0.4, 0.8, 2.4) else most = math.clamp(pace * 0.5, 1.5, 3.4) end
			elseif v.kind == "Car" then most = math.min(pace * (wall and toTurn and 0.4 or 0.2), 1.2) -- little room between the row and the turn behind it
			elseif v.manner == "cutting" then most = math.min(pace * 0.6, 4)
			else most = math.min(0.35 + pace * 0.25, v.rider == "Reckless" and 2.6 or 1.6) end
			if wall and v.side > wall then quick, most = 5, math.max(most, v.kind == "Car" and math.clamp(pace * 0.4, 0.4, 3) or 2) end
			local step = math.clamp(to * math.min(dt * quick, 1), -most * dt, most * dt)
			local meant = math.abs(step)
			if math.abs(v.side) <= hw - v.width / 2 + 0.1 then v.back = false end
			if v.manner == "normal" and not v.back and not v.swerve and not v.around and math.abs(v.side) > hw - v.width / 2 + 0.1 then
				local quickest = v.kind == "Car" and math.clamp(pace * 0.4, 0.3, 4) or 4
				step = math.clamp(to * math.min(dt * 2.5, 1), -quickest * dt, quickest * dt) -- the road got narrower
			elseif step > 0 then
				step = math.clamp(rightmost - v.side, 0, step)
			else
				step = math.clamp(leftmost - v.side, step, 0)
			end
			if hurdles[1] then
				if step > 0 then step = math.clamp(v.keepRight - v.side, 0, step) else step = math.clamp(v.keepLeft - v.side, step, 0) end
			end
			-- somebody it was just pushed off by is right beside it
			if clock < (step > 0 and v.noRight or step < 0 and v.noLeft or 0) then step = 0 end
			if step > 0 then step = math.clamp(yourRight - v.side, 0, step) else step = math.clamp(yourLeft - v.side, step, 0) end
			if p.bus and level and v.x and step ~= 0 and math.abs(forward) < 14 * M and across < 10 * M then
				local soon = intoBus(p, v, 0, step)
				if soon > 0 and soon > intoBus(p, v, 0, 0) then step = 0 end
			end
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

			local gone = v.s < 0 or v.s > path.length or close and p.onBus
			-- along the road, to the player who still sees it best
			local far, off = path.turn and away or math.huge, math.huge
			for _, q in ipairs(path.turn and NONE or watch) do
				local me = q.here[v.index]
				local along = math.abs(v.s - me.s)
				local more = q.far - FAR -- who rides fast has traffic further ahead
				if me.away <= 1050 + more and along - more < far then far, off = along - more, me.away - more end
			end
			-- a vehicle that cannot get past you gives up after a while, so a queue never locks up
			if not path.cross and (far > GONE or off > 1050 or v.stuck > (far > 250 and 45 or 20)) then gone = true end
			if path.turn and v.stuck > 25 then gone = true end
			-- who missed the turn before the streets without traffic goes as soon as nobody is near
			if not gone and v.dir == 1 and noTraffic(path, v.s) and v.nearest and (v.nearest.pos.X - v.x) ^ 2 + (v.nearest.pos.Z - v.z) ^ 2 > NEAR ^ 2 then gone = true end
			if gone then
				retire(v)
			else
				local x, z, dx, dz, y, slope = pose(path, v.s, v.side * M)
				if hurdles[1] and v.x and ontoSomebody(v, x, z, dx, dz) then
					v.speed, step = 0, 0
					if path == pathBefore then
						v.s, v.side = before, sideBefore
						x, z, dx, dz, y, slope = pose(path, v.s, v.side * M)
					end
				end
				v.x, v.y, v.z, v.dx, v.dz = x, y, z, dx, dz
				-- Points a little to the side it moves to
				v.flip = v.flip * math.max(1 - 4 * dt, 0)
				local yaw = math.atan2(-dx * v.dir, -dz * v.dir) - math.atan(math.clamp(step / dt * M * v.dir / math.max(v.speed, 3 * M), -0.35, 0.35)) + v.flip
				v.yaw = yaw
			end
		end
	end
	Crash.keepApart(dt, ontoSomebody)
end

-- Where everything is, to each player what is close to them. Those that crashed are moved by the game's own physics; the
-- message only says where they are, for the players' own crashes.
local function send()
	for _, p in ipairs(watch) do
		if ready[p.player] then
			local list, wrecks = {}, {}
			for _, v in ipairs(vehicles) do
				if v.active and v.x and (v.x - p.pos.X) ^ 2 + (v.z - p.pos.Z) ^ 2 < SEEN * SEEN then
					if v.crash then table.insert(wrecks, v) else table.insert(list, v) end
				end
			end
			for first = 1, math.max(#list, 1), Vehicles.MOST do
				snapshot:FireClient(p.player, Vehicles.pack(clock, list, first, first == 1 and wrecks or NONE))
			end
		end
	end
	Crash.send(watch, snapshot)
end

-- What the players' sides say
event.OnServerEvent:Connect(function(player, what, ...)
	if what == "ready" then
		if ready[player] then return end
		ready[player] = true
		for _, set in ipairs(sets) do event:FireClient(player, "fleet", fleet(set)) end
	elseif what == "hit" then
		for _, p in ipairs(watch) do if p.player == player then Crash.hit(p, ...) end end
	elseif what == "clear" then -- back on a motorbike or in a bus
		for _, p in ipairs(watch) do if p.player == player then Crash.makeRoom(p) end end
	end
end)

local function come(player)
	table.insert(everyone, { player = player, here = {}, turn = 0, fill = 3, quiet = 0, angry = -100, angryPhase = 0, own = {}, others = {}, part = 1 })
end
Players.PlayerAdded:Connect(come)
for _, player in ipairs(Players:GetPlayers()) do come(player) end
Players.PlayerRemoving:Connect(function(player)
	ready[player] = nil
	for i, p in ipairs(everyone) do
		if p.player == player then
			if p.set then p.set.owner = nil end
			table.remove(everyone, i)
			break
		end
	end
end)

local waited, unsent = 0, 0
RunService.Heartbeat:Connect(function(dt)
	waited = waited + dt
	if waited < STEP - 0.004 then return end
	local passed = math.min(waited, 0.1)
	waited = 0
	clock = Roads.clock()
	step(passed)
	unsent = unsent + passed
	if unsent > SEND - 0.01 then
		unsent = 0
		send()
	end
end)
