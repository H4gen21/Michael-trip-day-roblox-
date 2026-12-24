-- Players who ride along in a train or bus of the timetable, on the screens of the others. Those are drawn on each player's
-- own screen from the shared clock, while the players in them come over the network a moment late: at 47 km/h they would
-- stand 3 m too far back, and at full speed outside the car. So the side of each rider says where in the car they are, and
-- the others put them there in the car as they see it. Who sits on a bus seat is held there by BusSeats instead.
local EVERY = 0.1 -- seconds between two messages of a rider who moves about
local STILL = 0.3 -- and of one who stands still
local FORGOTTEN = 2.5 -- seconds without a message until a rider is shown where the network has them again
local OFF = 3 -- how many times getting off is said, because messages can be lost
local EASE = 12 -- how fast the shown place follows the one that was said; higher is faster
local SEEN = 900 -- studs: how far away others hear about a rider
local INSIDE = 50 -- studs: no place in a car or bus is further from its middle
local FAR = 80 -- studs: further than this from where the network has them it cannot be right

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Riders = {}

local function number(...)
	for _, n in ipairs({ ... }) do if type(n) ~= "number" or n ~= n or math.abs(n) > 1e6 then return false end end
	return select("#", ...) > 0
end
local function bodyOf(player) return player.Character and player.Character:FindFirstChild("HumanoidRootPart") end
local function yawOf(frame)
	local look = frame.LookVector
	return math.atan2(-look.X, -look.Z)
end

-- Server: passes it on to everyone close by. The scripts of the trains and of the buses both ask for this.
local serving = false
function Riders.serve()
	if serving then return end
	serving = true
	local event = Instance.new("UnreliableRemoteEvent")
	event.Name = "RiderEvent"
	event.Parent = ReplicatedStorage
	local last = {}
	event.OnServerEvent:Connect(function(player, car, spot, yaw)
		local body = bodyOf(player)
		if not body or type(car) ~= "string" or #car > 60 then return end
		if spot ~= nil and (typeof(spot) ~= "Vector3" or not number(spot.X, spot.Y, spot.Z, yaw) or spot.Magnitude > INSIDE) then return end
		local now = os.clock()
		if spot and last[player] and now - last[player] < EVERY * 0.4 then return end
		last[player] = now
		for _, other in ipairs(Players:GetPlayers()) do
			local theirs = other ~= player and bodyOf(other)
			if theirs and (theirs.Position - body.Position).Magnitude < SEEN then event:FireClient(other, player, car, spot, yaw) end
		end
	end)
	Players.PlayerRemoving:Connect(function(player) last[player] = nil end)
end

-- Client: the script of the trains and that of the buses each make one. Returns a table with
-- me(car, frame, body): call it every frame, with the name and the place of the car the player rides in, or with nothing.
-- show(cars): the cars that are drawn, by name, each with its place in `frame`
function Riders.client()
	local event = ReplicatedStorage:WaitForChild("RiderEvent")
	local out, shown = {}, {}
	local riders = {} -- by player: { car, spot, yaw, heard, and at, turn: where they are shown }

	local car, saidSpot, saidYaw, saidAt, offs = nil, nil, nil, -10, 0
	function out.me(name, frame, body)
		local now = os.clock()
		if not name then
			if car then offs = OFF end
			if offs > 0 and now - saidAt >= EVERY then
				event:FireServer(car or "")
				offs, saidAt = offs - 1, now
			end
			car = nil
			return
		end
		local spot, yaw = frame:PointToObjectSpace(body.Position), yawOf(body.CFrame) - yawOf(frame)
		local waited = now - saidAt
		if car == name and (waited < EVERY or waited < STILL and (spot - saidSpot).Magnitude < 0.05 and math.abs(yaw - saidYaw) < 0.05) then return end
		car, saidSpot, saidYaw, saidAt, offs = name, spot, yaw, now, 0
		event:FireServer(name, spot, yaw)
	end
	function out.show(cars) shown = cars end

	event.OnClientEvent:Connect(function(other, name, spot, yaw)
		if not other then return end -- left the game meanwhile
		if not spot then
			riders[other] = nil
			return
		end
		local r = riders[other] or {}
		riders[other] = r
		if r.car ~= name then
			-- walked on into the next car: goes on from the same place
			local from, to = shown[r.car], shown[name]
			r.at = r.at and from and to and to.frame:PointToObjectSpace(from.frame:PointToWorldSpace(r.at)) or nil
		end
		r.car, r.spot, r.yaw, r.heard = name, spot, yaw, os.clock()
	end)
	Players.PlayerRemoving:Connect(function(other) riders[other] = nil end)
	RunService.PreRender:Connect(function(dt)
		local now = os.clock()
		for other, r in pairs(riders) do
			if now - r.heard > FORGOTTEN then
				riders[other] = nil
			else
				local there, body = shown[r.car], bodyOf(other)
				local humanoid = body and other.Character:FindFirstChild("Humanoid")
				if there and humanoid and not humanoid.SeatPart and not other:GetAttribute("BusSeat") then
					if r.at then
						local share = 1 - math.exp(-EASE * dt)
						r.at = r.at + (r.spot - r.at) * share
						r.turn = r.turn + ((r.yaw - r.turn + math.pi) % (2 * math.pi) - math.pi) * share
					else
						r.at, r.turn = r.spot, r.yaw
					end
					local place = there.frame:PointToWorldSpace(r.at)
					if (place - body.Position).Magnitude < FAR then body.CFrame = CFrame.new(place) * CFrame.Angles(0, yawOf(there.frame) + r.turn, 0) end
				end
			end
		end
	end)
	return out
end

return Riders
