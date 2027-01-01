-- The server side of the race mode. Everything that counts is decided here: who is at the start, when it goes, which
-- checkpoints were passed, the time and the saved best times. A player's side only asks to leave or see times, and says when
-- its road has loaded. RaceLobby says who races which course, and when. BikeServer starts this and lends it the motorbikes.
--
-- Against cheating: the server follows every motorbike and looks at how far it moves. More than its top speed allows ends the
-- race, so "Skip ahead", the fly mode and teleports do not count. Checkpoints count in order and in the right direction only.
local LOAD = 45 -- the most seconds to wait until the road has loaded for everyone at the start
local COUNT = 4 -- seconds from "all here" to go: 3, 2, 1 and a moment before it
local REACH, FINISH_REACH = 25, 15 -- metres around a checkpoint and the finish that count
local HIGH = 12 -- and metres above or below it
local FASTER = 1.15 -- this much above the top speed is still fine: downhill, and positions that arrive late
local SLACK, SLACK_START = 10, 3 -- seconds of top speed it may move at once: a bad connection, or back to the road after a crash
local FOREVER = 3 -- a race is over after this many times the time in which you are late
local KEEP = 60 -- seconds until the list of best times is read again
local STORE = "Race1_" -- another number starts all lists of best times anew

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Courses = require(ReplicatedStorage:WaitForChild("RaceCourses"))
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
local ItemServer = require(ReplicatedStorage:WaitForChild("RaceItemServer"))
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local Race = {}

local given -- from BikeServer: bike(player), give(player, place)
local event
local heats = {} -- the races that are on: { course, list, riders, state = "loading" "count" "run", ends, go, results, over }
local riders = {} -- by player: { player, heat, slot, ready, next, at, pos, room, vehicle }
local function now() return workspace:GetServerTimeNow() end
local function tell(heat, ...) for _, r in ipairs(heat.riders) do event:FireClient(r.player, ...) end end

-- Best times ------------------------------------------------------------------------------------------
-- Saved in an ordered data store for each list, in milliseconds. Every course has two lists: its id for races in traffic, and
-- that with "_clear" for races on empty roads. Without a store, as in a place that is not published, the times last as long
-- as the server.
local function listOf(course, clear) return course.id .. (clear and "_clear" or "") end
local visits = {} -- by list: { [user id] = milliseconds }, the best ones of this server
local names = {} -- by user id
local boards = {} -- by list: { at, rows = { { user, ms } } }
local saving = 0
local function store(list) return game:GetService("DataStoreService"):GetOrderedDataStore(STORE .. list) end
local function nameOf(user)
	if not names[user] then
		local ok, name = pcall(function() return Players:GetNameFromUserIdAsync(user) end)
		if not ok then return "Player" end
		names[user] = name
	end
	return names[user]
end
-- The best time a player had, or nil
local function bestOf(list, user)
	local here = visits[list] and visits[list][user]
	local ok, saved = pcall(function() return store(list):GetAsync(tostring(user)) end)
	saved = ok and type(saved) == "number" and saved or nil
	return here and saved and math.min(here, saved) or here or saved
end
local function keep(list, user, ms)
	visits[list] = visits[list] or {}
	visits[list][user] = math.min(ms, visits[list][user] or ms)
	saving = saving + 1
	for try = 1, 3 do
		local ok, problem = pcall(function()
			store(list):UpdateAsync(tostring(user), function(old)
				if type(old) == "number" and old <= ms then return nil end -- leaves what is there
				return ms
			end)
		end)
		if ok then break end
		if try == 3 or RunService:IsStudio() then
			warn("Race time not saved: " .. tostring(problem))
			break
		end
		task.wait(2 * try)
	end
	saving = saving - 1
