-- The player's vehicle on speed bumps and rumble strips (RouteData.Bumps). Slowly it is a gentle rock. Too fast, the rider
-- is thrown up off the seat and comes down hard. Much too fast, the motorbike leaves the ground, and then it is luck: it lands well,
-- it lands in a death wobble that the rider has to catch (DeathWobble), or it throws the rider off at once (Crash). Cars and the bus thump over them: a car can jump, but nobody falls out.
-- Only the player's own side: BikeClient calls it every frame. The other riders and the traffic brake for bumps themselves.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Crash = require(ReplicatedStorage:WaitForChild("Crash"))
local DeathWobble = require(ReplicatedStorage:WaitForChild("DeathWobble"))
local RideFeel = require(ReplicatedStorage:WaitForChild("RideFeel"))
local M = Route.StudsPerMetre
local KMH = M / 3.6
local SpeedBumps = {}

-- Change these to tune it. ODDS: what happens after the jump, by km/h: { speed, fine, death wobble, fall at once }. Each line adds up
-- to 1, and between two lines it changes evenly. 30, 40 and 30% from 60 to 70 is what ran asked for; the rest follows from it
local ODDS = {
	bump = { { 42, 1, 0, 0 }, { 55, 0.6, 0.35, 0.05 }, { 60, 0.3, 0.4, 0.3 }, { 70, 0.3, 0.4, 0.3 }, { 85, 0.1, 0.35, 0.55 }, { 100, 0.03, 0.12, 0.85 } },
	tall = { { 24, 1, 0, 0 }, { 33, 0.6, 0.35, 0.05 }, { 38, 0.3, 0.4, 0.3 }, { 46, 0.3, 0.4, 0.3 }, { 58, 0.1, 0.35, 0.55 }, { 70, 0.03, 0.12, 0.85 } },
}
-- In km/h, for a motorbike: up to easy nothing happens, from leave it jumps, and at sure the jump is at its worst. half: metres from the middle to the edge, as the map builder makes them;
-- the tall ones are 15 cm high, the others 8 cm
local KINDS = {
	bump = { easy = 22, leave = 42, sure = 100, half = 1.05 },
	tall = { easy = 8, leave = 24, sure = 70, half = 1.3 },
}
-- How each sort of vehicle takes them. slower: how much faster it may go; jump: how high it goes, compared; nose: how much
-- of the nose is seen; front: metres from its middle to the front wheels; keep: the part left of the speed it had too much
local SORTS = {
	bike = { slower = 1, jump = 1, nose = 1, front = 0.65, keep = 0.8, wobble = 1, falls = true },
	car = { slower = 1.35, jump = 0.5, nose = 0.4, front = 1.3, keep = 0.8, wobble = 0.15 },
	bus = { slower = 1.15, jump = 0, nose = 0.2, front = 2.6, keep = 0.7, wobble = 0 },
}
local FLOAT = 16 -- m/s2 it comes down with after a jump. Roblox's own gravity is over 50: too short to see
local RISE, RISE_MORE = 2.2, 2.6 -- m/s it goes up with when it only just jumps, and on top of that at `sure`
local HOP, HOP_MORE, HOP_FALL = 0.05, 0.17, 14 -- metres the rider leaves the seat, and the m/s2 they come back with
local RISKY = 0.25 -- more chance to fall at once while leaning into a bend or braking hard
local SLAP, SLAP_LEAN, SLAP_BAR = 27, math.rad(11), 0.42 -- the death wobble: radians per second, how far it leans, and how far the handlebar goes
local SLOWS, WALK = 1.5, 10 -- m/s2 it loses during it, down to this many km/h. Braked below half of that it is over
local BRAKES = 0.4 -- how much of the brakes the rider dares to use
local SHAKE = 0.022 -- radians the nose dips on a rumble strip

-- Draws from the odds: "fine", "wobble" or "fall". luck: 0 to 1
local function outcome(kind, now, risk, luck)
	local list = ODDS[kind]
	local a, b = list[1], list[1]
	for _, line in ipairs(list) do
		a, b = b, line
		if now <= line[1] then break end
	end
	local part = b[1] > a[1] and math.clamp((now - a[1]) / (b[1] - a[1]), 0, 1) or 1
	local fall = math.min(a[4] + (b[4] - a[4]) * part + risk * RISKY * math.min((now - list[1][1]) / (list[3][1] - list[1][1]), 1), 1)
	local slap = math.min(a[3] + (b[3] - a[3]) * part, 1 - fall)
	return luck < fall and "fall" or luck < fall + slap and "wobble" or "fine"
end
SpeedBumps.outcome = outcome

local strips = {}
for _, b in ipairs(Route.Bumps or {}) do
	local key = math.floor(b.x / 64) .. "," .. math.floor(b.z / 64)
	strips[key] = strips[key] or {}
	table.insert(strips[key], b)
