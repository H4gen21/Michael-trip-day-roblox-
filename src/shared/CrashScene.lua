-- What happens around a serious crash: people walk over, two drag the wreck to the roadside, one calls an ambulance,
-- the ambulance comes through the traffic, takes the victim along and leaves. Meanwhile everyone who passes slows
-- down to look, so a jam builds up. One scene at a time. Crash.lua starts it and moves it along.
--
-- Everything here is placed along the road: s is the distance along the traffic path in studs, side is metres from
-- its middle, negative on the left. Change these numbers to tune it. Times in seconds, distances in metres.
local SETTLE = 2.5 -- before anyone comes over, so that everything has stopped rolling
local WALK, HURRY, DRAG = 1.5, 2.6, 0.9 -- metres per second
local CALL = 5 -- how long the phone call takes
local AMBULANCE_FROM, AMBULANCE_KMH = 130, 45
local ARRIVES = 60 -- when the ambulance gets there after the crash; later if the jam holds it up
local APPROACH = 6 -- metres per second it makes in traffic, to work out when it has to set off
local CROWD = 14 -- bystanders at once, the first four included
local JOIN_FROM, JOIN_EVERY = 7, { 2, 6 } -- when more people start to come, and how often
local FILMS = 0.45 -- the share of the crowd that takes pictures
local FLASH_EVERY = { 1.5, 5 } -- seconds between two pictures of the same phone
local MORE_VICTIMS = 2 -- riders of other wrecks in the pile-up who are carried off as well
local SHOCKED = 0.45 -- the share of the crowd that stands there with both hands on the head
local STAYERS = 3 -- riders who pull over at the kerb to watch until the ambulance has left
local LOOK_FROM, LOOK_KMH = 35, { 7, 14 } -- where drivers start slowing down, and to what
local STOP_SHARE, STOP_TIME = 0.25, { 1.5, 4.5 } -- some stop altogether for a moment
local IMPATIENT = 6 -- how long the ambulance waits behind someone before it squeezes through
local LONGEST = 200 -- the scene never lasts longer than this
local LEAVE = 320 -- studs: when the player is this far away the scene ends

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Horns = require(ReplicatedStorage:WaitForChild("Horns"))
local M = Route.StudsPerMetre
local KMH = M / 3.6
local player = Players.LocalPlayer

local Scene = {}
local now -- the scene going on, or nil
local pose, pointAt, vehicles -- from Traffic

local function between(a, b) return a + math.random() * (b - a) end
local function part(name, sx, sy, sz, color, shape)
	local p = Instance.new("Part")
	p.Name, p.Size, p.Color = name, Vector3.new(sx, sy, sz) * M, Color3.fromRGB(color[1], color[2], color[3])
	if shape then p.Shape = Enum.PartType[shape] end
	p.Material, p.Transparency = Enum.Material.SmoothPlastic, 0
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.CFrame = CFrame.new(0, 2100, 0)
	p.Parent = now.folder
	return p
end
local parts, frames, count = {}, {}, 0
local function move(p, cf)
	count = count + 1
	parts[count], frames[count] = p, cf
end

-- The road at a spot: where it is, and which way it goes
local function road(s, side)
	local x, z, dx, dz, y = pose(now.path, math.clamp(s, 0, now.path.length), side * M)
	local _, _, hw = pointAt(now.path, math.clamp(s, 0, now.path.length))
	return x, y + (side < -hw and 0.45 or 0.35), z, dx, dz, hw
end
-- The other way round, for spots close to the crash
local function onRoad(at)
	local s, side = now.s, 0
	for _ = 1, 5 do -- a few steps, because the road may bend
		local x, z, dx, dz = pose(now.path, s, 0)
		local mx, mz = at.X - x, at.Z - z
		s, side = math.clamp(s + mx * dx + mz * dz, 0, now.path.length), (mz * dx - mx * dz) / M
	end
	return s, side
end

-- People -----------------------------------------------------------------------
local SHIRTS = { { 200, 60, 50 }, { 60, 90, 150 }, { 235, 232, 224 }, { 70, 110, 80 }, { 225, 170, 60 }, { 90, 70, 110 } }
local SKIN = { 158, 112, 82 }
local UPPER, LOWER = 0.28, 0.29 -- the two halves of an arm
local MEDIC = { 235, 240, 240 }
local function person(s, side, shirt, trousers)
	local who = { s = s, side = side, yaw = 0, step = math.random() * 6, stride = 0, pose = "stand", age = 0 }
	who.torso = part("Torso", 0.42, 0.58, 0.24, shirt)
	who.head = part("Head", 0.24, 0.24, 0.24, SKIN, "Ball")
	who.hair = part("Hair", 0.25, 0.25, 0.25, { 26, 21, 19 }, "Ball")
	who.arms = {}
	for i = 1, 2 do who.arms[i] = { part("Arm", 0.12, UPPER + 0.05, 0.12, shirt), part("Forearm", 0.1, LOWER + 0.05, 0.1, SKIN) } end
	who.legs = { part("Leg", 0.16, 0.82, 0.16, trousers or { 48, 52, 66 }), part("Leg", 0.16, 0.82, 0.16, trousers or { 48, 52, 66 }) }
	who.all = { who.torso, who.head, who.hair, who.arms[1][1], who.arms[1][2], who.arms[2][1], who.arms[2][2], who.legs[1], who.legs[2] }
	for _, p in ipairs(who.all) do p.Transparency = 1 end
	table.insert(now.people, who)
	return who
