-- The Transjakarta buses' timetable: where every bus is at any moment. The server and the players' sides both use it with
-- the same clock, so everyone sees the same buses in the same places without anything being sent.
local TERMINAL_WAIT = 60 -- seconds a bus stands at Flavor Bliss with open doors, before it leaves and after it arrives
local GAP = 75 -- seconds that must stay behind a bus with players when another of its line is moved ahead of its timetable
local CLOSE = 30 -- the same behind an empty one; closer than this and the empty one leaves the timetable
local APART = 14 -- metres between a bus that is called and a bus of another line at the same stop

-- Speed bumps: a bus slows down to about this many km/h over one and makes up for it before and after, so its times at the
-- stops stay the same. reach: metres before and after a bump in which it does that, less when a stop or another bump is
-- closer; least: not when even that is closer than this. brakes: m/s2, so where there is little room it slows down less.
local BUMP = { kmh = 20, reach = 200, least = 50, brakes = 0.7 }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Bus = require(ReplicatedStorage:WaitForChild("BusData"))
local M = Bus.StudsPerMetre
local DAY = 86400
local Runs = {}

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
local function clock() return Bus.Start + workspace:GetServerTimeNow() - (workspace:GetAttribute("BusClockStart") or 0) end
-- How many seconds each run is ahead of its timetable: written by the server (RunControl), the same for everyone.
local shifts = {}
do
	local folder = ReplicatedStorage:FindFirstChild("BusShifts")
	if not folder then
		if RunService:IsServer() then
			folder = Instance.new("Folder")
			folder.Name = "BusShifts"
			folder.Parent = ReplicatedStorage
		else
			folder = ReplicatedStorage:WaitForChild("BusShifts")
		end
	end
	local function read(name)
		if name:sub(1, 1) == "b" then shifts[name] = folder:GetAttribute(name) end
	end
	for name in pairs(folder:GetAttributes()) do read(name) end
	folder.AttributeChanged:Connect(read)
	Runs.folder, Runs.shifts = folder, shifts
