-- Starts the station clock, and takes a player to a station when they pick one, once the ground there has loaded for them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rail = require(ReplicatedStorage:WaitForChild("RailData"))

-- Everyone's trains follow this clock: seconds since midnight are the server time minus this number.
workspace:SetAttribute("ClockBase", workspace:GetServerTimeNow() - Rail.ClockStart)

local event = Instance.new("RemoteEvent")
event.Name = "RailEvent"
event.Parent = ReplicatedStorage

local lastAsked = {}
event.OnServerEvent:Connect(function(player, name)
	if lastAsked[player] and os.clock() - lastAsked[player] < 1 then return end
	lastAsked[player] = os.clock()
	for _, station in ipairs(Rail.Stations) do
		if station.name == name then
			local character = player.Character
			local humanoid = character and character:FindFirstChild("Humanoid")
			if not humanoid or humanoid.Health <= 0 then return end
			humanoid.Sit = false
			local spot = Vector3.new(station.px, station.py + 3, station.pz)
			pcall(function() player:RequestStreamAroundAsync(spot, 5) end)
			if player.Character == character then character:PivotTo(CFrame.new(spot)) end
			return
		end
	end
end)
Players.PlayerRemoving:Connect(function(player) lastAsked[player] = nil end)
