-- What happens when the player's motorbike hits traffic. The outcome follows from the speed and direction of the hit
-- between the two, not from the player's speed alone. Runs on the player's side, like the traffic itself.
-- Traffic hands over its vehicles with Crash.traffic, BikeClient calls Crash.ride every frame.
--
-- Change these numbers to tune the crashes. Hits are in km/h of closing speed, times in seconds.
local TOUCH = 5 -- softer than this nothing happens
local FALL = 28 -- from here a motorbike falls over and a car is shoved aside; softer is a bump or a dent
local THROWN = 42 -- from here the player flies off the bike
local WRECK = 60 -- from here parts fly off and a car spins out
local STANDING = 12 -- slower than this you cannot cause a crash, only get bumped
local SCRAPE = 0.15 -- how much sliding along something adds to a hit
local HALT = { 3, 5 } -- how long someone stands still after a bump
local DOWN = 3.5 -- how long the player lies on the road
local BACK = 15 -- metres before the crash where the player gets the bike back
local SERIOUS = 50 -- from here people come over and an ambulance is called, see CrashScene
local STAYS = 12 -- how long a wreck stays
local MOST = 4 -- wrecks at once
-- A car or motorbike that is pushed sideways at speed can lose control: it slides to the roadside or across the road
local SLIP_FROM = 15 -- slower than this a driver always keeps control
local SLIP = 1 -- the chance at high speed and a hard push from the side; less speed or a softer push is less
local STARTLED = 0.5 -- the chance that a fast driver loses control from fright when you cut in, without a touch
local ACROSS = { 0.45, 0.75 } -- the chance to slide across the road instead of to the roadside: pushed left, pushed right
-- Whoever is right behind can be too late to brake and crash into it
local LATE = 0.9 -- the chance that a driver who is too close to stop reacts late
local REACTS = { 0.6, 1.2 } -- after how long they brake
local DEBRIS = 0.3 -- metres: traffic goes round loose parts longer than this
local DREAMS = 0.95 -- the chance that the next driver further back is not paying attention and crashes into it too
local BRAKES = 7 -- how hard they brake then, m/s2
local WRITTEN_OFF = 40 -- from here a car that another car crashes into is a wreck too; softer is a dent
local ANGRY = 25 -- how long everyone in the jam keeps honking after a crash
local ANGRY_REST = { 0.5, 1.6 } -- time between two honks from the jam
local PLAYER_MASS, BIKE_MASS, CAR_MASS = 180, 180, 1100 -- kg, riders included
local MASS = { Pajero = 2000, Xpander = 1300, Ayla = 850, Brio = 950 }
local BOUNCE, SLIDE = 0.15, 0.25
local FRICTION = 0.11 -- Roblox gravity is 5.6 times the real one, so real tyre grip would stop a wreck on the spot

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Scene = require(ReplicatedStorage:WaitForChild("CrashScene"))
local player = Players.LocalPlayer
local M = Route.StudsPerMetre
local KMH = M / 3.6

-- obstacles: everything on the road after a crash, for Traffic to go round or brake for: wrecks, loose parts, people and
-- the ambulance. Each has x, y, z (studs), dx, dz (the way it lies), long and width (metres). What still flies or slides
-- fast is in `flying` instead.
local Crash = { wrecks = {}, obstacles = {} }
-- The bus the player can drive, for Crash.ride: half its length and width in studs, its weight in kg. Nobody flies out of it.
Crash.BUS = { long = 6 * M, wide = 1.25 * M, mass = 12000 }
local flying = {}
local wrecks = Crash.wrecks
local vehicles, honk = {}, function() end
local clock, down, safeUntil, clearSpot = 0, false, 0, false
local shake -- the player's wobble after a light hit
local lastRoot

local function flat(x, z) return Vector3.new(x, 0, z) end
local function between(a, b) return a + math.random() * (b - a) end
local function massOf(v) return v.kind == "Motorbike" and BIKE_MASS or MASS[v.type] or CAR_MASS end
local function velocityOf(v)
	if v.crash then
		local now = v.crash.body.AssemblyLinearVelocity
		return now.X, now.Z
	end
	return v.dx * v.dir * v.speed, v.dz * v.dir * v.speed
end

