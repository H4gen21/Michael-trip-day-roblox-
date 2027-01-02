-- What happens when the player's motorbike hits traffic, on the player's own side: it notices the hit, throws the player
-- off or makes them wobble right away, and makes the sounds. The outcome follows from the speed and direction of the hit
-- between the two (CrashParts), not from the player's speed alone. What becomes of the vehicle is up to the server
-- (CrashServer), which is told about the hit, so that everyone sees the same.
-- Traffic hands over its vehicles with Crash.traffic, BikeClient calls Crash.ride every frame.
local BACK = 15 -- metres before the crash where the player gets the bike back
local KNOCK = 0.6 -- seconds a vehicle is drawn as pushed away until the server says what became of it
local SHOVED = 0.6 -- how long a vehicle that another one shoves slides on their screen, seconds; longer than the time between two of those messages

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Parts = require(ReplicatedStorage:WaitForChild("CrashParts"))
local View = require(ReplicatedStorage:WaitForChild("CrashView"))
local FALL, THROWN, WRECK, DOWN = Parts.FALL, Parts.THROWN, Parts.WRECK, Parts.DOWN
local player = Players.LocalPlayer
local M = Route.StudsPerMetre

local Crash = { BUS = Parts.BUS, meet = Parts.meet, carOf = Parts.carOf }
local vehicles, event = {}, nil
local clock, down, safeUntil, clearSpot = 0, false, 0, false
local shake -- the player's wobble after a light hit
local lastRoot

local function flat(x, z) return Vector3.new(x, 0, z) end
local function between(a, b) return a + math.random() * (b - a) end
local function velocityOf(v)
	if v.crash then return v.crash.vx, v.crash.vz end
	return v.dx * v.dir * v.speed, v.dz * v.dir * v.speed
end