end
-- The ten best: { name, ms, user }
local function board(list)
	local kept = boards[list]
	if not kept or os.clock() - kept.at > KEEP then
		local rows = {}
		local ok = pcall(function()
			for _, entry in ipairs(store(list):GetSortedAsync(true, 10):GetCurrentPage()) do
				table.insert(rows, { user = tonumber(entry.key), ms = entry.value })
			end
		end)
		kept = { at = os.clock(), rows = ok and rows or kept and kept.rows or {} }
		boards[list] = kept
	end
	local best, all = {}, {}
	for _, row in ipairs(kept.rows) do best[row.user] = row.ms end
	for user, ms in pairs(visits[list] or {}) do best[user] = math.min(ms, best[user] or ms) end
	for user, ms in pairs(best) do table.insert(all, { user = user, ms = ms }) end
	table.sort(all, function(a, b) return a.ms < b.ms or a.ms == b.ms and a.user < b.user end)
	local rows = {}
	for i = 1, math.min(#all, 10) do rows[i] = { user = all[i].user, ms = all[i].ms, name = nameOf(all[i].user) } end
	return rows
end

-- Who is in which race --------------------------------------------------------------------------------
-- Takes a player out of their race. why: what their side is told, nil for nothing
local function drop(player, why)
	local r = riders[player]
	if not r then return end
	riders[player] = nil
	local heat = r.heat
	table.remove(heat.riders, table.find(heat.riders, r))
	if #heat.riders == 0 then
		table.remove(heats, table.find(heats, heat))
		heat.over()
	end
	if why then event:FireClient(player, "out", why) end
end
local function mode(player, course)
	player:SetAttribute("Mode", course and "Race" or "FreeRoam")
	player:SetAttribute("RaceRide", course and course.name or nil)
end

-- Two columns at the start, the first rows in front. wide: there are cars, which need more room
local function place(course, slot, wide)
	local at = Courses.at(course, (2 + (slot - 1) // 2 * (wide and 5.5 or 3)) * M)
	local side = (slot % 2 == 1 and -1 or 1) * (wide and 1.3 or 0.9) * M -- metres to the right
	local pos = Vector3.new(at.x - at.dz * side, at.y + 2.4, at.z + at.dx * side)
	return CFrame.lookAt(pos, pos + Vector3.new(at.dx, 0, at.dz))
end
-- The first place at this start that nobody waits in, also not someone of another race
local function freeSlot(course)
	local first, used = course.points[course.first], {}
	for _, heat in ipairs(heats) do
		local theirs = heat.course.points[heat.course.first]
		if heat.state ~= "run" and math.abs(theirs.x - first.x) + math.abs(theirs.z - first.z) < 30 * M then
			for _, r in ipairs(heat.riders) do used[r.slot] = true end
		end
	end
	local slot = 1
	while used[slot] do slot = slot + 1 end
	return slot
end

-- Puts these players at the start of a course; it goes when the road has loaded for all of them.
-- rules: clear (no traffic: another list of best times), items (item boxes: no best times), over() runs when nobody rides any more
function Race.begin(players, course, rules)
	for _, player in ipairs(players) do drop(player) end
	local heat = { course = course, list = not rules.items and listOf(course, rules.clear) or nil, riders = {}, state = "loading", ends = now() + LOAD, results = {}, over = rules.over, items = rules.items == true }
	table.insert(heats, heat)
	local wide = false
	for _, player in ipairs(players) do
		if Bikes.bus(player:GetAttribute("Bike")) then player:SetAttribute("Bike", Bikes.Default) end
		if Bikes.kind(player:GetAttribute("Bike") or Bikes.Default) == "car" then wide = true end
	end
	for _, player in ipairs(players) do
		local r = { player = player, heat = heat, slot = freeSlot(course), ready = false }
		r.place = place(course, r.slot, wide)
		table.insert(heat.riders, r)
		riders[player] = r
		mode(player, course)
		event:FireClient(player, "grid", course.id, rules.clear == true, rules.items == true)
	end
	for _, r in ipairs(table.clone(heat.riders)) do task.spawn(given.give, r.player, r.place) end
	return heat
end
-- Ends a race for everyone who still rides
function Race.stop(heat)
	for _, r in ipairs(table.clone(heat.riders)) do drop(r.player, "ended") end
end
function Race.leave(player)
	drop(player)
	mode(player, nil)
end

-- For BikeServer: where the motorbike of someone who waits at the start has to stand; nil for anyone else
function Race.spot(player)
	local r = riders[player]
	return r and r.heat.state ~= "run" and r.place or nil
end

-- The ride itself -------------------------------------------------------------------------------------
-- The motorbike of a rider while they sit on it themselves
local function ridden(player)
	local model = given.bike(player)
	local root, seat = model and model.Parent and model:FindFirstChild("Root"), model and model:FindFirstChild("Seat")
	local who = root and seat and seat.Occupant
	if who and who.Parent == player.Character then return root end
	return nil
end
-- When on the way from a to b a circle is first touched, from 0 to 1; nil if it is not
local function touch(a, b, check, reach)
	local dx, dz, fx, fz = b.X - a.X, b.Z - a.Z, a.X - check.x, a.Z - check.z
	if fx * fx + fz * fz <= reach * reach then return 0 end
	local long2 = dx * dx + dz * dz
	local half = fx * dx + fz * dz
	local root = half * half - long2 * (fx * fx + fz * fz - reach * reach)
	if long2 == 0 or root < 0 then return nil end
	local t = (-half - math.sqrt(root)) / long2
	return t >= 0 and t <= 1 and t or nil
end
local function finish(r, time)
	local heat, player = r.heat, r.player
	local ms = math.max(math.floor(time * 1000 + 0.5), 1)
	table.insert(heat.results, { player = player, time = time })
	table.sort(heat.results, function(a, b) return a.time < b.time end)
	local place = 1
	for i, result in ipairs(heat.results) do if result.player == player then place = i end end
	event:FireClient(player, "finish", time, place, heat.size)
	drop(player)
	local list = heat.list
	if not list then return end
	task.spawn(function()
		local user = player.UserId
		names[user] = names[user] or player.Name
		local before = bestOf(list, user)
		keep(list, user, ms)
		event:FireClient(player, "board", list, board(list), math.min(before or ms, ms), before)
	end)
end
local function follow(r, t)
	local passed = t - r.at
	r.room = math.min(r.room + passed * r.fast, r.fast * SLACK)
	local root = ridden(r.player)
	if (r.player:GetAttribute("Bike") or Bikes.Default) ~= r.vehicle then return drop(r.player, "vehicle") end
	if not root then
		r.at = t
		return
	end
	local a, b = r.pos, root.Position
	local moved = math.sqrt((b.X - a.X) ^ 2 + (b.Z - a.Z) ^ 2)
	if moved < 0.5 then
		r.at = t
		return
	end
	if not (moved <= r.room) then return drop(r.player, "jump") end -- also for a place that is no number
	r.room = r.room - moved
	local checks, from, last = Courses.checks(r.heat.course), r.at, 0
	r.pos, r.at = b, t
	if r.heat.boxes then r.heat.boxes:moved(r, a, b, t) end
	while true do
		local check = checks[r.next]
		local part = touch(a, b, check, (check.finish and FINISH_REACH or REACH) * M)
		local right = check.finish or (b.X - a.X) * check.dx + (b.Z - a.Z) * check.dz > 0
		if not part or not right or not (math.abs(b.Y - check.y) < HIGH * M) then return end
		last = math.max(last, part) -- never before the one it comes after
		local time = from + passed * last - r.heat.go
		if check.finish then return finish(r, time) end
		r.next = r.next + 1
		event:FireClient(r.player, "pass", r.next, time)
	end
end
-- Tells everyone their place, when there are more than one
local function places(heat)
	if heat.size < 2 then return end
	local checks, order = Courses.checks(heat.course), {}
	for _, r in ipairs(heat.riders) do
		local check = checks[r.next]
		table.insert(order, { r = r, next = r.next, left = (r.pos.X - check.x) ^ 2 + (r.pos.Z - check.z) ^ 2 })
	end
	table.sort(order, function(a, b) return a.next > b.next or a.next == b.next and a.left < b.left end)
	for i, o in ipairs(order) do
		o.r.rank = #heat.results + i
		event:FireClient(o.r.player, "place", o.r.rank, heat.size)
	end
end
local function go(heat)
	heat.state, heat.size, heat.told = "run", #heat.riders, heat.go
	for _, r in ipairs(table.clone(heat.riders)) do
		r.vehicle = r.player:GetAttribute("Bike") or Bikes.Default
		local root = ridden(r.player)
		if Bikes.bus(r.vehicle) then
			drop(r.player, "vehicle")
		elseif not root then
			drop(r.player, "load")
		else
			r.next, r.at, r.pos = 1, heat.go, r.place.Position
			r.fast = VehicleSpecs.of(Bikes.engine(r.vehicle)).top / 3.6 * M * FASTER
			r.room = r.fast * SLACK_START
			if root.Anchored then
				root.Anchored = false
				root:SetNetworkOwner(r.player)
			end
		end
	end
	if heat.items and heat.riders[1] then heat.boxes = ItemServer.new(heat, event, touch) end
end
local function step()
	local t = now()
	for _, heat in ipairs(table.clone(heats)) do
		if heat.state == "loading" then
			local all = true
			for _, r in ipairs(table.clone(heat.riders)) do
				if t > heat.ends and not r.ready then drop(r.player, "load") elseif not r.ready then all = false end
			end
			if all and #heat.riders > 0 then
				heat.state, heat.go = "count", t + COUNT
				tell(heat, "count", heat.go)
			end
		elseif heat.state == "count" then
			if t >= heat.go then go(heat) end
		elseif heat.state == "run" then
			for _, r in ipairs(table.clone(heat.riders)) do
				if t - heat.go > heat.course.late * FOREVER then drop(r.player, "forever") else follow(r, t) end
			end
			if t - heat.told >= 1 then
				heat.told = t
				places(heat)
			end
		end
	end
end

function Race.start(lent)
	given = lent
	event = Instance.new("RemoteEvent")
	event.Name = "RaceEvent"
	event.Parent = ReplicatedStorage
	Race.event = event -- also for RaceLobby
	local looked = {}
	event.OnServerEvent:Connect(function(player, what, key, clear)
		local r = riders[player]
		if what == "leave" then
			Race.leave(player)
		elseif what == "ready" then
			if r and r.heat.state ~= "run" and ridden(player) then r.ready = true end
		elseif what == "use" then
			local root = r and r.heat.boxes and ridden(player)
			if root then r.heat.boxes:use(r, root, now()) end
		elseif what == "board" then
			local course = type(key) == "string" and Courses.get(key)
			if not course or looked[player] and os.clock() - looked[player] < 0.5 then return end
			looked[player] = os.clock()
			local list = listOf(course, clear == true)
			task.spawn(function() event:FireClient(player, "board", list, board(list), bestOf(list, player.UserId)) end)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		drop(player)
		looked[player] = nil
	end)
	RunService.Heartbeat:Connect(step)
end
-- For the end of the server: whether a time is still being saved
function Race.saving() return saving > 0 end

return Race
