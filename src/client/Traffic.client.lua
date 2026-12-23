-- Cars, motorbikes and traffic lights around the player.
-- Change these numbers to tune the traffic.
local CARS = 26
local MOTORBIKES = 40
local LAWAN_ARAH = 0.08 -- chance that a new motorbike rides against traffic
local ON_SIDEWALK = 0.06 -- chance that a new motorbike rides on the sidewalk
local RUNS_RED_LIGHT = 0.35 -- share of the other motorbikes that ignore red lights
local CAR_KMH = { 20, 40 }
local MOTORBIKE_KMH = { 28, 55 }
local GREEN, YELLOW, ALL_RED = 20, 3, 2 -- seconds

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local player = Players.LocalPlayer
local M = Route.StudsPerMetre
local KMH = M / 3.6
local BRAKE = 7 * M
local NEAR, FAR, GONE = 350, 600, 700 -- studs along the road from the player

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
	return a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t, a.hw, a.two, a.y + (b.y - a.y) * t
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

-- Traffic lights -----------------------------------------------------------
local HALF = GREEN + YELLOW + ALL_RED
local function lightColor(phase, now)
	local t = (now - phase * HALF) % (2 * HALF)
	if t < GREEN then return "Green" elseif t < GREEN + YELLOW then return "Yellow" end
	return "Red"
