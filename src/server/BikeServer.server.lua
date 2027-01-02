-- Gives every player a motorbike at the start of the route and seats them on it. The cars and the bus to drive are made here as well.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
local RiderSize = require(ReplicatedStorage:WaitForChild("RiderSize"))
local Graphics = require(ReplicatedStorage:WaitForChild("Graphics"))
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Race = require(ReplicatedStorage:WaitForChild("RaceServer"))
-- Bikes roll through what lies on the road after a crash: a small part under a wheel would throw them into the air.
local PhysicsService = game:GetService("PhysicsService")
PhysicsService:RegisterCollisionGroup("Bike")
PhysicsService:RegisterCollisionGroup("Wreckage")
PhysicsService:CollisionGroupSetCollidable("Bike", "Wreckage", false)
-- The driven bus ploughs through traffic and wrecks instead of being stopped by them: its hits are worked out by the
-- crash scripts (Crash, CrashServer). Walls, kerbs and the road still stop it.
PhysicsService:RegisterCollisionGroup("DrivenBus")
PhysicsService:RegisterCollisionGroup("TrafficSolid")
PhysicsService:RegisterCollisionGroup("Wreck") -- may not be there yet: CrashServer makes it too
for _, other in ipairs({ "TrafficSolid", "Wreck", "Wreckage" }) do PhysicsService:CollisionGroupSetCollidable("DrivenBus", other, false) end
-- A player's car ploughs through motorbikes the same way; cars, buses and their wrecks still stop it
PhysicsService:RegisterCollisionGroup("DrivenCar")
PhysicsService:RegisterCollisionGroup("TrafficBike")
for _, pair in ipairs({ { "DrivenCar", "TrafficBike" }, { "DrivenCar", "Wreckage" }, { "DrivenBus", "TrafficBike" } }) do PhysicsService:CollisionGroupSetCollidable(pair[1], pair[2], false) end
local BusSeats = require(ReplicatedStorage:WaitForChild("BusSeats"))
local GROUND = CFrame.new(0, -1.7, 0) -- the ground, from the middle of the bike's root
local bikes = {}

-- The bike's script on the player's side uses this to say "the ground is here", to ask for a new bike and to pick which one.
local event = Instance.new("RemoteEvent")
event.Name = "BikeEvent"
event:SetAttribute("Buses", ReplicatedStorage:FindFirstChild("BusData") ~= nil)
event.Parent = ReplicatedStorage

local function weld(root, p, offset)
	p.CFrame = root.CFrame * offset
	local w = Instance.new("Weld")
	w.Name = "Hold"
	w.Part0, w.Part1, w.C0 = root, p, offset
	w.Parent = p
end

-- Puts the looks of a bus on it, its doors last: they are kept in `doors` to open and close them.
local doors = {}
local function dressBus(model, line)
	local Model = require(ReplicatedStorage:WaitForChild("BusModel"))
	local set = Model.new(Model.Shape, "Bus")
	Model.paint(set, line)
	local looks = Instance.new("Folder")
	looks.Name = "Looks"
	local leaves = {}
	for i, p in ipairs(set.parts) do
		local d = set.list[i]
		p.CanCollide, p.CanQuery, p.Massless = false, false, true
		weld(model.Root, p, GROUND * Model.spot(d, 0, 0))
		p.Anchored = false
		if d.slide then table.insert(leaves, { hold = p.Hold, d = d }) end
		p.Parent = looks
	end
	looks.Parent = model
	doors[model] = { leaves = leaves, open = 0, side = 1, spot = Model.spot }
end
-- side: 1 right, -1 left, 0 closes them
local function moveDoors(model, side)
	local these = doors[model]
	if not these then return end
	local run = {}
	these.run = run -- a newer wish stops this one
	model:SetAttribute("Doors", side) -- getting off depends on it
	if side ~= 0 and these.open == 0 then these.side = side end
	local goal = side ~= 0 and side == these.side and 1 or 0
	task.spawn(function()
		while these.run == run and model.Parent and these.open ~= goal do
			local dt = task.wait() or 0.03
			these.open = goal > these.open and math.min(these.open + dt, 1) or math.max(these.open - dt, 0)
			for _, leaf in ipairs(these.leaves) do leaf.hold.C0 = GROUND * these.spot(leaf.d, these.open, these.side) end
		end
	end)
end

