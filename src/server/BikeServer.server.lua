-- Gives every player a motorbike at the start of the route and seats them on it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
-- Bikes roll through what lies on the road after a crash: a small part under a wheel would throw them into the air.
local PhysicsService = game:GetService("PhysicsService")
PhysicsService:RegisterCollisionGroup("Bike")
PhysicsService:RegisterCollisionGroup("Wreckage")
PhysicsService:CollisionGroupSetCollidable("Bike", "Wreckage", false)
local GROUND = CFrame.new(0, -1.7, 0) -- the ground, from the middle of the bike's root
local bikes = {}

-- The bike's script on the player's side uses this to say "the ground is here", to ask for a new bike and to pick which one.
local event = Instance.new("RemoteEvent")
event.Name = "BikeEvent"
event.Parent = ReplicatedStorage

local function weld(root, p, offset)
	p.CFrame = root.CFrame * offset
	local w = Instance.new("Weld")
	w.Name = "Hold"
	w.Part0, w.Part1, w.C0 = root, p, offset
	w.Parent = p
end

-- Puts the looks of a bike on it. Works while someone rides it: what drives the bike stays as it is.
local function dress(model, id)
	local root = model.Root
	local looks = model:FindFirstChild("Looks")
	if looks then looks:Destroy() end
	looks = Instance.new("Folder")
	looks.Name = "Looks"
	for _, made in ipairs(Bikes.parts(id)) do
		weld(root, made[1], GROUND * made[2])
		made[1].Parent = looks
	end
	looks.Parent = model
	model.Seat.Hold.C0 = GROUND * Bikes.seat(id) * CFrame.new(0, -0.2, 0)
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
		local ball = Instance.new("Part")
		ball.Name, ball.Shape, ball.Size = "Contact", Enum.PartType.Ball, Vector3.new(2.2, 2.2, 2.2)
		ball.Transparency, ball.CanCollide = 1, true
		ball.CustomPhysicalProperties = slick
		weld(root, ball, CFrame.new(0, -0.6, z))
		ball.Parent = model
	end

	local seat = Instance.new("VehicleSeat")
	seat.Name, seat.Size = "Seat", Vector3.new(1, 0.4, 2)
	seat.Transparency, seat.CanCollide, seat.Massless = 1, false, true
	weld(root, seat, CFrame.new(0, 0.8, 0.6))
	seat.Parent = model
	dress(model, player:GetAttribute("Bike") or Bikes.Default)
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

-- parked: the bike stands there and the player stays where they are
local function giveBike(player, cf, parked)
	local character = player.Character
	local humanoid = character and character:FindFirstChild("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end
	if bikes[player] then bikes[player]:Destroy() end
	pcall(player.RequestStreamAroundAsync, player, cf.Position, 5) -- load the road there first
	if player.Character ~= character or humanoid.Health <= 0 then return end
	local model, seat = buildBike(player, cf)
	bikes[player] = model
	if parked then return end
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

-- Asks for the ground a few seconds ahead of every moving bike, so that it is there before the bike is.
local AHEAD_SECONDS = { 2.5, 5 }
task.spawn(function()
	while task.wait(0.8) do
		for player, model in pairs(bikes) do
			local root = model.Parent and model:FindFirstChild("Root")
			local v = root and not root.Anchored and root.AssemblyLinearVelocity
			if v and v.Magnitude > 20 then
				for _, seconds in ipairs(AHEAD_SECONDS) do
					task.spawn(pcall, player.RequestStreamAroundAsync, player, root.Position + v * seconds, 3)
				end
			end
		end
	end
end)

local lastAsked, honking = {}, {}
event.OnServerEvent:Connect(function(player, what, x, y, z, yaw)
	local model = bikes[player]
	if what == "choose bike" then
		if not Bikes.valid(x) or player:GetAttribute("Bike") == x then return end
		player:SetAttribute("Bike", x)
		if model and model.Parent then dress(model, x) end
	elseif what == "horn" then
		if type(x) == "boolean" and x ~= (honking[player] or false) then
			honking[player] = x
			event:FireAllClients("horn", player, x)
		end
	elseif what == "ground ready" then
		local root = model and model:FindFirstChild("Root")
		if root and root.Anchored then
			root.Anchored = false
			root:SetNetworkOwner(player)
		end
	elseif what == "get on" then
		local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
		local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local seat = model and model.Parent and model:FindFirstChild("Seat")
		if humanoid and body and seat and not seat.Occupant and (seat.Position - body.Position).Magnitude < 40 then seat:Sit(humanoid) end
	elseif what == "new bike" or what == "park bike" then
		for _, n in ipairs({ x or false, y or false, z or false, yaw or false }) do
			if type(n) ~= "number" or n ~= n or math.abs(n) > 100000 then return end
		end
		if lastAsked[player] and os.clock() - lastAsked[player] < 1 then return end
		lastAsked[player] = os.clock()
		giveBike(player, CFrame.new(x, y + 2.4, z) * CFrame.Angles(0, yaw, 0), what == "park bike")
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
	bikes[player], lastAsked[player], honking[player] = nil, nil, nil
end)
