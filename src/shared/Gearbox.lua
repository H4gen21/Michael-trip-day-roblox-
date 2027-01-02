-- The gears of the cars and of the motorbikes with a clutch. Automatic: the numbers of VehicleSpecs as they are, which are
-- those of a well driven one. Manual: what is left of that in the gear the player picked. In the right gear it pulls as
-- hard as the automatic, too high a gear is slow, and at the red line it pulls no further.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Engines = require(ReplicatedStorage:WaitForChild("Engines"))
local Gearbox = {}
Gearbox.__index = Gearbox

local PEAK = 0.72 -- the part of the top revs where the engine gives its full power; below it, it pulls as hard as it does there
local LUG = 0.18 -- below this part of the top revs it only just pulls
local OVER = 1.04 -- how far over the red line it may be after changing down
local HOLD, HOLD_MORE = 0.3, 1.7 -- m/s2 the engine holds it back without gas: always, and on top of that at the red line

function Gearbox.new() return setmetatable({ manual = false, gear = 1 }, Gearbox) end

-- Whether this vehicle has gears to change, the number of them, its red line
function Gearbox.has(id) return Engines.gears(id) ~= nil end
function Gearbox.count(id) return #Engines.gears(id).gears end
function Gearbox.redline(id) return Engines.gears(id).redline end
-- How fast it goes in a gear at the red line, in km/h
function Gearbox.most(id, gear)
	local box = Engines.gears(id)
	return box.gears[gear] * box.redline / 1000
end

function Gearbox:on(id) return self.manual and Gearbox.has(id) end
-- Changes between the two, and returns whether it has gears at all. The gear is one that fits the speed.
function Gearbox:toggle(id, kmh)
	if not Gearbox.has(id) then return false end
	self.manual = not self.manual
	self:fit(id, kmh)
	return true
end
function Gearbox:fit(id, kmh)
	self.gear = 1
	if not Gearbox.has(id) then return end
	while self.gear < Gearbox.count(id) and math.abs(kmh) > Gearbox.most(id, self.gear) * 0.8 do self.gear = self.gear + 1 end
end
-- by: 1 up, -1 down. Returns false when there is no such gear, or the engine would turn too fast in it.
function Gearbox:shift(id, kmh, by)
	local gear = self.gear + by
	if not self:on(id) or gear < 1 or gear > Gearbox.count(id) then return false end
	if by < 0 and math.abs(kmh) > Gearbox.most(id, gear) * OVER then return false end
	self.gear = gear
	return true
end

-- The most it can speed up now, in m/s2. cut: the part of it that is gone while the gear is being changed (ShiftFeel)
function Gearbox:pull(id, kmh) return self:full(id, kmh) * (1 - (self.cut or 0)) end
function Gearbox:full(id, kmh)
	local all = VehicleSpecs.pull(id, kmh)
	if not self:on(id) then return all end
	self.gear = math.min(self.gear, Gearbox.count(id))
	local most = Gearbox.most(id, self.gear)
	if kmh >= most then return 0 end
	if self.gear == 1 then return all end -- the clutch slips as it sets off
	local part = math.max(kmh, 0) / most
	local force = VehicleSpecs.of(id).power / (most * PEAK / 3.6)
	return math.min(all, force * math.clamp(0.3 + 0.7 * part / LUG, 0.3, 1))
end
-- How much the engine holds it back without gas in a manual gear, in m/s2: most in a low gear
function Gearbox:hold(id, kmh)
	if not self:on(id) then return 0 end
	local part = math.max(kmh, 0) / Gearbox.most(id, math.min(self.gear, Gearbox.count(id)))
	return (HOLD + HOLD_MORE * math.min(part, 1.2) ^ 2) * math.clamp(kmh / 5, 0, 1)
end
-- For the display: 1 when it is time to change up, -1 to change down, 0 when it fits
function Gearbox:hint(id, kmh)
	if not self:on(id) then return 0 end
	local part = math.abs(kmh) / Gearbox.most(id, self.gear)
	if part > 0.93 and self.gear < Gearbox.count(id) then return 1 end
	if part < 0.24 and self.gear > 1 then return -1 end
	return 0
end

-- What a display shows: R backwards, the gear, N when an automatic stands still, and D for one without gears
function Gearbox.letter(id, kmh, gear, manual)
	if kmh < -0.3 then return "R" end
	if manual then return tostring(gear) end
	return math.abs(kmh) < 0.5 and "N" or Gearbox.has(id) and tostring(gear) or "D"
end

return Gearbox