-- Sounds and sparks ----------------------------------------------------------
-- Recordings from Roblox's Creator Store, some played together: a big crash is metal and glass. Each layer: asset id,
-- volume, pitch, and from which second to which second of the recording. They are not equally loud: measured in Studio, the
-- metal crash peaks at 278, the impact at 98, the glass at 153 and the fall at 97. The tyres
-- start at 0.1 s, peak at 269 and are loud until 1.2 s.
-- map/sounds/crashes.wav, made by map/sounds/crashes.py, has them all as well, for when nothing in the store fits: upload
-- it and put its id in SOUNDS. at: where each one starts and ends in that file, as crashes.py prints them.
local SOUNDS = "" -- "rbxassetid://..."
local METAL_CRASH, METAL_IMPACT, METAL_BENDS = 9116546593, 9116669896, 9116554136
local GLASS, THUD, TYRES = 9113850618, 9113471570, 9120397746
local KINDS = {
	scrape = { volume = 0.35, at = { { 0.000, 0.550 }, { 0.670, 1.220 } }, layers = { { METAL_BENDS, 0.25, 1.5, 0.5, 1.1 } } },
	knock = { volume = 0.4, at = { { 1.340, 1.640 }, { 1.760, 2.060 } }, layers = { { THUD, 1.2, 1.25, 4.7, 5.3 } } },
	crunch = { volume = 0.8, at = { { 2.180, 2.980 }, { 3.100, 3.900 } }, layers = { { METAL_IMPACT, 1.6, 0.9, 0, 0.5 }, { METAL_CRASH, 0.35, 1.15, 0.15, 0.9 }, { METAL_BENDS, 0.45, 1.1, 0.5, 1.2 } } },
	crash = { volume = 1.3, at = { { 4.020, 5.920 }, { 6.040, 7.940 } }, layers = { { METAL_CRASH, 1.1, 0.95, 0.15, 2.2 }, { GLASS, 1.2, 0.9, 0.1, 0.8 }, { METAL_BENDS, 0.35, 0.9, 8.1, 9 } } },
	-- Speed bumps (SpeedBumps.lua): the wheels, the rider back on the seat, the whole bike back on the road, and a rumble strip
	thump = { volume = 0.5, at = { { 1.340, 1.640 }, { 1.760, 2.060 } }, layers = { { THUD, 1.3, 0.8, 4.7, 5.3 } } },
	seat = { volume = 0.3, at = { { 1.340, 1.640 }, { 1.760, 2.060 } }, layers = { { THUD, 0.7, 1.05, 4.7, 5.3 } } },
	landing = { volume = 0.8, at = { { 1.340, 1.640 }, { 1.760, 2.060 } }, layers = { { THUD, 1.8, 0.65, 4.7, 5.3 }, { METAL_BENDS, 0.25, 1.4, 0.5, 1 } } },
	rattle = { volume = 0.2, at = { { 1.340, 1.640 }, { 1.760, 2.060 } }, layers = { { THUD, 0.4, 1.7, 4.7, 5 } } },
	skid = { volume = 0.5, at = { { 8.060, 9.360 }, { 9.480, 10.780 } }, layers = { { TYRES, 0.42, 0.95, 0.1, 1.6 } } },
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
Crash.sound = sound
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

-- The player comes off -----------------------------------------------------------
local JOINTS = { "Shoulder", "Elbow", "Hip", "Knee" }
-- Lets the arms and legs hang loose. Returns a function that puts everything back.
local function goLimp(character)
	local made, was, loose = {}, {}, {}
	for _, m in ipairs(character:GetDescendants()) do
		local limb = false
		for _, name in ipairs(JOINTS) do if m.Name:find(name, 1, true) then limb = true end end
		if limb and m:IsA("AnimationConstraint") then
			-- The newer avatar joints: such a body has ball joints of its own, which hold it together from here
			if m.Enabled then
				m.Enabled = false
				table.insert(loose, m)
			end
		elseif limb and m:IsA("Motor6D") and m.Part0 and m.Part1 then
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
	return function()
		for _, w in ipairs(was) do w[1].Enabled, w[2].CanCollide = true, w[3] end
		for _, m in ipairs(loose) do m.Enabled = true end
		for _, x in ipairs(made) do x:Destroy() end
	end
end

local rise -- gets the player back on their feet
-- The player flies off what they sit on, and gets up after a while. back(): what happens then, if anything
local function throwRider(flight, force, back)
	local character = player.Character
	local humanoid = character and character:FindFirstChild("Humanoid")
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp then return false end
	down, shake = true, nil
	Crash.lastHit = force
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
		local off, from, since = flight + Vector3.new(0, math.clamp(18 + force * 0.42, 34, 62), 0), hrp.Position, os.clock()
		hrp.AssemblyLinearVelocity = off
		-- Who sat behind was moved by the rider's computer until now: a push is lost until their own one has taken over
		while not back and rise == mine and (hrp.Position - from).Magnitude < 3 and os.clock() - since < 0.8 do
			task.wait()
			hrp.AssemblyLinearVelocity = off
		end
		if rise ~= mine then return end
		local spin = math.clamp(force / 10, 4, 10)
		-- Head over heels in the direction of flight
		local along = flight.Magnitude > 1 and flight.Unit or Vector3.new(0, 0, -1)
		hrp.AssemblyAngularVelocity = Vector3.new(along.Z, 0, -along.X) * spin + Vector3.new(0, between(-2, 2), 0)
		task.wait(DOWN)
		if rise == mine and mine() and back then back() end
	end)
	return true
end
-- For who sat behind the rider: they get up where they lie
function Crash.throwOff(flight, force)
	if not down then throwRider(flight, force) end
end
local function throwPlayer(root, bikeVelocity, flight, force, other)
	-- Back a bit before the crash, not in the middle of it
	local pos, came = root.Position, flat(flight.X, flight.Z)
	local function before()
		if came.Magnitude < 1 then return pos end
		-- What you hit slides on: counted from where it lies now, or you would come back much further away
		local on = other and other.crash and (flat(other.x - pos.X, other.z - pos.Z)):Dot(came.Unit) or 0
		return pos + came.Unit * (math.clamp(on, 0, 40 * M) - BACK * M)
	end
	if not throwRider(flight, force, function() if Crash.back then Crash.back(before()) end end) then return end
	if Crash.thrown then Crash.thrown(flight, force) end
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
end
-- The player comes off by themselves, without hitting anyone: a speed bump taken much too fast. force: their speed in km/h
function Crash.fall(root, going, force)
	if down then return end
	impact(root.Position, math.clamp(force, FALL, WRECK - 1), false)
	throwPlayer(root, going * 0.8, going * 0.75, force)
end
-- Gets the player up at once, for when they restart or skip ahead while lying down
function Crash.standUp() if rise then rise() end end
function Crash.isDown() return down end

