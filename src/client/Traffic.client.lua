-- Cars, motorbikes and traffic lights around the player.
-- Change these numbers to tune the traffic. Speeds are in km/h, times in seconds, shares from 0 to 1.
local CARS = 26
local MOTORBIKES = 40
-- Only here do some riders go against traffic (lawan arah), use the sidewalk or run red lights.
-- Sections of the commute by name, and whole rides whose name holds the word.
local WILD_SECTIONS = { "Joglo", "Pos Pengumben" }
local WILD_RIDES = { "Palmerah" }
-- share: part of all motorbikes, the rest is Normal. patience: how long they follow someone slow before going round.
-- gap: following time. runsRed, wrongWay and sidewalk only count in the areas above.
local RIDERS = {
	Normal = { kmh = { 28, 46 }, pickup = 2.2, gap = 1.0, patience = 4, runsRed = 0.05, wrongWay = 0, sidewalk = 0 },
	Ojol = { share = 0.27, kmh = { 32, 54 }, pickup = 2.6, gap = 0.8, patience = 1.5, runsRed = 0.1, wrongWay = 0, sidewalk = 0 },
	Reckless = { share = 0.18, kmh = { 52, 78 }, pickup = 3.8, gap = 0.35, patience = 0.2, runsRed = 0.85, wrongWay = 0.4, sidewalk = 0.12 },
}
local DRIVER = { kmh = { 26, 46 }, pickup = 1.6, gap = 1.3, patience = 5, runsRed = 0 }
-- How common each vehicle is
local BIKE_TYPES = { Vario125 = 30, Vario150 = 20, Scoopy2017 = 28, NMAX = 22 }
local CAR_TYPES = { Xpander = 16, Xenia = 17, Pajero = 9, Calya = 15, Ayla = 12, Brio = 12, Carry = 4, CarrySacks = 3, CarryTarpaulin = 3, Angkot = 9 }
local GREEN, YELLOW, ALL_RED = 20, 3, 2

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Models = require(ReplicatedStorage:WaitForChild("VehicleModels"))
local Crash = require(ReplicatedStorage:WaitForChild("Crash"))
local player = Players.LocalPlayer
local M = Route.StudsPerMetre
local KMH = M / 3.6
local BRAKE = 7 * M
local NEAR, FAR, GONE = 350, 600, 700 -- studs along the road from the player
local DETAIL = 260 -- studs: closer than this a vehicle has all its parts, further away only the big ones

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
	return a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t, a.hw, a.two, a.y + (b.y - a.y) * t, a.wild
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

local function project(path, x, z)
	local best, bs = math.huge, 0
	for i = 1, #path.points - 1 do
		local a, b = path.points[i], path.points[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local len2 = dx * dx + dz * dz
		if len2 > 0 then
			local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / len2, 0, 1)
			local d = (x - a.x - dx * t) ^ 2 + (z - a.z - dz * t) ^ 2
			if d < best then best, bs = d, path.along[i] + math.sqrt(len2) * t end
		end
	end
	return bs, math.sqrt(best)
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
	end)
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

