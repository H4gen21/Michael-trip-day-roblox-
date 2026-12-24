-- What happens around a serious crash: people walk over, two drag the wreck to the roadside, one calls an ambulance,
-- the ambulance comes through the traffic, takes the victim along and leaves. Meanwhile everyone who passes slows
-- down to look, so a jam builds up. CrashServer starts it and moves it along. It runs on the server; the people and the
-- ambulance are drawn by CrashView on each player's side.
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
local MORE_VICTIMS = 2 -- riders of other wrecks in the pile-up who are carried off as well
local SHOCKED = 0.45 -- the share of the crowd that stands there with both hands on the head
local STAYERS = 3 -- riders who pull over at the kerb to watch until the ambulance has left
local LOOK_FROM, LOOK_KMH = 35, { 7, 14 } -- where drivers start slowing down, and to what
local STOP_SHARE, STOP_TIME = 0.25, { 1.5, 4.5 } -- some stop altogether for a moment
local IMPATIENT = 6 -- how long the ambulance waits behind someone before it squeezes through
local LONGEST = 200 -- the scene never lasts longer than this
local LEAVE = 320 -- studs: when every player is this far away the scene ends
local APART, MOST = 150, 3 -- metres between two scenes, and how many there can be at once
local SEEN = 750 -- studs: from this close the players' sides are told about it, the same as for the vehicles (TrafficServer)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Roads = require(ReplicatedStorage:WaitForChild("Roads"))
local CrashNews = require(ReplicatedStorage:WaitForChild("CrashNews"))
local M = Route.StudsPerMetre
local KMH = M / 3.6
local pose, pointAt = Roads.pose, Roads.pointAt

local Scene = {}
local scenes = {}
local now -- the one of them that is looked at right now, or nil
local vehicles, tell -- from TrafficServer
local watch = {} -- the players

local function between(a, b) return a + math.random() * (b - a) end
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
local MEDIC = { 235, 240, 240 }
local function person(s, side, shirt, trousers)
	now.numbers = now.numbers % 250 + 1
	local who = { id = now.numbers, s = s, side = side, yaw = 0, stride = 0, pose = "stand", shirt = shirt, trousers = trousers or { 48, 52, 66 } }
	table.insert(now.people, who)
	return who
end
local function say(who, text, time) tell(now.x, now.z, SEEN, nil, "say", now.id, who.id, text, time) end
local function walkTo(who, s, side, speed)
	who.toS, who.toSide, who.speed, who.lets = s, side, speed or WALK, nil
end
local function there(who) return who.toS == nil end
local function facing(who, s, side)
	local x, _, z = road(who.s, who.side)
	local x2, _, z2 = road(s, side)
	who.wantYaw = math.atan2(-(x2 - x), -(z2 - z))
end

-- Would a step to (s, side) end inside a vehicle that moves, or that stands where they want to go? They do walk past
-- vehicles that wait, which stay put as long as somebody is that close. Not when they already stand against it.
local function intoVehicle(who, s, side)
	local x, y, z = road(s, side)
	local x0, _, z0 = road(who.s, who.side)
	local x1, _, z1 = road(who.toS, who.toSide)
	local function depth(v, px, pz)
		local rx, rz = px - v.x, pz - v.z
		return math.min((v.long / 2 + 0.3) * M - math.abs(rx * v.dx + rz * v.dz), (v.width / 2 + 0.3) * M - math.abs(rz * v.dx - rx * v.dz))
	end
	for _, v in ipairs(vehicles) do
		if v.active and v.x and not v.crash and math.abs(v.x - x) < 30 and math.abs(v.z - z) < 30 and math.abs(v.y - y) < 9 then
			local deep = depth(v, x, z)
			if deep > 0 and deep > depth(v, x0, z0) and (v.speed > 0.5 * M or depth(v, x1, z1) > 0) then return true end
		end
	end
	return false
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

local function stepPerson(who, dt)
	if who.gone then who.gone = who.gone + dt end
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
			elseif intoVehicle(who, s, side) then -- never walks into anyone who drives, however long it takes
				walking = false
			else
				who.s, who.side = s, side
				walking = true
			end
		end
	end
	who.stride = who.stride + ((walking and 1 or 0) - who.stride) * math.min(dt * 8, 1)
	if who.wantYaw then who.yaw = who.yaw + ((who.wantYaw - who.yaw + math.pi) % (2 * math.pi) - math.pi) * math.min(dt * 8, 1) end