-- Hits -----------------------------------------------------------------------------
-- Returns the speed the player keeps, or nothing when it was nothing or they come off
local function hit(v, root, going, nx, nz, closing, ox, oz, big)
	local force, px, pz, sliding = Parts.blow(v, going, ox, oz, nx, nz, closing, big)
	if not force then return nil end
	v.hitAt, v.halt = clock, true
	local pos, look = root.Position, root.CFrame.LookVector
	event:FireServer("hit", v.id, v.life, going, pos.X - v.x, pos.Z - v.z, look.X, look.Z, nx, nz)
	local _, _, wx, wz = Parts.spotOn(v, pos.X + look.X * 2.5, pos.Z + look.Z * 2.5)
	impact(Vector3.new(v.x + wx, pos.Y, v.z + wz), force, sliding > closing * 3)
	local plows = Parts.plows(big, v, going.Magnitude)
	if big and (plows or not big.car) then
		-- The bus ploughs on at its speed; the vehicle is drawn flying off until the server says where it went
		if not v.crash and force > FALL then
			local flatLook = math.max(math.sqrt(look.X * look.X + look.Z * look.Z), 0.001)
			local lx, lz = look.X / flatLook, look.Z / flatLook
			local kx, kz = Parts.busThrow(going, lx, lz, nx, nz, Parts.busSide(v, pos.X, pos.Z, lx, lz), big.car and Parts.CAR_THROW)
			v.knock = { left = KNOCK, x = kx, z = kz }
		end
		-- A car shakes from it, but goes on as fast as it went
		if big.car then shake = { age = 0, push = Vector3.new(0, 0, 0), lean = math.rad(math.clamp(force * 0.03, 0.5, 2)), force = force, way = math.random() < 0.5 and 1 or -1, bump = true } end
		return nil
	end
	if not v.crash and force > FALL then
		local mass = Parts.massOf(v)
		v.knock = { left = KNOCK, x = ox + px / mass, z = oz + pz / mass }
	end

	local mass = big and big.mass or Parts.PLAYER_MASS -- the rider's own weight: the local mass above only lives inside its if block
	local after = flat(going.X - px / mass, going.Z - pz / mass)
	if force > THROWN and not big then
		-- The rider flies on where the bike stops
		throwPlayer(root, after, flat(going.X * 0.7 - px / mass * 0.15, going.Z * 0.7 - pz / mass * 0.15), force, v)
		return nil
	end
	local speed = after.X * look.X + after.Z * look.Z
	if not big then speed = math.max(speed, 0) end
	local side = after - flat(look.X, look.Z) * speed
	if side.Magnitude > 14 then side = side.Unit * 14 end
	shake = { age = 0, push = side, lean = math.rad(big and math.clamp(force * 0.12, 1, 7) or math.clamp(force * 0.6, 4, 24)), force = force, way = math.random() < 0.5 and 1 or -1 }
	return speed
end

