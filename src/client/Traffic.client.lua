-- Draws the traffic round the player: cars, motorbikes, their turn signals, horns and engines, and the traffic lights. Where
-- everybody goes is worked out on the server (TrafficServer), the same for all players. It says ten times a second where each
-- one is on which road and how fast it goes; here they drive on in between, so that they move smoothly.
local BLINKERS = 12 -- turn signals that can be seen at the same time
local MOST_HORNS = 8 -- sounding at the same time
local DRAWN = 620 -- studs: closer than this they are drawn
local DETAIL = 150 -- studs: closer than this nobody waits for their parts, and riders turn their heads
-- Studs: up to where the parts of rank 1, 2 and 3 are drawn (see Vehicles); those of rank 4 always are.
local REACH = { High = { 45, 120, 300 }, Low = { 20, 60, 150 } }
local SLACK = { 8, 20, 30 } -- studs further before they go again, so that they do not flicker at the edge
local SOLID = 90 -- studs: only this close can the player bump into a vehicle
-- Vehicles whose parts are kept. The parts of one that is out of sight are made again when it is back.
-- Crowded stretches have more vehicles than this: then the nearest ones are drawn, never one right beside you last.
local KEPT = 140
local CLOSER = 80 -- studs: how much nearer one has to be to take the parts of another that is in sight
-- Work that is spread over frames, because a lot of it in one frame shows as a hitch
local BUILDS, DETAIL_CHANGES = 2, 2
local SILENT = 3 -- seconds: when nothing at all arrives for this long they all go
local LOST = 0.7 -- seconds: whoever the server does not mention any more for this long is out of sight
-- How hard they swing into another lane at most, in m/s2, and how soon they get to it: higher is sooner
local SWING = { Car = 4, Motorbike = 7, soon = 5 }
local ASTRAY = 0.6 -- metres: how far the front may be from where it belongs
local JUMP = 14 -- metres: further off than this it is put right at once, closer by it glides there

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Roads = require(ReplicatedStorage:WaitForChild("Roads"))
local Vehicles = require(ReplicatedStorage:WaitForChild("Vehicles"))
local Meshes = require(ReplicatedStorage:WaitForChild("VehicleMeshes"))
local Crash = require(ReplicatedStorage:WaitForChild("Crash"))
local CrashParts = require(ReplicatedStorage:WaitForChild("CrashParts"))
local CrashView = require(ReplicatedStorage:WaitForChild("CrashView"))
local Specs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Horns = require(ReplicatedStorage:WaitForChild("Horns"))
local Engines = require(ReplicatedStorage:WaitForChild("Engines"))
local Graphics = require(ReplicatedStorage:WaitForChild("Graphics"))
local event = ReplicatedStorage:WaitForChild("TrafficEvent")
local snapshot = ReplicatedStorage:WaitForChild("TrafficSnapshot")
local player = Players.LocalPlayer
local paths, pointAt, pose, lightColor = Roads.paths, Roads.pointAt, Roads.pose, Roads.lightColor
local M = Route.StudsPerMetre

local folder = Instance.new("Folder")
folder.Name = "Traffic"
folder.Parent = workspace

-- Traffic lights -------------------------------------------------------------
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
-- The ground arrives only as the player comes near, and a pole before that hangs in the sky. So a light and its stop line
-- wait until there is ground below them, but never longer than NEAR: at 100 km/h a rider needs about 110 m to stop.
-- This is only what the player sees: the drivers go by the times in Roads.
local NEAR, SIGHT = 150 * M, 250 * M
local standing = {} -- each: where it stands, its folder, and whether it can be seen
local function stand(x, y, z)
	local group = Instance.new("Folder")
	group.Name = "Light"
	table.insert(standing, { at = Vector3.new(x, y, z), group = group, seen = false })
	return group
end
local onGround
local function grounded(at)
	if not onGround then
		local ground = workspace:FindFirstChild("Ground")
		if not ground then return true end
		onGround = RaycastParams.new()
		onGround.FilterType = Enum.RaycastFilterType.Include
		onGround.FilterDescendantsInstances = { ground }
	end
	return workspace:Raycast(at + Vector3.new(0, 10, 0), Vector3.new(0, -30, 0), onGround) ~= nil
