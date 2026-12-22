-- Starts the shared clock of the buses, and takes a player to a stop once the ground there has loaded for them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Bus = require(ReplicatedStorage:WaitForChild("BusData"))

workspace:SetAttribute("BusClockStart", workspace:GetServerTimeNow())
local event = Instance.new("RemoteEvent")
event.Name = "BusEvent"
event.Parent = ReplicatedStorage

local lastAsked = {}
event.OnServerEvent:Connect(function(player, index)
	local place = type(index) == "number" and Bus.Places[index]
	if not place or lastAsked[player] and os.clock() - lastAsked[player] < 1 then return end
	lastAsked[player] = os.clock()
	local character = player.Character
	local humanoid = character and character:FindFirstChild("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end
	humanoid.Sit = false
	local spot = Vector3.new(place.x, place.y + 3, place.z)
	pcall(function() player:RequestStreamAroundAsync(spot, 5) end)
	if player.Character == character then character:PivotTo(CFrame.new(spot)) end
end)
Players.PlayerRemoving:Connect(function(player) lastAsked[player] = nil end)