-- Sounds and sparks ----------------------------------------------------------
-- Recordings from Roblox's Creator Store, some played together: a big crash is metal and glass. Each layer: asset id,
-- volume, pitch, and from which second to which second of the recording. They are not equally loud: measured in Studio, the
-- metal crash peaks at 278, the impact at 98, the glass at 153 and the fall at 97. The tyres are not measured yet.
-- map/sounds/crashes.wav, made by map/sounds/crashes.py, has them all as well, for when nothing in the store fits: upload
-- it and put its id in SOUNDS. at: where each one starts and ends in that file, as crashes.py prints them.
local SOUNDS = "" -- "rbxassetid://..."
local METAL_CRASH, METAL_IMPACT, METAL_BENDS = 9116546593, 9116669896, 9116554136
local GLASS, THUD, TYRES = 9113850618, 9113471570, 9126104015
local KINDS = {
	scrape = { volume = 0.35, at = { { 0.000, 0.550 }, { 0.670, 1.220 } }, layers = { { METAL_BENDS, 0.25, 1.5, 0.5, 1.1 } } },
	knock = { volume = 0.4, at = { { 1.340, 1.640 }, { 1.760, 2.060 } }, layers = { { THUD, 1.2, 1.25, 4.7, 5.3 } } },
	crunch = { volume = 0.8, at = { { 2.180, 2.980 }, { 3.100, 3.900 } }, layers = { { METAL_IMPACT, 1.6, 0.9, 0, 0.5 }, { METAL_CRASH, 0.35, 1.15, 0.15, 0.9 }, { METAL_BENDS, 0.45, 1.1, 0.5, 1.2 } } },
	crash = { volume = 1.3, at = { { 4.020, 5.920 }, { 6.040, 7.940 } }, layers = { { METAL_CRASH, 1.1, 0.95, 0.15, 2.2 }, { GLASS, 1.2, 0.9, 0.1, 0.8 }, { METAL_BENDS, 0.35, 0.9, 8.1, 9 } } },
	skid = { volume = 0.5, at = { { 8.060, 9.360 }, { 9.480, 10.780 } }, layers = { { TYRES, 0.45, 0.95, 0, 1.5 } } },
}
local SPOTS = 9
local FADE = 0.3 -- seconds: a recording is cut off, so it goes quiet at the end
local fades = {}
local spots, nextSpot, sparks = {}, 0, nil -- a few spots that take turns, so that one hit does not cut off the other
local function play(kind, id, at, volume, pitch, from, to)
	nextSpot = nextSpot % SPOTS + 1
	local s = spots[nextSpot]
	if not s then
		local spot = Instance.new("Part")
		spot.Name, spot.Size, spot.Transparency = "Impact", Vector3.new(1, 1, 1), 1
		spot.Anchored, spot.CanCollide, spot.CanQuery, spot.CanTouch = true, false, false, false
		s = Instance.new("Sound")
		s.RollOffMode, s.RollOffMinDistance, s.RollOffMaxDistance = Enum.RollOffMode.InverseTapered, 12, 400
		s.PlaybackRegionsEnabled = true
		s.Parent = spot
		spot.Parent = workspace
		spots[nextSpot] = s
	end
	s.Name, s.SoundId = kind, id
	s.Parent.CFrame = CFrame.new(at.X, at.Y, at.Z)
	pitch = pitch * between(0.92, 1.08)
	s.Volume, s.PlaybackSpeed, s.PlaybackRegion = volume, pitch, NumberRange.new(from, to)
	local long = (to - from) / pitch
	fades[s] = { ends = clock + long, over = math.min(FADE, long / 2), volume = volume }
	s:Play()
end
local function sound(kind, at, loudness)
	local this = KINDS[kind]
	if SOUNDS ~= "" then
		local from = this.at[math.random(#this.at)]
		play(kind, SOUNDS, at, this.volume * loudness, 1, from[1], from[2])
	else
		for _, layer in ipairs(this.layers) do
			play(kind, "rbxassetid://" .. layer[1], at, layer[2] * loudness, layer[3], layer[4], layer[5])
		end
	end
end
-- Loaded beforehand, or the first crash is silent
task.spawn(function()
	pcall(function()
		local all = {}
		for _, id in ipairs(SOUNDS ~= "" and { SOUNDS } or { METAL_CRASH, METAL_IMPACT, METAL_BENDS, GLASS, THUD, TYRES }) do
			local s = Instance.new("Sound")
			s.SoundId = SOUNDS ~= "" and id or "rbxassetid://" .. id
			table.insert(all, s)
		end
		game:GetService("ContentProvider"):PreloadAsync(all)
	end)
end)
-- A bump is a dull knock, or a scrape when the two mostly slide along each other; bodywork crunches; only a big crash
-- is loud and breaks glass
local function impact(at, force, sliding)
	if force < FALL then
		sound(sliding and "scrape" or "knock", at, math.clamp(0.4 + force / FALL * 0.6, 0.4, 1))
	elseif force < WRECK then
		sound("crunch", at, math.clamp(force / WRECK, 0.5, 1))
	else
		sound("crash", at, math.clamp(force / 100, 0.7, 1))
	end
	if force > 12 then
		if not sparks then
			sparks = Instance.new("ParticleEmitter")
			sparks.Rate, sparks.Enabled = 0, false
			sparks.Lifetime, sparks.Speed = NumberRange.new(0.2, 0.5), NumberRange.new(12, 30)
			sparks.SpreadAngle, sparks.Acceleration = Vector2.new(70, 70), Vector3.new(0, -80, 0)
			sparks.Size, sparks.LightEmission = NumberSequence.new(0.25), 1
			sparks.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90))
		end
		sparks.Parent = spots[nextSpot].Parent
		sparks:Emit(math.floor(math.min(force / 3, 25)))
	end
end

-- Dents ----------------------------------------------------------------------
-- Which parts are vehicle and which are people: the people were added after the first v.people.big and v.people.small
local function eachPart(v, seen)
	for _, list in ipairs({ { v.big, v.bigAt, v.people and v.people.big }, { v.small, v.smallAt, v.people and v.people.small } }) do
		for i, p in ipairs(list[1]) do
			if p ~= v.solid then seen(p, list[2][i], list[3] ~= nil and i > list[3], list[2], i) end
		end
	end
