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
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Crash = require(ReplicatedStorage:WaitForChild("Crash"))
local HeldHorn = require(ReplicatedStorage:WaitForChild("HeldHorn"))
local Engines = require(ReplicatedStorage:WaitForChild("Engines"))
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

-- The name of the street under the bike when it has left the route: the streets come with the street detail, cell by cell
local streetCell, streets, streetName, namedAt = nil, {}, nil, 0
local function streetsAround(pos)
	local cells, size = Route.Street, Route.StreetCell
	if not cells then return streets end
	local ci, cj = math.floor(pos.X / size), math.floor(pos.Z / size)
	if streetCell ~= ci .. "," .. cj then
		streetCell, streets = ci .. "," .. cj, {}
		for i = ci - 1, ci + 1 do
			for j = cj - 1, cj + 1 do
				local cell = cells[i .. "," .. j]
				for x, z, u, v, half, name in string.gmatch(cell and cell[2] or "", "Q (%S+) %S+ (%S+) (%S+) (%S+) (%S+) |([^\n]*)") do
					table.insert(streets, { { x = tonumber(x), y = 0, z = tonumber(z) }, { x = tonumber(u), y = 0, z = tonumber(v) }, half = tonumber(half), name = name })
				end
			end
		end
	end
	return streets
end
local function sideStreet(pos)
	if os.clock() - namedAt < 0.4 then return streetName end
	namedAt = os.clock()
	streetsAround(pos)
	local best = 6
	streetName = nil
	for _, s in ipairs(streets) do
		local _, d = closest(s, pos)
		if d - s.half < best then best, streetName = d - s.half, s.name end
	end
	return streetName
end

local status = Hud.status("Bike", 1, 210)

-- The card to pick a motorbike: shown at the start, and later from the menu or with B
local picker = Instance.new("Frame")
picker.Name = "Pick a bike"
picker.AnchorPoint, picker.Position, picker.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 6), UDim2.new(0, 324, 0, 178)
picker.BackgroundColor3, picker.BackgroundTransparency, picker.Visible = Color3.fromRGB(20, 24, 30), 0.2, false
Hud.round(picker)
local tiles = {}
local function currentBike() return player:GetAttribute("Bike") or Bikes.Default end
local bikeItem = Hud.item(3, "", function() picker.Visible = true end)
local function showBike()
	bikeItem.set("Motorbike: " .. Bikes.name(currentBike()) .. Hud.key("B"))
	for id, tile in pairs(tiles) do
		tile.BackgroundColor3 = id == currentBike() and Color3.fromRGB(40, 110, 190) or Color3.fromRGB(60, 66, 76)
	end