end
-- The bumps on each line (RouteData.Bumps, not in every map)
do
	local route
	if RunService:IsServer() then
		route = ReplicatedStorage:FindFirstChild("RouteData")
		Runs.folder:SetAttribute("Route", route ~= nil)
	elseif Runs.folder:GetAttribute("Route") then -- both sides must know the same bumps
		route = ReplicatedStorage:WaitForChild("RouteData")
	end
	local bumps = route and require(route).Bumps or {}
	for _, line in ipairs(lines) do
		local track = line.track
		line.bumps = {}
		for i = 1, bumps[1] and #track.x - 1 or 0 do
			local x, z = track.x[i], track.z[i]
			local dx, dz = track.x[i + 1] - x, track.z[i + 1] - z
			local flat = math.max(math.sqrt(dx * dx + dz * dz), 0.001)
			for _, b in ipairs(bumps) do
				local along = ((b.x - x) * dx + (b.z - z) * dz) / flat
				if b.kind ~= "rumble" and along >= 0 and along < flat and math.abs((b.x - x) * dz - (b.z - z) * dx) / flat < b.half
					and math.abs(dx * b.ux + dz * b.uz) / flat > 0.8 and math.abs(track.y[i] + (track.y[i + 1] - track.y[i]) * along / flat - b.y) < 3 * M then
					local s = track.s[i] + (track.s[i + 1] - track.s[i]) * along / flat
					local reach = math.min(BUMP.reach * M, s, track.length - s)
					for _, stop in ipairs(line.stops) do reach = math.min(reach, math.abs(stop.s - s)) end
					local speed = track.speed[i] + (track.speed[i + 1] - track.speed[i]) * along / flat
					local before = line.bumps[#line.bumps]
					if speed / M * 3.6 > BUMP.kmh and reach > BUMP.least * M and not (before and s - before.s < BUMP.least * M) then
						table.insert(line.bumps, { s = s, reach = reach, speed = speed })
					end
				end
			end
		end
	end
end
for _, line in ipairs(lines) do
	for i, b in ipairs(line.bumps) do
		local after = line.bumps[i + 1]
		if after then
			local apart = after.s - b.s
			b.reach, after.reach = math.min(b.reach, apart), math.min(after.reach, apart)
		end
		b.less = math.min(1 - BUMP.kmh / (b.speed / M * 3.6), BUMP.brakes * M * b.reach / 5 / (0.6 * b.speed ^ 2))
	end
end
-- Where a bus is that would be at s without the bumps: a little ahead before each one, a little behind after it
local function overBumps(line, s)
	local moved = s
	for _, b in ipairs(line.bumps) do
		local d = s - b.s
		if math.abs(d) < b.reach then
			local wide = b.reach / 5
			moved = moved - b.less * wide * (1 - 2 / (math.exp(2 * d / wide) + 1)) * (1 - (d / b.reach) ^ 2) ^ 2
		end
	end
	return moved
end
-- A bus goes by a name, which is also the name of the attribute with its shift
local function nameOf(line, due) return string.format("b%s_%d", line.id, due) end
local function named(name)
	local id, due = tostring(name):match("^b(%w+)_(%d+)$")
	local line = id and lines[id]
	if type(line) ~= "table" then return nil end
	return line, tonumber(due)
end
local function ahead(line, due) return shifts[nameOf(line, due)] or 0 end
-- Where the bus is that was due at its first stop at the given time
local function state(line, due, now)
	local t = now + ahead(line, due) - due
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
	local s, speed = driven(line.track, t + line.zero - waited)
	o.s, o.speed = overBumps(line, s), speed * (overBumps(line, s + 1) - overBumps(line, s))
	return o
end
local function buses(now)
	local out = {}
	for _, line in ipairs(lines) do
		for day = math.floor(now / DAY) - 1, math.floor(now / DAY) do
			local base = day * DAY + line.first
			local trips = math.floor((line.last - line.first) / line.headway)
			for k = math.max(0, math.floor((now - base - line.exit) / line.headway)), math.min(trips, math.ceil((now - base - line.enter) / line.headway)) do
				local due = base + k * line.headway
				local o = ahead(line, due) == 0 and state(line, due, now)
				if o then out[#out + 1] = o end
			end
		end
	end
	for name in pairs(shifts) do
		local line, due = named(name)
		local o = line and state(line, due, now)
		if o then out[#out + 1] = o end
	end
	return out
end
-- Seconds until the next bus of a line stands at its stop number i, or less than 0 while one is there with open doors.
-- Also when it was due.
local function nextArrival(line, i, now)
	local best, which
	local function try(due)
		local wait = due - ahead(line, due) + line.arrive[i] - now
		if due - ahead(line, due) + line.leave[i] - 4 >= now and (not best or wait < best) then best, which = wait, due end
	end
	for day = math.floor(now / DAY) - 1, math.floor(now / DAY) + 1 do
		local base = day * DAY + line.first
		local k = math.max(0, math.ceil((now + 4 - base - line.leave[i]) / line.headway))
		-- the ones that were moved ahead are looked at below
		while base + k * line.headway <= day * DAY + line.last do
			local due = base + k * line.headway
			if ahead(line, due) == 0 then
				try(due)
				break
			end
			k = k + 1
		end
	end
	for name in pairs(shifts) do
		local l, due = named(name)
		if l == line then try(due) end
	end
	return best, which
end
local function busFrame(o)
	local reach = 3.1 * M
	local s = math.clamp(o.s, reach, o.line.track.length - reach)
	local a, b = at(o.line.track, s + reach), at(o.line.track, s - reach)
	local p = (a + b) / 2
	return CFrame.lookAt(p, p + (a - b))
end

-- For moving a bus ahead, see RunControl -----------------------------------------------------------
Runs.name = nameOf
function Runs.state(name, now)
	local line, due = named(name)
	if not line or (due - line.first) % DAY % line.headway ~= 0 then return nil end
	return state(line, due, now)
end
-- Whether a bus's trip is over by the timetable alone, so that its shift can be forgotten
function Runs.over(name, now)
	local line, due = named(name)
	return not line or now - due > line.exit
end
-- Whether a bus that was moved ahead is done, or made way, before its time on the timetable: then it can run at that time
function Runs.again(name, now)
	local line, due = named(name)
	return line and now + ahead(line, due) - due > line.exit and now - due < line.enter - 60
end
-- Whether someone at this position can be in the bus. Their side is a little behind or ahead, so it is not exact.
function Runs.inside(name, now, position)
	local o = Runs.state(name, now)
	return o ~= nil and (at(o.line.track, o.s) - position).Magnitude < 10 * M + o.speed
end
-- How far ahead a bus has to move to be `before` seconds from its next stop, or to close its doors when it stands at one.
-- Also what it is about, so that a vote ends when that changes, and where the bus will be.
function Runs.skip(name, now, before)
	local o = Runs.state(name, now)
	if not o or not o.next then return nil end
	local line = o.line
	if o.at then
		if o.at == #line.stops and line.ends then return nil end
		return o.closes - 1, "leave" .. o.at, at(line.track, o.s)
	end
	local more = line.arrive[o.next] - o.t - before
	local later = state(line, o.due, now + math.max(more, 0))
	return more, "stop" .. o.next, at(line.track, later and later.s or o.s)
end
-- How many of `more` seconds a bus can move ahead without coming too close to one with players in front. taken(name):
-- whether players ride in a bus. Gives the names of the empty ones that are in the way as well.
function Runs.room(name, more, now, taken)
	local line, due = named(name)
	local gone = {}
	local mine = due - ahead(line, due)
	local close = {}
	local stands = 0 -- the longest stop it still has to make: the one in front stands there just as long
	for i in ipairs(line.stops) do
		if mine + line.leave[i] > now then stands = math.max(stands, line.leave[i] - line.arrive[i]) end
	end
	for _, o in ipairs(buses(now)) do
		local theirs = o.due - ahead(line, o.due)
		local left = mine - theirs - stands
		if o.line == line and o.due ~= due and theirs <= mine and left - GAP < more then table.insert(close, { name = nameOf(line, o.due), left = left }) end
	end
	for _, c in ipairs(close) do
		if taken(c.name) then more = math.min(more, math.max(c.left - GAP, 0)) end
	end
	for _, c in ipairs(close) do
		if c.left - CLOSE < more and not taken(c.name) then table.insert(gone, c.name) end
	end
	return more, gone
end
-- How many seconds from now a bus can first stand at stop i of its line without another line's bus in the same spot, and
-- not right behind the one of its own line that just left
function Runs.free(line, i, now, soonest)
	for _, o in ipairs(buses(now)) do
		local passed = o.due - ahead(line, o.due)
		if o.line == line and passed + line.arrive[i] <= now then soonest = math.max(soonest, passed + line.leave[i] + CLOSE - now) end
	end
	local spot = at(line.track, line.stops[i].s)
	for wait = soonest, soonest + 80, 5 do
		local free = true
		for _, t in ipairs({ -4, 0, 10, 20 }) do
			for _, o in ipairs(buses(now + wait + t)) do
				if o.line ~= line and (at(o.line.track, o.s) - spot).Magnitude < APART * M then free = false end
			end
		end
		if free then return wait end
	end
	return soonest + 80
end

Runs.metre = M
Runs.clock, Runs.at, Runs.newTrack, Runs.lines = clock, at, newTrack, lines
Runs.where, Runs.buses, Runs.busFrame, Runs.nextArrival = state, buses, busFrame, nextArrival
return Runs