-- Passengers ------------------------------------------------------------------------------------------
local M = Route.StudsPerMetre
local changing = {} -- who is on the way to another seat
local cabins = {} -- the passenger seats and the door prompts of every bus: { seats, prompts }
-- Off whatever they sit on, at once: moving a player who is still on a seat would move the whole bus
local function leaveSeat(humanoid)
	local seat = humanoid.SeatPart
	if not seat then return end
	local hold = seat:FindFirstChild("SeatWeld")
	if hold then hold:Destroy() end
	humanoid.Sit = false
end
local function sitDown(model, seat, humanoid)
	changing[humanoid] = true
	leaveSeat(humanoid)
	for _ = 1, 10 do
		if not model.Parent or humanoid.Health <= 0 or seat.Occupant then break end
		seat:Sit(humanoid)
		task.wait(0.1)
	end
	changing[humanoid] = nil
end
local function addCabin(model, owner)
	local root = model.Root
	root.RootPriority = 100 -- whoever sits in it, the bus stays the driver's to move
	local cabin = { seats = BusSeats.fit(model, weld, GROUND), prompts = {} }
	for _, seat in ipairs(cabin.seats) do
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			local driver = model:FindFirstChild("Seat") and model.Seat.Occupant
			local who = driver and Players:GetPlayerFromCharacter(driver.Parent)
			if who and not root.Anchored then root:SetNetworkOwner(who) end
		end)
	end
	for _, at in ipairs({ Vector3.new(-1.25, 1.3, -4.2), Vector3.new(1.25, 1.6, 0.4), Vector3.new(1.25, 1.6, 4.6) }) do
		local door = Instance.new("Part")
		door.Name, door.Size, door.Transparency = "Door", Vector3.new(0.2, 0.2, 0.2), 1
		door.CanCollide, door.CanQuery, door.CanTouch, door.Massless = false, false, false, true
		weld(root, door, GROUND * CFrame.new(at * M))
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText, prompt.ObjectText = "Get on", owner.DisplayName .. "'s bus"
		prompt.RequiresLineOfSight, prompt.MaxActivationDistance = false, 12
		prompt.Triggered:Connect(function(player)
			local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
			if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or not prompt.Enabled then return end
			local seat = player == owner and not model.Seat.Occupant and model.Seat or BusSeats.free(cabin.seats, 0)
			if seat then sitDown(model, seat, humanoid) end
		end)
		prompt.Parent = door
		door.Parent = model
		table.insert(cabin.prompts, prompt)
	end
	cabins[model] = cabin
end
-- The seat behind the rider of a motorbike, for another player. Its prompt works like those of the bus.
local function addPillion(model, owner)
	local root = model.Root
	root.RootPriority = 100 -- whoever sits behind, the bike stays the rider's to move
	local seat = Instance.new("Seat")
	seat.Name, seat.Size = "Pillion", Vector3.new(1, 0.4, 1)
	seat.Transparency, seat.CanCollide, seat.CanQuery, seat.CanTouch, seat.Massless = 1, false, false, false, true
	weld(root, seat, CFrame.new(0, 1, 2))
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText, prompt.ObjectText = "Get on", owner.DisplayName .. "'s motorbike"
	prompt.RequiresLineOfSight, prompt.MaxActivationDistance, prompt.Enabled = false, 10, false
	prompt.Triggered:Connect(function(player)
		local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
		if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or not prompt.Enabled then return end
		local to = player == owner and not model.Seat.Occupant and model.Seat or seat
		if not to.Occupant then sitDown(model, to, humanoid) end
	end)
	prompt.Parent = seat
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local rider = model:FindFirstChild("Seat") and model.Seat.Occupant
		local who = rider and Players:GetPlayerFromCharacter(rider.Parent)
		if who and not root.Anchored then root:SetNetworkOwner(who) end
	end)
	seat.Parent = model
	cabins[model] = { seats = { seat }, prompts = { prompt }, pillion = seat }
end
-- The seats beside and behind the driver of a car, each with its own prompt at the door
local function addSeats(model, owner, car)
	local root = model.Root
	root.RootPriority = 100
	local cabin = { seats = {}, prompts = {}, each = true }
	for i, at in ipairs(car.seats) do
		local seat = Instance.new("Seat")
		seat.Name, seat.Size = "Passenger", Vector3.new(1, 0.4, 1)
		seat.Transparency, seat.CanCollide, seat.CanQuery, seat.CanTouch, seat.Massless = 1, false, false, false, true
		weld(root, seat, GROUND * CFrame.new(at) * CFrame.new(0, -0.2, 0))
		local door = Instance.new("Attachment")
		door.Name, door.Position = "Door", Vector3.new((at.X < 0 and -1 or 1) * car.width / 2 - at.X, 0.6, 0)
		door.Parent = seat
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText, prompt.ObjectText = "Get in", owner.DisplayName .. "'s car"
		prompt.RequiresLineOfSight, prompt.MaxActivationDistance, prompt.Enabled = false, 9, false
		prompt.Triggered:Connect(function(player)
			local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
			if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or not prompt.Enabled then return end
			local to = player == owner and not model.Seat.Occupant and model.Seat or seat
			if not to.Occupant then sitDown(model, to, humanoid) end
		end)
		prompt.Parent = door
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			local driver = model:FindFirstChild("Seat") and model.Seat.Occupant
			local who = driver and Players:GetPlayerFromCharacter(driver.Parent)
			if who and not root.Anchored then root:SetNetworkOwner(who) end
		end)
		seat.Parent = model
		cabin.seats[i], cabin.prompts[i] = seat, prompt
	end
	cabins[model] = cabin
