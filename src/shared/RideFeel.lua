-- What the rider feels: the head that is knocked about, the nose of the vehicle, the left hand on the clutch, the left foot on
-- the shifter and how far the rider is off the seat. ShiftFeel and SpeedBumps fill this in, and RiderView, RiderPose and BikeClient
-- show it. How strong the kicks of the camera are is up to the player: the attribute "Kick", 0 (none) to 2, kept by Graphics.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local player = Players.LocalPlayer

local RideFeel = {
	clutch = 0, -- 0 to 1: the lever is pulled
	foot = 0, -- 1: the toes lift the shifter, -1: they press it down
	nose = 0, -- radians up, from changing gear
	hop = 0, -- metres between the rider and the seat
}
local QUICK, CALM = 20, 0.5 -- how fast the head swings back, and how soon that dies out
local OUTSIDE = 4 -- seen from behind, the camera moves this much more than the head would

function RideFeel.strength()
	local n = player:GetAttribute("Kick")
	return type(n) == "number" and math.clamp(n, 0, 2) / 2 or 1
end
function RideFeel.set(n)
	player:SetAttribute("Kick", n)
	ReplicatedStorage:WaitForChild("BikeEvent"):FireServer("kick", n)
end

-- The head swings up (or down) and back (or forward) by about this many metres, and returns
local up, upSpeed, back, backSpeed = 0, 0, 0, 0
function RideFeel.kick(higher, backward)
	upSpeed, backSpeed = upSpeed + higher * QUICK / 0.55, backSpeed + backward * QUICK / 0.55
end
function RideFeel.rest() up, upSpeed, back, backSpeed, RideFeel.hop, RideFeel.nose, RideFeel.clutch, RideFeel.foot = 0, 0, 0, 0, 0, 0, 0, 0 end
-- Where the head is off its usual place, in studs: y up, z back
function RideFeel.head()
	local k = RideFeel.strength() * M
	return Vector3.new(0, (up + RideFeel.hop * 0.7) * k, back * k)
end

function RideFeel.step(dt)
	local left = math.min(dt, 0.1)
	while left > 0 do -- in small steps, or it would swing ever further when the game runs slowly
		local t = math.min(left, 1 / 120)
		left = left - t
		upSpeed = upSpeed - (QUICK * QUICK * up + 2 * CALM * QUICK * upSpeed) * t
		backSpeed = backSpeed - (QUICK * QUICK * back + 2 * CALM * QUICK * backSpeed) * t
		up, back = up + upSpeed * t, back + backSpeed * t
	end
	if math.abs(up) + math.abs(back) < 0.0003 and math.abs(upSpeed) + math.abs(backSpeed) < 0.006 then up, upSpeed, back, backSpeed = 0, 0, 0, 0 end
end

-- From outside: right after Roblox's own camera has been placed. It is only moved, not turned, so the next frame starts afresh
function RideFeel.start()
	RunService:BindToRenderStep("Ride feel", Enum.RenderPriority.Camera.Value + 1, function()
		if up == 0 and back == 0 then return end
		local camera = workspace.CurrentCamera
		if camera.CameraType ~= Enum.CameraType.Custom then return end -- the other views do it themselves
		camera.CFrame = camera.CFrame + Vector3.new(0, up * RideFeel.strength() * M * OUTSIDE, 0)
	end)
end

return RideFeel