end
local function say(who, text, time)
	if not who.bubble then
		local gui = Instance.new("BillboardGui")
		gui.Size, gui.StudsOffset, gui.MaxDistance = UDim2.new(0, 170, 0, 26), Vector3.new(0, 3.2, 0), 150
		local label = Instance.new("TextLabel")
		label.Name, label.Size, label.BackgroundTransparency = "Words", UDim2.new(1, 0, 1, 0), 0.25
		label.BackgroundColor3, label.TextColor3 = Color3.fromRGB(255, 255, 255), Color3.fromRGB(25, 25, 28)
		label.Font, label.TextSize = Enum.Font.GothamBold, 13
		label.Parent = gui
		gui.Parent = who.head
		who.bubble, who.words = gui, label
	end
	who.words.Text, who.bubble.Enabled, who.quiet = text, true, time
end
local function walkTo(who, s, side, speed)
	who.toS, who.toSide, who.speed, who.lets = s, side, speed or WALK, nil
end
local function there(who) return who.toS == nil end
local function facing(who, s, side)
	local x, _, z = road(who.s, who.side)
	local x2, _, z2 = road(s, side)
	who.wantYaw = math.atan2(-(x2 - x), -(z2 - z))
end

-- Would somebody who drives be at (s, side) within a moment? Then whoever wants to walk there lets them pass first.
local function driverComes(s, side)
	local x, y, z = road(s, side)
	for _, v in ipairs(vehicles) do
		if v.active and v.x and not v.crash and v.speed > 0.2 * M and math.abs(v.x - x) < 60 and math.abs(v.z - z) < 60 and math.abs(v.y - y) < 9 then
			local rx, rz = x - v.x, z - v.z
			local forward = (rx * v.dx + rz * v.dz) * v.dir
			if forward > -(v.long / 2 + 0.4) * M and forward < (v.long / 2 + 0.6) * M + v.speed * 0.7 and math.abs(rz * v.dx - rx * v.dz) < (v.width / 2 + 0.5) * M then return true end
		end
	end
	return false
end

-- Where the elbow and the hand of the right arm are, seen from the hips: right, up, forward, in metres. The left arm
-- mirrors it. Both arms forward is only for hands that hold something.
local SHOULDER = { 0.27, 0.55, 0 }
local ARMS = {
	shock = { { 0.47, 0.75, 0.02 }, { 0.16, 0.8, 0.02 } }, -- both hands on the head, elbows out
	phone = { { 0.4, 0.34, 0.1 }, { 0.17, 0.66, 0.06 } }, -- one hand at the ear
	film = { { 0.33, 0.4, 0.22 }, { 0.2, 0.62, 0.4 } }, -- one hand holds a phone up
	drag = { { 0.27, 0.34, 0.18 }, { 0.2, 0.22, 0.42 } }, -- both hands on the wreck
	tend = { { 0.27, 0.3, 0.12 }, { 0.16, 0.05, 0.22 } }, -- bent over the victim
	carry = { { 0.27, 0.28, 0.08 }, { 0.27, 0.04, 0.24 } }, -- behind the stretcher
	lead = { { 0.28, 0.28, -0.08 }, { 0.28, 0.02, -0.2 } }, -- before the stretcher, hands behind
}
local ONE_ARM = { phone = true, film = true }
-- Half an arm between two such points, for the side `way`
local function bone(p, base, a, b, way)
	local x, y, z = (b[1] - a[1]) * way, b[2] - a[2], a[3] - b[3]
	local long = math.sqrt(x * x + y * y + z * z)
	move(p, base * CFrame.new((a[1] + b[1]) / 2 * way * M, (a[2] + b[2]) / 2 * M, -(a[3] + b[3]) / 2 * M)
		* CFrame.Angles(0, 0, math.atan2(x, -y)) * CFrame.Angles(math.asin(math.clamp(-z / long, -1, 1)), 0, 0))
end

-- A phone in the hand of whoever takes pictures, with a flash now and then
local function stepPhone(who, dt)
	local films = who.pose == "film" and not who.toS and not who.gone
	if films and not who.phone then
		who.phone = part("Phone", 0.08, 0.165, 0.02, { 22, 23, 27 })
		who.flash = part("Flash", 0.07, 0.07, 0.03, { 255, 255, 255 })
		who.flash.Material = Enum.Material.Neon
		who.light = Instance.new("PointLight")
		who.light.Range, who.light.Brightness, who.light.Enabled = 14, 4, false
		who.light.Parent = who.flash
		who.nextFlash, who.flashes = between(FLASH_EVERY[1], FLASH_EVERY[2]), 0
		who.shown = nil
	end
	if not who.phone then return end
	who.phone.Transparency = films and 0 or 1
	who.nextFlash = who.nextFlash - dt
	local on = films and who.nextFlash < 0
	if who.nextFlash < -0.12 then
		who.nextFlash, who.flashes = between(FLASH_EVERY[1], FLASH_EVERY[2]), who.flashes + 1
		on = false
	end
	if on ~= who.lit then
		who.lit = on
		who.flash.Transparency, who.light.Enabled = on and 0 or 1, on
	end
end

