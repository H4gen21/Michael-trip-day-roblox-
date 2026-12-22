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
local event = ReplicatedStorage:WaitForChild("BikeEvent")
local player = Players.LocalPlayer

local KMH = Route.StudsPerMetre / 3.6
local TOP = TOP_SPEED_KMH * KMH
-- The rides to pick from: the one this map is made for, then any others on it
local rides = { { name = Route.Name, finish = Route.Finish, points = Route.Points, sections = Route.Sections or {} } }
for _, ride in ipairs(Route.Rides or {}) do table.insert(rides, ride) end
local chosen = 1
local points, along, total, sections
local function useRide(n)
	chosen = n
	points, along = rides[n].points, { 0 }
	sections = rides[n].sections or {}
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		along[i] = along[i - 1] + math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
	end
	total = along[#points]
end
useRide(1)

-- Closest spot on a line of points: distance along it, sideways distance, segment, x, z, y
local function closest(line, pos, from, to)
	local best, bs, bi, bx, bz, by = math.huge, 0, 1, line[1].x, line[1].z, line[1].y
	for i = from or 1, to or #line - 1 do
		local a, b = line[i], line[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local len2 = dx * dx + dz * dz
		if len2 > 0 then
			local t = math.clamp(((pos.X - a.x) * dx + (pos.Z - a.z) * dz) / len2, 0, 1)
			local x, z = a.x + dx * t, a.z + dz * t
			local d = math.sqrt((pos.X - x) ^ 2 + (pos.Z - z) ^ 2)
			if d < best then best, bs, bi, bx, bz, by = d, math.sqrt(len2) * t, i, x, z, a.y + (b.y - a.y) * t end
		end
	end
	return bs, best, bi, bx, bz, by
end

-- Closest spot on the route. Looks near the last spot first, so a place where the
-- route passes close to itself does not make the distance jump.
local lastSegment = 1
local function locate(pos)
	local from, to = lastSegment, lastSegment
	while from > 1 and along[lastSegment] - along[from] < 1200 do from = from - 1 end
	while to < #points - 1 and along[to] - along[lastSegment] < 1200 do to = to + 1 end
	local s, away, i, x, z, y = closest(points, pos, from, to)
	if away > 150 then s, away, i, x, z, y = closest(points, pos) end
	lastSegment = i
	return along[i] + s, away, i, x, z, y
end

-- The shortcut the bike is on, if that is closer than the route
local function onShortcut(pos, away)
	for _, line in ipairs(Route.Shortcuts or {}) do
		local _, d, i, x, z, y = closest(line, pos)
		if d < away - 5 then return line, i, x, z, y end
	end
	return nil
end

local gui = Instance.new("ScreenGui")
gui.Name = "RideHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
-- Everything sits in the top right corner, away from the road ahead and from Roblox's touch controls below
local function make(class, position, size, textSize)
	local l = Instance.new(class)
	l.AnchorPoint = Vector2.new(1, 0)
	l.Position = position
	l.Size = size
	l.BackgroundColor3 = Color3.fromRGB(20, 24, 30)
	l.BackgroundTransparency = 0.25
	l.TextColor3 = Color3.fromRGB(255, 255, 255)
	l.Font = Enum.Font.GothamBold
	l.TextSize = textSize
	l.TextWrapped = true
	l.Parent = gui
	return l
end
local status = make("TextLabel", UDim2.new(1, -8, 0, 6), UDim2.new(0, 230, 0, 42), 13)
local unstick = make("TextButton", UDim2.new(1, -84, 0, 52), UDim2.new(0, 154, 0, 34), 13)
unstick.Text = "Back to road (R)"
local menu = make("TextButton", UDim2.new(1, -8, 0, 52), UDim2.new(0, 72, 0, 34), 13)
local restart = make("TextButton", UDim2.new(1, -8, 0, 90), UDim2.new(0, 230, 0, 34), 13)
restart.Text = "Restart ride"
local change = make("TextButton", UDim2.new(1, -8, 0, 128), UDim2.new(0, 230, 0, 46), 13)
local skip = make("TextButton", UDim2.new(1, -8, 0, #rides > 1 and 178 or 128), UDim2.new(0, 230, 0, 34), 13)
local open = false
local function showButtons()
	menu.Text = open and "Close" or "Menu"
	change.Text = "Ride: " .. rides[chosen].name .. "  (tap to change)"
	restart.Visible = open
	change.Visible = open and #rides > 1
	skip.Visible = open and #sections > 1
end
menu.Activated:Connect(function()
	open = not open
	showButtons()
end)
local function closeMenu()
	open = false
	showButtons()
end
-- The player list would cover the same corner
task.spawn(function()
	pcall(function()
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	end)
end)
showButtons()

local seat, root, lv, ao
local speed, yaw, lean, pitch = 0, 0, 0, 0
local startedAt, finishedIn
local skipped = false
local rescuedAt = -10

local function yawOf(cf)
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function place(x, y, z, i, line)
	line = line or points
	local a, b = line[i], line[i + 1]
	yaw = math.atan2(-(b.x - a.x), -(b.z - a.z))
	speed, lean, pitch = 0, 0, 0
	if not root or not root.Parent or (root.Position - Vector3.new(x, y, z)).Magnitude > 250 then
		-- Off the bike, or going far: ask for a new one there. It waits until the ground has loaded.
		event:FireServer("new bike", x, y, z, yaw)
		return
	end
	root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
	root.Parent:PivotTo(CFrame.new(x, y + 2.4, z) * CFrame.Angles(0, yaw, 0))
end
local function backToRoad()
	local body = root and root.Parent and root or (player.Character and player.Character:FindFirstChild("HumanoidRootPart"))
	if not body then return end
	local _, away, i, x, z, y = locate(body.Position)
	local line, li, lx, lz, ly = onShortcut(body.Position, away)
	if line then place(lx, ly, lz, li, line) else place(x, y, z, i) end
end
local function startOver()
	startedAt, finishedIn, skipped, lastSegment = nil, nil, false, 1
	place(points[1].x, points[1].y, points[1].z, 1)
end
restart.Activated:Connect(function()
	closeMenu()
	startOver()
end)
change.Activated:Connect(function()
	useRide(chosen % #rides + 1)
	closeMenu()
	startOver()
end)
unstick.Activated:Connect(backToRoad)

-- Jump to the start of the next section, for testing one part without riding there
local function nextSection()
	for _, section in ipairs(sections) do
		if section.point > lastSegment + 1 then return section end
	end
	return sections[2] and sections[1]
end
skip.Activated:Connect(function()
	closeMenu()
	local section = nextSection()
	if not section then return end
	lastSegment, skipped, finishedIn = section.point, true, nil
	local p = points[section.point]
	place(p.x, p.y, p.z, section.point)
end)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.R then backToRoad() end
end)

-- The ground or bridge under the bike: nil until it has loaded here. Looks from just above the bike,
-- so the road over an underpass does not count.
local params
local function groundUnder(pos)
	if not params then
		local ground = workspace:FindFirstChild("Ground")
		if not ground then return nil end
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { ground }
	end
	return workspace:Raycast(pos + Vector3.new(0, 7, 0), Vector3.new(0, -60, 0), params)
end

local function onSeated(humanoid, active, seatPart)
	if active and seatPart and seatPart:IsA("VehicleSeat") then
		local r = seatPart.Parent:WaitForChild("Root", 10)
		local v, u = r and r:WaitForChild("Velocity", 10), r and r:WaitForChild("Upright", 10)
		if not v or not u or humanoid.SeatPart ~= seatPart or root == r then return end
		seat, root, lv, ao = seatPart, r, v, u
		speed, lean, pitch, yaw = 0, 0, 0, yawOf(r.CFrame)
		while r.Parent and r.Anchored do
			if groundUnder(r.Position) then event:FireServer("ground ready") end
			task.wait(0.25)
		end
	elseif not active then
		if lv then lv.VectorVelocity = Vector3.new(0, 0, 0) end
		seat, root, lv, ao = nil, nil, nil, nil
	end
end
local function onCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	startedAt, finishedIn, skipped, lastSegment = nil, nil, false, 1
	seat, root, lv, ao = nil, nil, nil, nil
	humanoid.Seated:Connect(function(active, seatPart) onSeated(humanoid, active, seatPart) end)
	-- Seated can fire before the bike has loaded here, with no seat; try again once the seat arrives.
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		if humanoid.SeatPart then onSeated(humanoid, true, humanoid.SeatPart) end
	end)
	if humanoid.SeatPart then onSeated(humanoid, true, humanoid.SeatPart) end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then task.spawn(onCharacter, player.Character) end

RunService.Heartbeat:Connect(function(dt)
	if not root or not root.Parent then
		status.Text = "Press R to get your motorbike back"
		return
	end
	if root.Anchored then
		status.Text = "Loading the road..."
		return
	end
	-- A bike sitting this low has sunk into the ground: lift it back out.
	local ground = groundUnder(root.Position)
	if ground and root.Position.Y < ground.Position.Y + 0.9 then
		local v, p = root.AssemblyLinearVelocity, root.Position
		root.Parent:PivotTo(CFrame.new(p.X, ground.Position.Y + 2.4, p.Z) * CFrame.Angles(0, yaw, 0))
		root.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
	end
	-- Fallen through or off the map: back onto the road at the same spot, with the ride still running.
	if not ground and os.clock() - rescuedAt > 2 then
		local _, _, _, _, _, roadY = locate(root.Position)
		if root.Position.Y < roadY - 45 then
			rescuedAt = os.clock()
			backToRoad()
			return
		end
	end
	-- Small edges in the road can kick a fast bike into the air: take away any climb the road does not have.
	if ground and ground.Normal.Y > 0.94 and root.Position.Y < ground.Position.Y + 5 then
		local v = root.AssemblyLinearVelocity
		local climb = math.max(-(v.X * ground.Normal.X + v.Z * ground.Normal.Z) / ground.Normal.Y, 0) + 4
		if v.Y > climb then root.AssemblyLinearVelocity = Vector3.new(v.X, climb, v.Z) end
	end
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
	-- Nose up or down with the slope of the road
	local wantPitch = pitch
	if not ground then
		wantPitch = 0
	elseif ground.Normal.Y > 0.94 then -- a steeper face is the side of something, not the road
		wantPitch = -math.asin(math.clamp(ground.Normal:Dot(look), -0.4, 0.4))
	end
	pitch = pitch + (wantPitch - pitch) * math.min(dt * 10, 1)
	local force = root.AssemblyMass * 400
	lv.MaxAxesForce = Vector3.new(force, 0, force)
	lv.VectorVelocity = look * speed
	ao.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, lean)

	local done, side, i = locate(root.Position)
	local left = total - done
	if startedAt and not finishedIn and left < 25 and side < 40 then finishedIn = os.clock() - startedAt end
	local t = finishedIn or (startedAt and os.clock() - startedAt) or 0
	local clock = string.format("%d:%04.1f", math.floor(t / 60), t % 60)
	local line, li = onShortcut(root.Position, side)
	local road = line and line[li].name or points[i].name
	local following = nextSection()
	if following then skip.Text = "Skip to " .. following.name end
	if finishedIn then
		status.Text = "You reached " .. rides[chosen].finish .. " in " .. clock .. (skipped and " (skipped ahead)" or "")
	else
		status.Text = string.format("%s\n%d km/h   %s   %.1f km left", road, math.floor(math.abs(speed) / KMH + 0.5), clock, left / Route.StudsPerMetre / 1000)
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