end
-- The bump or strip under this spot, reach metres to both sides of its middle, and how many metres before or past it this is
local function under(pos, reach, rumbling)
	local cx, cz = math.floor(pos.X / 64), math.floor(pos.Z / 64)
	for ix = cx - 1, cx + 1 do
		for iz = cz - 1, cz + 1 do
			for _, b in ipairs(strips[ix .. "," .. iz] or {}) do
				local dx, dz = pos.X - b.x, pos.Z - b.z
				local along, across = dx * b.ux + dz * b.uz, dx * b.uz - dz * b.ux
				if (b.kind == "rumble") == rumbling and math.abs(along) < reach * M and math.abs(across) < b.half + 1 and math.abs(pos.Y - b.y) < 12 then return b, along / M end
			end
		end
	end
	return nil
end

local jolt, last = 0, nil -- the nose right now, and the bump that was felt last
local second -- { left, loud }: the back wheels, a moment later
local hopSpeed = 0 -- of the rider off the seat
local air -- { rise, age, hard, nose, after } while it flies; after: see outcome
local rest = 2.4 -- studs from the ground to its middle, on the road
local wobble -- { age, lean, way } after a good landing
local slap, slapped = 0, 0 -- the beat of the death wobble, and seconds until it rattles again
local rattled = 0

-- After it was put somewhere else
local whose -- the root of the vehicle all of this is about
function SpeedBumps.rest()
	jolt, last, second, hopSpeed, air, wobble = 0, nil, nil, 0, nil, nil
	DeathWobble.stop()
	RideFeel.rest()
end
function SpeedBumps.flying() return air ~= nil end
-- How much of the steering works: little in the air, and not all of it while it wobbles
function SpeedBumps.grip() return air and 0.15 or DeathWobble.on() and 0.25 or wobble and math.clamp(wobble.age / 0.9, 0.4, 1) or 1 end
-- Radians the nose is up, and the lean and the turning (per second) of the wobble
function SpeedBumps.nose() return jolt + (air and math.clamp(air.rise * 0.02, -0.06, 0.1) * air.nose or 0) end
function SpeedBumps.sway()
	if DeathWobble.on() then
		local s = math.sin(slap + 0.6) * DeathWobble.strength()
		return s * SLAP_LEAN, s * SLAP_LEAN * 2
	end
	if not wobble then return 0, 0 end
	local s = wobble.way * math.sin(wobble.age * 12) * (1 - wobble.age / 1.3)
	return s * wobble.lean, s * wobble.lean * 0.9
end
-- What the gas does: nothing in the air, and in a death wobble only some of the brake works
function SpeedBumps.gas(throttle) return air and 0 or DeathWobble.on() and math.min(throttle, 0) * BRAKES or throttle end
-- How far the handlebar is slapped aside right now
function SpeedBumps.bar() return DeathWobble.on() and math.sin(slap) * SLAP_BAR * DeathWobble.strength() or 0 end
local function thump(kind, root, loud) Crash.sound(kind, root.Position + root.AssemblyLinearVelocity * 0.15, loud) end

