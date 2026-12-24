-- Starts the station clock, decides which trains run ahead of the timetable (see RunControl), and takes a player to a
-- station when they pick one, once the ground there has loaded for them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rail = require(ReplicatedStorage:WaitForChild("RailData"))

-- Everyone's trains follow this clock: seconds since midnight are the server time minus this number.
workspace:SetAttribute("ClockBase", workspace:GetServerTimeNow() - Rail.ClockStart)

require(ReplicatedStorage:WaitForChild("Riders")).serve() -- where riders stand, for the other players
local event = Instance.new("RemoteEvent")
event.Name = "RailEvent"
event.Parent = ReplicatedStorage
local Runs = require(ReplicatedStorage:WaitForChild("RailRuns"))
local control = require(ReplicatedStorage:WaitForChild("RunControl")).new(Runs, "OnTrain", event)
local M = Rail.StudsPerMetre

local lastAsked = {}
local function find(name)
	for _, station in ipairs(Rail.Stations) do if station.name == name then return station end end
end
local function go(player, name)
	if lastAsked[player] and os.clock() - lastAsked[player] < 1 then return end
	lastAsked[player] = os.clock()
	local station = find(name)
	local character = player.Character
	local humanoid = character and character:FindFirstChild("Humanoid")
	if not station or not humanoid or humanoid.Health <= 0 then return end
	-- Off the seat at once: moving a player who still sits in the bus somebody drives would move that bus too
	local hold = humanoid.SeatPart and humanoid.SeatPart:FindFirstChild("SeatWeld")
	if hold then hold:Destroy() end
	humanoid.Sit = false
	local spot = Vector3.new(station.px, station.py + 3, station.pz)
	pcall(function() player:RequestStreamAroundAsync(spot, 5) end)
	if player.Character == character then character:PivotTo(CFrame.new(spot)) end
end
-- Someone at a station calls the next train in one direction
local function bring(player, name, east)
	local station = find(name)
	local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not station or not body or (Vector3.new(station.x, body.Position.Y, station.z) - body.Position).Magnitude > 200 * M then return end
	local now = Runs.clock()
	local wait, _, _, k = Runs.nextArrival(east == true, name, now)
	if wait then control.bring(player, Runs.name(k), wait, Runs.free(Runs.name(k), name, east == true, now, 0)) end
end
event.OnServerEvent:Connect(function(player, what, ...)
	if what == "go" then go(player, ...)
	elseif what == "aboard" then control.aboard(player, ...)
	elseif what == "skip" then control.skip(player)
	elseif what == "bring" then bring(player, ...) end
end)
Players.PlayerRemoving:Connect(function(player) lastAsked[player] = nil end)
