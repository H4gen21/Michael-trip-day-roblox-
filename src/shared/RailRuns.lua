-- The commuter trains' timetable: where every train is at any moment. The server and the players' sides both use it with
-- the same clock, so everyone sees the same trains in the same places without anything being sent.
local GAP = 75 -- seconds that must stay behind a train with players when another is moved ahead of its timetable
local CLOSE = 40 -- the same behind an empty one; closer than this and the empty one leaves the timetable

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Rail = require(ReplicatedStorage:WaitForChild("RailData"))
local M = Rail.StudsPerMetre
local CARS, CAR = Rail.Cars, Rail.CarLength
local A = Rail.Acceleration
local Runs = {}

-- Tracks -----------------------------------------------------------------------------------------
local function newTrack(flat)
	local t = { x = {}, y = {}, z = {}, s = { 0 }, last = 1 }
	for i = 1, #flat, 3 do
		local n = #t.x + 1
		t.x[n], t.y[n], t.z[n] = flat[i], flat[i + 1], flat[i + 2]
		if n > 1 then t.s[n] = t.s[n - 1] + math.sqrt((t.x[n] - t.x[n - 1]) ^ 2 + (t.y[n] - t.y[n - 1]) ^ 2 + (t.z[n] - t.z[n - 1]) ^ 2) end
	end
	t.length = t.s[#t.s]
	return t
end
local function at(t, s)
	local lo, hi = 1, #t.s - 1
	while lo < hi do
		local mid = math.floor((lo + hi + 1) / 2)
		if t.s[mid] <= s then lo = mid else hi = mid - 1 end
	end
	local w = (s - t.s[lo]) / (t.s[lo + 1] - t.s[lo])
	return Vector3.new(t.x[lo] + (t.x[lo + 1] - t.x[lo]) * w, t.y[lo] + (t.y[lo + 1] - t.y[lo]) * w, t.z[lo] + (t.z[lo + 1] - t.z[lo]) * w)
end
local function nearest(t, p)
	local best, bs = math.huge, 0
	for i = 1, #t.x - 1 do
		local dx, dz = t.x[i + 1] - t.x[i], t.z[i + 1] - t.z[i]
		local w = math.clamp(((p.X - t.x[i]) * dx + (p.Z - t.z[i]) * dz) / (dx * dx + dz * dz), 0, 1)
		local d = (p.X - t.x[i] - dx * w) ^ 2 + (p.Z - t.z[i] - dz * w) ^ 2
		if d < best then best, bs = d, t.s[i] + (t.s[i + 1] - t.s[i]) * w end
	end
	return bs, math.sqrt(best)
end

-- Timetable --------------------------------------------------------------------------------------
-- The day's real trains, each with one trip east, one trip west, or both. Times are seconds since midnight.
local DAY = 86400
local ENTER = 60 / 3.6 * M -- speed of trains that come onto the map or leave it west of Jatake
local YARD = 180 -- how long a train stands at the platform before its first trip or after its last one
local function travelled(leg, t)
	if leg.enters then
		-- the way in from the west: count back from the stop
		local left = leg.stop - t
		local d, v
		if left < ENTER / A then d, v = A * left * left / 2, A * left else d, v = ENTER * ENTER / A / 2 + ENTER * (left - ENTER / A), ENTER end
		return leg.to - d, v
	end
	t = t - leg.start
	local total = leg.stop - leg.start
	local ramp = leg.v / A
	if t < ramp then return leg.from + A * t * t / 2, A * t end
	if t > total - ramp and not leg.leaves then return leg.to - A * (total - t) ^ 2 / 2, A * (total - t) end
	return leg.from + leg.v * ramp / 2 + leg.v * (t - ramp), leg.v
end
local half = CARS * CAR / 2
local lines = {}
for name, l in pairs(Rail.Lines) do
	lines[name] = { name = name, east = name:sub(1, 4) == "east", track = newTrack(l.track), stops = l.stops }
end
local function plan(run, east, suffix)
	local line = lines[(east and "east" or "west") .. suffix]
	local p = { number = run.number, to = run.to, line = line, stops = line.stops, arrive = {}, leave = {}, legs = {} }
	local pattern, last = Rail.Timetable.Patterns[run.pattern], nil
	for n = 1, #pattern, 3 do
		local i = east and pattern[n] or #line.stops + 1 - pattern[n]
		p.arrive[i], p.leave[i] = run.start + pattern[n + 1], run.start + pattern[n + 2]
		if last then
			local from, to, time = line.stops[last].s, line.stops[i].s, p.arrive[i] - p.leave[last]
			p.legs[#p.legs + 1] = { from = from, to = to, start = p.leave[last], stop = p.arrive[i], index = i, v = A / 2 * (time - math.sqrt(math.max(0, time * time - 4 * (to - from) / A))) }
		else
			p.first = i
		end
		last = i
	end
	p.last = last
	p.begin, p.finish = p.leave[p.first] - YARD, p.arrive[last] + YARD
	if east and p.first == 1 then
		local d = line.stops[1].s - half - 1
		p.begin = p.arrive[1] - (d - ENTER * ENTER / A / 2) / ENTER - ENTER / A
		table.insert(p.legs, 1, { enters = true, to = line.stops[1].s, start = p.begin, stop = p.arrive[1], index = 1 })
	else
		p.arrive[p.first] = p.begin
	end
	if not east and last == #line.stops then
		local d = line.track.length - half - 1 - line.stops[last].s
		p.finish = p.leave[last] + (d - ENTER * ENTER / A / 2) / ENTER + ENTER / A
		p.legs[#p.legs + 1] = { leaves = true, from = line.stops[last].s, start = p.leave[last], stop = p.finish, v = ENTER }
	else
		p.leave[last] = p.finish
	end
	return p
end
local services = {}
for i, t in ipairs(Rail.Timetable.Trains) do
	local e, w = t.east and plan(t.east, true, t.track), t.west and plan(t.west, false, t.track)
	if e and w then
		-- the same train goes back: its signs change over while it stands at Tanah Abang
		w.begin, w.arrive[1] = e.arrive[e.last] + 20, e.arrive[e.last]
		e.finish, e.leave[e.last] = w.begin, w.leave[1]
	end
	services[i] = { east = e, west = w, begin = (e or w).begin, finish = (w or e).finish }
end
-- The game's clock starts at a fixed time of day when the server starts.
local function clock() return workspace:GetServerTimeNow() - (workspace:GetAttribute("ClockBase") or 0) end
-- How many seconds each run is ahead of its timetable: written by the server (RunControl), the same for everyone.
local shifts = {}
do
	local folder = ReplicatedStorage:FindFirstChild("TrainShifts")
	if not folder then
		if RunService:IsServer() then
			folder = Instance.new("Folder")
			folder.Name = "TrainShifts"
			folder.Parent = ReplicatedStorage
		else
			folder = ReplicatedStorage:WaitForChild("TrainShifts")
		end
	end
	local function read(name)
		if name:sub(1, 1) == "k" then shifts[tonumber(name:sub(2))] = folder:GetAttribute(name) end
	end
	for name in pairs(folder:GetAttributes()) do read(name) end
	folder.AttributeChanged:Connect(read)
	Runs.folder, Runs.shifts = folder, shifts
end

-- Where a train is. k counts the trains of the day, plus 1000 for each day.
local function state(k, now)
	local service = services[k % 1000]
	if not service then return nil end
	local t = now + (shifts[k] or 0) - math.floor(k / 1000) * DAY
	if t < service.begin or t >= service.finish then return nil end
	local p = service.east
	if not p or t >= p.finish then p = service.west end
	local o = { plan = p, line = p.line, t = t, speed = 0, doors = 0 }
	local stop = p.first
	for _, leg in ipairs(p.legs) do
		if t < leg.start then break end
		if t < leg.stop then
			o.s, o.speed = travelled(leg, t)
			o.next = leg.index
			return o
		end
		stop = leg.index
	end
	o.s, o.at, o.next = p.stops[stop].s, stop, stop
	o.closes = p.leave[stop] - 2 - t
	o.doors = math.clamp(math.min((t - p.arrive[stop] - 1) / 1.5, o.closes / 1.5), 0, 1)
	o.left = p.stops[stop].left
	return o
end
local function trains(now)
	local out = {}
	local function put(k)
		local o = state(k, now)
		if o then
			o.k = k
			out[#out + 1] = o
		end
	end
	local today = math.floor(now / DAY)
	for day = math.max(0, today - 1), today do
		local t = now - day * DAY
		for i, service in ipairs(services) do
			local k = day * 1000 + i
			if not shifts[k] and t >= service.begin and t < service.finish then put(k) end
		end
	end
	for k in pairs(shifts) do put(k) end
	return out
end
-- Car 1 leads towards Tanah Abang. The car's front (-Z) always points to the car 1 end.
local function carFrame(o, c)
	local way = o.line.east and 1 or -1
	local middle = o.s + way * (CARS / 2 + 0.5 - c) * CAR
	local reach = CAR * 0.35
	local a, b = at(o.line.track, middle + way * reach), at(o.line.track, middle - way * reach)
	local p = (a + b) / 2
	return CFrame.lookAt(p, p + (a - b))
end
-- The next train to stop at a station, for one direction (and one track): seconds until it arrives, its trip, when it
-- leaves, and its number k
local function nextArrival(east, station, now, track)
	local best, trip, leaves, number
	local today = math.floor(now / DAY)
	for day = math.max(0, today - 1), today + 1 do
		for n, service in ipairs(services) do
			local p = service[east and "east" or "west"]
			if p and (not track or p.line.name == track) then
				local k = day * 1000 + n
				local from = day * DAY - (shifts[k] or 0)
				for i, arrive in pairs(p.arrive) do
					local wait = arrive + from - now
					if p.stops[i].name == station and p.leave[i] + from - 4 > now and (i ~= p.last or p.legs[#p.legs].leaves) and (not best or wait < best) then best, trip, leaves, number = wait, p, p.leave[i] + from, k end
				end
			end
		end
	end
	return best, trip, leaves, number
end

-- For moving a train ahead, see RunControl ---------------------------------------------------------
-- Trains go by a name here, which is also the name of the attribute with their shift
function Runs.name(k) return string.format("k%d", k) end
local function number(name) return tonumber(tostring(name):match("^k(%d+)$")) end
function Runs.state(name, now)
	local k = number(name)
	return k and state(k, now)
end
-- Whether a train's day is over by the timetable alone, so that its shift can be forgotten
function Runs.over(name, now)
	local k = number(name)
	return not k or not services[k % 1000] or now - math.floor(k / 1000) * DAY >= services[k % 1000].finish
end
-- Whether a train that was moved ahead is done, or made way, before its time on the timetable: then it can run at that time
function Runs.again(name, now)
	local k = number(name)
	local service = services[k % 1000]
	local t = now - math.floor(k / 1000) * DAY
	return t + (shifts[k] or 0) >= service.finish and t < service.begin - 60
end
-- Whether someone at this position can be in the train. Their side is a little behind or ahead, so it is not exact.
function Runs.inside(name, now, position)
	local o = Runs.state(name, now)
	if not o then return false end
	local s, away = nearest(o.line.track, position)
	return away < 3 * M and math.abs(s - o.s) < half + 6 * M + o.speed and math.abs(at(o.line.track, s).Y + Rail.PlatformHeight - position.Y) < 5 * M
end
-- How far ahead a train has to move to be `before` seconds from its next stop, or to close its doors when it stands at
-- one. Also what it is about, so that a vote ends when that changes, and where the train will be.
function Runs.skip(name, now, before)
	local o = Runs.state(name, now)
	if not o or not o.next then return nil end
	if o.at then return o.closes - 3, "leave" .. o.plan.number .. o.at, at(o.line.track, o.s) end
	local spot = o.plan.stops[o.next].s
	return o.plan.arrive[o.next] - o.t - before, "stop" .. o.plan.number .. o.next, at(o.line.track, spot)
end
-- When a train stands at Tanah Abang, and on which track
local function terminal(service)
	local e, w = service.east, service.west
	if e and e.last ~= #e.stops then e = nil end
	if w and w.first ~= 1 then w = nil end
	if not e and not w then return nil end
	return (e or w).line.name:sub(5), e and e.arrive[e.last] or w.begin, w and w.leave[1] or e.finish
end
-- How many of `more` seconds a train can move ahead without coming too close to one with players in front. taken(name):
-- whether players ride in a train. Gives the names of the empty ones that are in the way as well.
function Runs.room(name, more, now, taken)
	local k = number(name)
	local service, from = services[k % 1000], math.floor(k / 1000) * DAY - (shifts[k] or 0)
	local track, comes = terminal(service)
	local close = {}
	local today = math.floor(now / DAY)
	for day = math.max(0, today - 1), today + 1 do
		for i, other in ipairs(services) do
			local k2 = day * 1000 + i
			local from2 = day * DAY - (shifts[k2] or 0)
			if k2 ~= k and other.finish + from2 > now and other.begin + from2 < service.finish + from then
				local left = math.huge
				for _, way in ipairs({ "east", "west" }) do
					local p, q = service[way], other[way]
					if p and q then
						for n, arrive in pairs(p.arrive) do
							local ends = n == (way == "east" and #p.stops or 1)
							if not ends and q.arrive[n] and arrive + from > now and q.arrive[n] + from2 <= arrive + from then
								left = math.min(left, arrive + from - q.leave[n] - from2)
							end
						end
					end
				end
				if track and comes + from > now then
					local track2, comes2, leaves2 = terminal(other)
					if track2 == track and comes2 + from2 <= comes + from then left = math.min(left, comes + from - leaves2 - from2) end
				end
				if left - GAP < more then table.insert(close, { name = Runs.name(k2), left = left }) end
			end
		end
	end
	local gone = {}
	for _, c in ipairs(close) do
		if taken(c.name) then more = math.min(more, math.max(c.left - GAP, 0)) end
	end
	for _, c in ipairs(close) do
		if c.left - CLOSE < more and not taken(c.name) then table.insert(gone, c.name) end
	end
	return more, gone
end
-- How many seconds from now a train can first stand at a station, `soonest` at least: not right behind the one that just left
function Runs.free(name, station, east, now, soonest)
	local k = number(name)
	local mine = services[k % 1000][east and "east" or "west"]
	local today = math.floor(now / DAY)
	for day = math.max(0, today - 1), today do
		for n, service in ipairs(services) do
			local k2 = day * 1000 + n
			local p = service[east and "east" or "west"]
			if p and k2 ~= k and p.line == mine.line then
				local from = day * DAY - (shifts[k2] or 0)
				for i, arrive in pairs(p.arrive) do
					if p.stops[i].name == station and arrive + from <= now then soonest = math.max(soonest, p.leave[i] + from + CLOSE - now) end
				end
			end
		end
	end
	return soonest
end

Runs.metre = M
Runs.clock, Runs.at, Runs.nearest, Runs.lines, Runs.services = clock, at, nearest, lines, services
Runs.where, Runs.trains, Runs.carFrame, Runs.nextArrival = state, trains, carFrame, nextArrival
return Runs