end
local function volume(p) return p.Size.X * p.Size.Y * p.Size.Z end

-- Pushes the panels around a spot inwards. (x, z) is the spot and (nx, nz) the push, both seen from the vehicle.
local function dent(v, x, z, nx, nz, force)
	local deep = math.clamp(force / 70, 0.12, 1.1)
	local reach = 2.5 + deep * 3
	local hurt = v.hurt or { parts = {} }
	v.hurt = hurt
	local spotAt = Vector3.new(x, 0.55 * M, z)
	eachPart(v, function(p, at, person, places, i)
		if person then return end
		local big = math.max(p.Size.X, p.Size.Y, p.Size.Z)
		local away = math.max((at.Position - spotAt).Magnitude - big * 0.35, 0)
		if away > reach then return end
		local much = deep * (1 - away / reach)
		local whole = volume(p) > 60 -- the body itself gives way less than a bumper or a lamp
		if not hurt.parts[p] then hurt.parts[p] = { places = places, i = i, at = at, color = p.Color } end
		local push = much * (whole and 0.35 or 1)
		local turn = whole and 0.02 or 0.35 * much
		places[i] = CFrame.new(nx * push, 0, nz * push) * at * CFrame.Angles(between(-turn, turn), between(-turn, turn), between(-turn, turn))
		if not whole and p.Transparency < 0.5 then
			local c, dark = p.Color, 1 - 0.45 * much
			p.Color = Color3.new(c.R * dark, c.G * dark, c.B * dark)
		end
	end)
	if v.kind ~= "Car" or hurt.scar then return end
	-- A dark crumpled patch where it was hit
	local along = math.abs(nx) > math.abs(nz)
	local wide = math.clamp(0.4 + deep * 0.7, 0.4, 1.1) * M
	local scar = Instance.new("Part")
	scar.Name, scar.Size, scar.Color = "Dent", Vector3.new(along and 0.5 or wide, 0.32 * M, along and wide or 0.5), Color3.fromRGB(38, 38, 41)
	scar.Material, scar.Transparency = Enum.Material.CorrodedMetal, 0
	scar.Anchored, scar.CanCollide, scar.CanQuery, scar.CanTouch, scar.CastShadow = true, false, false, false, false
	scar.Parent = v.solid.Parent
	hurt.scar = scar
	table.insert(v.small, scar)
	table.insert(v.smallAt, CFrame.new(x, 0.62 * M, z) * CFrame.Angles(0, 0, between(-0.12, 0.12)))
end

-- Turns the head of a rider towards a crash they pass. angle is to the left, 0 is straight on.
local HEAD = { Helmet = true, Visor = true, ["Helmet stripe"] = true, Head = true, Hair = true }
local function turnHead(v, angle)
	if not v.people or math.abs(angle - (v.headTurn or 0)) < 0.03 and angle ~= 0 then return end
	if angle == 0 and (v.headTurn or 0) == 0 then return end
	if not v.head then
		v.head = {}
		eachPart(v, function(p, at, person, places, i)
			if person and HEAD[p.Name] then table.insert(v.head, { places = places, i = i, at = at, skull = p.Name == "Helmet" or p.Name == "Head" }) end
		end)
	end
	v.headTurn = angle
	local neck
	for _, h in ipairs(v.head) do if h.skull then neck = h.at.Position end end
	if not neck then return end
	for _, h in ipairs(v.head) do
		h.places[h.i] = angle == 0 and h.at or CFrame.new(neck.X, 0, neck.Z) * CFrame.Angles(0, angle, 0) * CFrame.new(-neck.X, 0, -neck.Z) * h.at
	end
end

-- Takes all dents off a vehicle, for its next life
function Crash.mend(v)
	v.halt, v.looked = nil, nil
	turnHead(v, 0)
	local hurt = v.hurt
	if not hurt then return end
	for p, was in pairs(hurt.parts) do
		was.places[was.i] = was.at
		p.Color = was.color
	end
	if hurt.scar then
		for i, p in ipairs(v.small) do
			if p == hurt.scar then
				table.remove(v.small, i)
				table.remove(v.smallAt, i)
				break
			end
		end
		hurt.scar:Destroy()
	end
	v.hurt = nil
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
local function make(wreck, class, parent)
	local made = Instance.new(class)
	table.insert(wreck.made, made)
	made.Parent = parent
	return made
end
local function weld(wreck, root, p, offset)
	p.CFrame = root.CFrame * offset
	p.Massless, p.Anchored = true, false
	local w = make(wreck, "Weld", p)
	w.Part0, w.Part1, w.C0 = root, p, offset
