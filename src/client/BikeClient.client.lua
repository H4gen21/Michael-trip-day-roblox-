-- Rides the motorbike and shows speed, time and distance left.
-- Change these numbers to tune how the bike feels.
local TOP_SPEED_KMH = 100
local ACCELERATION = 16 -- studs per second, per second
local BRAKING = 45
local COASTING = 5
local REVERSE_SPEED = 8
local LEAN_DEGREES = 22

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local player = Players.LocalPlayer

local KMH = Route.StudsPerMetre / 3.6
local TOP = TOP_SPEED_KMH * KMH
local points = Route.Points
local along = { 0 }
for i = 2, #points do
	local a, b = points[i - 1], points[i]
	along[i] = along[i - 1] + math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
end
local total = along[#points]

-- Closest spot on the route: distance ridden, sideways distance, segment, x, z
local function locate(pos)
	local best, bs, bi, bx, bz = math.huge, 0, 1, points[1].x, points[1].z
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local len2 = dx * dx + dz * dz
		if len2 > 0 then
			local t = math.clamp(((pos.X - a.x) * dx + (pos.Z - a.z) * dz) / len2, 0, 1)
			local x, z = a.x + dx * t, a.z + dz * t
			local d = math.sqrt((pos.X - x) ^ 2 + (pos.Z - z) ^ 2)
			if d < best then best, bs, bi, bx, bz = d, along[i] + math.sqrt(len2) * t, i, x, z end
		end
	end
	return bs, best, bi, bx, bz
end

local gui = Instance.new("ScreenGui")
gui.Name = "RideHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local function make(class, position, size, textSize)
	local l = Instance.new(class)
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = position
	l.Size = size
	l.BackgroundColor3 = Color3.fromRGB(20, 24, 30)
	l.BackgroundTransparency = 0.25
	l.TextColor3 = Color3.fromRGB(255, 255, 255)
	l.Font = Enum.Font.GothamBold
	l.TextSize = textSize
	l.Parent = gui
	return l
end
local status = make("TextLabel", UDim2.new(0.5, 0, 0, 8), UDim2.new(0, 360, 0, 54), 18)
local restart = make("TextButton", UDim2.new(0.5, -65, 0, 68), UDim2.new(0, 120, 0, 30), 14)
restart.Text = "Restart ride"
local unstick = make("TextButton", UDim2.new(0.5, 65, 0, 68), UDim2.new(0, 120, 0, 30), 14)
unstick.Text = "Back to road (R)"

local seat, root, lv, ao
local speed, yaw, lean = 0, 0, 0
local startedAt, finishedIn

local function yawOf(cf)
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function place(x, z, i)
	if not root then return end
	local a, b = points[i], points[i + 1]
	yaw = math.atan2(-(b.x - a.x), -(b.z - a.z))
	speed, lean = 0, 0
	root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
	root.Parent:PivotTo(CFrame.new(x, 2.4, z) * CFrame.Angles(0, yaw, 0))
end
local function backToRoad()
	if not root then return end
	local _, _, i, x, z = locate(root.Position)
	place(x, z, i)
end
restart.Activated:Connect(function()
	startedAt, finishedIn = nil, nil
	place(points[1].x, points[1].z, 1)
end)
unstick.Activated:Connect(backToRoad)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.R then backToRoad() end
end)

local function onSeated(active, seatPart)
	if active and seatPart and seatPart:IsA("VehicleSeat") and seatPart.Parent:FindFirstChild("Root") then
		local r = seatPart.Parent.Root
		lv, ao = r:WaitForChild("Velocity"), r:WaitForChild("Upright")
		seat, root = seatPart, r
		speed, lean, yaw = 0, 0, yawOf(r.CFrame)
	else
		if lv then lv.VectorVelocity = Vector3.new(0, 0, 0) end
		seat, root, lv, ao = nil, nil, nil, nil
	end
end
local function onCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	startedAt, finishedIn = nil, nil
	humanoid.Seated:Connect(onSeated)
	if humanoid.SeatPart then onSeated(true, humanoid.SeatPart) end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then task.spawn(onCharacter, player.Character) end

RunService.Heartbeat:Connect(function(dt)
	if not root or not root.Parent then return end
	local throttle, steer = seat.ThrottleFloat, seat.SteerFloat
	local look = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))

	-- Hitting something: lose the speed instead of pushing against the wall.
	local actual = root.AssemblyLinearVelocity:Dot(look)
	if speed > actual + 15 then speed = math.max(actual, 0) end

	if throttle > 0 then
		speed = math.min(speed + ACCELERATION * throttle * dt, TOP)
		if not startedAt and not finishedIn then startedAt = os.clock() end
	elseif throttle < 0 then
		speed = math.max(speed - (speed > 0 and BRAKING or ACCELERATION) * -throttle * dt, -REVERSE_SPEED)
	elseif speed > 0 then
		speed = math.max(speed - COASTING * dt, 0)
	else
		speed = math.min(speed + COASTING * dt, 0)
	end

	local grip = math.clamp(math.abs(speed) / 10, 0, 1) * (2.2 - 1.3 * math.clamp(speed / TOP, 0, 1))
	yaw = yaw - steer * grip * dt * (speed < 0 and -1 or 1)
	local wantLean = -steer * math.rad(LEAN_DEGREES) * math.clamp(speed / (TOP * 0.5), 0, 1)
	lean = lean + (wantLean - lean) * math.min(dt * 8, 1)

	look = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local force = root.AssemblyMass * 400
	lv.MaxAxesForce = Vector3.new(force, 0, force)
	lv.VectorVelocity = look * speed
	ao.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, lean)

	local done, side, i = locate(root.Position)
	local left = total - done
	if startedAt and not finishedIn and left < 25 and side < 40 then finishedIn = os.clock() - startedAt end
	local t = finishedIn or (startedAt and os.clock() - startedAt) or 0
	local clock = string.format("%d:%04.1f", math.floor(t / 60), t % 60)
	if finishedIn then
		status.Text = "You reached " .. Route.Finish .. " in " .. clock
	else
		status.Text = string.format("%s\n%d km/h   %s   %d m left", points[i].name, math.floor(math.abs(speed) / KMH + 0.5), clock, math.floor(left / Route.StudsPerMetre))
	end
end)

-- Floating street and place names
for _, s in ipairs(Route.Labels) do
	local p = Instance.new("Part")
	p.Name = "Label"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = Vector3.new(s.x, s.y, s.z)
	p.Parent = workspace
	local b = Instance.new("BillboardGui")
	b.Size = UDim2.new(0, 220, 0, 30)
	b.MaxDistance = 260
	b.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.Text = s.text
	l.TextColor3 = s.road and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(255, 225, 140)
	l.TextStrokeTransparency = 0.3
	l.Font = Enum.Font.GothamBold
	l.TextSize = 16
	l.Parent = b
end
