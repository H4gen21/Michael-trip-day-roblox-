-- Getting off the seat behind the rider of a motorbike: beside it, on the left, where the kerb is. Done on the player's own side.
-- The seat itself is made by BikeServer, its place is in Bikes and the way they sit in RiderPose.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local ROOT = 1.7 -- studs: how high the root of a motorbike is above the ground
local ASIDE, BACK = 0.75 * M, 0.4 * M
local Pillion = {}

-- Still welded to the seat? Moving the player before that is gone would move the whole bike.
local function welded(model)
	local seat = model:FindFirstChild("Pillion")
	return seat ~= nil and seat:FindFirstChild("SeatWeld") ~= nil
end
-- Where to stand beside it: on the right when something is in the way on the left
local function beside(model, humanoid, body)
	local root = model.Root
	local look = root.CFrame.LookVector
	local level = CFrame.new(root.Position) * CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
	local ignore = RaycastParams.new()
	ignore.FilterType, ignore.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { model, humanoid.Parent }
	local side = workspace:Raycast(level.Position, -level.RightVector * (ASIDE + 1), ignore) and 1 or -1
	return level * CFrame.new(side * ASIDE, humanoid.HipHeight + body.Size.Y / 2 + 0.2 - ROOT, BACK)
end
function Pillion.getOff(model, humanoid)
	task.spawn(function()
		local since = os.clock()
		while model.Parent and welded(model) do
			if os.clock() - since > 2 then return end
			task.wait()
		end
		local body = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart")
		-- not when the bike is gone, or they already sit somewhere else or were taken elsewhere
		if not model.Parent or not model:FindFirstChild("Root") or not body or humanoid.SeatPart or humanoid.Health <= 0 then return end
		if (body.Position - model.Root.Position).Magnitude > 20 then return end
		body.CFrame = beside(model, humanoid, body)
		body.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	end)
end

return Pillion