end

-- The ambulance --------------------------------------------------------------------
local LONG, WIDE = 4.7, 1.75
local function makeAmbulance() return { wait = 0, think = 0, speed = AMBULANCE_KMH * KMH * 0.7, width = WIDE, long = LONG } end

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
	for _, p in ipairs(watch) do
		if not (squeeze and a.tries > 2) and math.abs(p.pos.Y - a.y) < 4 * M then see(p.pos.X, p.pos.Z, p.width, p.long, false) end
	end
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
		-- Close enough to walk: stops right here. Otherwise it squeezes through, in the end past a player as well.
		if stopAt and stopAt - a.s < 30 * M and now.age > ARRIVES - 3 then
			a.parked, arrived = true, true
		else
			a.wait, a.squeeze, a.tries = 0, 4, (a.tries or 0) + 1
			if a.tries > 2 then a.ghost = true end -- nobody bumps into it any more
		end
	end
	local slide = math.clamp((a.goal or a.side) - a.side, -1.6 * dt, 1.6 * dt) * math.clamp(a.speed / (2 * M), 0.3, 1)
	a.side = a.side + slide
	a.x, a.z, a.dx, a.dz = x, z, dx, dz
	a.yaw = math.atan2(-dx, -dz) - math.atan(slide / dt * M / math.max(a.speed, 4 * M))
	a.loud = not arrived
	return arrived
end

-- The scene --------------------------------------------------------------------------
local function kerbFor(wreck)
	local _, _, hw = pointAt(now.path, now.s)
	return -(hw + (wreck.v.kind == "Car" and 0.95 or 0.7))
end

-- all: the vehicles; tellWith: see TrafficServer
function Scene.traffic(all, tellWith) vehicles, tell = all, tellWith end
function Scene.current() return scenes[1] end

-- wreck: from CrashServer. victims: the bodies of the riders who fell. finish(wreck, soon): it clears the wreck, right away or a bit later.
local count = 0
function Scene.start(wreck, victims, finish)
	local v = wreck.v
	if #scenes >= MOST then return false end
	for _, other in ipairs(scenes) do
		if (other.x - v.x) ^ 2 + (other.z - v.z) ^ 2 < (APART * M) ^ 2 then return false end
	end
	count = count % 60000 + 1
	now = { id = count, wreck = wreck, victims = victims, finish = finish, path = v.path, s = v.s, age = 0, people = {}, numbers = 0, stage = "settle", drag = 0, stayers = 0 }
	table.insert(scenes, now)
	now.x, now.z, now.side0 = v.x, v.z, v.side
	now.y = v.y
	wreck.scene = true
	return true
end

local function stop(soon)
	local was = now
	now = nil
	for i, scene in ipairs(scenes) do if scene == was then table.remove(scenes, i) break end end
	for _, v in ipairs(vehicles) do v.looked = nil end
	was.wreck.scene = nil
	was.finish(was.wreck, soon)
end

local function leave(who)
	who.pose, who.lying = "stand", nil
	walkTo(who, who.homeS, who.homeSide)
	who.leaving = true
end

-- Stretchers -------------------------------------------------------------------------
-- A stretcher with somebody on it. load: body (a rider from a wreck) or who (one of the people here), and s, side
-- x, y, z and yaw: the middle of the bed
local function lay(load, x, y, z, yaw)
	load.bed = { x, y, z, yaw }
	if load.who then
		load.who.pose, load.who.lying = "stand", { x, y + 0.16 * M, z, yaw }
		load.who.s, load.who.side, load.who.toS = load.s, load.side, nil
	else
		load.body.Anchored = true
		load.body.CFrame = CFrame.new(x, y + 0.16 * M, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.pi / 2, 0, 0)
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
			load.stretcher, load.done, load.fromS, load.fromSide = true, 0, load.s, load.side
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
	lay(load, x, y + 0.84 * M, z, math.atan2(-dx * load.back, -dz * load.back))
	if load.done < 1 then return end
	-- Into the ambulance
	load.loaded = true
	load.bed = nil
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
	now = nil
	for _, scene in ipairs(scenes) do
		if (at.X - scene.x) ^ 2 + (at.Z - scene.z) ^ 2 < (45 * M) ^ 2 and math.abs(y - scene.y) < 4 * M then now = scene end
	end
	if not now or not now.loads or now.loaded or (now.more or 0) >= MORE_VICTIMS then return end
	now.more = (now.more or 0) + 1
	local s, side = onRoad(at)
	local who = person(s, side, { color.R * 255, color.G * 255, color.B * 255 })
	local x, ground, z, dx, dz = road(s, side)
	who.lying = { x, ground + 0.16 * M, z, math.atan2(-dx, -dz) + between(-0.8, 0.8) }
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