end
-- A loose joint between two parts at a point in the world
local function joint(wreck, a, b, at)
	local one, two = make(wreck, "Attachment", a), make(wreck, "Attachment", b)
	one.Position, two.Position = a.CFrame:PointToObjectSpace(at), b.CFrame:PointToObjectSpace(at)
	local ball = make(wreck, "BallSocketConstraint", a)
	ball.Attachment0, ball.Attachment1, ball.LimitsEnabled, ball.UpperAngle = one, two, true, 75
	local apart = make(wreck, "NoCollisionConstraint", a)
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
				joint(wreck, holder, q.p, near)
			else
				weld(wreck, root.p, q.p, root.at:Inverse() * q.at)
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
	for _, made in ipairs(wreck.made) do made:Destroy() end
	eachPart(v, function(p)
		p.Anchored, p.CanCollide, p.Massless, p.CollisionGroup = true, false, false, "Default"
		p.CustomPhysicalProperties = nil
		if wreck.clearness[p] then p.Transparency = wreck.clearness[p] end
	end)
	v.width, v.long = wreck.width, wreck.long
	v.crash, v.active = nil, false -- Traffic takes it out of sight and uses it again
	Crash.mend(v)
	for i, w in ipairs(wrecks) do if w == wreck then table.remove(wrecks, i) break end end
end

-- velocity: the vehicle after the hit, spin: turning speed round the upright axis, both in studs and radians per second
local function startWreck(v, velocity, spin, riderVelocity, force)
	if #wrecks >= MOST then clear(wrecks[1].scene and wrecks[2] or wrecks[1]) end
	turnHead(v, 0)
	local bike = v.kind == "Motorbike"
	local wreck = { v = v, born = clock, honkIn = 0.3, asked = {}, debris = {}, made = {}, bodies = {}, riders = {}, loose = {}, clearness = {}, age = 0, force = force, width = v.width, long = v.long, x = v.x, z = v.z, s = v.s, side = v.side }
	local base = v.big[1].CFrame * (v.hurt and v.hurt.parts[v.big[1]] and v.hurt.parts[v.big[1]].at or v.bigAt[1]):Inverse()
	local solid = v.solid.Size
	local size = Vector3.new(solid.X, bike and 1.05 * M or solid.Y + 0.1 * M, bike and v.long * M or solid.Z)
	local body = make(wreck, "Part", v.solid.Parent)
	body.Name, body.Size, body.Transparency = "Wreck", size, 1
	body.CanQuery, body.CanTouch = false, false
	body.CFrame = base * CFrame.new(0, size.Y / 2, 0)
	wreck.body = body
	v.solid.CFrame = v.parked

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
			weld(wreck, body, p, under * at)
		end
	end)
	body.CustomPhysicalProperties = PhysicalProperties.new(0.7, FRICTION, BOUNCE, 100, 1)
	if bike then body.CollisionGroup = "Wreckage" end
	body.CanCollide, body.Anchored = true, false
	local turn = Vector3.new(0, spin, 0)
	if bike then -- tips over to the side it is pushed to
		local look = base.LookVector
		local right = velocity.X * -look.Z + velocity.Z * look.X
		local way = math.abs(right) > 2 and (right > 0 and 1 or -1) or (math.random() < 0.5 and 1 or -1)
		turn = turn + Vector3.new(look.X, 0, look.Z) * (way * math.clamp(6 + force / 25, 7, 11))
	end
	body.AssemblyLinearVelocity = velocity + Vector3.new(0, bike and math.clamp(force * 0.25, 8, 28) or force > WRECK and 10 or 0, 0)
	body.AssemblyAngularVelocity = turn
	if #people > 0 then throwRiders(wreck, people, riderVelocity, force) end
	if force > WRECK then
		local smoke = make(wreck, "ParticleEmitter", body)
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

-- The player comes off -----------------------------------------------------------
local JOINTS = { "Shoulder", "Elbow", "Hip", "Knee" }
-- Lets the arms and legs hang loose. Returns a function that puts everything back.
local function goLimp(character)
	local made, was = {}, {}
	for _, m in ipairs(character:GetDescendants()) do
		if m:IsA("Motor6D") and m.Part0 and m.Part1 then
			local limb = false
			for _, name in ipairs(JOINTS) do if m.Name:find(name, 1, true) then limb = true end end
			if limb then
				local a, b = Instance.new("Attachment"), Instance.new("Attachment")
				a.CFrame, b.CFrame = m.C0, m.C1
				a.Parent, b.Parent = m.Part0, m.Part1
				local ball = Instance.new("BallSocketConstraint")
				ball.Attachment0, ball.Attachment1, ball.LimitsEnabled, ball.UpperAngle = a, b, true, 80
				ball.Parent = m.Part0
				local apart = Instance.new("NoCollisionConstraint")
				apart.Part0, apart.Part1 = m.Part0, m.Part1
				apart.Parent = m.Part0
				for _, x in ipairs({ a, b, ball, apart }) do table.insert(made, x) end
				table.insert(was, { m, m.Part1, m.Part1.CanCollide })
				m.Enabled = false
				m.Part1.CanCollide = true
			end
		end
	end
	return function()
		for _, w in ipairs(was) do w[1].Enabled, w[2].CanCollide = true, w[3] end
		for _, x in ipairs(made) do x:Destroy() end
	end
end