local function stepPerson(who, dt)
	who.age = who.age + dt
	stepPhone(who, dt)
	local clear = who.gone and math.min(who.gone / 0.6, 1) or math.max(1 - who.age / 0.6, 0)
	if who.gone then who.gone = who.gone + dt end
	if clear ~= who.clear then
		who.clear = clear
		for _, p in ipairs(who.all) do p.Transparency = clear end
	end
	if who.quiet then
		who.quiet = who.quiet - dt
		if who.quiet < 0 then who.quiet, who.bubble.Enabled = nil, false end
	end
	local walking = false
	if who.toS then
		local ds, dside = (who.toS - who.s) / M, who.toSide - who.side
		local left, go = math.sqrt(ds * ds + dside * dside), who.speed * dt
		if left <= go then
			who.s, who.side, who.toS = who.toS, who.toSide, nil
		else
			facing(who, who.toS, who.toSide)
			local s, side = who.s + ds / left * go * M, who.side + dside / left * go
			who.lets = who.lets or 5 -- seconds of patience, so that nobody waits forever
			if who.lets > 0 and driverComes(who.s + ds / left * math.min(left, 0.6) * M, who.side + dside / left * math.min(left, 0.6)) then
				who.lets = who.lets - dt
			else
				who.s, who.side = s, side
				walking = true
			end
		end
	end
	who.stride = who.stride + ((walking and 1 or 0) - who.stride) * math.min(dt * 8, 1)
	who.step = who.step + dt * (who.speed or WALK) * 4.2
	-- Someone who just stands there does not have to be moved
	local turning = who.wantYaw and math.abs((who.wantYaw - who.yaw + math.pi) % (2 * math.pi) - math.pi) > 0.02
	local busy = walking or turning or who.at or who.stride > 0.02 or who.shown ~= who.pose
	if not busy then return end
	who.shown = not who.at and who.stride <= 0.02 and not turning and who.pose or nil
	if who.wantYaw then who.yaw = who.yaw + ((who.wantYaw - who.yaw + math.pi) % (2 * math.pi) - math.pi) * math.min(dt * 8, 1) end
	local x, y, z = road(who.s, who.side)
	local cf = who.at or CFrame.new(x, y, z) * CFrame.Angles(0, who.yaw, 0)
	local swing = math.sin(who.step) * 0.6 * who.stride
	local sit = who.pose == "sit"
	if sit then cf = cf * CFrame.new(0, -0.62 * M, 0) end
	local bend = who.pose == "tend" and -0.8 or who.pose == "drag" and -0.35 or 0
	local upper = cf * CFrame.new(0, 0.82 * M, 0) * CFrame.Angles(bend, 0, 0)
	move(who.torso, upper * CFrame.new(0, 0.3 * M, 0))
	move(who.head, upper * CFrame.new(0, 0.71 * M, 0))
	move(who.hair, upper * CFrame.new(0, 0.745 * M, 0.02 * M))
	for i, way in ipairs({ -1, 1 }) do
		local hold = ARMS[sit and "shock" or who.pose]
		if ONE_ARM[who.pose] and way == -1 then hold = nil end
		local elbow, hand
		if hold then
			elbow, hand = hold[1], hold[2]
		else -- hangs, or swings while walking
			local arm = -swing * way
			elbow = { 0.29, SHOULDER[2] - math.cos(arm) * UPPER, math.sin(arm) * UPPER }
			hand = { 0.28, elbow[2] - math.cos(arm + 0.15) * LOWER, elbow[3] + math.sin(arm + 0.15) * LOWER }
		end
		bone(who.arms[i][1], upper, SHOULDER, elbow, way)
		bone(who.arms[i][2], upper, elbow, hand, way)
		if way == 1 and who.phone and who.pose == "film" then
			local held = upper * CFrame.new(hand[1] * M, (hand[2] + 0.07) * M, -(hand[3] + 0.03) * M)
			move(who.phone, held)
			move(who.flash, held * CFrame.new(0, 0.05 * M, -0.02 * M))
		end
		local leg = sit and 1.4 or swing * way
		move(who.legs[i], cf * CFrame.new(way * 0.1 * M, 0.82 * M, 0) * CFrame.Angles(leg, 0, 0) * CFrame.new(0, -0.41 * M, 0))
	end
end

-- The ambulance --------------------------------------------------------------------
local WHITE, RED, GLASS, DARK, TYRE = { 240, 241, 240 }, { 205, 30, 35 }, { 38, 45, 54 }, { 44, 45, 49 }, { 24, 24, 25 }
local LONG, WIDE = 4.7, 1.75
local function lettering(p, face)
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.CanvasSize = face, Vector2.new(400, 80)
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency = UDim2.new(1, 0, 1, 0), 1
	label.Text, label.TextScaled, label.Font, label.TextColor3 = "AMBULANS", true, Enum.Font.GothamBlack, Color3.fromRGB(RED[1], RED[2], RED[3])
	label.Parent = gui
	gui.Parent = p