end
-- Passengers can only get on while the bus or the motorbike stands still
task.spawn(function()
	while task.wait(0.3) do
		for model, cabin in pairs(cabins) do
			local root = model.Parent and model:FindFirstChild("Root")
			if root then
				local still = not root.Anchored and root.AssemblyLinearVelocity.Magnitude < 1.5 * M and not (cabin.pillion and cabin.pillion.Occupant)
				for i, prompt in ipairs(cabin.prompts) do
					local on = still and not (cabin.each and cabin.seats[i].Occupant)
					if prompt.Enabled ~= on then prompt.Enabled = on end
				end
			else
				cabins[model] = nil
			end
		end
	end
end)

-- Puts the looks of a bike on it. Works while someone rides it: what drives the bike stays as it is.
local function dress(model, id, player)
	local root = model.Root
	local looks = model:FindFirstChild("Looks")
	if looks then looks:Destroy() end
	looks = Instance.new("Folder")
	looks.Name = "Looks"
	for _, made in ipairs(Bikes.parts(id, Bikes.paint(player, id))) do
		weld(root, made[1], GROUND * made[2])
		made[1].Parent = looks
	end
	looks.Parent = model
	model.Seat.Hold.C0 = GROUND * Bikes.seat(id) * CFrame.new(0, -0.2, 0)
	if model:FindFirstChild("Pillion") then model.Pillion.Hold.C0 = GROUND * Bikes.pillion(id) * CFrame.new(0, -0.2, 0) end
	model:SetAttribute("Looks", id)
	-- For the loading screen: 1 once it wears its detailed model
	local part = Bikes.progress(id)
	model:SetAttribute("Loaded", part)
	model:SetAttribute("Refused", false)
	if part < 1 then
		task.spawn(function()
			while looks.Parent == model do
				local now, refused = Bikes.progress(id)
				model:SetAttribute("Loaded", math.min(now, 0.99))
				model:SetAttribute("Refused", refused)
				task.wait(0.4)
			end
		end)
	end
	Bikes.later(id, function()
		if model.Parent and model:GetAttribute("Looks") == id then dress(model, id, player) end
	end, Bikes.paint(player, id))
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

	-- Two hidden frictionless balls carry the bike, four the car and the bus; the drive script does the rest.
	local slick = PhysicalProperties.new(1, 0, 0, 100, 100)
	local bus, car = Bikes.bus(player:GetAttribute("Bike")), Bikes.car(player:GetAttribute("Bike"))
	local x, z = car and car.width / 2 - 1.2, car and car.axles / 2
	for _, at in ipairs(car and { { -x, -z }, { x, -z }, { -x, z }, { x, z } } or bus and { { -3.2, -9.3 }, { 3.2, -9.3 }, { -3.2, 12.1 }, { 3.2, 12.1 } } or { { 0, -2 }, { 0, 2 } }) do
		local ball = Instance.new("Part")
		ball.Name, ball.Shape, ball.Size = "Contact", Enum.PartType.Ball, Vector3.new(2.2, 2.2, 2.2)
		ball.Transparency, ball.CanCollide = 1, true
		ball.CustomPhysicalProperties = slick
		weld(root, ball, CFrame.new(at[1], -0.6, at[2]))
		if bus then ball.CollisionGroup = "DrivenBus" elseif car then ball.CollisionGroup = "DrivenCar" end
		ball.Parent = model
	end
	if bus then
		-- One hidden box is what a bus bumps into things with. It starts above the ground, so kerbs pass under it.
		local body = Instance.new("Part")
		body.Name, body.Size = "Body", Vector3.new(2.5, 2.6, 12) * Route.StudsPerMetre
		body.Transparency, body.CanCollide, body.CanQuery = 1, true, false
		body.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 100)
		body.CollisionGroup = "DrivenBus"
		weld(root, body, GROUND * CFrame.new(0, 1.8 * Route.StudsPerMetre, 0))
		body.Parent = model
	end

	if car then
		-- The same for a car. Other cars and their wrecks stop it, motorbikes do not
		local low, high = 0.3 * M, car.height * 0.92
		local shell = Instance.new("Part")
		shell.Name, shell.Size = "Shell", Vector3.new(car.width * 0.96, high - low, car.length * 0.98)
		shell.Transparency, shell.CanCollide, shell.CanQuery = 1, true, false
		shell.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 100)
		shell.CollisionGroup = "DrivenCar"
		shell:SetAttribute("Mass", car.mass)
		weld(root, shell, GROUND * CFrame.new(0, (low + high) / 2, 0))
		shell.Parent = model
	end

	local seat = Instance.new("VehicleSeat")
	seat.Name, seat.Size = "Seat", Vector3.new(1, 0.4, 2)
	seat.Transparency, seat.CanCollide, seat.Massless = 1, false, true
	weld(root, seat, CFrame.new(0, 0.8, 0.6))
	seat.Parent = model
	if bus then
		dressBus(model, bus)
		addCabin(model, player)
		seat.Hold.C0 = GROUND * Bikes.seat(player:GetAttribute("Bike"))
	else
		if car then addSeats(model, player, car) else addPillion(model, player) end
		dress(model, player:GetAttribute("Bike") or Bikes.Default, player)
	end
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
	ao.MaxTorque = (bus or car) and math.huge or 1000000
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

