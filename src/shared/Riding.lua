-- How a player's motorbike moves: gas, brakes, leaning and turning. Only calculates; BikeClient puts it on the bike.
-- What each model can do comes from VehicleSpecs. Speeds in metres per second, angles in radians, left is positive.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Riding = {}
Riding.__index = Riding

local G = 9.81
local LEAN = math.rad(33) -- the furthest an everyday rider leans over: at speed this is what limits a bend
local LEAN_FAST = math.rad(41.2) -- more lean allowed at speed, so the bike turns tighter above 50 km/h (still inside the tyre grip)
local LEAN_FROM, LEAN_TO = 50, 75 -- km/h: unchanged up to LEAN_FROM, tightening smoothly up to LEAN_TO, then held
local GRIP = 8.8 -- m/s2 the tyres hold in all, for braking and turning together
local ROLL_SLOW, ROLL_FAST = math.rad(105), math.rad(55) -- how fast it leans over, per second, in town and at 100 km/h: the weight
local CALM = 0.55 -- how much of the lean is shown up to 15 km/h, growing to all of it at 45
local HANDS = 5.5 -- how quickly the rider's hands follow the keys: higher is twitchier
local TWIST, SQUEEZE = 4, 9 -- the same for the gas and for the brakes: a full pull takes about 1/4 and 1/9 s
local BRAKED = 0.8 -- the part of the grip that full braking takes away from the turning
local WALK = 1.6 -- backwards, with the feet
local DIVE, SQUAT = math.rad(2.2), math.rad(1.1) -- the nose under full braking and at full gas

function Riding.new()
	local bike = setmetatable({}, Riding)
	bike:rest()
	return bike
end
-- Standing still and upright
function Riding:rest()
	-- bend: 1 / radius of the turn in metres. wheel: how far the front wheel is turned. nose: up or down from gas and brakes
	self.bend, self.hands, self.gas, self.brake, self.lean, self.nose, self.wheel = 0, 0, 0, 0, 0, 0, 0
end

-- A thumbstick pushed into a corner gives 0.7 and 0.7: full gas and full steering together are possible on a phone as well.
-- The middle of it is less sensitive. Keys are not changed by this.
function Riding.stick(throttle, steer)
	local most = math.max(math.abs(throttle), math.abs(steer))
	if most > 0 then
		local k = math.sqrt(throttle * throttle + steer * steer) / most
		throttle, steer = math.clamp(throttle * k, -1, 1), math.clamp(steer * k, -1, 1)
	end
	local off = math.max((math.abs(steer) - 0.08) / 0.92, 0) ^ 1.4
	return math.abs(throttle) < 0.08 and 0 or throttle, steer < 0 and -off or off
end

local function toward(now, goal, step) return now + math.clamp(goal - now, -step, step) end

-- The new speed. slope: how much the road rises ahead, in radians. box: its Gearbox
function Riding:drive(dt, id, speed, throttle, slope, box)
	local spec, brakes = VehicleSpecs.of(id), VehicleSpecs.stop(id)
	local kmh = speed * 3.6
	local braking = speed > 0 and throttle < 0
	self.gas = toward(self.gas, throttle > 0 and throttle or 0, (throttle > 0 and TWIST or 10) * dt)
	self.brake = toward(self.brake, braking and -throttle or 0, SQUEEZE * dt)
	local change = 0
	if braking then
		change = -brakes * self.brake
	elseif throttle > 0 then
		change = speed < 0 and brakes or (box and box:pull(id, kmh) or VehicleSpecs.pull(id, kmh)) * self.gas
	elseif throttle < 0 then
		return math.max(speed + throttle * 2 * dt, -WALK)
	elseif speed < 0 then
		return math.min(speed + 3 * dt, 0)
	end
	if speed > 0 and throttle <= 0 then change = change - 0.5 - 0.0012 * speed * speed - (box and not braking and box:hold(id, kmh) or 0) end -- the engine and the wind hold it back
	if speed > 1 or throttle > 0 then change = change - G * math.sin(math.clamp(slope, -0.2, 0.2)) end
	local new = speed + change * dt
	if speed >= 0 and throttle <= 0 then new = math.max(new, 0) end -- stands still, also on a hill
	if throttle > 0 and speed >= 0 then new = math.max(new, math.min(speed, 2)) end -- never rolls back with the gas open
	return math.min(new, math.max(spec.top / 3.6 * 1.04, speed - 3 * dt)) -- a little over the top downhill
end

-- How fast it turns, in radians per second to the left. Sets lean, wheel and nose.
function Riding:steer(dt, id, speed, steer)
	local spec = VehicleSpecs.of(id)
	local v2 = math.max(speed * speed, 0.01)
	self.hands = self.hands + (-steer - self.hands) * math.min(HANDS * dt, 1)
	-- The tightest turn: what the handlebar allows, and what leaning and the grip left over by the brakes hold
	local held = GRIP * BRAKED * self.brake
	local t = math.clamp((math.abs(speed) * 3.6 - LEAN_FROM) / (LEAN_TO - LEAN_FROM), 0, 1)
	local maxLean = LEAN + (LEAN_FAST - LEAN) * (t * t * (3 - 2 * t))
	local side = math.min(G * math.tan(maxLean), math.sqrt(math.max(GRIP * GRIP - held * held, 9)))
	local want = self.hands * math.min(1 / spec.radius, side / v2)
	-- It has to lean before it turns, and that takes time
	local now, goal = math.atan(self.bend * v2 / G), math.atan(want * v2 / G)
	local roll = ROLL_SLOW + (ROLL_FAST - ROLL_SLOW) * math.clamp(math.abs(speed) / 28, 0, 1)
	local lean = toward(now, goal, roll * dt)
	if math.abs(goal) < 0.03 and math.abs(now) < 0.03 then
		self.bend = toward(self.bend, want, 2.5 * dt) -- walking pace: only the handlebar turns
	else
		self.bend = toward(self.bend, math.tan(lean) * G / v2, 2.5 * dt)
	end
	self.bend = math.clamp(self.bend, -1.15 * side / v2, 1.15 * side / v2)
	-- Only the look: slow, tight turns stay calmer than the full lean. The turn itself is the same.
	local shown = CALM + (1 - CALM) * math.clamp((math.abs(speed) * 3.6 - 15) / 30, 0, 1)
	self.lean = self.lean + (math.atan(self.bend * v2 / G) * shown - self.lean) * math.min(14 * dt, 1)
	self.wheel = math.atan(self.bend * spec.axles)
	local pull = speed > 0.5 and VehicleSpecs.pull(id, speed * 3.6) / spec.launch * self.gas or 0
	local nose = pull * SQUAT - (speed > 1 and self.brake or 0) * DIVE
	self.nose = self.nose + (nose - self.nose) * math.min(8 * dt, 1)
	return self.bend * speed
end

return Riding
