-- Crashes in the traffic, on the server, so that every player sees the same ones. A player's own side (Crash.lua) notices
-- that they ride into something and says so; here it is checked and worked out what happens to the vehicle: a bump, a
-- dent, or a wreck that the game's physics moves. Also who else crashes into it, and what lies on the road afterwards.
--
-- Change these numbers to tune it, and those in CrashParts. Hits are in km/h of closing speed, times in seconds.
local HALT = { 3, 5 } -- how long someone stands still after a bump
local SERIOUS = 50 -- from here people come over and an ambulance is called, see CrashScene
local STAYS = 12 -- how long a wreck stays
local MOST, MOST_ANYWHERE = 4, 12 -- wrecks at once in one place, and in the whole world
local PLACE = 300 -- metres round a wreck that count as the same place
-- A car or motorbike that is pushed sideways at speed can lose control: it slides to the roadside or across the road
local SLIP_FROM = 15 -- slower than this a driver always keeps control
local SLIP = 0.45 -- the chance at high speed and a hard push from the side; less speed or a softer push is less
local STARTLED = 0.12 -- the chance that a fast driver loses control from fright when you cut in, without a touch
local ACROSS = { 0.45, 0.75 } -- the chance to slide across the road instead of to the roadside: pushed left, pushed right
-- Whoever is right behind can be too late to brake and crash into it
local LATE = 0.3 -- the chance that a driver who is too close to stop reacts late
local REACTS = { 0.4, 0.8 } -- after how long they brake
local DEBRIS = 0.3 -- metres: traffic goes round loose parts longer than this
local DREAMS = 0.25 -- the chance that the next driver further back is not paying attention and crashes into it too
local BRAKES = 7 -- how hard they brake then, m/s2
local WRITTEN_OFF = 40 -- from here a car that another car crashes into is a wreck too; softer is a dent
-- Vehicles around a crash are solid for each other: whoever is hit is shoved aside and can hit the next one
local AROUND = 45 -- metres round a wreck, or round someone who was just hit
local GRIP = 7 -- how fast someone who is shoved aside comes to a stop, m/s2
local APART = 3 -- how fast two that are inside each other are pushed apart, m/s
local ANGRY = 25 -- how long everyone in the jam keeps honking after a crash
local ANGRY_REST = { 0.5, 1.6 } -- time between two honks from the jam
local FRICTION = 0.11 -- Roblox gravity is 5.6 times the real one, so real tyre grip would stop a wreck on the spot
-- What a player's side may claim: how far off their place can be, how fast they can be and how often they can hit something
local REACH, TOP, OFTEN = 14, 150, 0.12 -- metres, km/h, seconds

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Roads = require(ReplicatedStorage:WaitForChild("Roads"))
local Vehicles = require(ReplicatedStorage:WaitForChild("Vehicles"))
local Parts = require(ReplicatedStorage:WaitForChild("CrashParts"))
local Scene = require(ReplicatedStorage:WaitForChild("CrashScene"))
local TOUCH, FALL, WRECK, BOUNCE = Parts.TOUCH, Parts.FALL, Parts.WRECK, Parts.BOUNCE
local eachPart, volume, massOf, meet, spotOn = Parts.eachPart, Parts.volume, Parts.massOf, Parts.meet, Parts.spotOn
local M = Route.StudsPerMetre
local KMH = M / 3.6

-- The roads are only drawn on the players' sides, so here a wreck lies on a hidden floor of its own, which nothing else
-- can touch.
PhysicsService:RegisterCollisionGroup("Bike")
PhysicsService:RegisterCollisionGroup("Wreckage")
PhysicsService:RegisterCollisionGroup("Wreck")
PhysicsService:RegisterCollisionGroup("Wreck floor")
for _, other in ipairs({ "Default", "Bike", "Wreck floor" }) do PhysicsService:CollisionGroupSetCollidable("Wreck floor", other, false) end
PhysicsService:CollisionGroupSetCollidable("Bike", "Wreckage", false)
PhysicsService:RegisterCollisionGroup("DrivenBus")
PhysicsService:RegisterCollisionGroup("TrafficSolid")
PhysicsService:RegisterCollisionGroup("DrivenCar")
for _, other in ipairs({ "Wreckage", "Wreck floor" }) do PhysicsService:CollisionGroupSetCollidable("DrivenCar", other, false) end
for _, other in ipairs({ "TrafficSolid", "Wreck", "Wreckage", "Wreck floor" }) do PhysicsService:CollisionGroupSetCollidable("DrivenBus", other, false) end
local folder = Instance.new("Folder")
folder.Name = "Wrecks"
folder.Parent = workspace

-- obstacles: everything on the road after a crash, for the traffic to go round or brake for: wrecks, loose parts, people
-- and the ambulance. Each has x, y, z (studs), dx, dz (the way it lies), long and width (metres). What still flies or
-- slides fast is in `flying` instead.
local Crash = { wrecks = {}, obstacles = {} }
local flying = {}
local wrecks = Crash.wrecks
local vehicles, honk, tell = {}, function() end, function() end
local clock, watch = 0, {}

local function flat(x, z) return Vector3.new(x, 0, z) end
local function between(a, b) return a + math.random() * (b - a) end
local function velocityOf(v)
	if v.crash then
		local now = v.crash.body.AssemblyLinearVelocity
		return now.X, now.Z
	end
	local ahead, aside = v.speed * v.dir, v.shoved or 0
	return v.dx * ahead - v.dz * aside, v.dz * ahead + v.dx * aside
end

-- What the players hear and see of it: their own sides make the sounds. except: the player who heard it already.
local HEARD = 420 -- studs
local function impact(at, force, sliding, except) tell(at.X, at.Z, HEARD, except, "impact", at, force, sliding or false) end
local function skid(v, loudness) tell(v.x, v.z, HEARD, nil, "skid", v.id, loudness) end
-- Pushes in the panels around a spot. Written down as well, for when it becomes a wreck.
local function dent(v, x, z, nx, nz, force)
	local this = { x, z, nx, nz, force, math.random(1, 1000000) }
	v.dents = v.dents or {}
	table.insert(v.dents, this)
	if v.big then Parts.dent(v, table.unpack(this)) else tell(v.x, v.z, 1200, nil, "dent", v.id, v.life % 256, this) end