end
local function block(name, size, color, parent)
	local p = Instance.new("Part")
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
local CAR_COLORS = { Color3.fromRGB(235, 235, 235), Color3.fromRGB(30, 30, 32), Color3.fromRGB(150, 152, 156), Color3.fromRGB(120, 25, 30), Color3.fromRGB(35, 60, 110) }
local BIKE_COLORS = { Color3.fromRGB(25, 25, 28), Color3.fromRGB(180, 30, 35), Color3.fromRGB(230, 230, 230), Color3.fromRGB(30, 80, 170) }
local JACKETS = { Color3.fromRGB(0, 140, 60), Color3.fromRGB(0, 140, 60), Color3.fromRGB(50, 50, 55), Color3.fromRGB(90, 60, 45), Color3.fromRGB(40, 60, 100) }
local function pick(list) return list[math.random(#list)] end
local function between(range) return range[1] + math.random() * (range[2] - range[1]) end

local vehicles = {}
local function newVehicle(kind)
	local v = { kind = kind, parts = {}, offsets = {}, solid = {}, active = false }
	local function add(size, color, offset, solid)
		local p = block(kind, size * M, color, folder)
		p.CanCollide = solid
		table.insert(v.parts, p)
		table.insert(v.solid, solid)
		table.insert(v.offsets, CFrame.new(offset.X * M, offset.Y * M, offset.Z * M))
	end
	if kind == "Car" then
		local angkot = math.random() < 0.2
		local color = angkot and Color3.fromRGB(40, 120, 200) or pick(CAR_COLORS)
		v.width, v.long = 1.75, 4.2
		add(Vector3.new(1.75, 0.8, 4.2), color, Vector3.new(0, 0.7, 0), true)
		add(Vector3.new(1.6, angkot and 0.9 or 0.65, angkot and 3.6 or 2.4), Color3.fromRGB(40, 46, 54), Vector3.new(0, 1.4, 0.2), true)
	else
		v.width, v.long = 0.7, 1.9
		add(Vector3.new(0.45, 0.7, 1.9), pick(BIKE_COLORS), Vector3.new(0, 0.55, 0), true)
		add(Vector3.new(0.5, 0.75, 0.4), pick(JACKETS), Vector3.new(0, 1.25, 0.2), true)
		add(Vector3.new(0.3, 0.3, 0.3), pick(BIKE_COLORS), Vector3.new(0, 1.8, 0.15), false)
	end
	table.insert(vehicles, v)
end
for _ = 1, CARS do newVehicle("Car") end
for _ = 1, MOTORBIKES do newVehicle("Motorbike") end

-- Sideways position in metres from the middle of the path; negative is left, the side Indonesia rides on
local function sideFor(v, hw, two)
	if v.manner == "sidewalk" then return -(hw + 1.1) end
	-- Hugs the kerb, and on a narrow road climbs onto the sidewalk to get past you
	if v.manner == "lawan arah" then return -math.max(hw + 0.35, 3.6) end
	if v.kind == "Car" then
		if two then return -(hw / 2 + 0.2) end
		return hw < 2.9 and 0 or v.lane * hw / 2 -- too narrow for two cars side by side
	end
	if two then return v.lane < 0 and -(hw - 0.45) or -0.45 end
	return v.lane < 0 and -(hw - 0.45) or 0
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
		if v.kind == "Motorbike" and not path.small then
			local m = math.random()
			if m < LAWAN_ARAH then v.manner, v.dir = "lawan arah", -1
			elseif m < LAWAN_ARAH + ON_SIDEWALK then v.manner = "sidewalk" end
		end
	end
	if s < 0 or s > path.length then return end
	v.lane = math.random() < 0.5 and -1 or 1
	v.runsRed = v.manner == "sidewalk" or (v.kind == "Motorbike" and math.random() < RUNS_RED_LIGHT)
	local _, _, hw, two = pointAt(path, s)
	v.side = sideFor(v, hw, two)
	v.goal = v.side
	for _, o in ipairs(vehicles) do
		if o.active and o.path == path and math.abs(o.s - s) < 9 * M and math.abs(o.side - v.side) < (o.width + v.width) / 2 + 0.1 then return end
	end
	v.path, v.index, v.s = path, index, s
	v.want = between(v.kind == "Car" and CAR_KMH or MOTORBIKE_KMH) * KMH
	if v.manner == "sidewalk" or v.manner == "lawan arah" or path.small then v.want = v.want * 0.6 end
	v.speed, v.stuck, v.active = v.want * 0.7, 0, true
end

-- In a bus or a train the traffic cannot push the player about, and it makes way for the bus.
local function passenger() return player:GetAttribute("OnBus") or player:GetAttribute("OnTrain") or false end
local function setSolid()
	local solid = not passenger()
	for _, v in ipairs(vehicles) do
		for i, p in ipairs(v.parts) do p.CanCollide = solid and v.solid[i] end
	end
end
player:GetAttributeChangedSignal("OnBus"):Connect(setSolid)
player:GetAttributeChangedSignal("OnTrain"):Connect(setSolid)

local first, clock = true, 0
local here, turn = {}, 0
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.1)
	clock = clock + dt
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local pos = hrp.Position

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
		end
	end

	local parts, frames = {}, {}
	for _, v in ipairs(vehicles) do
		if not v.active then
			for _ = 1, first and 12 or 1 do
				spawnVehicle(v, here, first)
				if v.active then break end
			end
		end
		if v.active then
			local path = v.path
			-- Free road ahead, in studs
			local free = math.huge
			for _, o in ipairs(vehicles) do
				-- Also gives way to whoever is ahead where the road narrows and both lanes become one
				if o ~= v and o.active and o.path == path and o.dir == v.dir and math.min(math.abs(o.side - v.side), math.abs(o.goal - v.goal)) < (o.width + v.width) / 2 then
					local gap = (o.s - v.s) * v.dir
					if gap > 0 then free = math.min(free, gap - (o.long + v.long) / 2 * M - 1.2 * M) end
				end
			end
			local x, z, dx, dz, y, slope = pose(path, v.s, v.side * M)
			local px, pz = pos.X - x, pos.Z - z
			local ahead = (px * dx + pz * dz) * v.dir
			local close = math.abs(pos.Y - y) < 4 * M and math.abs(pz * dx - px * dz) < 2.4 * M and math.abs(ahead) < 12 * M
			if ahead > 0 and math.abs(pos.Y - y) < 4 * M and math.abs(pz * dx - px * dz) < (v.width / 2 + 0.6) * M then
				free = math.min(free, ahead - (v.long / 2 + 1.5) * M)
			end
			local waiting = false
			if v.dir == 1 and not v.runsRed then
				for _, stop in ipairs(path.stops) do
					local gap = stop.s - v.s - v.long / 2 * M
					if gap > -1 and lightColor(stop.phase, clock) ~= "Green" and gap >= v.speed * v.speed / (2 * BRAKE) - 4 then
						if gap < free then free, waiting = gap, gap < 60 end
					end
				end
			end
			local target = math.min(v.want, math.sqrt(2 * BRAKE * 0.8 * math.max(free - 1, 0)))
			if target > v.speed then
				v.speed = math.min(target, v.speed + 3 * M * dt)
			else
				v.speed = math.max(target, v.speed - BRAKE * 1.6 * dt)
			end
			if free < math.huge then v.speed = math.min(v.speed, math.max(free, 0) / dt) end
			v.s = v.s + v.speed * v.dir * dt
			v.stuck = (v.speed < 1 and not waiting) and v.stuck + dt or 0

			local _, _, hw, two = pointAt(path, v.s)
			local _, _, nextHw, nextTwo = pointAt(path, v.s + 15 * M * v.dir)
			v.goal = sideFor(v, nextHw, nextTwo)
			v.side = v.side + (sideFor(v, hw, two) - v.side) * math.min(dt * 2, 1)
			local gone = v.s < 0 or v.s > path.length or close and player:GetAttribute("OnBus") == true
			local far = math.abs(v.s - here[v.index].s)
			-- a vehicle that cannot get past you gives up after a while, so a queue never locks up
			if not path.cross and (far > GONE or here[v.index].away > 900 or v.stuck > (far > 250 and 45 or 20)) then gone = true end
			if gone then
				v.active = false
			else
				x, z, dx, dz, y, slope = pose(path, v.s, v.side * M)
				v.x, v.y, v.z = x, y, z
				local lift = v.manner == "sidewalk" and 0.45 or 0.3
				local cf = CFrame.new(x, y + lift, z) * CFrame.Angles(0, math.atan2(-dx * v.dir, -dz * v.dir), 0) * CFrame.Angles(math.atan(slope) * v.dir, 0, 0)
				for i, p in ipairs(v.parts) do
					table.insert(parts, p)
					table.insert(frames, cf * v.offsets[i])
				end
			end
		end
		if not v.active then
			for _, p in ipairs(v.parts) do
				table.insert(parts, p)
				table.insert(frames, CFrame.new(0, 2000, 0)) -- parked out of sight
			end
		end
	end
	first = false
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end)