local rise -- gets the player back on their feet
local function throwPlayer(root, bikeVelocity, flight, force, other)
	local character = player.Character
	local humanoid = character and character:FindFirstChild("Humanoid")
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp then return end
	down, shake = true, nil
	Crash.lastHit = force
	-- The bike tumbles on by itself
	for _, name in ipairs({ "Velocity", "Upright" }) do -- by FindFirstChild: root.Velocity is an old property of parts
		local drive = root:FindFirstChild(name)
		if drive then drive.Enabled = false end
	end
	for _, p in ipairs(root.Parent:GetChildren()) do
		if p.Name == "Contact" then p.CustomPhysicalProperties = PhysicalProperties.new(1, 0.15, 0.1, 100, 1) end
	end
	root.CanCollide = true
	root.AssemblyLinearVelocity = bikeVelocity + Vector3.new(0, math.clamp(force * 0.2, 8, 22), 0)
	local look, way = root.CFrame.LookVector, math.random() < 0.5 and 1 or -1
	root.AssemblyAngularVelocity = Vector3.new(look.X, 0, look.Z) * (way * 8) + Vector3.new(0, between(-5, 5), 0)

	-- Back a bit before the crash, not in the middle of it
	local pos, came = root.Position, flat(flight.X, flight.Z)
	local function before()
		if came.Magnitude < 1 then return pos end
		-- What you hit slides on: counted from where it lies now, or you would come back much further away
		local on = other and other.crash and (flat(other.x - pos.X, other.z - pos.Z)):Dot(came.Unit) or 0
		return pos + came.Unit * (math.clamp(on, 0, 40 * M) - BACK * M)
	end
	local getUp
	local function mine()
		rise, down, clearSpot = nil, false, true
		if getUp then getUp() end
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
		humanoid.PlatformStand = false
		if player.Character ~= character or humanoid.Health <= 0 then return false end
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		return true
	end
	rise = mine
	task.spawn(function()
		humanoid.Sit = false
		for try = 1, 20 do
			if not humanoid.SeatPart then break end
			if try == 5 then humanoid.Jump = true end
			task.wait()
		end
		if rise ~= mine then return end
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false) -- or falling onto the seat would seat them again
		humanoid.PlatformStand = true
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		getUp = goLimp(character)
		hrp.AssemblyLinearVelocity = flight + Vector3.new(0, math.clamp(18 + force * 0.42, 34, 62), 0)
		local spin = math.clamp(force / 10, 4, 10)
		-- Head over heels in the direction of flight
		local along = flight.Magnitude > 1 and flight.Unit or Vector3.new(0, 0, -1)
		hrp.AssemblyAngularVelocity = Vector3.new(along.Z, 0, -along.X) * spin + Vector3.new(0, between(-2, 2), 0)
		task.wait(DOWN)
		if rise == mine and mine() and Crash.back then Crash.back(before()) end
	end)
end
-- Gets the player up at once, for when they restart or skip ahead while lying down
function Crash.standUp() if rise then rise() end end
function Crash.isDown() return down end

-- Hits -----------------------------------------------------------------------------
-- When and how two flat boxes meet within `soon` seconds. The box of the bike is at (x, z), facing (lx, lz); the other at
-- (ox, oz), facing (ex, ez). (vx, vz) is the speed of the bike as seen from the other one. ownLong, ownWide: for another box than the bike.
-- Returns the direction of the hit from the bike to the other, and the closing speed.
local HALF_LONG, HALF_WIDE = 3.1, 1.1
local function meet(x, z, lx, lz, ox, oz, ex, ez, halfLong, halfWide, vx, vz, soon, ownLong, ownWide)
	ownLong, ownWide = ownLong or HALF_LONG, ownWide or HALF_WIDE
	local rx, rz = ox - x, oz - z
	local enter, shallow = -1, -math.huge
	local nx, nz, closing
	for i = 1, 4 do
		local ax, az
		if i == 1 then ax, az = lx, lz elseif i == 2 then ax, az = -lz, lx elseif i == 3 then ax, az = ex, ez else ax, az = -ez, ex end
		local apart = rx * ax + rz * az
		if apart < 0 then ax, az, apart = -ax, -az, -apart end
		local reach = ownLong * math.abs(lx * ax + lz * az) + ownWide * math.abs(-lz * ax + lx * az)
			+ halfLong * math.abs(ex * ax + ez * az) + halfWide * math.abs(-ez * ax + ex * az)
		local gap, speed = apart - reach, vx * ax + vz * az
		if gap > 0 then
			if speed <= 0 or gap / speed > soon then return nil end
			if gap / speed > enter then enter, nx, nz, closing = gap / speed, ax, az, speed end
		elseif enter < 0 and gap > shallow then
			shallow, nx, nz, closing = gap, ax, az, speed
		end
	end
	return nx, nz, closing
end
Crash.meet = meet

