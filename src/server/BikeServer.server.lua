-- Gives every player a motorbike at the start of the route and seats them on it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local bikes = {}

-- The bike's script on the player's side uses this to say "the ground is here" and to ask for a new bike.
local event = Instance.new("RemoteEvent")
event.Name = "BikeEvent"
event.Parent = ReplicatedStorage

local function part(model, root, props, offset)
	local p = Instance.new(props.ClassName or "Part")
	p.Name = props.Name
	p.Size = props.Size
	p.Color = props.Color or Color3.fromRGB(30, 30, 34)
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then p.Shape = props.Shape end
	p.Transparency = props.Transparency or 0
	p.CanCollide = props.CanCollide or false
	p.Massless = not props.CanCollide
	p.CFrame = root.CFrame * offset
	p.Parent = model
	local w = Instance.new("WeldConstraint")
	w.Part0 = root
	w.Part1 = p
	w.Parent = p
	return p
end

local function buildBike(player, cf)
	local model = Instance.new("Model")
	model.Name = player.Name .. "_Motor"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 4)
	root.Transparency = 1
	root.CanCollide = false
	root.Anchored = true
	root.CFrame = cf
	root.Parent = model
	model.PrimaryPart = root

	-- Two hidden frictionless balls carry the bike; the drive script does the rest.
	local slick = PhysicalProperties.new(1, 0, 0, 100, 100)
	for _, z in ipairs({ -2, 2 }) do
		local ball = part(model, root, { Name = "Contact", Size = Vector3.new(2.2, 2.2, 2.2), Shape = Enum.PartType.Ball, Transparency = 1, CanCollide = true }, CFrame.new(0, -0.6, z))
		ball.CustomPhysicalProperties = slick
		part(model, root, { Name = "Wheel", Size = Vector3.new(0.5, 2.2, 2.2), Shape = Enum.PartType.Cylinder }, CFrame.new(0, -0.4, z))
	end
	local red = Color3.fromRGB(200, 40, 40)
	part(model, root, { Name = "Body", Size = Vector3.new(0.9, 1, 2.6), Color = red }, CFrame.new(0, 0.1, 0.5))
	part(model, root, { Name = "Floor", Size = Vector3.new(1.1, 0.3, 1.6), Color = red }, CFrame.new(0, -0.5, -0.7))
	part(model, root, { Name = "Front", Size = Vector3.new(1.1, 2.4, 0.4), Color = red }, CFrame.new(0, 0.7, -1.7) * CFrame.Angles(math.rad(12), 0, 0))
	part(model, root, { Name = "Handlebar", Size = Vector3.new(2.6, 0.2, 0.2) }, CFrame.new(0, 1.9, -1.4))
	part(model, root, { Name = "Headlight", Size = Vector3.new(0.6, 0.5, 0.2), Color = Color3.fromRGB(255, 250, 220) }, CFrame.new(0, 1.4, -2))

	local seat = part(model, root, { ClassName = "VehicleSeat", Name = "Seat", Size = Vector3.new(1, 0.4, 2) }, CFrame.new(0, 0.8, 0.6))
	seat.HeadsUpDisplay = false

	local att = Instance.new("Attachment")
	att.Name = "Drive"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "Velocity"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(20000, 0, 20000) -- no vertical force, gravity keeps it down
	lv.VectorVelocity = Vector3.new(0, 0, 0)
	lv.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Name = "Upright"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.MaxTorque = 1000000
	ao.Responsiveness = 40
	ao.CFrame = cf.Rotation
	ao.Parent = root

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local rider = seat.Occupant and Players:GetPlayerFromCharacter(seat.Occupant.Parent)
		if rider then
			if not root.Anchored then root:SetNetworkOwner(rider) end
		else
			-- Stay facing the way it was left.
			local look = root.CFrame.LookVector
			ao.CFrame = CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
		end
	end)

	-- Stays anchored until the player's side has the ground, or it would fall through.
	model.Parent = workspace
	return model, seat
end

local function startCFrame(slot)
	local a, b = Route.Points[1], Route.Points[2]
	local flat = Vector3.new(b.x - a.x, 0, b.z - a.z)
	local dir = flat.Unit
	local ahead = 6 + slot * 8
	local rise = (b.y - a.y) * ahead / math.sqrt(flat.X ^ 2 + flat.Z ^ 2)
	local pos = Vector3.new(a.x, a.y + rise + 2.4, a.z) + dir * ahead
	return CFrame.lookAt(pos, pos + dir)
end

local function giveBike(player, cf)
	local character = player.Character
	local humanoid = character and character:FindFirstChild("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end
	if bikes[player] then bikes[player]:Destroy() end
	pcall(player.RequestStreamAroundAsync, player, cf.Position, 5) -- load the road there first
	if player.Character ~= character or humanoid.Health <= 0 then return end
	local model, seat = buildBike(player, cf)
	bikes[player] = model
	character:PivotTo(seat.CFrame * CFrame.new(0, 3, 0))
	for _ = 1, 20 do
		task.wait(0.1)
		if bikes[player] ~= model or not model.Parent or seat.Occupant then break end
		seat:Sit(humanoid)
	end
end

local function onCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local hrp = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not hrp then return end
	task.wait(0.5)
	if player.Character == character then giveBike(player, startCFrame(player.UserId % 4)) end
end

local lastAsked = {}
event.OnServerEvent:Connect(function(player, what, x, y, z, yaw)
	local model = bikes[player]
	if what == "ground ready" then
		local root = model and model:FindFirstChild("Root")
		if root and root.Anchored then
			root.Anchored = false
			root:SetNetworkOwner(player)
		end
	elseif what == "new bike" then
		for _, n in ipairs({ x or false, y or false, z or false, yaw or false }) do
			if type(n) ~= "number" or n ~= n or math.abs(n) > 100000 then return end
		end
		if lastAsked[player] and os.clock() - lastAsked[player] < 1 then return end
		lastAsked[player] = os.clock()
		giveBike(player, CFrame.new(x, y + 2.4, z) * CFrame.Angles(0, yaw, 0))
	end
end)

local function onPlayer(player)
	player.CharacterAdded:Connect(function(character) onCharacter(player, character) end)
	if player.Character then onCharacter(player, player.Character) end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in ipairs(Players:GetPlayers()) do task.spawn(onPlayer, player) end
Players.PlayerRemoving:Connect(function(player)
	if bikes[player] then bikes[player]:Destroy() end
	bikes[player], lastAsked[player] = nil, nil
end)