end
local looked = 0
local function showLights(pos)
	if os.clock() - looked < 0.2 then return end
	looked = os.clock()
	for _, l in ipairs(standing) do
		local away = math.sqrt((l.at.X - pos.X) ^ 2 + (l.at.Z - pos.Z) ^ 2)
		local seen = away < NEAR or away < SIGHT and grounded(l.at)
		if seen ~= l.seen then
			l.seen = seen
			l.group.Parent = seen and folder or nil
		end
	end
end
-- The pole stands left of the road, or where the map says (stop.at, metres to the right of the path). With stop.arm the
-- lamps hang over the middle of the lanes. Junctions that were looked up list all their poles (stop.poles): each with its
-- own place, metres past the stop line, and a low pole or how far its arm reaches to the right. They change together.
local function lightAt(path, stop)
	local function pole(s, at, reach, low)
		local x, z, dx, dz, y = pose(path, s, at * M)
		local face = CFrame.new(x, y, z) * CFrame.Angles(0, math.atan2(-dx, -dz), 0)
		local gray = Color3.fromRGB(70, 70, 74)
		local head = face
		local group = stand(x, y, z)
		if reach then
			block("Pole", Vector3.new(0.7, 22, 0.7), gray, group).CFrame = face * CFrame.new(0, 11, 0)
			block("Arm", Vector3.new(math.abs(reach) * M, 0.4, 0.4), gray, group).CFrame = face * CFrame.new(reach * M / 2, 21.6, 0)
			head = face * CFrame.new(reach * M, 3, 0) -- 4.8 m free below the lamps
		else
			local high = low and 7.5 or 15
			block("Pole", Vector3.new(0.6, high, 0.6), gray, group).CFrame = face * CFrame.new(0, high / 2, 0)
			if low then head = face * CFrame.new(0, -7.5, 0) end
		end
		block("Head", Vector3.new(2, 5.4, 1), Color3.fromRGB(25, 25, 28), group).CFrame = head * CFrame.new(0, 17, 0)
		local lamps = {}
		for i, name in ipairs({ "Red", "Yellow", "Green" }) do
			local lamp = block(name, Vector3.new(1.3, 1.3, 0.3), DARK, group)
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
-- White arrows in every lane before a light, on the roads that are ridden
local ARROWS, WHITE = { 9, 32 }, Color3.fromRGB(240, 240, 240) -- metres before the stop line
local function arrowsBefore(path, stop)
	for _, before in ipairs(ARROWS) do
		local s = stop.s - before * M
		if s > 0 then
			local _, _, hw, two = pointAt(path, s)
			local wide = 2 * hw
			local lanes = two and (wide >= 12.5 and 2 or 1) or wide < 6.5 and 1 or wide < 9.5 and 2 or wide < 13.5 and 3 or 4
			local lane = (two and hw or wide) / lanes
			for k = 1, lane >= 2.6 and lanes or 0 do
				local x, z, dx, dz, y, slope = pose(path, s, (-hw + (k - 0.5) * lane) * M)
				local group = stand(x, y, z)
				local flat = CFrame.new(x, y + 0.4, z) * CFrame.Angles(0, math.atan2(-dx, -dz), 0) * CFrame.Angles(math.atan(slope), 0, 0)
				block("Lane arrow", Vector3.new(0.6, 0.05, 7), WHITE, group).CFrame = flat * CFrame.new(0, 0, 2.5)
				for side = -1, 1, 2 do -- the head: two flat wedges, back to back
					block("Lane arrow", Vector3.new(0.05, 1.7, 4.5), WHITE, group, "WedgePart").CFrame = flat * CFrame.new(side * 0.85, 0, -3.25) * CFrame.Angles(0, 0, -side * math.pi / 2)
				end
			end
		end
	end
end
for _, path in ipairs(paths) do
	for _, stop in ipairs(path.shown) do lightAt(path, stop) end
	for _, stop in ipairs(path.stops) do
		lightAt(path, stop)
		if path.ride then arrowsBefore(path, stop) end
		local _, _, hw, two = pointAt(path, stop.s)
		local lx, lz, dx, dz, y, slope = pose(path, stop.s, 0)
		block("Stop line", Vector3.new((two and hw or 2 * hw) * M, 0.05, 1.4), Color3.fromRGB(240, 240, 240), stand(lx, y, lz)).CFrame =
			CFrame.new(lx, y + 0.4, lz) * CFrame.Angles(0, math.atan2(-dx, -dz), 0) * CFrame.Angles(math.atan(slope), 0, 0) * CFrame.new(two and -hw * M / 2 or 0, 0, 0)
	end
