-- The roads as the traffic sees them: the paths of RouteData with distances along them, the U-turns and the traffic
-- lights. The server (TrafficServer) drives on them and every player's side (Traffic) draws on them, so both have to
-- come to the same numbers.
local GREEN, YELLOW, ALL_RED = 20, 3, 2 -- seconds
-- At the big crossing, where each side has its turn on its own: longer for the road you ride on, or its queue needs
-- two or three greens
local GREEN_BIG, GREEN_CROSS = 20, 9
-- The big junction where everyone waiting honks as soon as it turns green, and where the crossing road honks at you
-- if you run the red: a section of the commute, and which of its lights
local HONK_SECTION, HONK_LIGHT = "Pos Pengumben", 1 -- the crossing with Jalan Panjang
local U_TURN_FROM = 90 -- metres before a U-turn where they signal and move over

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Openings = require(ReplicatedStorage:WaitForChild("UTurns"))
local Crowds = require(ReplicatedStorage:WaitForChild("Crowds"))
local M = Route.StudsPerMetre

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
	return a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t, a.hw, a.two, a.y + (b.y - a.y) * t, a.wild, a.crowd, a.eager, a.keep, a.walk
end

-- The line that vehicles follow: the path with its corners rounded, worked out once a metre when somebody first gets there.
-- A corner is spread over ROUND metres to both sides, as long as that cuts no more than CUT metres (or CUT_SHARE of half
-- the road) off it. bend: how fast the direction changes, in radians per stud; positive to the right.
local ROUND, CUT, CUT_SHARE = 5, 1.6, 0.3
local function spotOn(path, k)
	local s = math.min(k * M, path.length)
	local x, z, hw, _, y = pointAt(path, s)
	local wide = math.clamp(math.min(s, path.length - s), 1 * M, (path.turn and 1.5 or ROUND) * M)
	local most = math.min(CUT, hw * CUT_SHARE) * M
	local mx, mz, x1, z1, x2, z2
	local function spread()
		mx, mz = 0, 0
		for i = -4, 4 do
			local px, pz = pointAt(path, s + wide * i / 4)
			local share = math.abs(i) == 4 and 1 / 16 or 1 / 8
			mx, mz = mx + px * share, mz + pz * share
			if i == -4 then x1, z1 = px, pz elseif i == 4 then x2, z2 = px, pz end
		end
		return math.sqrt((mx - x) ^ 2 + (mz - z) ^ 2)
	end
	local off = spread()
	if off > most then
		wide = math.max(wide * most / off, 1 * M)
		spread()
	end
	if s < 1 * M or s > path.length - 1 * M then mx, mz = x, z end -- starts and ends where the path does
	local dx, dz = x2 - x1, z2 - z1
	local n = math.max(math.sqrt(dx * dx + dz * dz), 0.001)
	local _, _, _, _, y1 = pointAt(path, s - 5)
	local _, _, _, _, y2 = pointAt(path, s + 5)
	return { mx, mz, dx / n, dz / n, y, (y2 - y1) / 10 }
end
local function spotsAt(path, s)
	local fine = path.fine
	if not fine then
		fine = {}
		path.fine = fine
	end
	s = math.clamp(s, 0, path.length) / M
	local k = math.floor(s)
	local a, b = fine[k], fine[k + 1]
	if not a then
		a = spotOn(path, k)
		fine[k] = a
	end
	if not b then
		b = spotOn(path, k + 1)
		fine[k + 1] = b
	end
	local rest = path.length / M - k
	return a, b, rest < 1 and math.min((s - k) / math.max(rest, 0.001), 1) or s - k
end

-- Position beside the path. Returns x, z, the direction (dx, dz), the height of the road and its slope
local function pose(path, s, side)
	local a, b, t = spotsAt(path, s)
	local dx, dz = a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t
	local n = math.max(math.sqrt(dx * dx + dz * dz), 0.001)
	dx, dz = dx / n, dz / n
	return a[1] + (b[1] - a[1]) * t - dz * side, a[2] + (b[2] - a[2]) * t + dx * side, dx, dz, a[5] + (b[5] - a[5]) * t, a[6] + (b[6] - a[6]) * t
end
-- How sharp the bend is here, in radians per stud; positive to the right
local function bendAt(path, s)
	local a, b = spotsAt(path, s)
	return math.asin(math.clamp(a[3] * b[4] - a[4] * b[3], -1, 1)) / M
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