end
local heading = Hud.text("TextLabel", picker, UDim2.new(1, 0, 0, 28), 14)
heading.Text, heading.BackgroundTransparency = "Pick your motorbike", 1
for i, id in ipairs(Bikes.Order) do
	local tile = Hud.text("TextButton", picker, UDim2.new(0, 152, 0, 142), 14)
	tile.Position, tile.Text = UDim2.new(0, 8 + (i - 1) * 156, 0, 28), ""
	tile.BackgroundTransparency = 0.2
	local name = Hud.text("TextLabel", tile, UDim2.new(1, 0, 0, 26), 14)
	name.Position, name.BackgroundTransparency, name.Text = UDim2.new(0, 0, 1, -28), 1, Bikes.name(id)
	local view = Instance.new("ViewportFrame")
	view.Size, view.BackgroundTransparency, view.Active = UDim2.new(1, 0, 1, -26), 1, false
	view.Ambient, view.LightColor = Color3.fromRGB(170, 170, 175), Color3.fromRGB(255, 255, 255)
	for _, made in ipairs(Bikes.parts(id)) do
		made[1].Anchored, made[1].CFrame = true, made[2]
		made[1].Parent = view
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView, camera.CFrame = 30, CFrame.lookAt(Vector3.new(9.5, 4.5, -8), Vector3.new(0, 1.8, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = tile
	tile.Activated:Connect(function()
		picker.Visible = false
		event:FireServer("choose bike", id)
	end)
	tiles[id] = tile
end
player:GetAttributeChangedSignal("Bike"):Connect(showBike)
showBike()
picker.Parent = Hud.gui("BikePicker")
picker.Visible = true

local seat, root, lv, ao
local speed, yaw, lean, pitch = 0, 0, 0, 0
local startedAt, finishedIn
local skipped = false
local rescuedAt = -10
local pushing, stuckFor = false, 0 -- stuckFor: seconds of pushing without getting anywhere

local function yawOf(cf)
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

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

-- Puts the bike at a spot with the player on it. parked: only brings the bike, the player stays where they are.
local function placeAt(x, y, z, heading, parked)
	Crash.standUp()
	if parked then
		event:FireServer("park bike", x, y, z, heading)
		return
	end
	yaw = heading
	speed, lean, pitch, stuckFor = 0, 0, 0, 0
	if not root or not root.Parent or (root.Position - Vector3.new(x, y, z)).Magnitude > 250 then
		-- Off the bike, or going far: ask for a new one there. It waits until the ground has loaded.
		event:FireServer("new bike", x, y, z, yaw)
		return
	end
	root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
	root.Parent:PivotTo(CFrame.new(x, y + 2.4, z) * CFrame.Angles(0, yaw, 0))
end
local function place(x, y, z, i, line, parked)
	line = line or points
	local a, b = line[i], line[i + 1]
	placeAt(x, y, z, math.atan2(-(b.x - a.x), -(b.z - a.z)), parked)
end

-- The road closest to a spot, whichever it is, not only the ride: away, x, y, z, yaw. Nothing if there is none within reach.
local REACH = 420 -- studs, about 120 m
local ROAD_FOLDERS = { "Roads", "Side streets", "Rail roads", "Scenery" }
-- In the map with everything in it, Scenery draws the roads: flat, wide, dark blocks without a name of their own
local function isRoad(p)
	if p.Name == "Road" then return true end
	return p.Name == "B" and not p.CanCollide and p.Size.Y < 0.3 and p.Size.X > 6 and p.Size.Z > 10 and p.Color.R < 0.27 and p.Color.B < 0.3
end
local function nearestRoad(pos, facing)
	local best, bx, by, bz, dx, dz, half = REACH, nil, nil, nil, nil, nil, 0
	local function try(line, wide, flat)
		local _, away, i, x, z, y = closest(line, pos)
		if away >= best then return end
		if flat then
			-- the streets have no heights of their own
			local ground = groundUnder(Vector3.new(x, pos.Y + 8, z))
			if not ground then return end
			y = ground.Position.Y
		elseif math.abs(y - pos.Y) > 60 then
			return -- on a bridge far above, or under one
		end
		best, bx, by, bz, half = away, x, y, z, wide
		dx, dz = line[i + 1].x - line[i].x, line[i + 1].z - line[i].z
	end
	for _, ride in ipairs(rides) do try(ride.points, 0) end
	for _, line in ipairs(Route.Shortcuts or {}) do try(line, 0) end
	for _, s in ipairs(streetsAround(pos)) do try(s, s.half, true) end
	for _, name in ipairs(ROAD_FOLDERS) do
		local folder = workspace:FindFirstChild(name)
		for _, p in ipairs(folder and folder:GetChildren() or {}) do
			if isRoad(p) and (p.Position - pos).Magnitude < REACH + p.Size.X / 2 then
				local a, b = (p.CFrame * CFrame.new(-p.Size.X / 2, p.Size.Y / 2, 0)).Position, (p.CFrame * CFrame.new(p.Size.X / 2, p.Size.Y / 2, 0)).Position
				try({ { x = a.X, y = a.Y, z = a.Z }, { x = b.X, y = b.Y, z = b.Z } }, p.Size.Z / 2)
			end
		end
	end
	if not bx then return nil end
	local length = math.sqrt(dx * dx + dz * dz)
	dx, dz = dx / length, dz / length
	-- The way the player looks, on the left side of the road
	if dx * -math.sin(facing) + dz * -math.cos(facing) < 0 then dx, dz = -dx, -dz end
	local side = math.min(half / 2, 7)
	return best, bx + dz * side, by, bz - dx * side, math.atan2(-dx, -dz)
end
local safe -- the last spot with ground under the bike
-- parked: bring the bike to the player, instead of the player to the road
local function returnTo(pos, parked)
	local _, away, i, x, z, y = locate(pos)
	local line, li, lx, lz, ly = onShortcut(pos, away)
	if line then
		x, y, z, i = lx, ly, lz, li
		away = math.sqrt((pos.X - lx) ^ 2 + (pos.Z - lz) ^ 2)
	end
	local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local facing = body and yawOf(body.CFrame) or yaw
	if away < 60 and math.abs(y - pos.Y) < 60 and not parked then
		place(x, y, z, i, line)
		return
	end
	-- Away from the ride, also after its end: the road right here, never a jump to the ride
	local near, rx, ry, rz, heading = nearestRoad(pos, facing)
	if not near then
		-- No road here: at the player's feet, or on the last ground that was under the bike
		local ground = not parked and groundUnder(pos)
		local spot = ground and ground.Position or (not parked and safe) or pos - Vector3.new(0, 3, 0)
		rx, ry, rz, heading = spot.X, spot.Y, spot.Z, facing
	end
	if parked and math.sqrt((rx - pos.X) ^ 2 + (rz - pos.Z) ^ 2) < 6 then
		local all = RaycastParams.new()
		all.FilterType = Enum.RaycastFilterType.Exclude
		all.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild(player.Name .. "_Motor") }
		-- not on top of the player: ahead, or where the ground goes on, as on a platform
		for _, turn in ipairs({ 0, math.pi, math.pi / 2, -math.pi / 2 }) do
			local sx, sz = rx - math.sin(heading + turn) * 8, rz - math.cos(heading + turn) * 8
			local ground = workspace:Raycast(Vector3.new(sx, ry + 5, sz), Vector3.new(0, -8, 0), all)
			if ground and math.abs(ground.Position.Y - ry) < 2 then
				rx, ry, rz = sx, ground.Position.Y, sz
				break
			end
		end
	end
	placeAt(rx, ry, rz, heading, parked)
end
Crash.back = returnTo
-- The bike standing somewhere without its rider: how far from the player, in studs
local function parkedAway()
	local bike = workspace:FindFirstChild(player.Name .. "_Motor")
	local r, body = bike and bike:FindFirstChild("Root"), player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return r and body and (r.Position - body.Position).Magnitude or math.huge
end
local MOUNT = 30 -- studs: from this close you can get on
local function backToRoad()
	if Crash.isDown() then return end -- lying on the road: Crash brings the player back
	if root and root.Parent then
		returnTo(root.Position)
	elseif parkedAway() < MOUNT then
		event:FireServer("get on")
	else
		local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if body then returnTo(body.Position, true) end
	end
end
local function startOver()
	startedAt, finishedIn, skipped, lastSegment = nil, nil, false, 1
	place(points[1].x, points[1].y, points[1].z, 1)
end
Hud.item(1, "Back to road" .. Hud.key("R"), backToRoad)
Hud.item(2, "Restart ride", startOver)
if #rides > 1 then
	local names = {}
	for i, ride in ipairs(rides) do names[i] = ride.name end
	Hud.list(4, "Change ride", names, function(n)
		useRide(n)
		startOver()
	end)
end

-- Jump to the start of the next section, for testing one part without riding there
local function nextSection()
	for _, section in ipairs(sections) do
		if section.point > lastSegment + 1 then return section end
	end
	return sections[2] and sections[1]
end
local skip = Hud.item(5, "Skip ahead", function()
	local section = nextSection()
	if not section then return end
	lastSegment, skipped, finishedIn = section.point, true, nil
	local p = points[section.point]
	place(p.x, p.y, p.z, section.point)
end)
skip.set("Skip ahead", #sections > 1)
UserInputService.InputBegan:Connect(function(input, typing)
	if typing then return end
	if input.KeyCode == Enum.KeyCode.R then backToRoad() end
	if input.KeyCode == Enum.KeyCode.B then picker.Visible = not picker.Visible end
end)

-- The horn: H, or the round button on a touch screen. Held it is one long honk, tapped it beeps as fast as you can tap.
-- The attribute "Horn" on the player tells the traffic about it.
local myHorn
local function readyHorn()
	if myHorn and myHorn.id == currentBike() then return end
	if myHorn then myHorn.destroy() end
	myHorn = HeldHorn.new(currentBike(), nil, true)
end
local honking = false
local function honk(on)
	on = on and root ~= nil and root.Parent ~= nil
	if on == honking then return end
	honking = on
	player:SetAttribute("Horn", on)
	if on then
		readyHorn()
		myHorn.press()
	else
		myHorn.release()
	end
	event:FireServer("horn", on)
end
player:GetAttributeChangedSignal("Bike"):Connect(function()
	honk(false)
	readyHorn()
end)
task.spawn(readyHorn)
-- Other players' horns
local theirs = {}
event.OnClientEvent:Connect(function(what, who, on)
	if what ~= "horn" or who == player then return end
	local bike = workspace:FindFirstChild(who.Name .. "_Motor")
	local body = bike and bike:FindFirstChild("Root")
	local id, horn = who:GetAttribute("Bike") or Bikes.Default, theirs[who]
	if horn and (horn.id ~= id or horn.sound.Parent ~= body or not body) then
		horn.destroy()
		horn, theirs[who] = nil, nil
	end
	if on and body then
		horn = horn or HeldHorn.new(id, body, false)
		theirs[who] = horn
		horn.press()
	elseif horn then
		horn.release()
	end
end)
Players.PlayerRemoving:Connect(function(who) theirs[who] = nil end)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.H then honk(true) end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.H then honk(false) end
end)
UserInputService.WindowFocusReleased:Connect(function() honk(false) end)
local hornButton
if UserInputService.TouchEnabled then
	hornButton = Hud.text("TextButton", Hud.gui("HornButton"), UDim2.new(0, 56, 0, 56), 13)
	hornButton.AnchorPoint = Vector2.new(1, 1)
	hornButton.Text, hornButton.Visible = "Horn", false
	-- Just left of Roblox's jump button, which is larger and higher up on tablets
	Hud.onScreen(function()
		local small = Hud.small()
		local size = small and 56 or 80
		hornButton.Size = UDim2.new(0, size, 0, size)
		hornButton.Position = UDim2.new(1, small and -107 or -186, 1, small and -26 or -110)
		Hud.round(hornButton, size / 2)
	end)
	hornButton.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then honk(true) end
	end)
	hornButton.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then honk(false) end
	end)