end

-- The server holds the lights of the big crossing back for those in the queue there
local function shiftLights() Roads.hold(workspace:GetAttribute("LightShift") or 0) end
workspace:GetAttributeChangedSignal("LightShift"):Connect(shiftLights)
shiftLights()

-- Vehicles -----------------------------------------------------------------
local vehicles = {} -- by number, as on the server
local built = 0 -- how many have their parts
local function parkedAt(v) return CFrame.new(v.id % 1000 * 40, 2000, math.floor(v.id / 1000) * 40) end -- out of sight, each in a place of its own
-- In a bus or a train the traffic cannot push the player about, and it makes way for the bus.
local function passenger() return player:GetAttribute("OnBus") or player:GetAttribute("OnTrain") or false end
-- Driving a bus, or sitting in one that someone drives: traffic must not stop the bus or push its passengers about
local function inDrivenBus()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and seat.Parent ~= nil and seat.Parent:FindFirstChild("Body") ~= nil
end
local solidsOn
local function setSolid()
	local solid = not passenger() and not inDrivenBus()
	solidsOn = solid
	for _, v in ipairs(vehicles) do if v.solid then v.solid.CanCollide = solid end end
end
player:GetAttributeChangedSignal("OnBus"):Connect(setSolid)
player:GetAttributeChangedSignal("OnTrain"):Connect(setSolid)

local level -- of the graphics, "High" or "Low": vehicles made for the other one are made again, a few per frame
Graphics.onChange(function(now) level = now end)
local function build(v)
	v.level, v.heavy = level, Meshes.light(v.type) == nil -- without its light parts yet: made again once they are there
	Vehicles.build(v, folder, v.parked, level)
	-- One plain hidden box is all the player can bump into
	local solid = block("Solid", v.size, Color3.fromRGB(0, 0, 0), folder)
	solid.Transparency, solid.CastShadow, solid.CanCollide, solid.CFrame = 1, false, solidsOn ~= false and not passenger(), v.parked
	solid.CollisionGroup = v.kind == "Motorbike" and "TrafficBike" or "TrafficSolid" -- see BikeServer
	v.solid = solid
	v.shown, v.detailed, v.solidOut = false, false, false
	built = built + 1
	if v.dentsOf == v.life then
		for _, this in ipairs(v.dents) do CrashParts.dent(v, table.unpack(this)) end
	end
end
local function scrap(v)
	for _, list in ipairs({ v.big, v.small }) do for _, p in ipairs(list) do p:Destroy() end end
	v.solid:Destroy()
	v.big, v.small, v.bigAt, v.smallAt, v.solid, v.people, v.hurt, v.head, v.headTurn, v.speaker = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
	v.shown, v.detailed, v.solidOut = false, false, false
	built = built - 1
end
-- Those made before the detailed model of their kind had arrived are made again with it, a few per frame
for id in pairs(Meshes.Sets) do
	Meshes.later(id, function()
		if not Meshes.get(id) then return end -- only for a player's own bike
		local n = 0
		for _, v in ipairs(vehicles) do
			if v.big and v.type == id and not v.crash then
				scrap(v)
				if v.active then build(v) end
				n = n + 1
				if n % BUILDS == 0 then task.wait() end
			end
		end
	end)
end
local function scrapOldest() -- of those that are out of sight
	local oldest
	for _, v in ipairs(vehicles) do
		if v.big and not v.shown and (not oldest or (v.seen or 0) < (oldest.seen or 0)) then oldest = v end
	end
	if oldest then scrap(oldest) end
	return oldest ~= nil
end
local function scrapFarthest(than) -- of those in sight, if one is clearly further away than this
	local farthest
	for _, v in ipairs(vehicles) do
		if v.big and v.away and v.away > than + CLOSER and (not farthest or v.away > farthest.away) then farthest = v end
	end
	if farthest then scrap(farthest) end
	return farthest ~= nil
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

