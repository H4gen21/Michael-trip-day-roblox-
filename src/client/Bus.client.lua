-- Draws the Transjakarta buses (S61 and 9E), and carries the player along in one. Where they are follows from the timetable
-- and the shared clock (BusRuns), so everyone sees the same buses; the server decides which run ahead of the timetable
-- (RunControl).
local BRING_FROM = 15 -- the next bus can be called when it is more than this many seconds away
local DETAIL_METRES, SIMPLE_METRES = 90, 700 -- how far away a bus is drawn with doors and seats, and as plain boxes
local CARS, CAR_GAP, CAR_METRES = 26, 75, 330 -- cars on the road: how many at most, metres between them, how far they are drawn

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Bus = require(ReplicatedStorage:WaitForChild("BusData"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Model = require(ReplicatedStorage:WaitForChild("BusModel"))
local event = ReplicatedStorage:WaitForChild("BusEvent")
local seats = require(ReplicatedStorage:WaitForChild("BusSeats")).client()
local riders = require(ReplicatedStorage:WaitForChild("Riders")).client()
local player = Players.LocalPlayer
local M = Bus.StudsPerMetre
while not workspace:GetAttribute("BusClockStart") do workspace:GetAttributeChangedSignal("BusClockStart"):Wait() end
local Runs = require(ReplicatedStorage:WaitForChild("BusRuns"))
local at, newTrack, lines, clock = Runs.at, Runs.newTrack, Runs.lines, Runs.clock
local state, buses, nextArrival, busFrame = Runs.where, Runs.buses, Runs.nextArrival, Runs.busFrame

-- Buses ------------------------------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = "Buses"
folder.Parent = workspace
local PARKED = CFrame.new(0, 9000, 0)
local rgb = Color3.fromRGB
local shape, simple, HALF, TOP = Model.Shape, Model.Simple, Model.Half, Model.Top
local function make(list, name)
	local set = Model.new(list, name)
	for _, p in ipairs(set.parts) do
		p.CFrame = PARKED
		p.Parent = folder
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
	{ size = Vector3.new(1.75, 0.75, 4.3) * M, offset = Vector3.new(0, 0.62, 0) * M, color = rgb(238, 241, 243), solid = false },
	{ size = Vector3.new(1.6, 0.6, 2.5) * M, offset = Vector3.new(0, 1.28, 0.25) * M, color = rgb(44, 48, 54), solid = false },
	{ size = Vector3.new(1.78, 0.32, 3.6) * M, offset = Vector3.new(0, 0.2, 0) * M, color = rgb(44, 48, 54), solid = false },
}
local detailPool, simplePool, carPool = newPool(shape, 3, "Bus"), newPool(simple, 8, "Bus"), newPool(carShape, CARS, "Car")
local moveParts, moveFrames = {}, {}
local function put(set, frame, doors, doorSide)
	for i, d in ipairs(set.list) do
		moveParts[#moveParts + 1] = set.parts[i]
		moveFrames[#moveFrames + 1] = frame * Model.spot(d, doors, doorSide)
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
-- When the player drives a bus here, the cars behind it brake and queue, and those in front keep ahead of it
local held = {} -- cars that are not where their plan has them: { s, speed }
local function besideBus(lane, bus, dt)
	local t, p = lane.track, bus.Position
	local best, s0, at_ = math.huge, nil, nil
	local from = math.min(lane.nearAt, #t.x - 1)
	local to = from
	while from > 1 and lane.near - t.s[from] < 60 * M do from = from - 1 end
	while to < #t.x - 1 and t.s[to] - lane.near < 60 * M do to = to + 1 end
	for i = from, to do
		local dx, dz = t.x[i + 1] - t.x[i], t.z[i + 1] - t.z[i]
		local w = math.clamp(((p.X - t.x[i]) * dx + (p.Z - t.z[i]) * dz) / math.max(dx * dx + dz * dz, 0.001), 0, 1)
		local x, z = t.x[i] + dx * w, t.z[i] + dz * w
		local d = (p.X - x) ^ 2 + (p.Z - z) ^ 2
		if d < best then best, s0, at_ = d, t.s[i] + (t.s[i + 1] - t.s[i]) * w, t.y[i] end
	end
	if not s0 or best > (2.4 * M) ^ 2 or math.abs(p.Y - at_) > 4 * M then return nil end
	return s0, math.max((s0 - (lane.busAt or s0)) / math.max(dt, 0.001), 0)
end
local function moveCars(camera, time, bus, dt)
	if not laneSpot or (laneSpot - camera).Magnitude > 40 * M then
		laneSpot = camera
		for _, lane in ipairs(lanes) do
			local best, t = (CAR_METRES * M) ^ 2, lane.track
			lane.near = nil
			for i = 1, #t.x do
				local d = (t.x[i] - camera.X) ^ 2 + (t.z[i] - camera.Z) ^ 2
				if d < best then best, lane.near, lane.nearAt = d, t.s[i], i end
			end
		end
	end
	local gap, shown = CAR_GAP * M, 0
	for n, lane in ipairs(lanes) do
		local late = 0
		if lane.near then
			local t, run = lane.track, time * lane.speed
			local s0, busSpeed
			if bus then s0, busSpeed = besideBus(lane, bus, dt) end
			lane.busAt = s0
			local inFront, frontSpeed -- the one ahead, if it is held up
			-- from the first car to the last; further ahead when some are behind their plan
			for i = math.floor((lane.near + CAR_METRES * M + (lane.late or 0) - run) / gap), math.ceil((lane.near - CAR_METRES * M - run) / gap), -1 do
				-- every car keeps its number, so its colour and its place in the gap never change
				local mix = (i * 7919 + n * 104729) % 1000
				local s = run + i * gap + (mix / 1000 - 0.5) * gap * 0.6
				local key = n .. "/" .. i
				local car = held[key]
				if mix % 5 > 0 and (s0 or car) then
					local was = car and car.s or s - lane.speed * dt
					local go = was + math.min(lane.speed * (car and 1.15 or 1) * dt, math.max(s - was, 0)) -- catches up with its plan
					local function behind(limit, speed)
						-- closer than a second and a half: down to the speed of who is in front
						go = math.min(go, was + math.max(speed + (limit - was) / 1.5, 0) * dt)
					end
					if s0 and was < s0 then behind(s0 - 10 * M, busSpeed) end
					if s0 and was >= s0 then go = math.max(go, math.min(s0 + 9.5 * M, was + (busSpeed + 4 * M) * dt)) end
					if inFront then behind(inFront - 7 * M, frontSpeed) end
					if math.abs(go - s) > 0.05 * M then
						car = car or {}
						held[key] = car
						inFront, frontSpeed = go, (go - was) / math.max(dt, 0.001)
						car.s, car.seen, s = go, true, go
						late = math.max(late, run + i * gap - go)
					else
						inFront = nil
					end
				end
				if mix % 5 > 0 and s > 3 * M and s < t.length - 3 * M and shown < CARS then
					local set = carPool.get(key)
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
		lane.late = math.min(late, CAR_METRES * M)
	end
	for key, car in pairs(held) do
		if car.seen then car.seen = false else held[key] = nil end
	end
end

-- Screen -----------------------------------------------------------------------------------------
local chip = Hud.status("Bus", 3, 320)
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
local titles = {}
for i, place in ipairs(Bus.Places) do
	titles[i] = place.name .. (named[place.name] > 1 and " (to " .. calls[i][1].line.to .. ")" or "")
end
Hud.list(7, "Go to a bus stop", titles, function(i) event:FireServer("go", i) end)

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
local function show(text, ...) chip.show(text, { alone = riding ~= nil }, ...) end
-- What the server said about the last request, shown for a few seconds
local note, noteUntil = nil, 0
local function say(text) note, noteUntil = text, os.clock() + 5 end
event.OnClientEvent:Connect(function(what, wanted, needed)
	if what == "votes" then say(string.format("%d of %d riders needed want this", wanted, needed))
	elseif what == "behind" then say("Another bus with passengers is just ahead")
	elseif what == "soon" then say("The next bus is almost here")
	elseif what == "taken" then say("There are players in that bus, so it keeps to its time") end
end)
local function skip()
	if noteUntil < os.clock() then say("One moment, the road ahead is loading") end
	event:FireServer("skip")
end
local function showStatus(now, position)
	if riding then
		local o = state(riding.o.line, riding.o.due, now)
		if not o then return end
		local line = o.line
		local text = string.format("%s to %s   %s WIB\n", line.route, line.to, timeOfDay(now))
		if os.clock() < noteUntil then text = text .. note .. "\n" end
		local stop = line.stops[o.next]
		local hint = stop and CHANGES[line.id] and CHANGES[line.id][stop.name]
		if o.at then
			local last = o.at == #line.stops
			text = text .. stop.name .. (last and line.ends and ", last stop" or ", doors close in " .. minutes(o.closes))
			if last and not line.ends then hint = (hint or "Get off here") .. ". The bus leaves the map after this stop." end
			show(text .. (hint and "\n" .. hint or ""), not (last and line.ends) and { "Leave now", skip } or nil)
		elseif stop then
			show(text .. string.format("Next: %s in %s   %d km/h", stop.name, minutes(line.arrive[o.next] - o.t), math.floor(o.speed / M * 3.6 + 0.5)) .. (hint and "\n" .. hint or ""), { "Skip to the next stop", skip })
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
			text = text .. string.format("\n%s to %s: %s", line.route, line.to, not wait and "no more today" or wait <= 0 and "at the stop" or minutes(wait))
			if wait and wait > BRING_FROM then
				buttons[#buttons + 1] = { "Bring the " .. line.route, function() event:FireServer("bring", line.id, call.stop) end }
			end
		end
	end
	if os.clock() < noteUntil then text = text .. "\n" .. note end
	show(text, buttons[1], buttons[2])
end

-- Every frame ------------------------------------------------------------------------------------
local poses, sinceStatus, leaving, told = {}, 1, false, 0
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
	-- Tells the server which bus they are in: at once when that changes, and every few seconds while they are
	told = told + dt
	if (riding and riding.key) ~= (was and was.key) or riding and told > 2 then
		told = 0
		event:FireServer("aboard", riding and riding.key or nil)
	end
	if (riding ~= nil) ~= (was ~= nil) then player:SetAttribute("OnBus", riding ~= nil) end

	-- The buses that players drive. Those of the timetable are left out right around one, unless somebody rides in them.
	local driven, own = {}, nil -- own: the closest, for the cars on the toll road
	for _, other in ipairs(Players:GetPlayers()) do
		local human = other.Character and other.Character:FindFirstChild("Humanoid")
		local seat = human and human.SeatPart
		local bus = seat and seat.Name == "Seat" and seat.Parent and seat.Parent:FindFirstChild("Body")
		if bus then
			driven[#driven + 1] = bus
			if not own or (bus.Position - here).Magnitude < (own.Position - here).Magnitude then own = bus end
		end
	end

	local near, found = {}, false
	for _, o in ipairs(buses(now)) do
		local key = Runs.name(o.line, o.due)
		local mine = riding ~= nil and riding.key == key
		if mine or (at(o.line.track, o.s) - camera).Magnitude < SIMPLE_METRES * M then
			local n = { o = o, key = key, frame = busFrame(o) }
			local free = mine or Runs.folder:GetAttribute("Riders_" .. key) ~= nil
			for _, bus in ipairs(free and {} or driven) do if (n.frame.Position - bus.Position).Magnitude < 30 * M then n.hidden = true end end
			if not n.hidden then near[#near + 1] = n end
			if mine then
				-- carry the player along
				found = true
				local spot = seats.hold(key, n.frame)
				if spot then
					body.CFrame = spot
				elseif (n.frame.Position - riding.frame.Position).Magnitude > 0.0005 then
					-- same place in the bus and turned with it, but always upright: tipping with the slope makes people hop
					local spot = (n.frame * CFrame.new(riding.frame:PointToObjectSpace(body.Position))).Position
					local a, b = riding.frame.LookVector, n.frame.LookVector
					local turn = math.atan2(-b.X, -b.Z) - math.atan2(-a.X, -a.Z)
					body.CFrame = CFrame.new(spot) * CFrame.Angles(0, turn, 0) * CFrame.new(body.Position):Inverse() * body.CFrame
				end
				if spot then riders.me(nil) else riders.me(key, n.frame, body) end -- the seats have their own way
			end
		end
	end
	if not found then
		seats.hold(nil)
		riders.me(nil)
	end
	if riding and not found and not leaving then
		-- the bus left the map, so put the player back at its last stop
		leaving = true
		local stops = riding.o.line.stops
		event:FireServer("go", stops[#stops].place)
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
			Model.paint(set, o.line)
			if set.inner ~= inner then
				set.inner = inner
				set.signs.inside.Text = inner
			end
		else
			set = simplePool.get(n.key)
			if set then put(set, n.frame, 0) end
		end
	end
	seats.show(poses)
	riders.show(poses)
	moveCars(here, now, own, dt)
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