-- The spot on the outline of v closest to (x, z): first as v sees it (to the right, to the back), then from its middle in
-- the directions of the map
local function spotOn(v, x, z)
	local fx, fz = -math.sin(v.yaw), -math.cos(v.yaw)
	local bx, bz = x - v.x, z - v.z
	local halfWide, halfLong = v.solid.Size.X / 2, v.solid.Size.Z / 2
	local cx = math.clamp(bx * -fz + bz * fx, -halfWide, halfWide)
	local cz = math.clamp(-(bx * fx + bz * fz), -halfLong, halfLong)
	return cx, cz, cx * -fz - cz * fx, cx * fx - cz * fz, fx, fz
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
	sound("skid", Vector3.new(v.x, v.y + 2, v.z), 1)
	startWreck(v, velocity, -side * between(2, 4.5), velocity * 0.9, strength)
	v.crash.slipped = across and "across" or "roadside"
end

local function hit(v, root, going, nx, nz, closing, ox, oz, big)
	local mass = big and big.mass or PLAYER_MASS
	local kmh = closing / KMH
	local rx, rz = going.X - ox, going.Z - oz
	local tx, tz = rx - nx * closing, rz - nz * closing
	local sliding = math.sqrt(tx * tx + tz * tz)
	local force = kmh + SCRAPE * sliding / KMH
	if kmh < 2 or force < TOUCH then return nil end
	-- Someone who drives into you while you stand still slams on the brakes: that is never more than a bump
	local standing = going.Magnitude < STANDING * KMH
	if standing then force = math.min(force, FALL - 1) end
	-- Bumped by the bus already and still in its way: goes over or is shoved aside, a bus does not stop for it
	if big and v.halt and going.Magnitude > 20 * KMH then force = math.max(force, FALL + 1) end
	v.hitAt = clock

	-- Action and reaction: the same push on both, shared out by weight
	local other = massOf(v)
	local push = (1 + BOUNCE) * closing * mass * other / (mass + other)
	local grip = sliding > 0.1 and math.min(SLIDE * push, sliding * math.min(mass, other) * 0.5) / sliding or 0
	local px, pz = nx * push + tx * grip, nz * push + tz * grip
	local pos = root.Position
	-- Where on the vehicle: the spot on its outline closest to the front of the bike, seen from the vehicle
	local look = root.CFrame.LookVector
	local halfWide, halfLong = v.solid.Size.X / 2, v.solid.Size.Z / 2
	local fromX, fromZ = pos.X + look.X * 2.5, pos.Z + look.Z * 2.5
	if big then -- the spot on the outline of the bus closest to the vehicle
		local ahead = math.clamp((v.x - pos.X) * look.X + (v.z - pos.Z) * look.Z, -big.long, big.long)
		local aside = math.clamp((v.z - pos.Z) * look.X - (v.x - pos.X) * look.Z, -big.wide, big.wide)
		fromX, fromZ = pos.X + look.X * ahead - look.Z * aside, pos.Z + look.Z * ahead + look.X * aside
	end
	local cx, cz, wx, wz, fx, fz = spotOn(v, fromX, fromZ)
	local inertia = other * (halfWide * halfWide + halfLong * halfLong) / 3
	local spin = (wz * px - wx * pz) / inertia
	impact(Vector3.new(v.x + wx, pos.Y, v.z + wz), force, sliding > closing * 3)

	-- The hit as the vehicle sees it, for the dent
	local inX, inZ = nx * -fz + nz * fx, -(nx * fx + nz * fz)
	if v.kind == "Car" or force > FALL then dent(v, cx, cz, inX, inZ, force) end
	-- Pushed sideways at speed: can lose control, more often the faster it goes and the harder the push
	local ownKmh = (v.lately or v.speed) / KMH -- the brakes were slammed on just before, and that is when it skids
	local aside = (nz * v.dx - nx * v.dz) * v.dir * kmh -- the push to its right, km/h
	-- You cut in and it runs into you with its nose: that throws it off as well, only less
	local unsettled = math.max(math.abs(aside), cz < -halfLong * 0.7 and ownKmh > going.Magnitude / KMH and kmh * 0.6 or 0)
	local slips = not v.crash and not standing and force < WRECK and #wrecks < MOST and ownKmh > SLIP_FROM and unsettled > 4
		and math.random() < SLIP * math.clamp((ownKmh - SLIP_FROM) / 20, 0.3, 1) * math.min(unsettled / 12, 1)
	local own = Vector3.new(ox, 0, oz)
	local shove = flat(px / other, pz / other)
	if v.crash then
		local body = v.crash.body
		body.AssemblyLinearVelocity = body.AssemblyLinearVelocity + shove
		body.AssemblyAngularVelocity = body.AssemblyAngularVelocity + Vector3.new(0, spin, 0)
	elseif slips then
		slip(v, aside, force)
	elseif force < FALL then
		-- Bumped: rocks, brakes to a halt and honks
		v.speed = math.max(v.speed + (shove.X * v.dx + shove.Z * v.dz) * v.dir, 0)
		if standing then v.speed = math.min(v.speed, 5 * KMH) end
		v.halt = between(HALT[1], HALT[2])
		if v.kind == "Motorbike" then v.lean = (cx > 0 and 1 or -1) * math.clamp(force / 60, 0.12, 0.45) end
	else
		if force > WRECK then -- a hard hit never lands so exactly in the middle that a car does not spin
			local least = math.clamp(force / 32, 2, 4)
			if math.abs(spin) < least then spin = (spin < 0 and -1 or 1) * least end
			shove = shove * 1.3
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

	local after = flat(going.X - px / mass, going.Z - pz / mass)
	if big then return math.max(after.X * look.X + after.Z * look.Z, 0) end
	if force > THROWN then
		-- The rider flies on where the bike stops
		throwPlayer(root, after, flat(going.X * 0.7 - px / PLAYER_MASS * 0.15, going.Z * 0.7 - pz / PLAYER_MASS * 0.15), force, v)
		return nil
	end
	local speed = math.max(after.X * look.X + after.Z * look.Z, 0)
	local side = after - flat(look.X, look.Z) * speed
	if side.Magnitude > 14 then side = side.Unit * 14 end
	shake = { age = 0, push = side, lean = math.rad(math.clamp(force * 0.6, 4, 24)), way = math.random() < 0.5 and 1 or -1 }
	return speed