end
-- Rocks from a bump. A motorbike leans over for a moment. way: 1 or -1
local function rock(v, lean) tell(v.x, v.z, HEARD, nil, "rock", v.id, lean) end

-- For its next life
function Crash.mend(v) v.halt, v.looked, v.dents, v.scare, v.shoved, v.touched, v.noLeft, v.noRight = nil, nil, nil, nil, nil, nil, nil, nil end

-- Whether there are as many wrecks here as there may be
local function crowded(v)
	local here = 0
	for _, wreck in ipairs(wrecks) do
		if (wreck.v.x - v.x) ^ 2 + (wreck.v.z - v.z) ^ 2 < (PLACE * M) ^ 2 then here = here + 1 end
	end
	return here >= MOST or #wrecks >= MOST_ANYWHERE
end

-- Wrecks -----------------------------------------------------------------------
-- From here on the game's own physics moves the vehicle, its riders and what came off, until the wreck is cleared.
local function loose(p, density)
	p.CollisionGroup = "Wreckage" -- the player's bike rolls through it, or a small part could throw it into the air
	p.CustomPhysicalProperties = PhysicalProperties.new(density or 0.7, 0.2, 0.2, 100, 1)
	p.CanCollide = true
	p.Massless = false
	p.Anchored = false
end
local function make(class, parent)
	local made = Instance.new(class)
	made.Parent = parent
	return made
end
local function weld(root, p, offset)
	p.CFrame = root.CFrame * offset
	p.Massless, p.Anchored = true, false
	local w = make("Weld", p)
	w.Part0, w.Part1, w.C0 = root, p, offset
end
-- A loose joint between two parts at a point in the world
local function joint(a, b, at)
	local one, two = make("Attachment", a), make("Attachment", b)
	one.Position, two.Position = a.CFrame:PointToObjectSpace(at), b.CFrame:PointToObjectSpace(at)
	local ball = make("BallSocketConstraint", a)
	ball.Attachment0, ball.Attachment1, ball.LimitsEnabled, ball.UpperAngle = one, two, true, 75
	local apart = make("NoCollisionConstraint", a)
	apart.Part0, apart.Part1 = a, b
end

