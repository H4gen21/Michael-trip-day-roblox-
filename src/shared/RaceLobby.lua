-- The lobbies of the race mode, on the server. A player makes one (which course, how many players, traffic or not), others find
-- it in the list and come in, and its host starts the race. Everyone is back in the lobby after it, for the next one.
--
-- In the published game a lobby is a server of its own: a reserved server of this same place, whose id is that of the lobby.
-- Whoever makes or picks one is teleported there, and back to a normal server when they leave. The servers tell each other about
-- their lobbies through a memory store. In Studio, where nobody can be teleported, the lobbies are on the server itself.
local MOST = 10 -- players in one lobby
local STORE = "RaceLobbies1"
local KEEP, TELL, HURRY = 45, 15, 3 -- seconds: how long a lobby stays listed, how often it says it is still there, and at most after a change
local SHOWN, FRESH = 30, 8 -- lobbies in the list, and for how many seconds a server uses the list it read

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Courses = require(ReplicatedStorage:WaitForChild("RaceCourses"))
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
local Lobby = {}

local Race, event
local lobbies = {} -- the ones on this server: { id, host, course (its id), max, npc, items, members = { player }, heat }
local of = {} -- by player: their lobby
local home -- on a race server: its only lobby
local away = false -- whether lobbies are servers of their own
local function store() return game:GetService("MemoryStoreService"):GetSortedMap(STORE) end

-- What a player asked for, or nil when that is nonsense
local function rules(asked)
	local course = type(asked) == "table" and type(asked.course) == "string" and Courses.get(asked.course)
	if not course or type(asked.max) ~= "number" or asked.max ~= asked.max then return nil end
	return { course = course.id, max = math.floor(math.clamp(asked.max, 1, MOST)), npc = asked.npc ~= false, items = asked.items == true }