-- Lights that only stand there: nobody on this path has to wait for them
for _, path in ipairs(paths) do
	path.shown, path.leave, path.zones = {}, {}, {}
	for i = #path.stops, 1, -1 do
		local stop = path.stops[i]
		stop.pole = stop.s -- the pole stays here when the stop line moves back
		if stop.free then table.insert(path.shown, table.remove(path.stops, i)) end
	end
end

-- U-turns: a short one-way path through each opening, from the lane at the divider to the other road. They are not in
-- paths, because nobody appears on them; their numbers go on after those of the paths, two for each opening, so that the
-- server and every player mean the same turn by the same number.
local turns, BUCKET = {}, 100
-- points: x, z, y. from, side: where it leaves the road; to, exit: where it joins the other one
local function addTurn(number, points, from, s, side, to, at, exit, share)
	local path = { points = {}, along = { 0 }, stops = {}, shown = {}, zones = {}, leave = {}, cross = true, turn = true, fed = true }
	for i, p in ipairs(points) do
		path.points[i] = { x = p[1], z = p[2], y = p[3], hw = 1.4, two = false, wild = false, crowd = Crowds.Other }
		if i > 1 then path.along[i] = path.along[i - 1] + math.sqrt((p[1] - points[i - 1][1]) ^ 2 + (p[2] - points[i - 1][2]) ^ 2) end
	end
	path.length = path.along[#points]
	path.last, path.into, path.intoAt, path.exit = path.length - 1, to, at, exit
	turns[number] = path
	local index = #paths + number
	local way = { index = index, path = path, s = s, side = side, from = math.max(s - U_TURN_FROM * M, 1), share = share }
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
local function layTurn(number)
	local opening = Openings[number]
	local origin = Route.Origin or paths[1].points[1]
	local ox, oz = origin.x, origin.z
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
		addTurn(2 * number - 1, points, from, s, side, to, at - 1 * M, exit, opening.share)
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
		if math.abs(at - b.s) < 60 * M then pair[i] = addTurn(2 * number - 2 + i, points, a.index, s, out, b.index, at - 1, exit) end
		a, b = b, a
	end
	if opening.shift < 1.2 and pair[1] and pair[2] then pair[1].facing, pair[2].facing = #paths + 2 * number, #paths + 2 * number - 1 end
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

-- How long the lights of the big crossing have been held back so far, for a player in the queue there
local held = 0
local function hold(seconds)
	if not busy or seconds == held then return end
	for _, arm in ipairs(busy.arms) do arm.start = arm.start + seconds - held end
	held = seconds
end

-- Speed bumps and rumble strips (Route.Bumps, not in every map): each path gets the ones it crosses, in path.bumps as
-- { s, kind }. Only when the path runs along that road at that height, so not from a road that crosses it or passes under it.
for _, bump in ipairs(Route.Bumps or {}) do
	for _, path in ipairs(paths) do
		for i = 1, #path.points - 1 do
			local a, b = path.points[i], path.points[i + 1]
			local dx, dz, len = b.x - a.x, b.z - a.z, path.along[i + 1] - path.along[i]
			if len > 0 then
				local on = ((bump.x - a.x) * dx + (bump.z - a.z) * dz) / len -- how far along this piece
				local beside = math.abs((bump.x - a.x) * dz - (bump.z - a.z) * dx) / len
				local parallel = math.abs(dx * bump.ux + dz * bump.uz) / len
				if on >= 0 and on < len and beside < bump.half and parallel > 0.8 and math.abs(a.y + (b.y - a.y) * on / len - bump.y) < 3 * M then
					path.bumps = path.bumps or {}
					table.insert(path.bumps, { s = path.along[i] + on, kind = bump.kind })
				end
			end
		end
	end
end

local Roads = { paths = paths, turns = turns, busy = busy, BUCKET = BUCKET, pointAt = pointAt, pose = pose, bendAt = bendAt, project = project, layTurn = layTurn, lightColor = lightColor, hold = hold }
Roads.hasTurns = #(Route.Sections or {}) > 1 -- the openings belong to the map with the whole commute
Roads.count = #paths + 2 * #Openings -- the highest number a path can have
-- The path with this number, or nil. Lays the U-turn first if that has not been done.
local laid = {}
function Roads.lay(number)
	if laid[number] or not Openings[number] or not Roads.hasTurns then return end
	laid[number] = true
	layTurn(number)
end
function Roads.path(index)
	if paths[index] then return paths[index] end
	Roads.lay(math.floor((index - #paths + 1) / 2))
	return turns[index - #paths]
end
-- Seconds on the clock of the lights, the same for everyone
function Roads.clock() return workspace:GetServerTimeNow() - (workspace:GetAttribute("TrafficStart") or 0) end
return Roads