-- Traffic lights -----------------------------------------------------------
local HALF = GREEN + YELLOW + ALL_RED
local function lightColor(phase, now)
	local t = (now - phase * HALF) % (2 * HALF)
	if t < GREEN then return "Green" elseif t < GREEN + YELLOW then return "Yellow" end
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
for _, path in ipairs(paths) do
	for _, stop in ipairs(path.stops) do
		local _, _, hw, two = pointAt(path, stop.s)
		local x, z, dx, dz, y, slope = pose(path, stop.s, -(hw + 1.7) * M)
		local face = CFrame.new(x, y, z) * CFrame.Angles(0, math.atan2(-dx, -dz), 0)
		block("Pole", Vector3.new(0.6, 15, 0.6), Color3.fromRGB(70, 70, 74), folder).CFrame = face * CFrame.new(0, 7.5, 0)
		block("Head", Vector3.new(2, 5.4, 1), Color3.fromRGB(25, 25, 28), folder).CFrame = face * CFrame.new(0, 17, 0)
		local lamps = {}
		for i, name in ipairs({ "Red", "Yellow", "Green" }) do
			local lamp = block(name, Vector3.new(1.3, 1.3, 0.3), DARK, folder)
			lamp.CFrame = face * CFrame.new(0, 20.4 - i * 1.7, 0.6)
			lamps[name] = lamp
		end
		local lx, lz = pose(path, stop.s, 0)
		block("Stop line", Vector3.new((two and hw or 2 * hw) * M, 0.05, 1.4), Color3.fromRGB(240, 240, 240), folder).CFrame =
			CFrame.new(lx, y + 0.37, lz) * CFrame.Angles(0, math.atan2(-dx, -dz), 0) * CFrame.Angles(math.atan(slope), 0, 0) * CFrame.new(two and -hw * M / 2 or 0, 0, 0)
		table.insert(lights, { stop = stop, lamps = lamps })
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
local PARKED = CFrame.new(0, 2000, 0) -- out of sight
-- Adds the parts of a model to a vehicle. Small parts are left out and only big ones cast a shadow, to stay light.
local function dress(v, model, shift)
	local paint = model.Paints[math.random(#model.Paints)]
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
	solid.CFrame = PARKED
	solid.CanCollide = true
	v.solid = solid
	table.insert(v.small, solid)
	table.insert(v.smallAt, CFrame.new(0, (tall / 2 + 0.1) * M, 0))
	v.phase = math.random() * 100
	table.insert(vehicles, v)
end
for _ = 1, CARS do newVehicle("Car") end
local ojol = math.floor(MOTORBIKES * RIDERS.Ojol.share + 0.5)
local reckless = math.floor(MOTORBIKES * RIDERS.Reckless.share + 0.5)
for i = 1, MOTORBIKES do newVehicle("Motorbike", i <= ojol and "Ojol" or i <= ojol + reckless and "Reckless" or "Normal") end

Crash.traffic(vehicles)

-- Sideways position in metres from the middle of the path; negative is left, the side Indonesia rides on.
-- place runs from 0, the kerb, to 1, the middle line or the far side of a one-way road.
local function lanes(hw, two) return math.max(1, math.floor((two and hw or 2 * hw) / 2.75)) end
local function sideFor(v, hw, two, place)
	place = place or v.place
	if v.manner == "sidewalk" then return -(hw + 1.1) end
	-- Hugs the kerb, and on a narrow road climbs onto the sidewalk to get past you
	if v.manner == "lawan arah" then return -math.max(hw + 0.35, 3.6) end
	if v.kind == "Car" then
		local n = lanes(hw, two)
		if n == 1 then return two and -(hw / 2 + 0.2) or 0 end
		local lane = math.min(math.floor(place * n), n - 1)
		return -hw + (lane + 0.5) * (two and hw or 2 * hw) / n
	end
	local left, right = -(hw - 0.45), two and -0.45 or hw - 0.45
	return left + (right - left) * place
end

local function spawnVehicle(v, here, filling)
	-- A direction of a ride, or a crossing road or shortcut, close to the player
	local main, close = {}, {}
	for i, path in ipairs(paths) do
		if here[i].away < (path.ride and 300 or 700) and (v.kind == "Motorbike" or not path.small) then table.insert(path.ride and main or close, i) end
	end
	local from = #main > 0 and (#close == 0 or math.random() < 0.85) and main or close
	if #from == 0 then return end
	local index = from[math.random(#from)]
	local path, me = paths[index], here[index]
	local s
	v.manner, v.dir = "normal", 1
	if path.cross then
		s = 0
	else
		local gap = (filling and 70 or NEAR) + math.random() * (FAR - (filling and 70 or NEAR))
		s = me.s + (math.random() < 0.65 and gap or -gap)
	end
	if s < 0 or s > path.length then return end
	local _, _, hw, two, _, wild = pointAt(path, s)
	if v.kind == "Motorbike" and wild and not path.cross and not path.small then
		local m = math.random()
		if m < v.habit.wrongWay then v.manner, v.dir = "lawan arah", -1
		elseif m < v.habit.wrongWay + v.habit.sidewalk then v.manner = "sidewalk" end
	end
	-- Motorbikes mostly keep to the kerb, the reckless ones to the middle
	v.place = math.random()
	if v.kind == "Motorbike" and math.random() < (v.rider == "Reckless" and 0.2 or 0.65) then v.place = v.place * 0.3 end
	v.home = v.place
	v.runsRed = v.manner == "sidewalk" or math.random() < v.habit.runsRed
	v.side = sideFor(v, hw, two)
	v.goal = v.side
	for _, o in ipairs(vehicles) do
		if o.active and o.path == path and math.abs(o.s - s) < 9 * M and math.abs(o.side - v.side) < (o.width + v.width) / 2 + 0.1 then return end
	end
	v.path, v.index, v.s = path, index, s
	Crash.mend(v)
	v.want = between(v.habit.kmh) * KMH
	if v.manner == "sidewalk" or v.manner == "lawan arah" then v.want = math.min(v.want * 0.6, 32 * KMH) elseif path.small then v.want = v.want * 0.6 end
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
	if me.side then see(me.s, me.side, 0.8, 2, mySpeed) end
	return room, theirs
end

-- Goes round a slow vehicle: another lane for a car, any gap wide enough for a motorbike (lane splitting)
local function chooseGap(v, hw, two, others, me, mySpeed)
	if v.manner ~= "normal" then return end
	local tries
	if v.kind == "Car" then
		local n = lanes(hw, two)
		if n == 1 then return end
		tries = {}
		for lane = 0, n - 1 do table.insert(tries, (lane + 0.5) / n) end
	else
		tries = { 0, 0.17, 0.33, 0.5, 0.67, 0.83, 1 }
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
		if best then v.place, v.held = best, 0 end
	elseif v.place ~= v.home and roomAt(v, sideFor(v, hw, two, v.home), others, me, mySpeed) > 25 * M then
		v.place = v.home
	end
end

-- Fastest comfortable speed for the bend ahead
local function bendSpeed(v, dx, dz)
	local look = math.max(v.speed * 1.1, 6 * M)
	local _, _, x2, z2 = pose(v.path, v.s + look * v.dir, 0)
	local turn = math.acos(math.clamp(dx * x2 + dz * z2, -1, 1))
	if turn < 0.12 then return math.huge end
	return math.max(math.sqrt((v.rider == "Reckless" and 4.5 or 2.6) * M * look / turn), 9 * KMH)
end

-- In a bus or a train the traffic cannot push the player about, and it makes way for the bus.
local function passenger() return player:GetAttribute("OnBus") or player:GetAttribute("OnTrain") or false end
local function setSolid()
	local solid = not passenger()
	for _, v in ipairs(vehicles) do v.solid.CanCollide = solid end
end
player:GetAttributeChangedSignal("OnBus"):Connect(setSolid)
player:GetAttributeChangedSignal("OnTrain"):Connect(setSolid)

local first, clock = true, 0
local here, turn, frame = {}, 0, 0
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	clock = clock + dt
	frame = frame + 1
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local pos = hrp.Position
	local velocity = hrp.AssemblyLinearVelocity or Vector3.new(0, 0, 0)

	for _, l in ipairs(lights) do
		local now = lightColor(l.stop.phase, clock)
		if l.now ~= now then
			l.now = now
			for name, lamp in pairs(l.lamps) do
				lamp.Color = name == now and LIT[name] or DARK
				lamp.Material = name == now and Enum.Material.Neon or Enum.Material.SmoothPlastic
			end
		end
	end

	-- Paths far away are looked up one per frame, near ones every frame
	turn = turn % #paths + 1
	for i, path in ipairs(paths) do
		if not here[i] or here[i].away < 1500 or i == turn then
			local s, away = project(path, pos.X, pos.Z)
			here[i] = { s = s, away = away }
			if away < 12 * M then
				local x, z, dx, dz, y = pose(path, s, 0)
				if math.abs(pos.Y - y) < 4 * M then
					here[i].side = ((pos.Z - z) * dx - (pos.X - x) * dz) / M
					here[i].speed = velocity.X * dx + velocity.Z * dz
				end
			end
		end
	end

	local onPath = {}
	for i = 1, #paths do onPath[i] = {} end
	for _, v in ipairs(vehicles) do
		if v.active then table.insert(onPath[v.index], v) end
	end

	local parts, frames = {}, {}
	local function park(list)
		for _, p in ipairs(list) do
			table.insert(parts, p)
			table.insert(frames, PARKED)
		end
	end
	for number, v in ipairs(vehicles) do
		if not v.active then
			for _ = 1, first and 12 or 1 do
				spawnVehicle(v, here, first)
				if v.active then break end
			end
			if v.active then table.insert(onPath[v.index], v) end
		end
		if v.active and not v.crash then -- a wreck is moved by Crash, and the others still see it in their way
			local path, me, others = v.path, here[v.index], onPath[v.index]
			local habit = v.habit
			if not v.x then
				v.x, v.z, v.dx, v.dz, v.y = pose(path, v.s, v.side * M)
			end
			local _, _, hw, two = pointAt(path, v.s)

			-- Free road ahead, in studs, and how fast whoever is there goes
			local free, ahead, waiting = math.huge, 0, false
			local leftmost, rightmost = -math.huge, math.huge -- as far as v can move sideways past those beside it
			for _, o in ipairs(others) do
				if o ~= v and o.active and math.abs(o.s - v.s) < (o.long + v.long) / 2 * M + 0.3 * M then
					local apart = (o.width + v.width) / 2 + 0.05
					if o.side > v.side then rightmost = math.min(rightmost, o.side - apart) else leftmost = math.max(leftmost, o.side + apart) end
				end
				-- Also gives way to whoever is ahead where the road narrows and both lanes become one
				if o ~= v and o.active and o.dir == v.dir and math.min(math.abs(o.side - v.side), math.abs(o.goal - v.goal)) < (o.width + v.width) / 2 then
					local gap = (o.s - v.s) * v.dir
					if gap > 0 then
						gap = gap - (o.long + v.long) / 2 * M - 1.2 * M
						if gap < free then free, ahead, waiting = gap, o.speed, o.waiting and gap < 15 * M end
					end
				end
			end
			local px, pz = pos.X - v.x, pos.Z - v.z
			local forward = (px * v.dx + pz * v.dz) * v.dir
			local across = math.abs(pz * v.dx - px * v.dz)
			local level = math.abs(pos.Y - v.y) < 4 * M
			local close = level and across < 2.4 * M and math.abs(forward) < 12 * M
			if forward > 0 and level and across < (v.width / 2 + 0.6) * M then
				local gap = forward - (v.long / 2 + 1.5) * M
				if gap < free then free, ahead, waiting = gap, math.max((velocity.X * v.dx + velocity.Z * v.dz) * v.dir, 0), false end
			end
			if v.dir == 1 then
				for _, stop in ipairs(path.stops) do
					local gap = stop.s - v.s - v.long / 2 * M
					if gap > -1 and gap < 300 and not (v.runsRed and stop.wild) and lightColor(stop.phase, clock) ~= "Green" and gap >= v.speed * v.speed / (2 * BRAKE) - 4 then
						if gap < free then free, ahead, waiting = gap, 0, gap < 60 end
					end
				end
			end
			local wreck = Crash.ahead(v)
			if wreck < free then free, ahead, waiting = wreck, 0, false end
			v.waiting = waiting

			-- A few times a second: look at the bend ahead and for a way round
			v.held = (free < math.max(v.speed * 1.6, 7 * M) and ahead < v.want * 0.8) and v.held + dt or 0
			v.think = v.think - dt
			if v.think < 0 then
				v.think = 0.3 + math.random() * 0.2
				v.bend = bendSpeed(v, v.dx, v.dz)
				chooseGap(v, hw, two, others, me, me.speed or 0)
			end

			-- Speed: heads for the speed this driver likes here and now, and keeps a following distance that grows
			-- with speed (the "intelligent driver model")
			local width = two and hw or 2 * hw
			local like = math.max(math.min(v.want * math.clamp(0.72 + width * 0.06, 0.8, 1.3) * mood(v, dt), v.bend), 0.1)
			local pickup, brake = habit.pickup * M, 3 * M
			local change
			if v.speed > like then change = -math.min((v.speed - like) * 1.5, brake) else change = pickup * (1 - (v.speed / like) ^ 4) end
			if free < 80 * M then
				local distance = 0.6 * M + math.max(v.speed * habit.gap + v.speed * (v.speed - ahead) / (2 * math.sqrt(pickup * brake)), 0)
				change = change - pickup * (distance / math.max(free, 0.3)) ^ 2
			end
			if v.halt then -- just got bumped: stops for a moment
				change = -BRAKE
				v.halt = v.halt > dt and v.halt - dt or nil
			end
			v.speed = math.max(v.speed + math.max(change, -BRAKE * 1.6) * dt, 0)
			-- Whatever happens, able to stop before what is ahead
			v.speed = math.min(v.speed, math.sqrt(2 * BRAKE * 1.4 * math.max(free, 0)) + ahead)
			if free < math.huge then v.speed = math.min(v.speed, math.max(free, 0) / dt) end
			v.s = v.s + v.speed * v.dir * dt
			v.stuck = (v.speed < 1 and not waiting and v.mood > 0) and v.stuck + dt or 0

			-- Sideways, no faster than a real vehicle could
			local _, _, nextHw, nextTwo, _, wildAhead = pointAt(path, v.s + 15 * M * v.dir)
			if v.manner == "lawan arah" and not wildAhead then
				v.manner, v.dir, v.flip, v.place, v.home = "normal", 1, math.pi, 0, 0 -- turns round where the calm part begins
			elseif v.manner == "sidewalk" and not wildAhead then
				v.manner, v.place, v.home = "normal", 0, 0
			end
			v.goal = sideFor(v, nextHw, nextTwo)
			local to = sideFor(v, hw, two) - v.side
			local most = v.kind == "Car" and math.min(v.speed / M * 0.2, 1.2) or math.min(0.35 + v.speed / M * 0.25, v.rider == "Reckless" and 2.6 or 1.6)
			local step = math.clamp(to * math.min(dt * 2.5, 1), -most * dt, most * dt)
			if v.manner == "normal" and math.abs(v.side) > hw - v.width / 2 + 0.1 then
				step = math.clamp(to * math.min(dt * 2.5, 1), -4 * dt, 4 * dt) -- the road got narrower
			elseif step > 0 then
				step = math.clamp(rightmost - v.side, 0, step)
			else
				step = math.clamp(leftmost - v.side, step, 0)
			end
			v.side = v.side + step

			local gone = v.s < 0 or v.s > path.length or close and player:GetAttribute("OnBus") == true
			local far = math.abs(v.s - me.s)
			-- a vehicle that cannot get past you gives up after a while, so a queue never locks up
			if not path.cross and (far > GONE or me.away > 900 or v.stuck > (far > 250 and 45 or 20)) then gone = true end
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
				if detailed or far < NEAR or (frame + number) % 2 == 0 or not v.shown then
					local lift = v.side < -hw - 0.2 and 0.45 or 0.35
					local cf = CFrame.new(x, y + lift, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.atan(slope) * v.dir, 0, v.lean)
					for i, p in ipairs(v.big) do
						table.insert(parts, p)
						table.insert(frames, cf * v.bigAt[i])
					end
					if detailed then
						for i, p in ipairs(v.small) do
							table.insert(parts, p)
							table.insert(frames, cf * v.smallAt[i])
						end
					elseif v.detailed ~= false then
						park(v.small)
					end
					v.detailed, v.shown = detailed, true
				end
			end
		end
		if not v.active and v.shown ~= false then
			park(v.big)
			park(v.small)
			v.shown, v.detailed = false, false
		end
	end
	first = false
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end)