end
local function makeAmbulance()
	local a = { parts = {}, at = {}, wait = 0, think = 0, speed = AMBULANCE_KMH * KMH * 0.7, width = WIDE, long = LONG }
	local function add(name, sx, sy, sz, color, x, y, z, rx, shape)
		local p = part(name, sx, sy, sz, color, shape)
		table.insert(a.parts, p)
		table.insert(a.at, CFrame.new(x * M, y * M, z * M) * CFrame.Angles(math.rad(rx or 0), 0, 0))
		return p
	end
	a.body = add("Body", WIDE, 0.75, LONG - 0.1, WHITE, 0, 0.68, 0)
	a.body.CastShadow = true
	local box = add("Box", WIDE - 0.06, 1.0, 3.3, WHITE, 0, 1.52, 0.6)
	lettering(box, Enum.NormalId.Left)
	lettering(box, Enum.NormalId.Right)
	add("Windscreen", WIDE - 0.12, 1.0, 0.08, GLASS, 0, 1.42, -1.42, 32)
	add("Cab roof", WIDE - 0.1, 0.08, 0.6, WHITE, 0, 1.98, -0.85)
	add("Side windows", WIDE - 0.02, 0.5, 0.8, GLASS, 0, 1.4, -0.75)
	add("Back window", WIDE - 0.5, 0.45, 0.05, GLASS, 0, 1.6, 2.26)
	add("Stripe", WIDE + 0.02, 0.18, LONG - 0.08, RED, 0, 0.9, 0)
	add("Bumpers", WIDE - 0.02, 0.2, LONG, DARK, 0, 0.36, 0)
	for _, z in ipairs({ -1.45, 1.4 }) do add("Wheels", WIDE + 0.02, 0.62, 0.62, TYRE, 0, 0.31, z, 0, "Cylinder") end
	for i, x in ipairs({ -0.4, 0.4 }) do
		a[i] = add("Flashing light", 0.7, 0.14, 0.25, i == 1 and { 220, 30, 30 } or { 40, 80, 230 }, x, 2.1, -0.8)
		add("Headlight", 0.3, 0.18, 0.06, { 244, 246, 240 }, x * 1.5, 0.8, -LONG / 2 + 0.04).Material = Enum.Material.Neon
	end
	-- One plain box to bump into, as with the other vehicles
	a.solid = part("Solid", WIDE, 1.9, LONG, DARK)
	a.solid.Transparency, a.solid.CanCollide = 1, true
	a.siren = Horns.make("Ambulance")
	a.siren.RollOffMaxDistance = 500
	a.siren.Parent = a.body
	return a
end

-- Free road ahead of the ambulance if it drove at this place on the road, in metres
local function freeFor(a, side, squeeze)
	local free = 60
	local x, _, z, dx, dz = road(a.s, 0)
	local function see(ox, oz, wide, long, comes)
		local mx, mz = ox - x, oz - z
		local forward, at = (mx * dx + mz * dz) / M, (mz * dx - mx * dz) / M
		if forward > 0 and forward < 45 and math.abs(at - side) < (wide + WIDE) / 2 + 0.15 then
			free = math.min(free, (forward - (long + LONG) / 2) * (comes and 0.4 or 1))
		end
	end
	if not squeeze then
		for _, v in ipairs(vehicles) do
			if v.active and v.x and math.abs(v.y - a.y) < 4 * M then
				see(v.x, v.z, v.width, v.long, (v.dx * dx + v.dz * dz) * v.dir < -0.3 and v.speed > 1)
			end
		end
	end
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if hrp and not (squeeze and a.tries > 2) and math.abs(hrp.Position.Y - a.y) < 4 * M then see(hrp.Position.X, hrp.Position.Z, 0.9, 2, false) end
	return free
end

local function driveAmbulance(a, dt, stopAt)
	local x, y, z, dx, dz, hw = road(a.s, a.side)
	local _, _, _, two = pointAt(now.path, a.s)
	a.y = y
	a.think = a.think - dt
	a.squeeze = a.squeeze and a.squeeze > dt and a.squeeze - dt or nil
	if a.think < 0 then
		a.think = 0.4
		-- Its own lanes, the middle of the road, or the other side while nobody comes there
		local places = two and { -hw / 2, -hw + 1.1, -0.4, hw / 2 } or { 0, -hw + 1.2, hw - 1.2, -hw / 2, hw / 2 }
		local best = -math.huge
		for i, side in ipairs(places) do
			local score = freeFor(a, side, a.squeeze) - math.abs(side - a.side) * 2 - (i - 1) * 1.5
			if score > best then best, a.goal = score, side end
		end
		-- Whoever is in front moves over to the kerb
		for _, v in ipairs(vehicles) do
			if v.active and v.path == now.path and not v.crash and v.s > a.s and v.s < a.s + 45 * M then v.place = 0 end
		end
	end
	if stopAt and stopAt - a.s < 14 * M then a.goal = two and -hw / 2 or a.goal end
	local free = freeFor(a, a.side, a.squeeze)
	local most = a.squeeze and 14 * KMH or AMBULANCE_KMH * KMH
	local target = math.min(most, math.sqrt(2 * 4 * M * math.max(free - 1.5, 0) * M))
	if a.parked and stopAt then target = 0 end
	-- On an empty road it takes its time, so that it does not get there too early
	if stopAt and now.age < ARRIVES - 1 then target = math.min(target, math.max((stopAt - a.s) / (ARRIVES - now.age), 2 * M)) end
	if stopAt then target = math.min(target, math.sqrt(2 * 3 * M * math.max(stopAt - a.s, 0))) end
	a.speed = math.max(a.speed + math.clamp(target - a.speed, -7 * M * dt, 3 * M * dt), 0)
	a.s = a.s + a.speed * dt
	local arrived = stopAt ~= nil and now.age > ARRIVES - 2 and (stopAt - a.s < 0.5 * M or a.parked)
	a.wait = (a.speed < 0.6 * M and not arrived) and a.wait + dt or 0
	if a.wait > IMPATIENT then
		-- Close enough to walk: stops right here. Otherwise it squeezes through, in the end past you as well.
		if stopAt and stopAt - a.s < 30 * M and now.age > ARRIVES - 3 then
			a.parked, arrived = true, true
		else
			a.wait, a.squeeze, a.tries = 0, 4, (a.tries or 0) + 1
			if a.tries > 2 then a.solid.CanCollide = false end
		end
	end
	local slide = math.clamp((a.goal or a.side) - a.side, -1.6 * dt, 1.6 * dt) * math.clamp(a.speed / (2 * M), 0.3, 1)
	a.side = a.side + slide
	local cf = CFrame.new(x, y, z) * CFrame.Angles(0, math.atan2(-dx, -dz) - math.atan(slide / dt * M / math.max(a.speed, 4 * M)), 0)
	a.x, a.z, a.dx, a.dz, a.cf = x, z, dx, dz, cf
	for i, p in ipairs(a.parts) do move(p, cf * a.at[i]) end
	move(a.solid, cf * CFrame.new(0, 1.05 * M, 0))
	-- Lights and siren
	local beat = math.floor(now.age * 5) % 2 + 1
	if beat ~= a.beat then
		a.beat = beat
		a[beat].Material, a[3 - beat].Material = Enum.Material.Neon, Enum.Material.SmoothPlastic
	end
	local loud = not arrived
	if a.siren.Playing ~= loud then a.siren.Playing = loud end
	-- Until the real siren is uploaded: two tones out of the horn sound
	if not Horns.Own then a.siren.PlaybackSpeed = math.floor(now.age * 1.6) % 2 == 0 and 1.45 or 1.95 end
	return arrived