-- News from the server ------------------------------------------------------------
-- A new life: it came out somewhere else, or as somebody else saw it before
local function begin(v, life)
	CrashParts.mend(v)
	v.life, v.active = life, true
	v.crash, v.knock, v.halt, v.hitAt, v.x, v.yaw, v.steered, v.drift, v.lean = nil, nil, nil, nil, nil, nil, nil, 0, 0
	if v.big and v.dentsOf == life then
		for _, this in ipairs(v.dents) do CrashParts.dent(v, table.unpack(this)) end
	end
end
-- Finds the place on its road (v.s, v.side) for where its front axle is now, unless that is too far off
local function keepPlace(v, dir)
	if not v.steered then return end
	local reach = v.axles / 2 * dir
	local x, z, dx, dz = pose(v.path, v.s + reach, v.side * M)
	local ox, oz = v.frontX - x, v.frontZ - z
	if ox * ox + oz * oz > (JUMP * M) ^ 2 then
		v.steered = false
	else
		v.s, v.side = v.s + ox * dx + oz * dz, v.side + (oz * dx - ox * dz) / M
	end
end
local function onVehicle(time, id, life, dir, signal, index, s, side, speed)
	local v = vehicles[id]
	if not v or v.time and time <= v.time then return end
	v.time = time
	if v.life ~= life or not v.active then begin(v, life) end
	if v.crash then return end
	if v.index ~= index then
		v.index, v.path, v.s, v.side = index, Roads.path(index), s, side
		if not v.path then v.active = false return end
		if v.x then keepPlace(v, dir) end -- onto another road: goes on from where it was
	elseif not v.x then
		v.s, v.side = s, side
	end
	v.dir, v.signal, v.toS, v.toSide, v.speed = dir, signal, s, side, speed
end
local function onWreck(time, id, life, x, y, z, yaw, vx, vz)
	local v = vehicles[id]
	if not v or v.time and time <= v.time then return end
	v.time = time
	if v.life ~= life or not v.active then begin(v, life) end
	v.crash = v.crash or {}
	v.crash.x, v.crash.z, v.crash.vx, v.crash.vz = x, z, vx, vz
	v.y, v.toYaw, v.speed, v.knock = y, yaw, 0, nil
	if not v.x then v.x, v.z = x, z end
	v.dx, v.dz, v.dir = v.dx or -math.sin(yaw), v.dz or -math.cos(yaw), v.dir or 1
	v.yaw = v.yaw or yaw
end
snapshot.OnClientEvent:Connect(function(data, what)
	if what == "scene" then CrashView.hear(data) else Vehicles.unpack(data, onVehicle, onWreck) end
end)
event.OnClientEvent:Connect(function(what, ...)
	if what == "fleet" then
		local first, looks = ...
		for i, look in ipairs(looks) do
			local id = first + i - 1
			if not vehicles[id] then
				local v = Vehicles.describe(look)
				v.id, v.phase, v.lean, v.drift = id, math.random() * 100, 0, 0
				local real = Specs.of(v.type)
				v.axles = real.axles * M
				v.tightest = math.tan(math.asin(math.min(real.axles / real.radius, 0.9))) / v.axles * 1.3 -- how sharp it can turn, in radians per stud; a bit more than the real one, because some openings are tight
				v.parked = parkedAt(v)
				vehicles[id] = v
			end
		end
	elseif what == "honk" then
		local id, number, wait = ...
		local v = vehicles[id]
		if v then v.blast, v.blasts, v.blastLeft = 0, number == 0 and Horns[v.horn].blasts or Horns.Spam[number], wait end
	else
		Crash.hear(what, ...)
	end
end)
Crash.traffic(vehicles, event)
event:FireServer("ready")

local loud, sounding = 0, 0 -- horns sounding in the last frame, and so far in this one
local function soundHorn(v, dt)
	if not v.blast then return end
	v.blastLeft = v.blastLeft - dt
	if v.blastLeft <= 0 then
		if not v.speaker and v.big then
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
		if v.speaker and v.speaker[1].Playing ~= on then
			for _, voice in ipairs(v.speaker) do voice.Playing = on end
		end
		if length then v.blastLeft = length else v.blast = nil end
	end
	if v.speaker and v.speaker[1].Playing then sounding = sounding + 1 end
end
local function hush(v)
	for _, voice in ipairs(v.speaker or {}) do voice.Playing = false end
	v.blast = nil
end