local function step(dt)
	now.age = now.age + dt
	local wreck, body = now.wreck, now.wreck.body
	local gone = true
	for _, p in ipairs(watch) do
		if (p.pos.X - now.x) ^ 2 + (p.pos.Z - now.z) ^ 2 < LEAVE ^ 2 then gone = false end
	end
	if now.age > LONGEST or gone or wreck.v.crash ~= wreck then
		stop(true)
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
	if now.driver and there(now.driver) and not now.driver.lying then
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
			stop(false)
			return
		end
	end

	for i = #now.people, 1, -1 do
		local who = now.people[i]
		stepPerson(who, dt)
		if who.leaving and there(who) and not who.gone then who.gone = 0 end
		if who.gone and who.gone > 0.7 then table.remove(now.people, i) end
	end
end

function Scene.step(dt, players)
	watch = players
	for _, scene in ipairs(table.clone(scenes)) do
		now = scene
		step(dt)
	end
end
-- To every player who is close enough to see it, on the unreliable event `by`
function Scene.send(players, by)
	for _, scene in ipairs(scenes) do
		local data
		for _, p in ipairs(players) do
			if (p.pos.X - scene.x) ^ 2 + (p.pos.Z - scene.z) ^ 2 < SEEN ^ 2 then
				now = scene
				data = data or CrashNews.pack(scene, road)
				by:FireClient(p.player, data, "scene")
			end
		end
	end
end

-- How traffic sees it ------------------------------------------------------------------
local VERGE = 2 -- metres beside the road where motorbikes come as well, on the sidewalk or to get past
-- Calls see(v, x, z, width, long, dx, dz, walks) for everything of the scene that stands on the road; v is the wrecked vehicle
local function inTheWay(see)
	local v = now.wreck.v
	for _, load in ipairs(now.loads or {}) do
		if not load.loaded then
			local at = load.body and load.body.Position
			local x, _, z
			if at then x, z = at.X, at.Z else x, _, z = road(load.s, load.side) end
			if load.body or load.who.lying then see(v, x, z, load.stretcher and 0.7 or 0.9, load.stretcher and 2.7 or 0.9) end
		end
	end
	if not now.loads then
		for _, body in ipairs(now.victims) do see(v, body.Position.X, body.Position.Z, 0.9, 0.9) end
	end
	for _, who in ipairs(now.people) do
		local _, _, hw = pointAt(now.path, math.clamp(who.s, 0, now.path.length))
		if who.side > -hw - VERGE and not who.gone then
			local x, _, z = road(who.s, who.side)
			see(v, x, z, 0.6, 0.6, nil, nil, who.toS ~= nil)
		end
	end
	local a = now.ambulance
	if a and a.x then see(v, a.x, a.z, WIDE, LONG, a.dx, a.dz) end
end
function Scene.inTheWay(see)
	for _, scene in ipairs(scenes) do
		now = scene
		inTheWay(see)
	end
end

-- The most a driver likes to drive here: past a crash everyone slows down to look, and some stop for a moment.
local function look(v, dt)
	if now.loaded or math.abs(v.y - now.y) > 4 * M then return math.huge end
	local x, z = now.x - v.x, now.z - v.z
	local away = math.sqrt(x * x + z * z)
	if away > LOOK_FROM * M then return math.huge end
	local forward = (x * v.dx + z * v.dz) * v.dir
	if forward < -6 * M then return math.huge end
	-- Those between the ambulance and the crash hurry up instead
	local a = now.ambulance
	if a and v.path == now.path and v.s > a.s and a.s > now.s - 60 * M and v.s < now.s + 10 * M then return math.huge end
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
		if forward < v.looked.stay then return 0 end
	end
	if v.looked.stop > 0 and forward < 4 * M then
		v.looked.stop = v.looked.stop - dt
		return 0
	end
	-- Slows down bit by bit on the way there
	return v.looked.kmh * KMH + math.max(away - 12 * M, 0) * 0.5
end

function Scene.look(v, dt)
	local most = math.huge
	for _, scene in ipairs(scenes) do
		now = scene
		most = math.min(most, look(v, dt))
	end
	return most
end

return Scene