end

-- The scene --------------------------------------------------------------------------
local function kerbFor(wreck)
	local _, _, hw = pointAt(now.path, now.s)
	return -(hw + (wreck.v.kind == "Car" and 0.95 or 0.7))
end

-- traffic: { vehicles, pose, pointAt } from Traffic
function Scene.traffic(all, poseFrom, pointFrom) vehicles, pose, pointAt = all, poseFrom, pointFrom end
function Scene.current() return now end

-- wreck: from Crash.lua. victims: the bodies of the riders who fell. finish(wreck, soon): Crash clears the wreck, right away or a bit later.
function Scene.start(wreck, victims, finish)
	if now or not pose then return false end
	local v = wreck.v
	now = { wreck = wreck, victims = victims, finish = finish, path = v.path, s = v.s, age = 0, people = {}, stage = "settle", drag = 0, stayers = 0 }
	now.folder = Instance.new("Folder")
	now.folder.Name = "Crash scene"
	now.folder.Parent = workspace
	now.x, now.z, now.side0 = v.x, v.z, v.side
	now.y = v.y
	wreck.scene = true
	return true
end

function Scene.stop(soon)
	local was = now
	if not was then return end
	now = nil
	for _, v in ipairs(vehicles) do v.looked = nil end
	was.folder:Destroy()
	was.wreck.scene = nil
	was.finish(was.wreck, soon)
end

local function leave(who)
	who.pose, who.at = "stand", nil
	walkTo(who, who.homeS, who.homeSide)
	who.leaving = true
end

-- Stretchers -------------------------------------------------------------------------
-- A stretcher with somebody on it. load: body (a rider from a wreck) or who (one of the people here), and s, side
local function makeStretcher()
	return {
		{ part("Stretcher", 0.56, 0.06, 1.9, { 230, 120, 30 }), CFrame.new(0, 0, 0) },
		{ part("Pole", 0.05, 0.05, 2.7, { 205, 208, 212 }), CFrame.new(0.3 * M, 0, 0) },
		{ part("Pole", 0.05, 0.05, 2.7, { 205, 208, 212 }), CFrame.new(-0.3 * M, 0, 0) },
		{ part("Pillow", 0.4, 0.08, 0.28, { 240, 241, 240 }), CFrame.new(0, 0.07 * M, 0.78 * M) },
	}
end
local function lay(load, flat) -- flat: the middle of the bed
	local lying = flat * CFrame.new(0, 0.16 * M, 0) * CFrame.Angles(math.pi / 2, 0, 0)
	if load.who then
		load.who.pose, load.who.at = "stand", lying * CFrame.new(0, -0.85 * M, 0)
		load.who.s, load.who.side, load.who.toS = load.s, load.side, nil
	else
		load.body.Anchored = true
		load.body.CFrame = lying
	end
end
-- Whoever is close and has nothing to do helps to carry
local function helper(load)
	local best, nearest = nil, math.huge
	for _, who in ipairs(now.people) do
		if who.homeS and not who.busy and not who.leaving and there(who) and who ~= now.filmer and who ~= now.caller then
			local away = math.abs(who.s - load.s) / M + math.abs(who.side - load.side)
			if away < nearest then best, nearest = who, away end
		end
	end
	return best
end
-- One medic and one bystander for every victim; a medic without a victim walks along
local function fetch(load, medic)
	local other = helper(load) or now.medics[medic == now.medics[1] and 2 or 1]
	load.back = now.carryS < load.s and -1 or 1 -- the way to the ambulance
	load.carriers = { medic, other }
	for i, who in ipairs(load.carriers) do
		who.busy = true
		who.pose = "stand"
		walkTo(who, load.s + (i == 1 and 1.35 or -1.35) * load.back * M, load.side, HURRY)
	end
	if other.homeS then say(other, "Ayo bantu angkat!", 3) end