end

-- A fast bike can get ahead of the ground that is still loading. Then a hidden floor carries it at the height of the
-- road, and it slows down until the ground is there. Returns whether the floor is in use.
local floor = Instance.new("Part")
floor.Name, floor.Size = "Safety floor", Vector3.new(24, 2, 40)
floor.Anchored, floor.Transparency, floor.CanQuery, floor.CanTouch = true, 1, false, false
floor.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0, 100, 100)
local FLOOR_AWAY = CFrame.new(0, -5000, 0)
floor.CFrame = FLOOR_AWAY
floor.Parent = workspace
local lastGround -- where the ground was last seen: { position, normal, when, root }
local floorUsed = false
local function carry(ground, heading)
	local pos = root.Position
	if ground then lastGround = { ground.Position, ground.Normal, os.clock(), root } end
	local soon = pos + heading * math.max(speed * 0.12, 0)
	local height
	if not (ground and groundUnder(soon)) and lastGround and lastGround[4] == root then
		local at, normal = lastGround[1], lastGround[2]
		local _, away, _, _, _, y = locate(pos)
		local line, _, _, _, ly = onShortcut(pos, away)
		if line then y, away = ly, 0 end
		if away < 60 then
			height = y
		elseif os.clock() - lastGround[3] < 5 then
			height = at.Y - (normal.X * (pos.X - at.X) + normal.Z * (pos.Z - at.Z)) / math.max(normal.Y, 0.9)
		end
		-- far below: it fell off something, and gets put back on the road. Far above: it is on a bridge.
		if height and (pos.Y < height - 4 or pos.Y > height + 12) then height = nil end
	end
	if height then
		floor.CFrame = CFrame.new(pos.X, height - 1.05, pos.Z) * CFrame.Angles(0, yaw, 0)
	elseif floorUsed then
		floor.CFrame = FLOOR_AWAY
	end
	floorUsed = height ~= nil
	return floorUsed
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
		honk(false)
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