end

-- Every frame while the player rides. root: the bike's root, going: the velocity it is meant to have.
-- big: Crash.BUS when they drive the bus.
-- Returns nothing in normal riding. After a light hit: { speed = drop to this, push = sideways velocity, lean = wobble }.
function Crash.ride(dt, root, going, big)
	if down then return nil end
	if root ~= lastRoot then
		lastRoot, shake, safeUntil = root, nil, clock + 2
		for _, p in ipairs(root.Parent:GetChildren()) do
			if p.Name == "Contact" then p.CollisionGroup = "Bike" end
		end
		if clearSpot or big then -- back after a crash: nobody stands where the bike comes down
			for _, v in ipairs(vehicles) do
				if v.active and v.x and (flat(v.x, v.z) - flat(root.Position.X, root.Position.Z)).Magnitude < (big and 10 or 4.5) * M then
					if not v.crash then v.active = false elseif not v.crash.scene then clear(v.crash) end
				end
			end
			clearSpot = false
		end
	end
	local speed
	if clock > safeUntil then
		local pos, look = root.Position, root.CFrame.LookVector
		local flatLook = math.max(math.sqrt(look.X * look.X + look.Z * look.Z), 0.001)
		local lx, lz = look.X / flatLook, look.Z / flatLook
		local reach = 18 + (big and big.long or 0)
		for _, v in ipairs(vehicles) do
			local close = v.active and v.x and v.yaw and math.abs(v.x - pos.X) < reach and math.abs(v.z - pos.Z) < reach and math.abs(pos.Y - v.y) < 9
			if close and not (v.crash and v.kind == "Motorbike") and clock - (v.hitAt or -10) > (big and 0.25 or 0.8) then
				local ox, oz = velocityOf(v)
				local nx, nz, closing = meet(pos.X, pos.Z, lx, lz, v.x, v.z, -math.sin(v.yaw), -math.cos(v.yaw),
					v.solid.Size.Z / 2, v.solid.Size.X / 2, going.X - ox, going.Z - oz, math.max(dt * 1.5, 1 / 40), big and big.long, big and big.wide)
				if nx and closing > 0 then
					speed = hit(v, root, going, nx, nz, closing, ox, oz, big) or speed
					if down then return nil end
				end
			end
		end
	end
	if big then return speed and { speed = speed, push = Vector3.new(0, 0, 0), lean = 0 } or nil end
	if not shake then return nil end
	shake.age = shake.age + dt
	local left = 1 - shake.age / 1.1
	if left <= 0 then
		shake = nil
		return nil
	end
	return { speed = speed, push = shake.push * (left * left), lean = shake.way * shake.lean * left * math.sin(shake.age * 17) }
end

-- Traffic ---------------------------------------------------------------------------
-- all: the list of vehicles, which this keeps looking at. honkWith(v): makes one vehicle honk.
-- pose and pointAt: where the road is, as Traffic knows it.
function Crash.traffic(all, honkWith, pose, pointAt)
	vehicles, honk = all, honkWith or honk
	if pose then Scene.traffic(all, pose, pointAt) end
end

-- The most v likes to drive here: people slow down to look at a crash, and turn their heads
function Crash.look(v, dt)
	local most, x, z = Scene.look(v, dt)
	local angle = 0
	if x and v.yaw then
		angle = math.clamp((math.atan2(-x, -z) - v.yaw + math.pi) % (2 * math.pi) - math.pi, -1.2, 1.2)
	end
	local turned = v.headTurn or 0
	if angle ~= turned then
		local next = turned + math.clamp(angle - turned, -3 * dt, 3 * dt)
		if angle == 0 and math.abs(next) < 0.03 then next = 0 end
		turnHead(v, next)
	end
	return most
end

-- How far a vehicle can drive before a wreck that is not in its own queue: one on a crossing road or in the other direction
function Crash.ahead(v)
	local free = math.huge
	for _, wreck in ipairs(wrecks) do
		local o = wreck.v
		if o ~= v and (o.path ~= v.path or o.dir ~= v.dir) and math.abs(o.y - v.y) < 4 * M then
			local x, z = o.x - v.x, o.z - v.z
			local forward = (x * v.dx + z * v.dz) * v.dir
			local across = math.abs(z * v.dx - x * v.dz)
			if forward > 0 and across < (math.min(o.width, o.long) + v.width) / 2 * M then
				free = math.min(free, forward - (math.max(o.width, o.long) + v.long) / 2 * M - 1.2 * M)
			end
		end
	end
	return math.min(free, Crash.clear(v))