end
local function carry(load, dt)
	if not load.stretcher then
		if not (there(load.carriers[1]) and there(load.carriers[2])) then return end
		load.tending = (load.tending or 0) + dt
		for _, who in ipairs(load.carriers) do
			who.pose = "tend"
			facing(who, load.s, load.side)
		end
		if load.tending > 2.5 then
			now.carried = true
			load.stretcher, load.done, load.fromS, load.fromSide = makeStretcher(), 0, load.s, load.side
		end
		return
	end
	local ds, dside = now.carryS - load.fromS, now.carrySide - load.fromSide
	load.done = math.min(load.done + dt * WALK / math.max(math.sqrt((ds / M) ^ 2 + dside ^ 2), 0.5), 1)
	load.s, load.side = load.fromS + ds * load.done, load.fromSide + dside * load.done
	for i, who in ipairs(load.carriers) do
		who.s, who.side, who.toS = load.s + (i == 1 and 1.35 or -1.35) * load.back * M, load.side, nil
		who.pose, who.stride = i == 1 and "lead" or "carry", 1
		facing(who, who.s + 5 * load.back * M, load.side)
	end
	local x, y, z, dx, dz = road(load.s, load.side)
	local flat = CFrame.new(x, y + 0.84 * M, z) * CFrame.Angles(0, math.atan2(-dx * load.back, -dz * load.back), 0)
	for _, q in ipairs(load.stretcher) do move(q[1], flat * q[2]) end
	lay(load, flat)
	if load.done < 1 then return end
	-- Into the ambulance
	load.loaded = true
	for _, q in ipairs(load.stretcher) do q[1].Transparency = 1 end
	if load.who then
		load.who.gone = 0
	else
		local mine = load.body.Position
		for p in pairs(now.wreck.riders) do
			local close = true
			for _, o in ipairs(now.loads) do
				if o ~= load and o.body and not o.loaded and (o.body.Position - p.Position).Magnitude < (mine - p.Position).Magnitude then close = false end
			end
			if close then p.Transparency = 1 end
		end
	end
	for _, who in ipairs(load.carriers) do
		who.busy, who.pose = nil, "stand"
		if who.homeS then leave(who) end
	end
end

-- A rider from another wreck of the same pile-up, who would vanish with it: lies here until carried off as well
function Scene.alsoHurt(at, y, color)
	if not now or not now.loads or now.loaded or (now.more or 0) >= MORE_VICTIMS then return end
	if (at.X - now.x) ^ 2 + (at.Z - now.z) ^ 2 > (45 * M) ^ 2 or math.abs(y - now.y) > 4 * M then return end
	now.more = (now.more or 0) + 1
	local s, side = onRoad(at)
	local who = person(s, side, { color.R * 255, color.G * 255, color.B * 255 })
	local x, ground, z, dx, dz = road(s, side)
	who.at = CFrame.new(x, ground + 0.16 * M, z) * CFrame.Angles(0, math.atan2(-dx, -dz) + between(-0.8, 0.8), 0) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(0, -0.85 * M, 0)
	table.insert(now.loads, { who = who, s = s, side = side })
end