-- Steers a vehicle like a real one: the front axle goes along the road, the back axle only ever rolls after it, so nothing
-- slides sideways through a bend or into another lane. Sets v.x, v.z and v.yaw, and returns the height of the road, its
-- slope and how far the vehicle turned.
local function steer(v, dt)
	local axles, dir, path = v.axles, v.dir, v.path
	local reach = axles / 2
	local cx, cz, dx, dz, y, slope = pose(path, v.s, v.side * M)
	local s = v.s + reach * dir
	local fx, fz, ex, ez = pose(path, s, v.side * M)
	local beyond = s - math.clamp(s, 0, path.length) -- where the road ends
	fx, fz = fx + ex * beyond, fz + ez * beyond
	v.y, v.dx, v.dz = y, dx, dz
	local turn = 0
	if not v.steered or (fx - v.frontX) ^ 2 + (fz - v.frontZ) ^ 2 > (JUMP * M) ^ 2 then
		v.steered, v.yaw = true, math.atan2(cx - fx, cz - fz)
		v.x, v.z = fx + math.sin(v.yaw) * reach, fz + math.cos(v.yaw) * reach
	else
		local lx, lz = -math.sin(v.yaw), -math.cos(v.yaw)
		local bx, bz = v.x - lx * reach, v.z - lz * reach -- the back axle
		turn = (math.atan2(bx - fx, bz - fz) - v.yaw + math.pi) % (2 * math.pi) - math.pi
		if math.abs(turn) > 1.7 then
			-- turns round on the spot, as a motorbike does with the feet on the ground
			turn = math.clamp(turn, -3.5 * dt, 3.5 * dt)
			v.yaw, v.x, v.z = v.yaw + turn, cx, cz
		else
			-- no tighter than the wheels turn; the little extra lets one that stands in a queue still straighten out
			local most = math.max((fx - bx) * lx + (fz - bz) * lz - axles, 0) * v.tightest + (v.kind == "Car" and 0.03 or 0.4) * dt
			turn = math.clamp(turn, -most, most)
			v.yaw = v.yaw + turn
			lx, lz = -math.sin(v.yaw), -math.cos(v.yaw)
			local roll = (fx - bx) * lx + (fz - bz) * lz - axles
			v.x, v.z = bx + lx * (roll + reach), bz + lz * (roll + reach)
			-- a bend that no wheels can follow: is helped back onto the road
			local ox, oz = fx - v.x - lx * reach, fz - v.z - lz * reach
			local off = math.sqrt(ox * ox + oz * oz)
			if off > ASTRAY * M then
				local share = (1 - ASTRAY * M / off) * math.min(3 * dt, 1)
				v.x, v.z = v.x + ox * share, v.z + oz * share
			end
		end
	end
	v.frontX, v.frontZ = v.x - math.sin(v.yaw) * reach, v.z - math.cos(v.yaw) * reach
	return y, slope, turn
end