local newest = {} -- counts what each player asked for: only the last one is given
-- parked: the bike stands there and the player stays where they are
local function giveBike(player, cf, parked)
	local character = player.Character
	local humanoid = character and character:FindFirstChild("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end
	if bikes[player] then
		doors[bikes[player]] = nil
		bikes[player]:Destroy()
	end
	local start = Race.spot(player) -- who waits for a race to begin gets every new one at its start
	if start then cf, parked = start, false end
	local mine = (newest[player] or 0) + 1
	newest[player] = mine
	pcall(player.RequestStreamAroundAsync, player, cf.Position, 5) -- load the road there first
	if player.Character ~= character or humanoid.Health <= 0 or newest[player] ~= mine then return end
	local model, seat = buildBike(player, cf)
	bikes[player] = model
	if parked then return end
	leaveSeat(humanoid) -- a passenger in the bus of someone else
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
	if Bikes.bus(player:GetAttribute("Bike")) then player:SetAttribute("Bike", Bikes.Default) end -- a new start is by motorbike
	task.wait(0.1)
	RiderSize.fit(character) -- before they sit down: how high they sit depends on it
	task.spawn(function() -- clothes and body can arrive late
		if not player:HasAppearanceLoaded() then
			player.CharacterAppearanceLoaded:Wait()
		end
		RiderSize.shape(character) -- the same body for everyone, in their own clothes
		RiderSize.fit(character)
		character:SetAttribute("Dressed", true) -- the loading screen waits for it
	end)
	task.wait(0.4)
	-- After a reset or a fall the player's side asks for the bike where the player was; at the start if it does not ask
	local before = newest[player]
	if before then
		task.wait(8)
		if newest[player] ~= before then return end
	end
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
		local other = Bikes.kind(x) ~= "bike" or Bikes.kind(player:GetAttribute("Bike") or Bikes.Default) ~= "bike"
		player:SetAttribute("Bike", x)
		if other then
			lastAsked[player] = nil -- the player's side asks for the new one at once, with the place for it
		elseif model and model.Parent then
			dress(model, x, player)
		end
	elseif what == "paint" then
		if table.find(Bikes.Order, x) and type(y) == "number" and Bikes.paints(x)[y] then Graphics.paint(player, Bikes.paintKey(x), y) end
	elseif what == "graphics" then
		Graphics.choose(player, x)
	elseif what == "gauges" then
		Graphics.gauges(player, x)
	elseif what == "kick" then
		Graphics.kick(player, x)
	elseif what == "hop" then
		-- thrown up by a speed bump, for the others to see (RiderPose): counts on, with the height in metres behind the dot
		if model and model.Parent and type(x) == "number" and x > 0 and x < 0.9 then
			model:SetAttribute("Hop", math.floor(model:GetAttribute("Hop") or 0) % 1000 + 1 + x)
		end
	elseif what == "sound" then
		Graphics.sound(player, x, y)
	elseif what == "key" then
		if Keys.valid(x, y) then Graphics.key(player, x, y) end
	elseif what == "doors" then
		if model and model.Parent and (x == 1 or x == -1 or x == 0) then moveDoors(model, x) end
	elseif what == "signal" then
		if x == -1 or x == 0 or x == 1 then player:SetAttribute("Signal", x) end
	elseif what == "horn" then
		if type(x) == "boolean" and x ~= (honking[player] or false) then
			honking[player] = x
			event:FireAllClients("horn", player, x)
		end
	elseif what == "ground ready" then
		local root = model and model:FindFirstChild("Root")
		if root and root.Anchored and not Race.spot(player) then -- a race lets everyone go at once
			root.Anchored = false
			root:SetNetworkOwner(player)
		end
	elseif what == "get on" then
		local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
		local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local seat = model and model.Parent and model:FindFirstChild("Seat")
		if humanoid and body and seat and not seat.Occupant and (seat.Position - body.Position).Magnitude < (model:FindFirstChild("Body") and 70 or 40) then
			leaveSeat(humanoid)
			seat:Sit(humanoid)
		end
	elseif what == "thrown" then
		-- the rider came off in a crash: so does who sits behind
		local seat = model and model.Parent and model:FindFirstChild("Pillion")
		local behind = seat and seat.Occupant and Players:GetPlayerFromCharacter(seat.Occupant.Parent)
		if not behind or typeof(x) ~= "Vector3" or type(y) ~= "number" then return end
		if not (x.Magnitude < 1000 and y >= 0 and y < 1000) then return end -- also false for numbers that are none
		event:FireClient(behind, "thrown", x, y)
		local body = behind.Character:FindFirstChild("HumanoidRootPart")
		for _ = 1, 30 do -- off the seat, they move by themselves again at once
			if not seat.Parent or not seat:FindFirstChild("SeatWeld") then break end
			task.wait()
		end
		if body and body.Parent and not seat:FindFirstChild("SeatWeld") then pcall(body.SetNetworkOwner, body, behind) end
	elseif what == "next seat" then
		-- a passenger goes to the next free seat
		local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
		local now = humanoid and humanoid.SeatPart
		local cabin = now and not changing[humanoid] and cabins[now.Parent]
		local seat = cabin and table.find(cabin.seats, now) and BusSeats.free(cabin.seats, table.find(cabin.seats, now))
		if seat then sitDown(now.Parent, seat, humanoid) end
	elseif what == "new bike" or what == "park bike" then
		for _, n in ipairs({ x or false, y or false, z or false, yaw or false }) do
			if type(n) ~= "number" or n ~= n or math.abs(n) > 100000 then return end
		end
		if lastAsked[player] and os.clock() - lastAsked[player] < 1 then return end
		lastAsked[player] = os.clock()
		giveBike(player, CFrame.new(x, y + 2.4, z) * CFrame.Angles(0, yaw, 0), what == "park bike")
	end
end)