-- More and more people come to look. They stand round the victim, off the road, so there is room to get past.
local WORDS = { "Ada apa? Ada apa?", "Waduh, parah banget...", "Kasihan ya...", "Videoin, videoin!", "Ambulansnya mana?", "Jangan dikerumunin!" }
local function joinCrowd(hw)
	local edge = -(hw + 0.4)
	for _ = 1, 8 do
		local angle, away = math.random() * 2 * math.pi, between(1.6, 3.8)
		local s = now.vs + math.cos(angle) * away * M
		local side = math.max(math.min(now.vside + math.sin(angle) * away, edge), math.min(now.vside, edge) - 3)
		local free = s > 0 and s < now.path.length
		for _, o in ipairs(now.people) do
			local os, oside = o.toS or o.s, o.toS and o.toSide or o.side
			if ((os - s) / M) ^ 2 + (oside - side) ^ 2 < 0.75 ^ 2 then free = false end
		end
		for _, b in ipairs({ now.wreck.body, now.victims[1] }) do
			local bs, bside = onRoad(b.Position)
			if ((bs - s) / M) ^ 2 + (bside - side) ^ 2 < 1.2 ^ 2 then free = false end
		end
		if free then
			local from = between(14, 24) * (math.random() < 0.5 and -1 or 1)
			local who = person(math.clamp(now.vs + from * M, 0, now.path.length), -(hw + between(1, 2)), SHIRTS[math.random(#SHIRTS)])
			who.homeS, who.homeSide, who.watches = who.s, who.side, true
			who.films = math.random() < FILMS
			walkTo(who, s, side, between(WALK, HURRY))
			if math.random() < 0.4 then who.line = WORDS[math.random(#WORDS)] end
			return
		end
	end
end

local function bodySpot(wreck) return onRoad(wreck.body.CFrame.Position) end

function Scene.step(dt)
	if not now then return end
	now.age = now.age + dt
	count = 0
	local wreck, body = now.wreck, now.wreck.body
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local gone = hrp and (hrp.Position.X - now.x) ^ 2 + (hrp.Position.Z - now.z) ^ 2 > LEAVE ^ 2
	if now.age > LONGEST or gone or wreck.v.crash ~= wreck then
		Scene.stop(true)
		return
	end
	local _, _, hw = pointAt(now.path, now.s)
	wreck.v.waiting = true -- so nobody in the queue behind it gives up and vanishes

	if now.stage == "settle" and now.age > SETTLE then
		now.stage = "coming"
		local s, side = bodySpot(wreck)
		local walkway = -(hw + 1.5)
		local function helper(from, toS, toSide)
			local who = person(math.clamp(now.s + from * M, 0, now.path.length), walkway, SHIRTS[math.random(#SHIRTS)])
			who.homeS, who.homeSide = who.s, who.side
			walkTo(who, toS, toSide, HURRY)
			return who
		end
		now.draggers = { helper(-13, s - 1.1 * M, side), helper(-16, s + 1.1 * M, side + 0.2) }
		now.caller = helper(14, 0, 0)
		now.filmer = helper(17, now.s + 5 * M, -(hw + 0.6)) -- there is always one
		local victim = now.victims[1]
		if victim then
			now.vs, now.vside = onRoad(victim.Position)
		else -- a car: the driver gets out and sits down at the roadside
			local driver = person(s, side + 1.3, SHIRTS[math.random(#SHIRTS)])
			now.driver, now.vs, now.vside = driver, s - 4 * M, -(hw + 0.5)
			driver.pose = "shock"
			walkTo(driver, now.vs, now.vside, 1)
		end
		walkTo(now.caller, now.vs + 0.9 * M, now.vside - 0.5, HURRY)
		now.loads = {}
		for _, v in ipairs(now.victims) do
			local vs, vside = onRoad(v.Position)
			table.insert(now.loads, { body = v, s = vs, side = vside })
		end
		if now.driver then table.insert(now.loads, { who = now.driver, s = now.vs, side = now.vside }) end
	end

	if now.draggers then
		local a, b = now.draggers[1], now.draggers[2]
		if now.stage == "coming" and there(a) and there(b) then
			now.stage = "dragging"
			-- Up on its wheels if it is a motorbike, and over to the kerb
			body.Anchored = true
			now.from = body.CFrame
			local s = bodySpot(wreck)
			now.kerbS, now.kerb = s + 1.5 * M, kerbFor(wreck)
			local x, y, z, dx, dz = road(now.kerbS, now.kerb)
			now.to = CFrame.new(x, y, z) * CFrame.Angles(0, math.atan2(-dx, -dz) + 0.12, 0) * CFrame.new(0, body.Size.Y / 2, 0)
			if wreck.v.kind == "Motorbike" then now.to = now.to * CFrame.Angles(0, 0, 0.14) end -- leans on its stand
			now.time = math.max((now.to.Position - now.from.Position).Magnitude / M / DRAG, 2)
			say(a, "Pinggirin dulu, pinggirin!", 3)
		elseif now.stage == "dragging" then
			now.drag = math.min(now.drag + dt / now.time, 1)
			body.CFrame = now.from:Lerp(now.to, now.drag)
			local s, side = bodySpot(wreck)
			local reach = wreck.v.kind == "Car" and 2.6 or 1.15
			for i, who in ipairs(now.draggers) do
				who.pose, who.stride = "drag", 1
				who.s, who.side, who.toS = s + (i == 1 and -reach or reach) * M, side + 0.3, nil
				facing(who, s, side)
			end
			if now.drag >= 1 then
				now.stage = "aside"
				for i, who in ipairs(now.draggers) do
					who.pose = "stand"
					walkTo(who, now.vs - (0.4 + i) * M, now.vside - 0.7)
				end
			end
		elseif there(a) and there(b) and now.stage == "aside" and not a.leaving then
			for _, who in ipairs({ a, b }) do
				if not who.busy then
					facing(who, now.vs, now.vside)
					if who == a then who.pose = "shock" end
				end
			end
		end
	end
	if now.caller and there(now.caller) and not now.called then
		now.called = now.age
		now.caller.pose = "phone"
		facing(now.caller, now.vs, now.vside)
		say(now.caller, "Halo, ambulans? Ada kecelakaan!", CALL)
	end
	if now.filmer and there(now.filmer) and not now.filmer.leaving then
		now.filmer.pose = "film"
		facing(now.filmer, now.vs, now.vside)
	end
	if now.driver and there(now.driver) and not now.driver.at then
		now.driver.pose = "sit"
		now.driver.wantYaw = nil
	end

	if now.vs and not now.loaded and now.age > JOIN_FROM and now.age > (now.nextJoins or 0) then
		now.nextJoins = now.age + between(JOIN_EVERY[1], JOIN_EVERY[2])
		if #now.people < CROWD then joinCrowd(hw) end
	end
	for _, who in ipairs(now.people) do
		if who.watches and there(who) and not who.leaving and not who.settled then
			who.settled = true
			facing(who, now.vs, now.vside)
			-- The first to arrive always is: one in a few would not be seen in a small crowd
			if not now.shocked or not who.films and math.random() < SHOCKED then
				who.pose, now.shocked = "shock", true
			elseif who.films then
				who.pose = "film"
			end
			if who.line then say(who, who.line, 3) end
		end
	end

	-- The ambulance is called, comes, and stops just before the victim
	if now.called and now.age > now.called + CALL and now.caller.pose == "phone" then now.caller.pose = "shock" end
	local start = math.max(now.s - AMBULANCE_FROM * M, 0)
	if now.called and not now.ambulance and now.age > math.max(now.called + CALL, ARRIVES - math.max(now.vs - start, 0) / M / APPROACH) then
		local a = makeAmbulance()
		a.s = start
		a.side = -hw / 2
		a.y = select(2, road(a.s, a.side))
		now.ambulance = a
	end
	local a = now.ambulance
	if a then
		local arrived = driveAmbulance(a, dt, not now.loaded and math.max(now.vs - 7 * M, 2 * M) or nil)
		if arrived and not now.medics then
			local back = a.s - (LONG / 2 + 0.6) * M
			now.medics = { person(back, a.side - 0.4, MEDIC, { 180, 40, 40 }), person(back, a.side + 0.4, MEDIC, { 180, 40, 40 }) }
			now.carryS, now.carrySide = a.s - (LONG / 2 + 1.6) * M, a.side
			walkTo(now.medics[2], now.vs + 0.5 * M, now.vside + 0.8, HURRY)
		elseif now.medics and not now.loaded then
			local left, before = 0, nil
			for _, load in ipairs(now.loads) do
				if not load.loaded then
					left = left + 1
					if not load.carriers then
						for _, medic in ipairs(now.medics) do
							-- the second one only for a second victim
							if not medic.busy and not load.carriers and (medic == now.medics[1] or #now.loads > 1) then fetch(load, medic) end
						end
					end
					-- one stretcher at a time at the back door
					if load.carriers and not (load.tending and load.tending > 2.3 and before and before.carriers and (before.done or 0) < 0.6) then carry(load, dt) end
					before = load
				end
			end
			local second = now.medics[2]
			local first = now.loads[1]
			if not second.busy and first and first.stretcher and not first.loaded then -- walks along beside it
				second.s, second.side, second.toS, second.stride, second.pose = first.s, first.side + 0.75, nil, 1, "stand"
				facing(second, first.s + 5 * first.back * M, first.side + 0.75)
			elseif not second.busy and there(second) and first and not first.loaded then
				second.pose = "tend"
				facing(second, first.s, first.side)
			end
			if left == 0 then -- and off it goes
				now.loaded = now.age
				wreck.hideRider = true
				for _, who in ipairs(now.medics) do who.gone, who.pose = 0, "stand" end
				for _, who in ipairs(now.people) do if who.homeS then leave(who) end end
			end
		end
		if now.loaded and (a.s - now.s > 180 * M or a.s >= now.path.length - 3 * M) then
			Scene.stop(false)
			return
		end
	end

	for i = #now.people, 1, -1 do
		local who = now.people[i]
		stepPerson(who, dt)
		if who.leaving and there(who) and not who.gone then who.gone = 0 end
		if who.gone and who.gone > 0.7 then
			for _, p in ipairs(who.all) do p.CFrame = CFrame.new(0, 2100, 0) end
			if who.phone then who.phone:Destroy() who.flash:Destroy() end
			table.remove(now.people, i)
		end
	end
	for i = #parts, count + 1, -1 do parts[i], frames[i] = nil, nil end
	if count > 0 then workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged) end
end

-- How traffic sees it ------------------------------------------------------------------
-- Calls see(x, z, width, long, dx, dz) for everything of the scene that stands on the road
function Scene.inTheWay(see)
	if not now then return end
	for _, load in ipairs(now.loads or {}) do
		if not load.loaded then
			local at = load.body and load.body.Position
			local x, _, z
			if at then x, z = at.X, at.Z else x, _, z = road(load.s, load.side) end
			if load.body or load.who.at then see(x, z, load.stretcher and 0.7 or 0.9, load.stretcher and 2.7 or 0.9) end
		end
	end
	if not now.loads then
		for _, body in ipairs(now.victims) do see(body.Position.X, body.Position.Z, 0.9, 0.9) end
	end
	for _, who in ipairs(now.people) do
		local _, _, hw = pointAt(now.path, math.clamp(who.s, 0, now.path.length))
		if who.side > -hw and not who.gone then
			local x, _, z = road(who.s, who.side)
			see(x, z, 0.6, 0.6)
		end
	end
	local a = now.ambulance
	if a and a.x then see(a.x, a.z, WIDE, LONG, a.dx, a.dz) end
end

-- The most a driver likes to drive here: past a crash everyone slows down to look, and some stop for a moment.
-- The second answer is where the crash is, for turning heads.
function Scene.look(v, dt)
	if not now or now.loaded or math.abs(v.y - now.y) > 4 * M then return math.huge end
	local x, z = now.x - v.x, now.z - v.z
	local away = math.sqrt(x * x + z * z)
	if away > LOOK_FROM * M then return math.huge end
	local forward = (x * v.dx + z * v.dz) * v.dir
	if forward < -6 * M then return math.huge end
	-- Those between the ambulance and the crash hurry up instead
	local a = now.ambulance
	if a and v.path == now.path and v.s > a.s and a.s > now.s - 60 * M and v.s < now.s + 10 * M then return math.huge, x, z end
	if not v.looked then
		v.looked = { kmh = between(LOOK_KMH[1], LOOK_KMH[2]), stop = math.random() < STOP_SHARE and between(STOP_TIME[1], STOP_TIME[2]) or 0 }
	end
	-- A few riders pull over at the kerb and stay, where the road is wide enough
	if v.kind == "Motorbike" and v.path == now.path and v.dir == 1 and v.manner == "normal" and now.age > JOIN_FROM and not a then
		local _, _, hw = pointAt(now.path, now.s)
		if not v.looked.asked then
			v.looked.asked = true
			if hw >= 3.3 and now.stayers < STAYERS and forward > 8 * M and math.random() < 0.3 then
				now.stayers = now.stayers + 1
				v.looked.stay = between(4, 14) * M
			end
		end
	end
	if v.looked.stay then
		v.place, v.home, v.stuck = 0, 0, 0
		if forward < v.looked.stay then return 0, x, z end
	end
	if v.looked.stop > 0 and forward < 4 * M then
		v.looked.stop = v.looked.stop - dt
		return 0, x, z
	end
	-- Slows down bit by bit on the way there
	return v.looked.kmh * KMH + math.max(away - 12 * M, 0) * 0.5, x, z
end

return Scene