-- Every frame while the player rides. root: the bike's root, going: the velocity it is meant to have.
-- big: Crash.BUS when they drive the bus, Crash.carOf its box for a car.
-- Returns nothing in normal riding. After a light hit: { speed = drop to this, push = sideways velocity, lean = wobble }.
local lastX, lastZ -- where the bus pointed a frame ago
function Crash.ride(dt, root, going, big)
	if down then return nil end
	if root ~= lastRoot then
		lastRoot, shake, safeUntil = root, nil, clock + 2
		for _, p in ipairs(root.Parent:GetChildren()) do
			-- The driven bus rolls through traffic and wrecks: see BikeServer
			if p.Name == "Contact" then p.CollisionGroup = root.Parent:FindFirstChild("Body") and "DrivenBus" or root.Parent:FindFirstChild("Shell") and "DrivenCar" or "Bike" end
		end
		if (clearSpot or big) and event then -- back after a crash: nobody stands where the bike comes down
			event:FireServer("clear")
			clearSpot = false
		end
	end
	local speed, held
	if clock > safeUntil and event then
		local pos, look = root.Position, root.CFrame.LookVector
		local flatLook = math.max(math.sqrt(look.X * look.X + look.Z * look.Z), 0.001)
		local lx, lz = look.X / flatLook, look.Z / flatLook
		local reach = 18 + (big and big.long or 0)
		-- A bus that turns swings its nose sideways, up to 3 m/s: that counts as much as its speed
		local swing = 0
		if big and lastX then swing = math.clamp((lastX * lz - lastZ * lx) / math.max(dt, 1 / 240), -1.5, 1.5) end
		lastX, lastZ = lx, lz
		for _, v in ipairs(vehicles) do
			local close = v.active and v.x and v.yaw and math.abs(v.x - pos.X) < reach and math.abs(v.z - pos.Z) < reach and math.abs(pos.Y - v.y) < 9
			local rested = clock - (v.hitAt or -10) > (big and (going.Magnitude > 20 * M / 3.6 and 0.1 or 0.25) or 0.8)
			if close and not (v.crash and v.kind == "Motorbike") and (rested or big and not v.crash) then
				local ox, oz = velocityOf(v)
				local sx, sz = 0, 0
				if swing ~= 0 then
					local ahead = math.clamp((v.x - pos.X) * lx + (v.z - pos.Z) * lz, -big.long, big.long)
					sx, sz = -lz * swing * ahead, lx * swing * ahead
				end
				local nx, nz, closing = Parts.meet(pos.X, pos.Z, lx, lz, v.x, v.z, -math.sin(v.yaw), -math.cos(v.yaw),
					v.size.Z / 2, v.size.X / 2, going.X + sx - ox, going.Z + sz - oz, math.max(dt * 1.5, 1 / 40), big and big.long, big and big.wide)
				if nx and closing > 0 then
					if rested then speed = hit(v, root, going + Vector3.new(sx, 0, sz), nx, nz, closing, ox, oz, big) or speed end
					if down then return nil end
					-- Backwards, a slow bus stops against what it touched, so that it does not back through it
					local along = going.X * lx + going.Z * lz
					if big and not big.car and not v.crash and along < 0 and -along < 20 * M / 3.6 then
						speed = math.min(speed or math.huge, -along) * math.exp(-20 * dt) * -1
						if math.abs(speed) < M then speed = 0 end
						held = -1
					end
				end
			end
		end
	end
	if big and not big.car then return speed and { speed = speed, held = held, push = Vector3.new(0, 0, 0), lean = 0 } or nil end
	if not shake then return nil end
	shake.age = shake.age + dt
	local bump = shake.bump
	shake.bump = nil
	local left = 1 - shake.age / 1.1
	if left <= 0 then
		shake = nil
		return nil
	end
	return { speed = speed, push = shake.push * (left * left), lean = shake.way * shake.lean * left * math.sin(shake.age * 17), bump = bump }
end

-- Traffic ---------------------------------------------------------------------------
-- all: the list of vehicles, by number, which this keeps looking at. tell: the event to the server
function Crash.traffic(all, tell) vehicles, event = all, tell end
function Crash.vehicles() return vehicles end

-- People who pass a crash turn their heads
function Crash.heads(v, dt)
	local x, z = View.attraction(v.x, v.y, v.z)
	local angle = 0
	if x and (x * v.dx + z * v.dz) * v.dir > -6 * M then
		angle = math.clamp((math.atan2(-x, -z) - v.yaw + math.pi) % (2 * math.pi) - math.pi, -1.2, 1.2)
	end
	local turned = v.headTurn or 0
	if angle ~= turned then
		local next = turned + math.clamp(angle - turned, -3 * dt, 3 * dt)
		if angle == 0 and math.abs(next) < 0.03 then next = 0 end
		Parts.turnHead(v, next)
	end
end

-- What the server says about crashes
local news = {}
function news.impact(at, force, sliding) impact(at, force, sliding) end
function news.skid(id, loudness)
	local v = vehicles[id]
	if v and v.x then sound("skid", Vector3.new(v.x, v.y + 2, v.z), loudness) end
end
function news.dent(id, life, this)
	local v = vehicles[id]
	if not v then return end
	if v.dentsOf ~= life then v.dents, v.dentsOf = {}, life end
	table.insert(v.dents, this)
	if v.big and v.life == life then Parts.dent(v, table.unpack(this)) end
end
function news.rock(id, lean)
	local v = vehicles[id]
	if v then v.lean = lean end
end
-- Shoved by another vehicle: slides along with where the server has it for a moment, instead of steering there
function news.shove(id, life)
	local v = vehicles[id]
	if not v or not v.active or v.crash or v.life ~= life or not v.x then return end
	if not v.knock then v.knock = { follow = true } end
	if v.knock.follow then v.knock.left = SHOVED end
end
news.say = View.say
function Crash.hear(what, ...)
	if news[what] then news[what](...) end
end

RunService.Heartbeat:Connect(function(dt)
	clock = clock + dt
	View.step(math.min(dt, 0.1))
	for s, fade in pairs(fades) do
		local left = fade.ends - clock
		if left < fade.over then s.Volume = fade.volume * math.max(left / fade.over, 0) end
		if left < 0 then fades[s] = nil end
	end
end)

return Crash
