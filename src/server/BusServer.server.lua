-- Starts the shared clock of the buses, decides which buses run ahead of the timetable (see RunControl), and takes a
-- player to a stop once the ground there has loaded for them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Bus = require(ReplicatedStorage:WaitForChild("BusData"))

-- Before the clock, because the players' sides start when they see the clock: whether there is a map with bumps to look for
workspace:SetAttribute("BusBumps", ReplicatedStorage:FindFirstChild("RouteData") ~= nil)
workspace:SetAttribute("BusClockStart", workspace:GetServerTimeNow())
require(ReplicatedStorage:WaitForChild("BusSeats")).serve() -- the seats in the buses
require(ReplicatedStorage:WaitForChild("Riders")).serve() -- where riders stand, for the other players
local event = Instance.new("RemoteEvent")
event.Name = "BusEvent"
event.Parent = ReplicatedStorage
local Runs = require(ReplicatedStorage:WaitForChild("BusRuns"))
local control = require(ReplicatedStorage:WaitForChild("RunControl")).new(Runs, "OnBus", event)
local M = Bus.StudsPerMetre

local lastAsked = {}
local function go(player, index)
	local place = type(index) == "number" and Bus.Places[index]
	if not place or lastAsked[player] and os.clock() - lastAsked[player] < 1 then return end
	lastAsked[player] = os.clock()
	local character = player.Character
	local humanoid = character and character:FindFirstChild("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end
	-- Off the seat at once: moving a player who still sits in the bus somebody drives would move that bus too
	local hold = humanoid.SeatPart and humanoid.SeatPart:FindFirstChild("SeatWeld")
	if hold then hold:Destroy() end
	humanoid.Sit = false
	local spot = Vector3.new(place.x, place.y + 3, place.z)
	pcall(function() player:RequestStreamAroundAsync(spot, 5) end)
	if player.Character == character then character:PivotTo(CFrame.new(spot)) end
end
-- Someone at a stop calls the next bus of a line. i: which stop of that line it is
local function bring(player, id, i)
	local line = type(id) == "string" and Runs.lines[id]
	local stop = line and type(i) == "number" and line.stops[i]
	local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not stop or not body then return end
	local place = Bus.Places[stop.place]
	if (Vector3.new(place.x, place.y, place.z) - body.Position).Magnitude > 90 * M then return end
	local now = Runs.clock()
	local wait, due = Runs.nextArrival(line, i, now)
	if wait and wait > 0 then control.bring(player, Runs.name(line, due), wait, Runs.free(line, i, now, 10)) end
end
event.OnServerEvent:Connect(function(player, what, ...)
	if what == "go" then go(player, ...)
	elseif what == "aboard" then control.aboard(player, ...)
	elseif what == "skip" then control.skip(player)
	elseif what == "bring" then bring(player, ...) end
end)
Players.PlayerRemoving:Connect(function(player) lastAsked[player] = nil end)