end
-- The same for everything else on the road: people, loose parts and the ambulance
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
	local function put(x, y, z, dx, dz, width, long, what, speed)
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
	end
	local scene
	for _, wreck in ipairs(wrecks) do
		if wreck.scene then scene = wreck end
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
	if scene then
		Scene.inTheWay(function(x, z, width, long, dx, dz) put(x, scene.v.y, z, dx or scene.v.dx, dz or scene.v.dz, width, long, dx and "ambulance" or "person") end)
	end
	local me = down and wrecks[#wrecks] and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if me then put(me.Position.X, wrecks[#wrecks].v.y, me.Position.Z, 1, 0, 1.4, 1.4, "player", me.AssemblyLinearVelocity) end
	for i = #Crash.obstacles, count + 1, -1 do Crash.obstacles[i] = nil end
	for i = #flying, flown + 1, -1 do flying[i] = nil end
end

-- Others that crash into it ---------------------------------------------------
-- One of the two after a hit. (nx, nz) is the way it is pushed, push the momentum, (x, z) where the other one is
local function struck(v, x, z, nx, nz, push, force)
	local cx, cz, wx, wz, fx, fz = spotOn(v, x, z)
	local mass = massOf(v)
	local size = v.solid.Size
	local spin = (wz * nx - wx * nz) * push / (mass * (size.X * size.X + size.Z * size.Z) / 12)
	local shove = flat(nx * push / mass, nz * push / mass)
	if v.kind == "Car" or force > FALL then dent(v, cx, cz, nx * -fz + nz * fx, -(nx * fx + nz * fz), force) end
	if v.crash then
		local body = v.crash.body
		body.AssemblyLinearVelocity = body.AssemblyLinearVelocity + shove
		body.AssemblyAngularVelocity = body.AssemblyAngularVelocity + Vector3.new(0, math.clamp(spin, -4, 4), 0)
	elseif force < (v.kind == "Car" and WRITTEN_OFF or FALL) or #wrecks >= MOST then
		v.speed = math.max(v.speed + (shove.X * v.dx + shove.Z * v.dz) * v.dir, 0)
		v.halt = between(HALT[1], HALT[2])
		if v.kind == "Motorbike" then v.lean = (cx > 0 and 1 or -1) * 0.4 end
	else
		local ox, oz = velocityOf(v)
		startWreck(v, flat(ox, oz) + shove, math.clamp(spin, -5, 5), flat(ox, oz) * 0.9 + shove * 0.5, force)
	end
	v.late = nil
	honk(v)
end
local function clash(a, b, soon)
	if clock - math.max(a.crash and -10 or a.clashed or -10, b.crash and -10 or b.clashed or -10) < 0.8 then return end
	if math.abs(a.x - b.x) > 14 * M or math.abs(a.z - b.z) > 14 * M or math.abs(a.y - b.y) > 9 then return end
	local ax, az = velocityOf(a)
	local bx, bz = velocityOf(b)
	local one, two = a.solid.Size, b.solid.Size
	local nx, nz, closing = meet(a.x, a.z, -math.sin(a.yaw), -math.cos(a.yaw), b.x, b.z, -math.sin(b.yaw), -math.cos(b.yaw),
		two.Z / 2, two.X / 2, ax - bx, az - bz, soon, one.Z / 2, one.X / 2)
	if not nx or closing < TOUCH * KMH then return end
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
			if wreck.slipped and not wreck.dreamer and age > 0.6 and age < 7 and #wrecks < MOST then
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
					sound("skid", Vector3.new(v.x, v.y + 2, v.z), math.clamp(late.speed / (70 * KMH), 0.3, 1))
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
	-- You cut in so close that a fast driver gets a fright and loses control without a touch
	if lastRoot and lastRoot.Parent and not down then
		for _, v in ipairs(vehicles) do
			-- the speed it had a moment ago: follows a rise at once, a fall slowly
			v.lately = v.active and math.max(v.speed, (v.lately or 0) - 3 * M * dt) or nil
			local startled = v.active and not v.crash and (v.startled or 0) > 0
			if startled and not v.frightened and (v.lately or v.speed) > 35 * KMH and #wrecks < MOST and math.random() < STARTLED then
				local p = lastRoot.Position
				slip(v, ((p.Z - v.z) * v.dx - (p.X - v.x) * v.dz) * v.dir > 0 and -1 or 1, FALL)
			end
			v.frightened = startled
		end
	end
end

RunService.Heartbeat:Connect(function(dt)
	clock = clock + dt
	Scene.step(math.min(dt, 0.1))
	for s, fade in pairs(fades) do
		local left = fade.ends - clock
		if left < fade.over then s.Volume = fade.volume * math.max(left / fade.over, 0) end
		if left < 0 then fades[s] = nil end
	end
	listObstacles()
	others(math.min(dt, 0.1))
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
	end
end)

return Crash