-- Every frame on the road. sort: "bike", "car" or "bus". speed: studs per second. floor: the height of the ground, or nil. risk: 0 to 1, how far it leans or brakes.
-- steer: -1 to 1, what the player does, to catch a death wobble.
-- Returns the speed that is left, how fast it has to go up (studs per second) while it flies, or nil, and how hard it was
-- hit just now, 0 to 1, or nil.
function SpeedBumps.ride(sort, root, speed, floor, risk, dt, steer)
	local this, pos, now = SORTS[sort], root.Position, math.abs(speed) / KMH
	local way, knock = speed < 0 and -1 or 1, nil
	if whose ~= root then
		whose, rest = root, 2.4
		SpeedBumps.rest()
	end
	jolt = jolt * math.max(1 - 5 * dt, 0)

	-- The rider falls back onto the seat
	if RideFeel.hop > 0 or hopSpeed > 0 then
		hopSpeed = hopSpeed - HOP_FALL * dt
		RideFeel.hop = RideFeel.hop + hopSpeed * dt
		if RideFeel.hop <= 0 then
			thump("seat", root, math.clamp(-hopSpeed / 3, 0.2, 1))
			RideFeel.kick(-0.02 + hopSpeed * 0.02, 0)
			RideFeel.hop, hopSpeed = 0, 0
		end
	end
	if second then
		second.left = second.left - dt
		if second.left <= 0 then
			thump("thump", root, second.loud)
			RideFeel.kick(0.015 * second.loud, 0)
			jolt = jolt - 0.05 * second.loud * this.nose
			second = nil
		end
	end
	local caught = DeathWobble.step(dt, steer or 0)
	if DeathWobble.on() and now < WALK / 2 then
		DeathWobble.stop()
		caught = "saved"
	end
	if caught == "fall" then
		thump("landing", root, 0.8)
		Crash.fall(root, Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z) * speed, now)
		return speed, nil, 1
	elseif caught == "saved" then
		wobble = { age = 0.5, lean = math.rad(4), way = math.sin(slap) < 0 and -1 or 1 } -- a last small swing
	elseif DeathWobble.on() then
		slap, slapped = slap + SLAP * dt, slapped - dt
		if now > WALK then speed = way * math.max(math.abs(speed) - SLOWS * M * dt, WALK * KMH) end
		if slapped <= 0 then
			slapped = math.pi / SLAP -- once for each side
			thump("rattle", root, 0.5 + 0.5 * DeathWobble.strength())
			RideFeel.kick(0.008 * DeathWobble.strength(), 0)
		end
	end
	if wobble then
		wobble.age = wobble.age + dt
		if wobble.age > 1.3 then wobble = nil end
	end

	if air then
		air.age = air.age + dt
		air.rise = math.max(air.rise - FLOAT * dt, -9)
		local landed = air.rise < 0 and floor and pos.Y <= floor + rest + 0.15
		if not landed and air.age < 1.6 then return speed, air.rise * M end
		-- Down again, hard
		local hard, after = air.hard, air.after
		air = nil
		root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, math.min(root.AssemblyLinearVelocity.Y, 0) * 0.2, root.AssemblyLinearVelocity.Z)
		thump("landing", root, 0.6 + 0.4 * hard)
		RideFeel.kick(-0.06 - 0.06 * hard, 0)
		jolt = (-0.05 - 0.05 * hard) * this.nose
		if after == "wobble" and floor then
			slap, slapped = math.random() < 0.5 and 0 or math.pi, 0
			DeathWobble.start(hard)
		elseif this.wobble > 0 then wobble = { age = 0, lean = math.rad(4 + 6 * hard) * this.wobble, way = math.random() < 0.5 and 1 or -1 } end
		if after == "fall" and floor then
			Crash.fall(root, Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z) * speed, now)
			return speed, nil, 1
		end
		return speed * (0.95 - 0.12 * hard), nil, 0.5 + 0.5 * hard
	end

	-- A little ahead of the middle, where the front wheel is, and the way it goes in this frame
	local b, along = under(pos, 4 + this.front, false)
	local kind = b and KINDS[b.kind]
	if not kind then
		last = nil
		if floor and pos.Y - floor > 0 and pos.Y - floor < 5 then rest = rest + (pos.Y - floor - rest) * math.min(5 * dt, 1) end
		return speed
	end
	if last == b or math.abs(along) > kind.half + this.front + now / 3.6 * dt or now < 2 then return speed end
	last = b
	local easy, leave = kind.easy * this.slower, kind.leave * this.slower
	local wheels = this.front * 2 / math.max(now / 3.6, 1)
	if now <= easy then
		local part = now / easy
		thump("thump", root, 0.12 + 0.2 * part)
		second = { left = wheels, loud = 0.1 + 0.15 * part }
		jolt = 0.03 * part * this.nose
		RideFeel.kick(0.012 * part, 0)
		return speed
	end
	-- Too fast: some of what was too much is gone
	local hard = math.clamp((now - easy) / (leave - easy), 0, 1)
	local over = math.clamp((now - leave) / (kind.sure * this.slower - leave), 0, 1)
	local left = (easy + (now - easy) * (this.keep + (1 - this.keep) * 0.5 * over)) * KMH * way
	thump("thump", root, 0.5 + 0.5 * hard)
	jolt = (0.05 + 0.09 * hard) * this.nose
	RideFeel.kick(0.03 + 0.04 * hard, 0)
	knock = 0.25 + 0.35 * hard
	if sort == "bike" then
		local high = HOP + HOP_MORE * hard + 0.06 * over
		hopSpeed = math.sqrt(2 * HOP_FALL * high)
		if SpeedBumps.hopped then SpeedBumps.hopped(high) end
	end
	if over > 0 and this.jump > 0 and way > 0 and floor and not DeathWobble.on() then -- one thing at a time: no second jump during a wobble
		air = { age = 0, rise = (RISE + RISE_MORE * over) * this.jump, hard = over, nose = this.nose, after = this.falls and outcome(b.kind, now, risk, math.random()) or "fine" }
		return left, air.rise * M, knock
	end
	second = { left = wheels, loud = 0.5 + 0.4 * hard }
	return left, nil, knock
end

-- A rumble strip: how far the nose dips right now, in radians, with a rattle. A car and the bus feel less of it
function SpeedBumps.rumble(sort, root, speed, dt)
	if air or math.abs(speed) < 8 * KMH or not under(root.Position, 2, true) then return 0 end
	rattled = rattled - dt
	if rattled <= 0 then
		rattled = math.clamp(0.8 * M / math.abs(speed), 0.07, 0.3) -- the lines lie 0.8 m apart
		thump("rattle", root, 0.6)
		RideFeel.kick(0.004, 0)
	end
	return math.sin(os.clock() * 75) * SHAKE * (sort == "bus" and 0.25 or sort == "car" and 0.35 or 1)
end

return SpeedBumps
