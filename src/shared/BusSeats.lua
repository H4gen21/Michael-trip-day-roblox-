-- The seats of the Transjakarta buses. The places of the seats are in BusModel.
-- * A bus that a player drives has real seats: BikeServer puts them in with BusSeats.fit.
-- * The buses of the timetable are drawn on each player's own screen, so nothing can be welded to them. Who sits there has
--   the attribute "BusSeat" ("<bus>#<seat>"), given out by the server, and is held on the seat by their own screen.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local REACH = 6 -- studs: from this close you can sit down on a seat
local BusSeats = {}
local function places() return require(ReplicatedStorage:WaitForChild("BusModel")).Seats end

-- Server: gives out the seats in the buses of the timetable
function BusSeats.serve()
	local event = Instance.new("RemoteEvent")
	event.Name = "BusSeatEvent"
	event.Parent = ReplicatedStorage
	event.OnServerEvent:Connect(function(player, bus, seat)
		if bus == nil then
			player:SetAttribute("BusSeat", nil)
			return
		end
		if type(bus) ~= "string" or #bus > 60 or type(seat) ~= "number" or not places()[seat] then return end
		local wanted = bus .. "#" .. seat
		for _, other in ipairs(Players:GetPlayers()) do
			if other:GetAttribute("BusSeat") == wanted then return end
		end
		local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
		if humanoid and humanoid.Health > 0 and not humanoid.SeatPart then player:SetAttribute("BusSeat", wanted) end
	end)
	local function watch(player)
		player.CharacterAdded:Connect(function() player:SetAttribute("BusSeat", nil) end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in ipairs(Players:GetPlayers()) do watch(player) end
end

-- Server: puts a hidden seat on every place of a bus that is driven. weld(root, part, offset), ground: the road from the root
function BusSeats.fit(model, weld, ground)
	local seats = {}
	for i, place in ipairs(places()) do
		local seat = Instance.new("Seat")
		seat.Name, seat.Size = "Passenger " .. i, Vector3.new(1.4, 0.4, 1.4)
		seat.Transparency, seat.CanCollide, seat.CanQuery, seat.CanTouch, seat.Massless = 1, false, false, false, true
		weld(model.Root, seat, ground * place * CFrame.new(0, -0.2, 0))
		seat.Parent = model
		seats[i] = seat
	end
	return seats
end
-- The free seat that comes after number `from`; at first one with nobody beside it
function BusSeats.free(seats, from)
	local spare
	for step = 1, #seats do
		local i = (from + step - 1) % #seats + 1
		if not seats[i].Occupant then
			local beside = seats[i % 2 == 1 and i + 1 or i - 1]
			if from > 0 or not (beside and beside.Occupant) then return seats[i] end
			spare = spare or seats[i]
		end
	end
	return spare
end

-- Client: sitting down in the buses of the timetable. Returns a table with
-- hold(bus, frame): call it every frame, with the name and the place of the bus the player is in, or with nothing.
--   Returns where the HumanoidRootPart belongs while the player sits, and once more when they stand up. Otherwise nil.
-- show(buses): all buses that are drawn, by name, each with its place in `frame`, so that the other players sit on their seats too
function BusSeats.client()
	local player = Players.LocalPlayer
	local event = ReplicatedStorage:WaitForChild("BusSeatEvent")
	local Bus = require(ReplicatedStorage:WaitForChild("BusData"))
	local SEATS, FLOOR = places(), Bus.Floor * Bus.StudsPerMetre
	local mark = Instance.new("Part")
	mark.Name, mark.Size, mark.Transparency = "Bus seat", Vector3.new(0.2, 0.2, 0.2), 1
	mark.Anchored, mark.CanCollide, mark.CanQuery, mark.CanTouch = true, false, false, false
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText, prompt.ObjectText = "Sit down", "Seat"
	prompt.RequiresLineOfSight, prompt.MaxActivationDistance, prompt.Enabled = false, REACH + 6, false
	prompt.Parent = mark
	mark.Parent = workspace

	local inBus, nearest -- the bus the player is in, and the free seat closest by
	local sitting -- { bus, seat, since }
	local leaving = false -- stood up, but the server has not heard it yet
	local function parse(text)
		local bus, seat = tostring(text or ""):match("^(.*)#(%d+)$")
		return bus, tonumber(seat)
	end
	prompt.Triggered:Connect(function()
		if inBus and nearest and not sitting then event:FireServer(inBus, nearest) end
	end)
	player:GetAttributeChangedSignal("BusSeat"):Connect(function()
		if player:GetAttribute("BusSeat") == nil then leaving = false end
	end)
	local function above(place, body) return place * CFrame.new(0, body.Size.Y / 2 + 0.5, 0) end
	local function leave()
		sitting, leaving = nil, player:GetAttribute("BusSeat") ~= nil
		if leaving then event:FireServer(nil) end
	end

	local out = {}
	function out.hold(bus, frame)
		inBus, nearest = bus, nil
		local character = player.Character
		local body = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChild("Humanoid")
		local given, seat = parse(player:GetAttribute("BusSeat"))
		if given and not leaving and not sitting then
			if bus == given and humanoid and humanoid.Health > 0 then
				sitting = { bus = given, seat = seat, since = os.clock() }
				humanoid.Sit = true
			else
				leave() -- got off before the seat was given
			end
		end
		local spot
		if sitting then
			if not body or not humanoid or humanoid.Health <= 0 or bus ~= sitting.bus or not given or humanoid.SeatPart then
				if humanoid and not humanoid.SeatPart then humanoid.Sit = false end
				leave()
			else
				local place = SEATS[sitting.seat]
				if humanoid.Sit or os.clock() - sitting.since < 0.3 then
					spot = above(frame * place, body)
				else
					-- jumped up: into the aisle beside the seat
					spot = frame * CFrame.new(0, FLOOR + humanoid.HipHeight + body.Size.Y / 2 + 0.1, place.Position.Z)
					leave()
				end
				body.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
			end
		elseif bus and body and humanoid and humanoid.Health > 0 then
			local taken = {}
			for _, other in ipairs(Players:GetPlayers()) do
				local theirs, n = parse(other:GetAttribute("BusSeat"))
				if theirs == bus then taken[n] = true end
			end
			local at, best = frame:PointToObjectSpace(body.Position), REACH
			for i, place in ipairs(SEATS) do
				local away = (place.Position + Vector3.new(0, 1.5, 0) - at).Magnitude
				if away < best and not taken[i] then best, nearest = away, i end
			end
		end
		if nearest then mark.CFrame = frame * SEATS[nearest] * CFrame.new(0, 1, 0) end
		if prompt.Enabled ~= (nearest ~= nil) then prompt.Enabled = nearest ~= nil end
		return spot
	end
	-- The others arrive late from the network, a few metres behind a moving bus: this puts them back on their seats
	local shown = {}
	function out.show(buses) shown = buses end
	RunService.PreRender:Connect(function()
		for _, other in ipairs(Players:GetPlayers()) do
			local bus, seat = parse(other ~= player and other:GetAttribute("BusSeat"))
			local frame = bus and shown[bus] and shown[bus].frame
			local body = frame and SEATS[seat] and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			if body then body.CFrame = above(frame * SEATS[seat], body) end
		end
	end)
	return out
end

return BusSeats