local STAYS_ON = { Rims = true, Wheels = true, ["Door mirrors"] = true } -- one part for both sides: looks odd on its own
local LIMBS = { Arm = true, Thighs = true, Shin = true }
local function throwRiders(wreck, people, velocity, force)
	local roots, thighs = {}, nil
	for _, q in ipairs(people) do
		if q.p.Name == "Torso" or q.p.Name == "Passenger" or q.p.Name == "Delivery box" then
			roots[q.p.Name] = q
			table.insert(wreck.bodies, q.p.Name == "Torso" and 1 or #wreck.bodies + 1, q.p)
		end
	end
	for _, q in ipairs(people) do if q.p.Name == "Thighs" then thighs = q.p end end
	if not (roots.Torso or roots.Passenger or roots["Delivery box"]) then return end
	for _, q in ipairs(people) do
		if roots[q.p.Name] ~= q then
			local root = q.p.Name:find("^Passenger") and roots.Passenger or roots.Torso or roots.Passenger or roots["Delivery box"]
			if LIMBS[q.p.Name] then
				local holder = q.p.Name == "Shin" and thighs or root.p
				-- The end of the limb that is closest to what it hangs on
				local s = q.p.Size
				local half = s.Y > s.Z and Vector3.new(0, s.Y / 2, 0) or Vector3.new(0, 0, s.Z / 2)
				local one, other = q.p.CFrame:PointToWorldSpace(half), q.p.CFrame:PointToWorldSpace(half * -1)
				local near = (one - holder.Position).Magnitude < (other - holder.Position).Magnitude and one or other
				loose(q.p, 0.5)
				joint(holder, q.p, near)
			else
				weld(root.p, q.p, root.at:Inverse() * q.at)
			end
		end
	end
	local up = math.clamp(8 + force * 0.42, 14, 52)
	for name, q in pairs(roots) do
		loose(q.p)
		local spin = math.clamp(force / 9, 2, 11)
		q.p.AssemblyLinearVelocity = Vector3.new(velocity.X * between(0.85, 1.1), up * (name == "Torso" and 1 or 0.8), velocity.Z * between(0.85, 1.1))
		q.p.AssemblyAngularVelocity = Vector3.new(between(-spin, spin), between(-spin, spin), between(-spin, spin))
	end
end

local function clear(wreck)
	local v = wreck.v
	wreck.model:Destroy()
	wreck.floor:Destroy()
	v.big, v.bigAt, v.small, v.smallAt, v.people, v.hurt = nil, nil, nil, nil, nil, nil
	v.width, v.long = wreck.width, wreck.long
	v.crash, v.active = nil, false -- the traffic uses it again
	Crash.mend(v)
	for i, w in ipairs(wrecks) do if w == wreck then table.remove(wrecks, i) break end end
end

-- Puts the floor of a wreck under it, as steep as the road there
local function lay(wreck)
	local at = wreck.body.CFrame.Position
	if wreck.laid and (wreck.laid - at).Magnitude < 25 then return end
	wreck.laid = at
	local v = wreck.v
	local s = math.clamp(wreck.s + (at.X - wreck.x) * v.dx + (at.Z - wreck.z) * v.dz, 0, v.path.length)
	local x, z, dx, dz, y, slope = Roads.pose(v.path, s, 0)
	wreck.floor.CFrame = CFrame.new(x, y + 0.35, z) * CFrame.Angles(0, math.atan2(-dx, -dz), 0) * CFrame.Angles(math.atan(slope), 0, 0) * CFrame.new(0, -2, 0)
end

-- velocity: the vehicle after the hit, spin: turning speed round the upright axis, both in studs and radians per second
local function startWreck(v, velocity, spin, riderVelocity, force)
	while crowded(v) do -- the oldest one makes room, but not the one people are busy with
		local oldest
		for _, wreck in ipairs(wrecks) do
			if not oldest and not wreck.scene and (#wrecks >= MOST_ANYWHERE or (wreck.v.x - v.x) ^ 2 + (wreck.v.z - v.z) ^ 2 < (PLACE * M) ^ 2) then oldest = wreck end
		end
		if not oldest then break end
		clear(oldest)
	end
	local bike = v.kind == "Motorbike"
	local wreck = { v = v, born = clock, honkIn = 0.3, asked = {}, debris = {}, bodies = {}, riders = {}, loose = {}, clearness = {}, age = 0, force = force, width = v.width, long = v.long, x = v.x, z = v.z, s = v.s, side = v.side }
	local x, z, dx, dz, y, slope = Roads.pose(v.path, v.s, v.side * M)
	local _, _, hw = Roads.pointAt(v.path, v.s)
	v.yaw = v.yaw or math.atan2(-dx * v.dir, -dz * v.dir)
	local base = CFrame.new(x, y + (v.side < -hw - 0.2 and 0.45 or 0.35), z) * CFrame.Angles(0, v.yaw, 0) * CFrame.Angles(math.atan(slope) * v.dir, 0, 0)
	local model = Instance.new("Model")
	model.Name = "Wreck_" .. v.id
	wreck.model = model
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	Vehicles.build(v, model, base)
	model.Parent = folder
	for _, this in ipairs(v.dents or {}) do Parts.dent(v, table.unpack(this)) end
	local floor = make("Part", folder)
	floor.Name, floor.Size, floor.Transparency = "Floor", Vector3.new(120, 4, 120), 1
	floor.Anchored, floor.CanQuery, floor.CanTouch, floor.CastShadow = true, false, false, false
	floor.CollisionGroup = "Wreck floor"
	wreck.floor = floor
	local solid = v.size
	local size = Vector3.new(solid.X, bike and 1.05 * M or solid.Y + 0.1 * M, bike and v.long * M or solid.Z)
	local body = make("Part", model)
	body.Name, body.Size, body.Transparency = "Wreck", size, 1
	body.CanQuery, body.CanTouch = false, false
	body.CFrame = base * CFrame.new(0, size.Y / 2, 0)
	wreck.body = body
	model.PrimaryPart = body
	lay(wreck)

	-- Small parts that come off
	local off, count = {}, force > WRECK and 6 or force > (FALL + WRECK) / 2 and 2 or 0
	local tries = {}
	eachPart(v, function(p, _, person)
		wreck.clearness[p] = p.Transparency
		if not person and not STAYS_ON[p.Name] and volume(p) < 6 and p.Transparency < 0.5 and not (v.hurt and v.hurt.scar == p) then table.insert(tries, p) end
	end)
	for _ = 1, math.min(count, #tries) do off[table.remove(tries, math.random(#tries))] = true end

	local people = {}
	local under = CFrame.new(0, -size.Y / 2, 0)
	eachPart(v, function(p, at, person)
		if person then
			p.CFrame = base * at
			wreck.riders[p] = true
			table.insert(people, { p = p, at = at })
		elseif off[p] then
			p.CFrame = base * at
			loose(p)
			wreck.loose[p] = true
			local longest = math.max(p.Size.X, p.Size.Y, p.Size.Z) / M
			if longest > DEBRIS then table.insert(wreck.debris, { part = p, long = longest }) end
			p.AssemblyLinearVelocity = velocity + Vector3.new(between(-1, 1) * force * 0.3, between(15, 25 + force * 0.25), between(-1, 1) * force * 0.3)
			p.AssemblyAngularVelocity = Vector3.new(between(-20, 20), between(-20, 20), between(-20, 20))
		else
			weld(body, p, under * at)
		end
	end)
	body.CustomPhysicalProperties = PhysicalProperties.new(0.7, FRICTION, BOUNCE, 100, 1)
	body.CollisionGroup = bike and "Wreckage" or "Wreck"
	body.CanCollide, body.Anchored = true, false
	local turn = Vector3.new(0, spin, 0)
	if bike then -- tips over to the side it is pushed to
		local look = base.LookVector
		local right = velocity.X * -look.Z + velocity.Z * look.X
		local way = math.abs(right) > 2 and (right > 0 and 1 or -1) or (math.random() < 0.5 and 1 or -1)
		turn = turn + Vector3.new(look.X, 0, look.Z) * (way * math.clamp(6 + force / 25, 7, 11))
	end
	body:SetNetworkOwner(nil) -- or the game would let the closest player move it
	body.AssemblyLinearVelocity = velocity + Vector3.new(0, bike and math.clamp(force * 0.25, 8, 28) or force > WRECK and 10 or 0, 0)
	body.AssemblyAngularVelocity = turn
	if #people > 0 then throwRiders(wreck, people, riderVelocity, force) end
	for _, rider in ipairs(wreck.bodies) do rider:SetNetworkOwner(nil) end
	for p in pairs(wreck.loose) do p:SetNetworkOwner(nil) end
	if force > WRECK then
		local smoke = make("ParticleEmitter", body)
		smoke.Texture, smoke.Rate = "rbxasset://textures/particles/smoke_main.dds", 6
		smoke.Lifetime, smoke.Speed = NumberRange.new(1.5, 2.5), NumberRange.new(4, 7)
		smoke.Size, smoke.Transparency = NumberSequence.new(1.5, 6), NumberSequence.new(0.5, 1)
		smoke.Color, smoke.Acceleration = ColorSequence.new(Color3.fromRGB(70, 70, 74)), Vector3.new(0, 4, 0)
	end
	v.crash, v.speed, v.halt, v.signal, v.late = wreck, 0, nil, 0, nil
	table.insert(wrecks, wreck)
	if force > SERIOUS then
		local victims = {}
		for _, body in ipairs(wreck.bodies) do if body.Name ~= "Delivery box" then table.insert(victims, body) end end
		Scene.start(wreck, victims, function(w, soon)
			if w.v.crash ~= w then return end
			if soon then clear(w) else w.age = STAYS - 8 end -- the wreck stays at the roadside a little longer
		end)
	end
end

-- Loses control: keeps its speed, turns round and slides to the roadside or across the road. way: 1 pushed to the right,
-- -1 to the left
local function slip(v, way, force)
	local tx, tz = v.dx * v.dir, v.dz * v.dir
	local across = math.random() < ACROSS[way > 0 and 2 or 1]
	local side = across and 1 or -1 -- they drive on the left, so the roadside is there
	local angle = math.rad(across and between(12, 24) or between(8, 16))
	local speed = math.max(v.speed, (v.lately or 0) * 0.8)
	local along, aside = math.cos(angle) * speed * 0.92, math.sin(angle) * speed * side
	local velocity = flat(tx * along - tz * aside, tz * along + tx * aside)
	local strength = math.clamp(math.max(force, speed / KMH * 0.7), FALL + 1, SERIOUS - 1)
	skid(v, 1)
	startWreck(v, velocity, -side * between(2, 4.5), velocity * 0.9, strength)
	v.crash.slipped = across and "across" or "roadside"
end

local function number(...)
	for _, n in ipairs({ ... }) do if type(n) ~= "number" or n ~= n or math.abs(n) > 100000 then return false end end
	return select("#", ...) > 0
end
-- A player says that they ride into vehicle `id` in its life `life`. going: their velocity. (rx, rz): where they are, seen
-- from the vehicle, (lx, lz) the way they face, (nx, nz) the direction of the hit: all as it looked on their side.
function Crash.hit(p, id, life, going, rx, rz, lx, lz, nx, nz)
	if not number(id, life, rx, rz, lx, lz, nx, nz) or typeof(going) ~= "Vector3" or not number(going.X, going.Z) then return end
	local v = vehicles[id]
	if not v or not v.active or not v.x or not v.yaw or v.life % 256 ~= life or p.riding or clock < (p.downUntil or 0) then return end
	local big = Parts.bigOf(p.bus)
	if v.crash and v.kind == "Motorbike" or clock - (v.hitAt or -10) < (big and 0.25 or 0.7) or clock - (p.hitAt or -10) < OFTEN then return end
	going = flat(going.X, going.Z)
	if going.Magnitude > TOP * KMH then return end
	-- They have to be about there, give or take what they covered since
	local most = REACH * M + (big and big.long or 0) + (going.Magnitude + v.speed) * 0.35
	if (p.pos.X - v.x) ^ 2 + (p.pos.Z - v.z) ^ 2 > most * most or math.abs(p.pos.Y - v.y) > 5 * M then return end
	local far, facing, way = math.sqrt(rx * rx + rz * rz), math.sqrt(lx * lx + lz * lz), math.sqrt(nx * nx + nz * nz)
	if far > (big and 14 or 8) * M or facing < 0.5 or way < 0.5 then return end
	nx, nz = nx / way, nz / way
	local look, x, z = flat(lx / facing, lz / facing), v.x + rx, v.z + rz
	local ox, oz = velocityOf(v)
	local closing = (going.X - ox) * nx + (going.Z - oz) * nz
	if closing <= 0 then return end
	local force, px, pz, sliding, standing = Parts.blow(v, going, ox, oz, nx, nz, closing, big)
	if not force then return end
	p.hitAt, v.hitAt = clock, clock
	local other, kmh = massOf(v), closing / KMH
	if not big and force > Parts.THROWN then p.downUntil = clock + Parts.DOWN end
	-- Where on the vehicle: the spot on its outline closest to the front of the bike, seen from the vehicle
	local halfWide, halfLong = v.size.X / 2, v.size.Z / 2
	local fromX, fromZ = x + look.X * 2.5, z + look.Z * 2.5
	if big then -- the spot on the outline of the bus closest to the vehicle
		local ahead = math.clamp((v.x - x) * look.X + (v.z - z) * look.Z, -big.long, big.long)
		local aside = math.clamp((v.z - z) * look.X - (v.x - x) * look.Z, -big.wide, big.wide)
		fromX, fromZ = x + look.X * ahead - look.Z * aside, z + look.Z * ahead + look.X * aside
	end
	local cx, cz, wx, wz, fx, fz = spotOn(v, fromX, fromZ)
	local inertia = other * (halfWide * halfWide + halfLong * halfLong) / 3
	local spin = (wz * px - wx * pz) / inertia
	impact(Vector3.new(v.x + wx, v.y + 2, v.z + wz), force, sliding > closing * 3, p.player)

	-- The hit as the vehicle sees it, for the dent
	local inX, inZ = nx * -fz + nz * fx, -(nx * fx + nz * fz)
	if v.kind == "Car" or force > FALL then dent(v, cx, cz, inX, inZ, force) end
	-- Pushed sideways at speed: can lose control, more often the faster it goes and the harder the push
	local ownKmh = (v.lately or v.speed) / KMH -- the brakes were slammed on just before, and that is when it skids
	local aside = (nz * v.dx - nx * v.dz) * v.dir * kmh -- the push to its right, km/h
	-- You cut in and it runs into you with its nose: that throws it off as well, only less
	local unsettled = math.max(math.abs(aside), cz < -halfLong * 0.7 and ownKmh > going.Magnitude / KMH and kmh * 0.6 or 0)
	local slips = not v.crash and not standing and force < WRECK and not crowded(v) and ownKmh > SLIP_FROM and unsettled > 4
		and math.random() < SLIP * math.clamp((ownKmh - SLIP_FROM) / 20, 0.3, 1) * math.min(unsettled / 12, 1)
	local own = Vector3.new(ox, 0, oz)
	local shove = flat(px / other, pz / other)
	-- The driven bus throws what it hits away, harder the faster it goes, and keeps its own speed
	-- A player's car does the same with motorbikes, less hard
	local plows = Parts.plows(big, v, going.Magnitude)
	if plows then
		local tx, tz = Parts.busThrow(going, look.X, look.Z, nx, nz, Parts.busSide(v, x, z, look.X, look.Z), big.car and Parts.CAR_THROW)
		shove = flat(tx, tz) - own
		if not big.car then force = math.max(force, WRECK + 5) end
		local side = Parts.busSide(v, x, z, look.X, look.Z)
		spin = v.kind == "Car" and -side * math.clamp(3 + kmh / 12, 3, 7) or spin
	end
	if v.crash then
		local body = v.crash.body
		if plows then
			body.AssemblyLinearVelocity = flat(own.X + shove.X, own.Z + shove.Z) + Vector3.new(0, math.max(body.AssemblyLinearVelocity.Y, 6), 0)
		else
			body.AssemblyLinearVelocity = body.AssemblyLinearVelocity + shove
		end
		body.AssemblyAngularVelocity = body.AssemblyAngularVelocity + Vector3.new(0, spin, 0)
	elseif slips and not plows then
		slip(v, aside, force)
	elseif force < FALL then
		-- Bumped: rocks, brakes to a halt and honks
		v.speed = math.max(v.speed + (shove.X * v.dx + shove.Z * v.dz) * v.dir, 0)
		if standing then v.speed = math.min(v.speed, 5 * KMH) end
		v.halt = between(HALT[1], HALT[2])
		if v.kind == "Motorbike" then rock(v, (cx > 0 and 1 or -1) * math.clamp(force / 60, 0.12, 0.45)) end
	else
		if force > WRECK then -- a hard hit never lands so exactly in the middle that a car does not spin
			local least = math.clamp(force / 32, 2, 4)
			if math.abs(spin) < least then spin = (spin < 0 and -1 or 1) * least end
			if not plows then shove = shove * 1.3 end -- the bus already throws it at the speed it means to
		end
		startWreck(v, own + shove, math.clamp(spin, -7, 7), own + shove * 0.8, force)
	end
	honk(v)
	if force > FALL or slips then -- people close by honk as well
		local more = 0
		for _, w in ipairs(vehicles) do
			if more < 2 and w ~= v and w.active and not w.crash and w.x and math.abs(w.x - v.x) + math.abs(w.z - v.z) < 30 * M and math.random() < 0.4 then
				more = more + 1
				honk(w)
			end
		end
	end
end

-- Traffic ---------------------------------------------------------------------------
-- all: the list of vehicles, which this keeps looking at. honkWith(v): makes one vehicle honk. tellWith: tells the players
-- within reach of a spot, see TrafficServer.
function Crash.traffic(all, honkWith, tellWith)
	vehicles, honk, tell = all, honkWith or honk, tellWith or tell
	Scene.traffic(all, tell)
end
-- Somebody got a new motorbike after a crash, or a bus: nobody stands where it comes down
function Crash.makeRoom(p)
	if clock - (p.madeRoom or -10) < 1 then return end
	p.madeRoom = clock
	for _, v in ipairs(vehicles) do
		if v.active and v.x and (v.x - p.pos.X) ^ 2 + (v.z - p.pos.Z) ^ 2 < ((p.bus and (p.bus.Name == "Shell" and 6 or 10) or 4.5) * M) ^ 2 then
			if not v.crash then v.active = false elseif not v.crash.scene then clear(v.crash) end
		end
	end
end

-- The most v likes to drive here: people slow down to look at a crash
function Crash.look(v, dt) return (Scene.look(v, dt)) end

-- How far a vehicle can drive before people, loose parts or the ambulance
function Crash.clear(v)
	local free = math.huge
	-- the strip it is about to use: also where it is moving to sideways
	local drift = math.clamp((v.goal or v.side) - v.side, -1.5, 1.5) * M * v.dir
	local left, right = math.min(drift, 0), math.max(drift, 0)
	for _, list in ipairs({ Crash.obstacles, flying }) do
		for _, o in ipairs(list) do
			local x, z = o.x - v.x, o.z - v.z
			local forward = (x * v.dx + z * v.dz) * v.dir
			local side = (z * v.dx - x * v.dz) * v.dir
			local apart = ((o.width + v.width) / 2 + 0.1) * M
			local near = forward < 12 * M
			if not o.wreck and forward > 0 and forward < 80 * M and math.abs(o.y - v.y) < 4 * M and side > (near and left or 0) - apart and side < (near and right or 0) + apart then
				free = math.min(free, forward - (o.long + v.long) / 2 * M - 1 * M)
			end
		end
	end
	return free
end

-- What lies and stands on the road, renewed every frame -------------------------
local FAST = 6 * M -- what goes faster than this is still in the middle of the crash
local LOW = 1.6 * M -- what is still in the air above this does not count yet
local function listObstacles()
	local count, flown = 0, 0
	local function put(x, y, z, dx, dz, width, long, what, speed, walks)
		local list, number = Crash.obstacles, nil
		if speed and speed.Magnitude > FAST then
			flown = flown + 1
			list, number = flying, flown
		else
			count = count + 1
			number = count
		end
		local o = list[number] or {}
		list[number] = o
		o.x, o.y, o.z, o.dx, o.dz, o.width, o.long, o.what, o.wreck = x, y, z, dx, dz, width, long, what, what == "wreck"
		o.walks = walks
	end
	for _, wreck in ipairs(wrecks) do
		local ground = wreck.v.y
		local at, look = wreck.body.Position, wreck.body.CFrame.LookVector
		local flatLook = math.max(math.sqrt(look.X * look.X + look.Z * look.Z), 0.001)
		put(at.X, ground, at.Z, look.X / flatLook, look.Z / flatLook, wreck.v.kind == "Motorbike" and 1.1 or wreck.width, wreck.long, "wreck", wreck.body.AssemblyLinearVelocity)
		if not wreck.scene and not wreck.hidden then
			for _, body in ipairs(wreck.bodies) do
				local p = body.Position
				if p.Y - ground < LOW then put(p.X, ground, p.Z, wreck.v.dx, wreck.v.dz, 0.9, 0.9, "rider", body.AssemblyLinearVelocity) end
			end
		end
		if wreck.age < STAYS then
			for _, big in ipairs(wreck.debris) do
				local p = big.part.Position
				if p.Y - ground < LOW then put(p.X, ground, p.Z, wreck.v.dx, wreck.v.dz, big.long, big.long, "part", big.part.AssemblyLinearVelocity) end
			end
		end
	end
	Scene.inTheWay(function(v, x, z, width, long, dx, dz, walks) put(x, v.y, z, dx or v.dx, dz or v.dz, width, long, dx and "ambulance" or "person", nil, walks) end)
	for _, p in ipairs(watch) do -- players who lie on the road
		if clock < (p.downUntil or 0) then put(p.pos.X, p.pos.Y - 0.5 * M, p.pos.Z, 1, 0, 1.4, 1.4, "player", p.velocity) end
	end
	for i = #Crash.obstacles, count + 1, -1 do Crash.obstacles[i] = nil end
	for i = #flying, flown + 1, -1 do flying[i] = nil end
end

-- Others that crash into it ---------------------------------------------------
-- One of the two after a hit. (nx, nz) is the way it is pushed, push the momentum, (x, z) where the other one is
local function struck(v, x, z, nx, nz, push, force)
	local cx, cz, wx, wz, fx, fz = spotOn(v, x, z)
	local mass = massOf(v)
	local size = v.size
	local spin = (wz * nx - wx * nz) * push / (mass * (size.X * size.X + size.Z * size.Z) / 12)
	local shove = flat(nx * push / mass, nz * push / mass)
	if v.kind == "Car" or force > FALL then dent(v, cx, cz, nx * -fz + nz * fx, -(nx * fx + nz * fz), force) end
	if v.crash then
		local body = v.crash.body
		body.AssemblyLinearVelocity = body.AssemblyLinearVelocity + shove
		body.AssemblyAngularVelocity = body.AssemblyAngularVelocity + Vector3.new(0, math.clamp(spin, -4, 4), 0)
	elseif force < (v.kind == "Car" and WRITTEN_OFF or FALL) or crowded(v) then
		v.speed = math.max(v.speed + (shove.X * v.dx + shove.Z * v.dz) * v.dir, 0)
		v.halt = between(HALT[1], HALT[2])
		shove = shove.Z * v.dx - shove.X * v.dz
		if math.abs(shove) > 0.3 * M then v.shoved = (v.shoved or 0) + shove end
		if v.kind == "Motorbike" then rock(v, (cx > 0 and 1 or -1) * 0.4) end
	else
		local ox, oz = velocityOf(v)
		startWreck(v, flat(ox, oz) + shove, math.clamp(spin, -5, 5), flat(ox, oz) * 0.9 + shove * 0.5, force)
	end
	v.late = nil
	honk(v)
end
-- a hits b: (nx, nz) is the way from a to b, closing the speed between them that way
local function collide(a, b, nx, nz, closing)
	a.clashed, b.clashed = clock, clock
	local ma, mb = massOf(a), massOf(b)
	local push, force = (1 + BOUNCE) * closing * ma * mb / (ma + mb), closing / KMH
	local _, _, wx, wz = spotOn(b, a.x, a.z)
	impact(Vector3.new(b.x + wx, b.y + 2, b.z + wz), force)
	Crash.pileups = (Crash.pileups or 0) + 1
	local x, z = b.x, b.z
	struck(b, a.x, a.z, nx, nz, push, force)
	struck(a, x, z, -nx, -nz, push, force)
end
local function clash(a, b, soon)
	if clock - math.max(a.crash and -10 or a.clashed or -10, b.crash and -10 or b.clashed or -10) < 0.8 then return end
	if math.abs(a.x - b.x) > 14 * M or math.abs(a.z - b.z) > 14 * M or math.abs(a.y - b.y) > 9 then return end
	local ax, az = velocityOf(a)
	local bx, bz = velocityOf(b)
	local one, two = a.size, b.size
	local nx, nz, closing = meet(a.x, a.z, -math.sin(a.yaw), -math.cos(a.yaw), b.x, b.z, -math.sin(b.yaw), -math.cos(b.yaw),
		two.Z / 2, two.X / 2, ax - bx, az - bz, soon, one.Z / 2, one.X / 2)
	if nx and closing > TOUCH * KMH then collide(a, b, nx, nz, closing) end
end

-- How far v is from o in studs, if it is about to drive into it
local function wayTo(v, o)
	local tx, tz = v.dx * v.dir, v.dz * v.dir
	local x, z = o.x - v.x, o.z - v.z
	local gap = x * tx + z * tz - (o.long + v.long) / 2 * M
	if gap < 0 or math.abs(z * tx - x * tz) > (o.width + v.width) / 2 * M then return nil end
	return gap, tx, tz
end
-- Is v too close to the wreck to stop in time? The wreck still slides on a little itself.
local function tooClose(v, wreck)
	local o = wreck.v
	if math.abs(o.y - v.y) > 4 * M then return false end
	local gap, tx, tz = wayTo(v, o)
	if not gap then return false end
	local wx, wz = velocityOf(o)
	local onward = wx * tx + wz * tz
	if onward > 0 then gap = gap + onward * onward / (2 * 6 * M) end
	return gap < v.speed * REACTS[2] + v.speed * v.speed / (2 * BRAKES * M)
end

local lateOnes = {}
local function others(dt)
	local soon = math.max(dt * 1.5, 1 / 40)
	for i = #wrecks, 1, -1 do
		local wreck = wrecks[i]
		local age = clock - wreck.born
		local o = wreck.v
		if age < ANGRY then
			wreck.honkIn = wreck.honkIn - dt
			local angry = wreck.honkIn < 0
			if angry then wreck.honkIn = between(ANGRY_REST[1], ANGRY_REST[2]) end
			local going = wreck.body.AssemblyLinearVelocity
			local sliding = going.X * going.X + going.Z * going.Z > (6 * KMH) ^ 2
			local who, choice = 0, nil
			if angry or age < 4 or sliding then
				for _, v in ipairs(vehicles) do
					if v.active and v.x and v.yaw and not v.crash and math.abs(v.x - o.x) + math.abs(v.z - o.z) < 70 * M then
						if angry and v.speed < 25 * KMH then -- one of those who wait, each with the same chance
							who = who + 1
							if math.random() * who < 1 then choice = v end
						end
						if sliding then clash(o, v, soon) end
						if age < 4 and not v.crash and not v.late and not wreck.asked[v] and v.speed > 15 * KMH and tooClose(v, wreck) then
							wreck.asked[v] = true
							if #lateOnes < 3 and math.random() < LATE then
								v.late = { speed = v.speed, wait = between(REACTS[1], REACTS[2]), age = 0 }
								table.insert(lateOnes, v)
							end
						end
					end
				end
			end
			if choice then honk(choice) end
			-- The next one who comes along looks at the phone: brakes only when it is too late
			if wreck.slipped and not wreck.dreamer and age > 0.6 and age < 7 and not crowded(o) then
				local nearest, room = nil, 100 * M
				for _, v in ipairs(vehicles) do
					if v.active and v.x and not v.crash and not v.late and v.speed > 20 * KMH and math.abs(v.y - o.y) < 4 * M then
						local gap = wayTo(v, o)
						if gap and gap < room then nearest, room = v, gap end
					end
				end
				if nearest then
					wreck.dreamer = true
					if math.random() < DREAMS then
						local stop = nearest.speed * nearest.speed / (2 * BRAKES * M)
						nearest.late = { speed = nearest.speed, wait = math.max((room - stop * 0.5) / nearest.speed, 0), age = 0 }
						table.insert(lateOnes, nearest)
					end
				end
			end
		end
	end
	for i = #lateOnes, 1, -1 do
		local v = lateOnes[i]
		local late = v.late
		if late and v.active and not v.crash then
			late.age = late.age + dt
			late.wait = late.wait - dt
			if late.wait < 0 then
				if not late.skids then
					late.skids = true
					skid(v, math.clamp(late.speed / (70 * KMH), 0.3, 1))
				end
				late.speed = late.speed - BRAKES * M * dt
			end
			-- never over someone who lies there, or over a part: then even a late driver stops in time
			late.speed = math.min(late.speed, math.sqrt(2 * 12 * M * math.max(Crash.clear(v), 0)))
			if late.speed < 1 * M or late.age > 9 then
				v.late = nil
			else
				-- Traffic braked for it in time; this driver did not
				v.s = v.s + math.max(late.speed - v.speed, 0) * dt * v.dir
				v.speed = math.max(v.speed, late.speed)
				for _, o in ipairs(vehicles) do
					if o ~= v and o.active and o.x and o.yaw and v.late then clash(v, o, soon) end
				end
			end
		end
		if not v.late or v.crash or not v.active then
			v.late = nil
			table.remove(lateOnes, i)
		end
	end
	-- A player cut in so close that a fast driver gets a fright and loses control without a touch
	for _, v in ipairs(vehicles) do
		-- the speed it had a moment ago: follows a rise at once, a fall slowly
		v.lately = v.active and math.max(v.speed, (v.lately or 0) - 3 * M * dt) or nil
		local startled = v.active and not v.crash and (v.startled or 0) > 0
		if startled and not v.frightened and v.scare and v.lately > 35 * KMH and not crowded(v) and math.random() < STARTLED then
			slip(v, ((v.scare.Z - v.z) * v.dx - (v.scare.X - v.x) * v.dz) * v.dir > 0 and -1 or 1, FALL)
		end
		v.frightened = startled
	end
end

-- Before the traffic moves. now: its clock; players: those in the world, with pos and velocity.
function Crash.step(dt, now, players)
	clock, watch = now, players
	Scene.step(dt, players)
	listObstacles()
	others(dt)
	for i = #wrecks, 1, -1 do
		local wreck = wrecks[i]
		local v, body = wreck.v, wreck.body
		if not wreck.scene or wreck.age < STAYS + 1 then wreck.age = wreck.age + dt end
		local cf = body.CFrame
		local p, look = cf.Position, cf.LookVector
		-- Traffic sees the wreck where it is now, as wide as it lies across the road
		v.yaw = math.atan2(-look.X, -look.Z)
		local mx, mz = p.X - wreck.x, p.Z - wreck.z
		v.x, v.z = p.X, p.Z
		v.s = wreck.s + mx * v.dx + mz * v.dz
		v.side = wreck.side + (mz * v.dx - mx * v.dz) / M
		v.goal = v.side
		local straight = math.min(math.abs(look.X * v.dx + look.Z * v.dz), 1)
		local crooked = math.sqrt(1 - straight * straight)
		local wide = v.kind == "Motorbike" and 1.1 or wreck.width
		v.width = wide * straight + wreck.long * crooked
		v.long = wreck.long * straight + wide * crooked
		local fallen = p.Y < v.y - 12 * M
		if not wreck.scene and wreck.age > STAYS + 1 or fallen then
			clear(wreck)
		elseif wreck.age > STAYS then -- fades out
			if not wreck.scene and not wreck.told then
				wreck.told = true
				for _, hurt in ipairs(wreck.bodies) do
					if hurt.Name ~= "Delivery box" then Scene.alsoHurt(hurt.Position, v.y, hurt.Color) end
				end
			end
			local step = math.floor((wreck.age - STAYS) * 5)
			if step ~= wreck.step then
				wreck.step = step
				for part, was in pairs(wreck.clearness) do
					-- while people are still busy with it only what flew off goes
					if not wreck.scene or wreck.loose[part] then part.Transparency = math.max(part.Transparency, was + (1 - was) * math.min(step, 5) / 5) end
				end
			end
		end
		if wreck.hideRider and not wreck.hidden then -- in the ambulance
			wreck.hidden = true
			for part in pairs(wreck.riders) do
				part.Transparency = 1
			end
		end
		if v.crash then lay(wreck) end
	end
end
-- After the traffic has moved: around a crash nobody goes through anybody. Those that touch at speed hit each other, and
-- all that are inside each other are pushed apart, the lighter one the furthest. onto(v, x, z, dx, dz): whether v would
-- stand on somebody there.
local close = {}
local function outline(v) -- half its length and width; a motorbike that lies on the road is wider
	return v.size.Z / 2, v.crash and v.kind == "Motorbike" and math.max(v.size.X / 2, 0.4 * M) or v.size.X / 2
end
-- Moves v over the road by (x, z) studs. Returns how much of it was left over at the edge of the road, or at the middle
-- line for a car.
local function push(v, x, z, onto)
	local along, aside = x * v.dx + z * v.dz, (z * v.dx - x * v.dz) / M
	local _, _, hw, two, _, _, _, _, keep = Roads.pointAt(v.path, v.s)
	local low, high = v.width / 2 - hw - 0.8, (two or keep) and v.kind == "Car" and -v.width / 2 or hw - v.width / 2 + 0.3
	local side = math.clamp(v.side + aside, math.min(low, v.side), math.max(high, v.side))
	local s = math.clamp(v.s + along, 0, v.path.length)
	local nowX, nowZ, dx, dz, y = Roads.pose(v.path, s, side * M)
	if onto and onto(v, nowX, nowZ, dx, dz) then return x, z end
	local left = (v.side + aside - side) * M
	v.s, v.side = s, side
	v.x, v.y, v.z, v.dx, v.dz = nowX, y, nowZ, dx, dz
	return -left * dz, left * dx
end
-- Its body slides now, so the players must not draw it as steering there itself
local function slides(v)
	if clock - (v.touched or -10) > 0.4 then
		v.touched = clock
		tell(v.x, v.z, 1200, nil, "shove", v.id, v.life % 256)
	end
end
local function separate(a, b, dt, onto)
	if math.abs(a.x - b.x) + math.abs(a.z - b.z) > 9 * M or math.abs(a.y - b.y) > 9 then return end
	local long, wide = outline(a)
	local otherLong, otherWide = outline(b)
	local deep, nx, nz = Parts.inside(a.x, a.z, -math.sin(a.yaw), -math.cos(a.yaw), long, wide, b.x, b.z, -math.sin(b.yaw), -math.cos(b.yaw), otherLong, otherWide)
	if not deep then return end
	local ax, az = velocityOf(a)
	local bx, bz = velocityOf(b)
	local closing = (ax - bx) * nx + (az - bz) * nz
	if closing > TOUCH * KMH and clock - math.max(a.clashed or -10, b.clashed or -10) > 0.5 then collide(a, b, nx, nz, closing) end
	deep = deep - 0.05 * M
	if deep <= 0 then return end
	local ma, mb = massOf(a), massOf(b)
	local move = math.min(deep, APART * M * dt)
	-- a wreck is moved by the game's own physics, so that one gets the speed to come free
	local function away(v, x, z, share)
		if not v.crash then
			-- does not drive on into it either
			local ahead = (x * v.dx + z * v.dz) * v.dir
			if ahead < -0.5 then v.speed = math.min(v.speed, 0.5 * M) end
			if move * share > 0.02 then slides(v) end
			-- nor steer into it again right away: see noLeft and noRight in TrafficServer
			local aside = z * v.dx - x * v.dz
			if aside > 0.5 then v.noLeft = clock + 0.5 elseif aside < -0.5 then v.noRight = clock + 0.5 end
			return push(v, x * move * share, z * move * share, onto)
		end
		local body = v.crash.body
		local now = body.AssemblyLinearVelocity
		local more = math.min(deep * 4, APART * M) * share - (now.X * x + now.Z * z)
		if more > 0 then body.AssemblyLinearVelocity = now + flat(x * more, z * more) end
		return 0, 0
	end
	local leftX, leftZ = away(a, -nx, -nz, mb / (ma + mb))
	local overX, overZ = away(b, nx, nz, ma / (ma + mb))
	-- what one could not move because of the edge of the road, the other one does
	if not b.crash and leftX * leftX + leftZ * leftZ > 0.0001 then push(b, -leftX, -leftZ, onto) end
	if not a.crash and overX * overX + overZ * overZ > 0.0001 then push(a, -overX, -overZ, onto) end
end
function Crash.keepApart(dt, onto)
	local count = 0
	for _, v in ipairs(vehicles) do
		if v.active and v.x and v.yaw and not v.crash then
			local shoved = v.shoved
			if shoved then
				slides(v)
				local leftX, leftZ = push(v, -v.dz * shoved * dt, v.dx * shoved * dt, onto)
				local slower = math.abs(shoved) - GRIP * M * dt
				v.shoved = slower > 0 and math.abs(leftX) + math.abs(leftZ) < 0.001 and (shoved > 0 and slower or -slower) or nil
			end
			local near = v.shoved or clock - (v.clashed or -10) < 3
			for _, wreck in ipairs(wrecks) do
				near = near or math.abs(v.x - wreck.v.x) + math.abs(v.z - wreck.v.z) < AROUND * M
			end
			if near then
				count = count + 1
				close[count] = v
			end
		end
	end
	for i = #close, count + 1, -1 do close[i] = nil end
	for i = 1, count do
		local v = close[i]
		for _, wreck in ipairs(wrecks) do
			if not v.crash and wreck.age < STAYS then separate(wreck.v, v, dt, onto) end
		end
		for j = i + 1, count do
			if not v.crash and not close[j].crash then separate(v, close[j], dt, onto) end
		end
	end
end

-- What the players see of the people and the ambulance, on the unreliable event `by`
function Crash.send(players, by) Scene.send(players, by) end


return Crash