end
local function row(lobby)
	return { id = lobby.id, host = lobby.host and lobby.host.DisplayName or "", course = lobby.course, max = lobby.max, npc = lobby.npc, items = lobby.items,
		count = #lobby.members, racing = lobby.heat ~= nil }
end

-- Tells everyone in a lobby how it is now
local function show(lobby)
	lobby.changed = true
	local room = row(lobby)
	room.host, room.members = lobby.host and lobby.host.UserId, {}
	for i, p in ipairs(lobby.members) do room.members[i] = { user = p.UserId, name = p.DisplayName } end
	for _, p in ipairs(lobby.members) do event:FireClient(p, "room", room) end
end
local function make(id, settings)
	local lobby = { id = id, members = {}, made = os.time(), told = 0 }
	for k, v in pairs(settings) do lobby[k] = v end
	table.insert(lobbies, lobby)
	return lobby
end

-- From one server to another. id: the lobby to go to, nil for a normal server. name: for the loading screen
local function send(player, id, data, name)
	event:FireClient(player, "going", name)
	local ok, problem = pcall(function()
		local options = Instance.new("TeleportOptions")
		if id then options.ReservedServerId = id end
		options:SetTeleportData(data)
		TeleportService:TeleportAsync(game.PlaceId, { player }, options)
	end)
	if not ok then
		warn("Teleport failed: " .. tostring(problem))
		event:FireClient(player, "failed", "Roblox could not take you there. Try again in a moment.")
	end
end

local function exit(player)
	local lobby = of[player]
	if not lobby then return end
	of[player] = nil
	table.remove(lobby.members, table.find(lobby.members, player))
	Race.leave(player)
	player:SetAttribute("NoTraffic", nil)
	if lobby.host == player then lobby.host = lobby.members[1] end
	if lobby.members[1] then
		show(lobby)
	elseif lobby == home then
		lobby.changed = true
	else
		table.remove(lobbies, table.find(lobbies, lobby))
	end
end
local function enter(player, lobby)
	if of[player] == lobby then return true end
	if #lobby.members >= lobby.max then return false end
	exit(player)
	of[player] = lobby
	table.insert(lobby.members, player)
	lobby.host = lobby.host or player
	player:SetAttribute("NoTraffic", not lobby.npc or nil)
	show(lobby)
	return true
end

-- The list, read again when it is old. Each server reads it only while somebody looks at it.
local known, read, reading = {}, -math.huge, false
local function list()
	if not away then
		local rows = {}
		for _, lobby in ipairs(lobbies) do table.insert(rows, row(lobby)) end
		return rows
	end
	while reading do task.wait(0.1) end
	if os.clock() - read < FRESH then return known end
	reading = true
	local ok, found = pcall(function() return store():GetRangeAsync(Enum.SortDirection.Descending, SHOWN) end)
	reading, read = false, os.clock()
	if not ok then
		warn("The lobbies could not be read: " .. tostring(found))
		return nil
	end
	known = {}
	for _, entry in ipairs(found) do
		local lobby = rules(entry.value) -- may come from another version of the game
		if lobby then
			lobby.id, lobby.host, lobby.count, lobby.racing = entry.key, tostring(entry.value.host), tonumber(entry.value.count) or 1, entry.value.racing == true
			table.insert(known, lobby)
		end
	end
	return known
end
-- Writes the lobby of this race server into the list, or takes it out when nobody is left
local function publish(lobby)
	lobby.changed, lobby.told = false, os.clock()
	local value, key = row(lobby), lobby.id
	value.id = nil
	local ok, problem = pcall(function()
		if #lobby.members > 0 then store():SetAsync(key, value, KEEP, lobby.made) else store():RemoveAsync(key) end
	end)
	if not ok then warn("The lobby could not be listed: " .. tostring(problem)) end
end

local function start(lobby)
	if lobby.heat then
		if #lobby.members > 1 then return end
		Race.stop(lobby.heat) -- alone: once more from the start
	end
	for _, p in ipairs(lobby.members) do
		if lobby[p] then p:SetAttribute("Bike", lobby[p]) end -- the vehicle they picked in the menu
	end
	local heat
	heat = Race.begin(table.clone(lobby.members), Courses.get(lobby.course), { clear = not lobby.npc, items = lobby.items, over = function()
		if lobby.heat ~= heat then return end
		lobby.heat = nil
		show(lobby)
	end })
	lobby.heat = heat
	show(lobby)
end

local ASK = {}
function ASK.list(player)
	local rows = list()
	event:FireClient(player, "lobbies", rows or {}, rows == nil)
end
function ASK.create(player, asked, vehicle)
	local settings = rules(asked)
	if not settings or home then return end
	local id = HttpService:GenerateGUID(false)
	if away then
		settings.vehicle = vehicle
		send(player, id, settings, "Your race lobby")
	else
		local lobby = make(id, settings)
		enter(player, lobby)
		lobby[player] = vehicle
	end
end
function ASK.enter(player, id, vehicle)
	if home or type(id) ~= "string" then return end
	for _, l in ipairs(list() or {}) do
		if l.id == id then
			if l.count >= l.max then return event:FireClient(player, "failed", "That lobby is full.") end
			if away then return send(player, id, { course = l.course, max = l.max, npc = l.npc, items = l.items, vehicle = vehicle }, l.host .. "'s race lobby") end
			for _, lobby in ipairs(lobbies) do
				if lobby.id == id and enter(player, lobby) then lobby[player] = vehicle end
			end
			return
		end
	end
	event:FireClient(player, "failed", "That lobby is gone.")
end
function ASK.vehicle(player, vehicle)
	if of[player] then of[player][player] = vehicle end
end
function ASK.exit(player)
	if not of[player] then return end
	if home then
		Race.leave(player) -- still in the lobby, in case the teleport fails
		send(player, nil, {}, "Free roam")
	else
		exit(player)
		event:FireClient(player, "room", nil)
	end
end
function ASK.settings(player, asked)
	local lobby, settings = of[player], rules(asked)
	if not lobby or lobby.host ~= player or lobby.heat or not settings then return end
	settings.max = math.max(settings.max, #lobby.members)
	for k, v in pairs(settings) do lobby[k] = v end
	for _, p in ipairs(lobby.members) do p:SetAttribute("NoTraffic", not lobby.npc or nil) end
	show(lobby)
end
function ASK.start(player)
	if of[player] and of[player].host == player then start(of[player]) end
end
function ASK.stop(player)
	local lobby = of[player]
	if lobby and lobby.host == player and lobby.heat then Race.stop(lobby.heat) end
end
local VEHICLE = { create = true, enter = true, vehicle = true }

-- Someone comes to this race server
local function arrive(player)
	local ok, data = pcall(function() return player:GetJoinData().TeleportData end)
	data = ok and type(data) == "table" and data or {}
	if not home then home = make(game.PrivateServerId, rules(data) or { course = Courses.list()[1].id, max = 4, npc = true, items = false }) end
	local vehicle = data.vehicle
	if Bikes.valid(vehicle) and not Bikes.bus(vehicle) then
		player:SetAttribute("Bike", vehicle)
		home[player] = vehicle
	end
	if not enter(player, home) then send(player, nil, { notice = "That lobby is full." }, "Free roam") end
end

-- given: from BikeServer, the one RaceServer gets
function Lobby.start(race, given)
	Race, event = race, race.event
	away = not RunService:IsStudio() and game.PlaceId ~= 0
	-- A reserved server has an id but no owner; the private servers that players can buy have both
	local own = away and game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
	workspace:SetAttribute("RaceServer", own)
	local asked = {} -- by player: when they asked for each thing
	event.OnServerEvent:Connect(function(player, what, a, b)
		local act = type(what) == "string" and ASK[what]
		if not act then return end
		asked[player] = asked[player] or {}
		if os.clock() - (asked[player][what] or -math.huge) < 0.5 then return end
		asked[player][what] = os.clock()
		if VEHICLE[what] then
			local id = b
			if what == "vehicle" then id = a end
			if not Bikes.valid(id) or Bikes.bus(id) then id = nil end
			if what == "vehicle" then a = id else b = id end
		end
		act(player, a, b)
	end)
	-- Free roam in the main menu
	given.event.OnServerEvent:Connect(function(player, what, which)
		if what == "mode" and which == "FreeRoam" and not home then
			exit(player)
			Race.leave(player)
			event:FireClient(player, "room", nil)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		exit(player)
		for _, lobby in ipairs(lobbies) do lobby[player] = nil end
		asked[player] = nil
		if home and not home.members[1] then publish(home) end
	end)
	if away then
		TeleportService.TeleportInitFailed:Connect(function(player, result, message)
			warn("Teleport failed: " .. tostring(result) .. " " .. tostring(message))
			event:FireClient(player, "failed", "Roblox could not take you there. Try again in a moment.")
		end)
	end
	if not own then return end
	Players.PlayerAdded:Connect(arrive)
	for _, player in ipairs(Players:GetPlayers()) do task.spawn(arrive, player) end
	RunService.Heartbeat:Connect(function()
		if not home or not home.members[1] then return end
		local since = os.clock() - home.told
		if since > TELL or home.changed and since > HURRY then task.spawn(publish, home) end
	end)
end

return Lobby