local soundEngines = Engines.traffic()
local wrecked -- the folder with the wrecks, moved by the game's physics on the server
local first = true
local parts, frames = {}, {}
-- Put down somewhere else, by a skip or the button back to the road: the server takes away the traffic there (REACH in
-- TrafficServer), and until that is known here, clearFor seconds, nothing is drawn within clear studs
local lastPos, lastPace, clear, clearFor = nil, 0, 0, 0
local LATE = 1.5 -- seconds: who rides along with somebody hears late where they are at times, and that is no jump
local newest = 0 -- when the last message about any vehicle was sent
local missing = {} -- vehicles close enough to be seen that have no parts yet
RunService.Heartbeat:Connect(function(dt)
	local real = dt
	dt = math.min(dt, 0.1)
	if (not passenger() and not inDrivenBus()) ~= solidsOn then setSolid() end -- got into or out of a driven bus
	local clock = Roads.clock()
	for _, l in ipairs(lights) do
		local now = lightColor(l.stop, clock)
		if l.now ~= now then
			l.now = now
			for name, lamp in pairs(l.lamps) do
				lamp.Color = name == now and LIT[name] or DARK
				lamp.Material = name == now and Enum.Material.Neon or Enum.Material.SmoothPlastic
			end
		end
	end
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local pos = hrp.Position
	showLights(pos)
	clearFor = clearFor - real
	local moved, pace = lastPos and (pos - lastPos).Magnitude or 0, hrp.AssemblyLinearVelocity.Magnitude
	if moved > 12 * M + math.max(2 * real * pace, LATE * math.min(pace, lastPace)) then clear, clearFor = moved > 150 and 380 or 20 * M, 1 end
	lastPos, lastPace = pos, pace
	wrecked = wrecked or workspace:FindFirstChild("Wrecks")

	local count, blinking, live = 0, 0, {}
	local builds, changes = first and math.huge or BUILDS, first and math.huge or DETAIL_CHANGES
	loud, sounding = sounding, 0
	local function move(p, cf)
		count = count + 1
		parts[count], frames[count] = p, cf
	end
	local function park(v, list)
		for _, p in ipairs(list) do move(p, v.parked) end
	end
	-- The nearest first. Those close by are never left for a later frame.
	table.sort(missing, function(a, b) return a.away < b.away end)
	for i, v in ipairs(missing) do
		if v.active and not v.big and (builds > 0 or v.away < DETAIL) then
			if built >= KEPT and not scrapOldest() and not scrapFarthest(v.away) then break end
			builds = builds - 1
			build(v)
		end
	end
	table.clear(missing)
	for _, v in ipairs(vehicles) do if v.active then newest = math.max(newest, v.time) end end
	for _, v in ipairs(vehicles) do
		local age = v.active and clock - v.time or 0
		-- When the server says nothing about anyone for a moment they all stay, or they would come back right beside you
		if age > LOST and (newest - v.time > LOST or age > SILENT) then v.active = false end
		local visible = false
		if v.active then
			table.insert(live, v)
			age = math.clamp(age, -0.1, 0.4)
			local cf
			if v.crash then
				local wreck = v.crash
				local x, z = wreck.x + wreck.vx * age, wreck.z + wreck.vz * age
				v.x, v.z = v.x + (x - v.x) * math.min(dt * 10, 1), v.z + (z - v.z) * math.min(dt * 10, 1)
				v.yaw = v.yaw + ((v.toYaw - v.yaw + math.pi) % (2 * math.pi) - math.pi) * math.min(dt * 10, 1)
				if not wreck.seen and wrecked and wrecked:FindFirstChild("Wreck_" .. v.id) then wreck.seen = true end
				-- until the real wreck has loaded
				if not wreck.seen then cf = CFrame.new(v.x, v.y + 0.35, v.z) * CFrame.Angles(0, v.yaw, 0) end
			elseif v.knock then -- hit by the player, or by another vehicle: slides away until the server says what became of it
				local knock = v.knock
				knock.left = knock.left - dt
				if knock.follow then -- shoved by another vehicle
					local x, z, dx, dz, y = pose(v.path, v.toS + v.speed * v.dir * age, v.toSide * M)
					local share = math.min(dt * 10, 1)
					v.x, v.y, v.z, v.dx, v.dz = v.x + (x - v.x) * share, y, v.z + (z - v.z) * share, dx, dz
				else
					v.x, v.z = v.x + knock.x * dt, v.z + knock.z * dt
				end
				if knock.left < 0 then
					v.knock, v.s, v.side, v.drift = nil, v.toS, v.toSide, 0
					v.steered, v.frontX, v.frontZ = true, v.x - math.sin(v.yaw) * v.axles / 2, v.z - math.cos(v.yaw) * v.axles / 2
					keepPlace(v, v.dir)
				end
				cf = CFrame.new(v.x, v.y + 0.35, v.z) * CFrame.Angles(0, v.yaw, 0)
			else
				local goal = v.toS + v.speed * v.dir * age
				v.s = v.s + v.speed * v.dir * dt
				if math.abs(goal - v.s) > JUMP * M then v.s, v.steered = goal, false else v.s = v.s + (goal - v.s) * math.min(dt * 6, 1) end
				-- swings over no harder than a driver would
				local over, swing = v.toSide - v.side, SWING[v.kind]
				local wanted = math.min(math.abs(over) * SWING.soon, math.sqrt(1.4 * swing * math.abs(over))) * (over < 0 and -1 or 1)
				v.drift = v.drift + math.clamp(wanted - v.drift, -swing * dt, swing * dt)
				v.side = v.side + v.drift * dt
				local y, slope, turned = steer(v, dt)
				if v.kind == "Motorbike" then
					v.lean = v.lean + (math.clamp(turned / math.max(dt, 0.001) * v.speed / (9.8 * M), -0.6, 0.6) - v.lean) * math.min(dt * 5, 1)
				end
				local _, _, hw = pointAt(v.path, v.s)
				cf = CFrame.new(v.x, y + (v.side < -hw - 0.2 and 0.45 or 0.35), v.z) * CFrame.Angles(0, v.yaw, 0) * CFrame.Angles(math.atan(slope) * v.dir, 0, v.lean)
			end
			local away = math.sqrt((v.x - pos.X) ^ 2 + (v.z - pos.Z) ^ 2)
			v.away = away
			if v.big and not v.crash and builds > 0 and (v.level ~= level or v.heavy and Meshes.light(v.type)) then
				builds = builds - 1
				scrap(v)
				build(v)
			end
			if clearFor > 0 and away < clear and not v.crash then cf = nil end
			if cf and away < DRAWN and not v.big then table.insert(missing, v) end
			if cf and v.big and away < DRAWN then
				visible, v.seen = true, clock
				if v.people and away < DETAIL then Crash.heads(v, dt) end
				-- The lowest rank that is drawn: 4 is only the biggest parts
				local detailed, reach = 4, REACH[v.level]
				for rank = 3, 1, -1 do
					if away < reach[rank] + (v.detailed and v.detailed <= rank and SLACK[rank] or 0) then detailed = rank end
				end
				if v.detailed and detailed ~= v.detailed then
					if changes > 0 then changes = changes - 1 else detailed = v.detailed end
				end
				local solid = away < SOLID
				-- A vehicle that stands in a queue does not have to be put there again every frame
				local was = v.putAt
				local still = was and v.shown and detailed == v.detailed and solid == v.solidOut and not v.crash and v.hurt == was.hurt and v.headTurn == was.head
					and math.abs(v.x - was.x) + math.abs(v.y - was.y) + math.abs(v.z - was.z) < 0.004 and math.abs(v.yaw - was.yaw) + math.abs((v.lean or 0) - was.lean) < 0.001
				if not still then
					v.putAt = { x = v.x, y = v.y, z = v.z, yaw = v.yaw, lean = v.lean or 0, hurt = v.hurt, head = v.headTurn }
					-- Parts without a rank are of a person or part-built: small ones are drawn as far as rank 2
					local rank, light, before = v.seenTo, v.light, v.detailed or 5
					local function put(list, at, usual)
						for i, p in ipairs(list) do
							local r = rank[p] or usual
							local instead = light[p]
							if r >= detailed and not (instead and detailed == 1) then move(p, cf * at[i])
							elseif r >= before and not (instead and before == 1) then move(p, v.parked) end
						end
					end
					put(v.big, v.bigAt, 4)
					put(v.small, v.smallAt, 2)
				end
				if solid and not still then move(v.solid, cf * v.solidAt) elseif not solid and v.solidOut then move(v.solid, v.parked) end
				v.detailed, v.shown, v.solidOut = detailed, true, solid
				if not v.crash and v.signal ~= 0 and away < 160 and blinking < BLINKERS and (clock + v.phase) % 0.7 < 0.4 then
					blinking = blinking + 1
					local b = blinkers[blinking]
					-- on a car as long as the car, so it shows at both ends; on a motorbike a small light at the back
					local car = v.kind == "Car"
					if b.v ~= v then b.v, b.part.Size = v, car and Vector3.new(0.6, 0.4, (v.long - 0.06) * M) or Vector3.new(0.3, 0.3, 0.3) end
					b.away = false
					move(b.part, cf * CFrame.new(v.signal * (car and v.width / 2 - 0.22 or 0.17) * M, 0.72 * M, car and 0 or v.long * 0.45 * M))
				end
			end
			if v.big then soundHorn(v, dt) end
		end
		if not visible and v.shown then
			park(v, v.big)
			park(v, v.small)
			move(v.solid, v.parked)
			hush(v)
			v.shown, v.detailed, v.solidOut = false, false, false
		end
	end
	for i = blinking + 1, BLINKERS do
		local b = blinkers[i]
		if not b.away then
			b.away = true
			move(b.part, b.home)
		end
	end
	soundEngines(dt, live, pos.X, pos.Z, M)
	if live[1] then first = false end
	for i = #parts, count + 1, -1 do parts[i], frames[i] = nil, nil end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end)