local runEngine = Engines.own()
RunService.Heartbeat:Connect(function(dt)
	-- The engine runs while you sit on the bike and dies when you fall
	local on = root ~= nil and root.Parent ~= nil and not Crash.isDown()
	runEngine(dt, currentBike(), on and speed / KMH or 0, on and not root.Anchored and math.max(seat.ThrottleFloat, 0) or 0, on, player:GetAttribute("Horn"))
	if hornButton then hornButton.Visible = root ~= nil and root.Parent ~= nil end
	if Crash.isDown() then
		status.show(string.format("You crashed at %d km/h", math.floor(Crash.lastHit + 0.5)))
		return
	end
	if not root or not root.Parent then
		-- On foot. A station or bus stop close by has the status instead.
		local away = parkedAway()
		status.show(away < 400 and string.format("Your motorbike is %d m away", math.floor(away / Route.StudsPerMetre + 0.5)) or "On foot", { filler = true },
			{ (away < MOUNT and "Get on" or "Get my motorbike") .. Hud.key("R"), backToRoad })
		return
	end
	if root.Anchored then
		status.show("Loading the road...")
		return
	end
	-- A bike sitting this low has sunk into the ground: lift it back out.
	local ground = groundUnder(root.Position)
	if ground and root.Position.Y < ground.Position.Y + 0.9 then
		local v, p = root.AssemblyLinearVelocity, root.Position
		root.Parent:PivotTo(CFrame.new(p.X, ground.Position.Y + 2.4, p.Z) * CFrame.Angles(0, yaw, 0))
		root.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
	end
	if ground then safe = ground.Position end
	-- Fallen through or off the map: back onto the road at the same spot, with the ride still running.
	if not ground and os.clock() - rescuedAt > 2 then
		if safe and root.Position.Y < safe.Y - 45 then
			rescuedAt = os.clock()
			-- at the height of the last ground, or no road would be close enough
			returnTo(Vector3.new(root.Position.X, safe.Y + 2, root.Position.Z))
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

	local late = carry(ground, look)
	-- Hitting traffic: how hard decides what happens to both.
	local hit = Crash.ride(dt, root, look * speed)
	if Crash.isDown() then return end
	if hit and hit.speed then speed = math.min(speed, hit.speed) end

	-- Hitting something: lose the speed instead of pushing against the wall.
	local actual = root.AssemblyLinearVelocity:Dot(look)
	if speed > actual + 15 then speed = math.max(actual, 0) end
	-- Riding off closes the card. Pushing without getting anywhere brings up the way back to the road.
	if throttle > 0 and not pushing then picker.Visible = false end
	pushing = throttle > 0
	if math.abs(actual) > 6 then stuckFor = 0 elseif throttle ~= 0 then stuckFor = stuckFor + dt end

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

	if late then speed = math.min(speed, math.max(speed - 2 * BRAKING * dt, 20)) end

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
	lv.VectorVelocity = hit and look * speed + hit.push or look * speed
	ao.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, hit and lean + hit.lean or lean)

	local done, side, i = locate(root.Position)
	local left = total - done
	if startedAt and not finishedIn and left < 25 and side < 40 then finishedIn = os.clock() - startedAt end
	local t = finishedIn or (startedAt and os.clock() - startedAt) or 0
	local clock = string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60))
	local line, li = onShortcut(root.Position, side)
	local road = line and line[li].name or side > 6 * Route.StudsPerMetre and sideStreet(root.Position) or points[i].name
	local following = nextSection()
	skip.set(following and "Skip to " .. following.name or "Skip ahead", #sections > 1)
	if finishedIn and side > 100 then
		-- Riding on after the end
		status.show(string.format("%s\n%d km/h", road, math.floor(math.abs(speed) / KMH + 0.5)), nil, stuckFor > 1.5 and { "Back to road" .. Hud.key("R"), backToRoad } or nil)
	elseif finishedIn then
		status.show("You reached " .. rides[chosen].finish .. " in " .. clock .. (skipped and " (skipped ahead)" or ""), nil, { "Ride again", startOver })
	else
		status.show(string.format("%s\n%d km/h   %s   %.1f km", road, math.floor(math.abs(speed) / KMH + 0.5), clock, left / Route.StudsPerMetre / 1000),
			nil, stuckFor > 1.5 and { "Back to road" .. Hud.key("R"), backToRoad } or nil)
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
