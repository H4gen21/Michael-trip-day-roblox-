-- How a player's car moves: gas, brakes, steering, and how the body leans on its springs. Only calculates; BikeClient puts it
-- on the car. What each model can do comes from VehicleSpecs. Metres per second and radians, left is positive.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Driving = {}
Driving.__index = Driving

local G = 9.81
local GRIP = 8.2 -- m/s2 the tyres hold sideways
local LEAST = 0.55 -- of that is left while braking as hard as it can
local HANDS, BACK = 3.2, 5 -- how fast the wheel is turned in, and how fast it comes back: whole turns per second at low speed
local CALM = 0.45 -- at 120 km/h the hands are this much as fast
local PEDAL = 5 -- how fast the foot goes down, per second
local REVERSE = 25 / 3.6 -- backwards at most
local ROLL, DIVE, SQUAT = math.rad(2.6), math.rad(1.6), math.rad(1.1) -- of the body in a hard bend, under full braking and at full gas

function Driving.new()
	local car = setmetatable({}, Driving)
	car:rest()
	return car
end
-- Standing still. wheel: how far the front wheels are turned. hands: how far the steering wheel is, -1 to 1
function Driving:rest()
	self.hands, self.gas, self.brake, self.lean, self.nose, self.wheel = 0, 0, 0, 0, 0, 0
end
local function toward(now, goal, step) return now + math.clamp(goal - now, -step, step) end

-- The new speed. slope: how much the road rises ahead. box: its Gearbox
function Driving:drive(dt, id, speed, throttle, slope, box)
	local spec = VehicleSpecs.of(id)
	local way = speed < -0.05 and -1 or speed > 0.05 and 1 or 0
	local braking = way ~= 0 and throttle * way < 0
	self.gas = toward(self.gas, throttle ~= 0 and not braking and math.abs(throttle) or 0, (throttle ~= 0 and PEDAL or 10) * dt)
	self.brake = toward(self.brake, braking and math.abs(throttle) or 0, PEDAL * dt)
	if braking then
		local new = speed - way * spec.brakes * self.brake * dt
		return new * way < 0 and 0 or new
	end
	local change = 0
	if throttle > 0 then
		change = (box and box:pull(id, speed * 3.6) or VehicleSpecs.pull(id, speed * 3.6)) * self.gas
	elseif throttle < 0 then
		change = -spec.launch * 0.8 * self.gas * (1 - math.min(-speed / REVERSE, 1))
	else
		-- The engine and the wind hold it back
		local hold = (0.8 + 0.0009 * speed * speed + (box and box:hold(id, speed * 3.6) or 0)) * dt
		if math.abs(speed) <= hold then return 0 end
		change = -way * hold / dt
	end
	if way ~= 0 or throttle ~= 0 then change = change - G * 0.7 * math.sin(math.clamp(slope, -0.2, 0.2)) end
	local new = speed + change * dt
	if throttle == 0 and new * way < 0 then new = 0 end -- does not roll away on a hill
	if throttle > 0 and speed >= 0 then new = math.max(new, math.min(speed, 2)) end
	return math.clamp(new, math.min(-REVERSE, speed + 4 * dt), math.max(spec.top / 3.6 * 1.04, speed - 3 * dt))
end

-- How fast it turns, in radians per second to the left. Sets wheel, lean and nose.
function Driving:steer(dt, id, speed, steer)
	local spec = VehicleSpecs.of(id)
	local fast = math.clamp(math.abs(speed) / 33, 0, 1)
	local rate = (steer * self.hands < 0 or math.abs(steer) < math.abs(self.hands)) and BACK or HANDS
	self.hands = toward(self.hands, -steer, rate * (1 + (CALM - 1) * fast) * dt)
	-- No tighter than the wheels turn, and at speed no tighter than the tyres hold
	local v2 = math.max(speed * speed, 0.01)
	local most = math.min(1 / spec.radius, GRIP * (1 - (1 - LEAST) * self.brake) / v2)
	local bend = self.hands * most
	self.wheel = math.atan(bend * spec.axles)
	local side = bend * v2 / GRIP -- -1 to 1
	self.lean = self.lean + (-side * ROLL - self.lean) * math.min(5 * dt, 1) -- away from the bend
	local pull = speed > 0.5 and VehicleSpecs.pull(id, speed * 3.6) / spec.launch * self.gas or 0
	local nose = pull * SQUAT - (speed > 1 and self.brake or 0) * DIVE
	self.nose = self.nose + (nose - self.nose) * math.min(6 * dt, 1)
	return bend * speed
end

return Driving
