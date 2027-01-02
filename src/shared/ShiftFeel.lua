-- Changing gear on a motorbike with a clutch: a clack, the revs that drop or blip, no drive for a moment, a small jolt, the
-- left hand that pulls the clutch and the left foot on the shifter. Only the look, sound and feel: the gears are in Gearbox.
-- An automatic does the same, softer and without losing drive, because its speeds are measured with the changes in them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engines = require(ReplicatedStorage:WaitForChild("Engines"))
local Gearbox = require(ReplicatedStorage:WaitForChild("Gearbox"))
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
local RideFeel = require(ReplicatedStorage:WaitForChild("RideFeel"))
local ShiftFeel = {}

-- Change these to tune it
local SOFT = 0.45 -- how strong an automatic does it, with 1 for a change by hand
local CUT = 0.9 -- the part of the drive that is gone while changing up by hand
local NOD = { up = 0.014, down = 0.011 } -- metres the head nods
local NOSE = { up = math.rad(0.7), down = math.rad(0.6) } -- radians the nose dips
local LONG = 0.45 -- seconds until all of it is over
-- Creator Store clips that the game uses already: the toggle switch of the menu, low and slow, over a short thud
local CLACK = { { 9119717523, 0.55, 0.62 }, { 9113471570, 0.5, 2, 4.7, 5 } } -- id, loudness, speed, from, to

local sounds
local function clack(hard)
	if not sounds then
		sounds = {}
		for i, c in ipairs(CLACK) do
			local s = Instance.new("Sound")
			s.Name, s.SoundId = "Gear change", "rbxassetid://" .. c[1]
			if c[4] then s.PlaybackRegionsEnabled, s.PlaybackRegion = true, NumberRange.new(c[4], c[5]) end
			s.Parent = game:GetService("SoundService")
			sounds[i] = s
		end
	end
	for i, s in ipairs(sounds) do
		s.Volume, s.PlaybackSpeed = CLACK[i][2] * (0.4 + 0.6 * hard), CLACK[i][3] * (0.95 + math.random() * 0.1)
		s.TimePosition = CLACK[i][4] or 0
		s:Play()
	end
end

-- 0 until a, up to 1 at b, 1 until c, 0 again from d
local function pulse(t, a, b, c, d)
	if t <= a or t >= d then return 0 end
	local p = t < b and (t - a) / (b - a) or t > c and (d - t) / (d - c) or 1
	return p * p * (3 - 2 * p)
end

local lastId, lastGear
local change -- { by = 1 up or -1 down, hard, age, gas, nodded }
-- Every frame. id: the engine of the vehicle being ridden, nil for none. gear: the one it is in. manual: the player changes.
-- gas: 0 to 1. box: its Gearbox, which loses its drive for a moment
function ShiftFeel.run(dt, id, gear, manual, kmh, gas, box)
	if not id or not Gearbox.has(id) or Bikes.car(id) then
		if lastId then RideFeel.clutch, RideFeel.foot, RideFeel.nose, box.cut = 0, 0, 0, 0 end
		lastId, lastGear, change = nil, nil, nil
		return
	end
	if lastId == id and gear ~= lastGear and (math.abs(gear - lastGear) == 1 or kmh > 3) then
		change = { by = gear > lastGear and 1 or -1, hard = manual and 1 or SOFT, age = 0, gas = gas, moving = math.clamp((kmh - 3) / 15, 0, 1) }
		clack(change.hard)
		Engines.change(change.by, change.hard)
		RideFeel.kick(0, -(change.by > 0 and NOD.up * (0.4 + 0.6 * gas) or NOD.down) * change.hard * change.moving)
	end
	lastId, lastGear = id, gear
	if not change then return end
	change.age = change.age + dt
	local t, hard = change.age, change.hard * change.moving
	RideFeel.clutch = pulse(t, -0.01, 0.07, 0.2, 0.38) * (manual and 1 or 0.7)
	RideFeel.foot = pulse(t, 0, 0.08, 0.19, 0.36) * change.by
	box.cut = manual and change.by > 0 and pulse(t, -0.01, 0.03, 0.13, 0.2) * CUT or 0
	if change.by > 0 then
		-- The pull stops and takes hold again in the next gear
		RideFeel.nose = NOSE.up * hard * RideFeel.strength() * (0.4 + 0.6 * change.gas) * (0.7 * pulse(t, 0.14, 0.22, 0.26, 0.44) - pulse(t, 0, 0.05, 0.11, 0.2))
		if t > 0.15 and not change.nodded then
			change.nodded = true
			RideFeel.kick(0, NOD.up * 1.2 * hard * change.gas)
		end
	else
		RideFeel.nose = -NOSE.down * hard * RideFeel.strength() * pulse(t, 0.06, 0.15, 0.2, 0.42) -- the engine holds it back
	end
	if t > LONG then
		change = nil
		RideFeel.clutch, RideFeel.foot, RideFeel.nose, box.cut = 0, 0, 0, 0
	end
end

return ShiftFeel