local lent = { event = event, bike = function(player) return bikes[player] end, give = giveBike }
Race.start(lent)
require(ReplicatedStorage:WaitForChild("RaceLobby")).start(Race, lent)

-- Who may use the fly mode for testing (G): anyone testing in Studio, and in the live game only the account that owns it
local function isDev(player)
	local ok, dev = pcall(function()
		return game:GetService("RunService"):IsStudio() or game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
	end)
	return ok and dev == true
end
local function onPlayer(player)
	player:SetAttribute("Dev", isDev(player))
	for _, id in ipairs(Bikes.Order) do -- picked in the menu, or read from the last visit
		player:GetAttributeChangedSignal(Bikes.paintKey(id)):Connect(function()
			local model = bikes[player]
			if model and model.Parent and (player:GetAttribute("Bike") or Bikes.Default) == id then dress(model, id, player) end
		end)
	end
	task.spawn(Graphics.load, player)
	player.CharacterAdded:Connect(function(character) onCharacter(player, character) end)
	if player.Character then onCharacter(player, player.Character) end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in ipairs(Players:GetPlayers()) do task.spawn(onPlayer, player) end
Players.PlayerRemoving:Connect(function(player)
	if bikes[player] then
		doors[bikes[player]] = nil
		bikes[player]:Destroy()
	end
	bikes[player], lastAsked[player], honking[player], newest[player] = nil, nil, nil, nil
	Graphics.save(player)
end)
-- When the server stops, the saves of who is still here have to finish first
pcall(function()
	game:BindToClose(function()
		local left = 0
		for _, player in ipairs(Players:GetPlayers()) do
			left = left + 1
			task.spawn(function()
				Graphics.save(player)
				left = left - 1
			end)
		end
		while left > 0 or Race.saving() do task.wait() end
	end)
end)
