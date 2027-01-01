-- The player's side of the race mode: what it asks the server (RaceServer), the gate at the next checkpoint, the countdown,
-- the status and the card with the best times. The server decides everything that counts; this only shows it.
--
-- For a menu:
--   RaceClient.courses()          every course: { id, name, from, to, ride, length (metres), late, record (seconds) }
--   RaceClient.state              nil, or "loading" "count" "run" "finished" "out"
--   RaceClient.onChange(call)     runs after every change of it
--   RaceClient.leave()            out of the race, on the spot. Still in the lobby
--   RaceClient.again()            for R: alone in a lobby the race starts once more; false when there is no race
--   RaceClient.times(key, clear, call)   the best times on full or on clear roads: call(rows, mine), rows = { { name, ms, user } },
--                                 mine in milliseconds or nil
-- The lobbies, see RaceLobby:
--   RaceClient.room               the one the player is in, or nil: { id, host (user id), course (id), max, npc, items, count, racing, members = { { user, name } } }
--   RaceClient.onRoom(call)       runs after every change of it
--   RaceClient.onLobbies(call)    call(rows, broken) when the list arrives: rows like a room, with the name of the host and without members
--   RaceClient.onTravel(call)     call(name) when another server is on its way, call(nil, problem) when that or something else failed
--   RaceClient.lobby(what, ...)   asks the server: "list", "create" settings vehicle, "enter" id vehicle, "vehicle" id, "settings" settings,
--                                 "start", "stop", "exit"
local LATE_SOON = 300 -- seconds before you are late in which the status counts down in red

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Courses = require(ReplicatedStorage:WaitForChild("RaceCourses"))
local Items = require(ReplicatedStorage:WaitForChild("RaceItemClient"))
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local player = Players.LocalPlayer
local Race = { state = nil, course = nil }

local given, event -- given by BikeClient: ride(number, point), ready(), spot(), menu()
local function now() return workspace:GetServerTimeNow() end
local clock = Courses.clock
local function exact(seconds) return string.format("%d:%06.3f", seconds // 60, seconds % 60) end
local function th(n)
	local last = n % 10
	return n .. ((n % 100 < 11 or n % 100 > 13) and ({ "st", "nd", "rd" })[last] or "th")
end

local goAt, nextCheck, place, of = 0, 1, nil, nil
local result -- { time, place, of, best, before } or the reason it is over
local changed, rooms, lists, travels = {}, {}, {}, {}
local function call(all, ...) for _, f in ipairs(all) do task.spawn(f, ...) end end
local function set(state)
	Race.state = state
	if state ~= "run" then Items.clear() end
	call(changed, state)
end
function Race.onChange(f) table.insert(changed, f) end
function Race.onRoom(f) table.insert(rooms, f) end
function Race.onLobbies(f) table.insert(lists, f) end
function Race.onTravel(f) table.insert(travels, f) end
function Race.lobby(what, ...) event:FireServer(what, ...) end
function Race.host() return Race.room ~= nil and Race.room.host == player.UserId end
-- On a course, or looking at how it ended
function Race.active() return Race.state ~= nil end
-- What the item boxes do to the speed, see RaceItemClient
function Race.ride(speed, top, throttle, dt) return Race.state == "run" and Race.items and Items.ride(speed, top, throttle, dt) or speed end
-- At the start, where the motorbike has to stand still
function Race.held() return Race.state == "loading" or Race.state == "count" end

function Race.courses() return Courses.list() end
function Race.leave()
	if not Race.state then return end
	Race.course = nil
	set(nil)
	event:FireServer("leave")
end
function Race.again()
	if not Race.state then return false end
	if Race.room and #Race.room.members == 1 then event:FireServer("start") end
	return true
end
-- To the lobby screen, out of the race
local function toLobby()
	Race.leave()
	given.menu()
end
local waiting = {} -- by list, see RaceServer: who wants to know the best times
local function listOf(course, clear) return course.id .. (clear and "_clear" or "") end
function Race.times(key, clear, f)
	local course = Courses.get(key)
	if not course or not event then return end
	local list = listOf(course, clear)
	waiting[list] = waiting[list] or {}
	table.insert(waiting[list], f)
	event:FireServer("board", course.id, clear == true)
end

-- The gate at the next checkpoint --------------------------------------------------------------------
local gate, sign
local function buildGate()
	gate = Instance.new("Model")
	gate.Name = "Checkpoint"
	for i, d in ipairs({ { -4.5, 2.5, 0.25, 5 }, { 4.5, 2.5, 0.25, 5 }, { 0, 5.3, 9.25, 0.6 } }) do
		local p = Instance.new("Part")
		p.Name, p.Size = "Gate", Vector3.new(d[3], d[4], 0.25) * M
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material, p.Transparency = Enum.Material.Neon, 0.25
		p:SetAttribute("X", d[1] * M)
		p:SetAttribute("Y", d[2] * M)
		p.Parent = gate
		if i == 3 then
			local board = Instance.new("BillboardGui")
			board.Name, board.Size, board.StudsOffset = "Sign", UDim2.new(0, 150, 0, 40), Vector3.new(0, 7, 0)
			board.AlwaysOnTop, board.MaxDistance = true, 2500
			sign = Hud.text("TextLabel", board, UDim2.new(1, 0, 1, 0), 14)
			board.Parent = p
		end
	end
end
local function showGate()
	local check = Race.state == "run" and Courses.checks(Race.course)[nextCheck]
	if not check then
		if gate then gate.Parent = nil end
		return
	end
	if not gate then buildGate() end
	local base = CFrame.lookAt(Vector3.new(check.x, check.y, check.z), Vector3.new(check.x + check.dx, check.y, check.z + check.dz))
	for _, p in ipairs(gate:GetChildren()) do
		p.CFrame = base * CFrame.new(p:GetAttribute("X"), p:GetAttribute("Y"), 0)
		p.Color = check.finish and Color3.fromRGB(60, 200, 110) or Color3.fromRGB(60, 150, 255)
	end
	gate.Parent = workspace
end

-- The countdown, large in the upper middle -----------------------------------------------------------
local big = Hud.text("TextLabel", Hud.gui("RaceCount"), UDim2.new(0, 220, 0, 110), 84)
big.Name, big.AnchorPoint, big.Position = "Count", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0.16, 0)
big.BackgroundTransparency, big.TextStrokeTransparency, big.Visible = 1, 0.3, false

-- The card with the best times -----------------------------------------------------------------------
local card = Instance.new("Frame")
card.Name = "Times"
card.AnchorPoint, card.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 6)
card.BackgroundColor3, card.BackgroundTransparency, card.Visible = Color3.fromRGB(20, 24, 30), 0.1, false
card.Active = true
Hud.round(card)
local heading = Hud.text("TextLabel", card, UDim2.new(1, -96, 0, 40), 14)
heading.Name, heading.Position, heading.BackgroundTransparency = "Heading", UDim2.new(0, 12, 0, 6), 1
heading.TextXAlignment = Enum.TextXAlignment.Left
local shut = Hud.text("TextButton", card, UDim2.new(0, 72, 0, 36), 13)
shut.Name, shut.Text, shut.AnchorPoint, shut.Position = "Close", "Close", Vector2.new(1, 0), UDim2.new(1, -8, 0, 6)
shut.BackgroundColor3, shut.BackgroundTransparency, shut.TextColor3 = Color3.fromRGB(255, 183, 27), 0, Color3.fromRGB(8, 10, 16)
shut.Activated:Connect(function() card.Visible = false end)
local lines = Instance.new("ScrollingFrame")
lines.Name, lines.Position, lines.Size = "Lines", UDim2.new(0, 12, 0, 50), UDim2.new(1, -16, 1, -58)
lines.BackgroundTransparency, lines.BorderSizePixel, lines.ScrollBarThickness = 1, 0, 6
lines.Parent = card
local left = Hud.text("TextLabel", lines, UDim2.new(1, -110, 0, 0), 15)
local right = Hud.text("TextLabel", lines, UDim2.new(0, 96, 0, 0), 15)
left.Name, right.Name = "Names", "Clocks"
right.AnchorPoint, right.Position = Vector2.new(1, 0), UDim2.new(1, -10, 0, 0)
for label, side in pairs({ [left] = "Left", [right] = "Right" }) do
	label.BackgroundTransparency, label.Font, label.TextWrapped = 1, Enum.Font.RobotoCondensed, false
	label.TextXAlignment, label.TextYAlignment = Enum.TextXAlignment[side], Enum.TextYAlignment.Top
end
card.Parent = Hud.gui("RaceTimes")
card.Parent.DisplayOrder = 9
local shownRows = 0
local function fitCard()
	local wide, tall = Hud.size()
	card.Size = UDim2.new(0, math.min(wide - 24, 380), 0, math.min(tall - 24, 66 + shownRows * 20))
end
Race.exact, Race.clock = exact, clock
local function showTimes(course, clear, rows, mine)
	local a, b = {}, {}
	for i, row in ipairs(rows) do
		a[i] = i .. ".  " .. row.name .. (row.user == player.UserId and "  (you)" or "")
		b[i] = exact(row.ms / 1000)
	end
	if #rows == 0 then a[1], b[1] = "No times yet", "" end
	if mine then
		table.insert(a, "Your best")
		table.insert(b, exact(mine / 1000))
	end
	shownRows = #a
	heading.Text = (clear and "Best times, no traffic\n" or "Best times\n") .. course.name
	left.Text, right.Text = table.concat(a, "\n"), table.concat(b, "\n")
	local high = shownRows * 20
	left.Size, right.Size, lines.CanvasSize = UDim2.new(1, -110, 0, high), UDim2.new(0, 96, 0, high), UDim2.new(0, 0, 0, high)
	fitCard()
	card.Visible = true
end

-- The status ------------------------------------------------------------------------------------------
local OVER = {
	jump = "The motorbike jumped ahead, so this race does not count",
	vehicle = "You changed vehicle, so this race is over",
	load = "You were not on your motorbike at the start",
	forever = "Time is up, this race is over",
	ended = "The host ended this race",
}
local WHITE, RED = Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 120, 110)
local status, leaveItem
local function draw()
	local state, course, t = Race.state, Race.course, now()
	status.label.TextColor3 = WHITE
	local count = state == "count" and math.ceil(goAt - t) or state == "run" and t - goAt < 1 and 0 or nil
	big.Visible = count ~= nil and count <= 3
	if count then big.Text = count > 0 and tostring(count) or "GO" end
	if not state then
		local room = Race.room
		if room then
			status.show(string.format("Race lobby, %d of %d riders\n%s", #room.members, room.max, room.racing and "They are racing" or Race.host() and "You can start the race" or "Waiting for the host"),
				{ below = true }, { "Open lobby", given.menu })
		else
			status.show(nil)
		end
		return
	end
	local options, leave = { below = true }, { "Leave", toLobby }
	if state == "loading" or state == "count" then
		status.show("Race: " .. course.name .. "\n" .. (state == "count" and "Get ready" or "Waiting until the road is there for everyone"), options, state == "loading" and leave or nil)
	elseif state == "run" then
		local checks, time = Courses.checks(course), t - goAt
		local check, spot = checks[nextCheck], given.spot()
		local away = check and spot and math.sqrt((spot.X - check.x) ^ 2 + (spot.Z - check.z) ^ 2) / M or 0
		local far = away < 950 and string.format("%d m", away // 10 * 10) or string.format("%.1f km", away / 1000)
		local what = check and check.finish and "Finish" or string.format("Checkpoint %d of %d", nextCheck, #checks - 1)
		local spare = course.late - time
		if spare < LATE_SOON then status.label.TextColor3 = RED end
		status.show(string.format("%s%s\n%s   %s\n%s", clock(time), place and string.format("   %s of %d", th(place), of) or "", what, far,
			spare >= 0 and "Late in " .. clock(spare) or "Late by " .. clock(-spare)), options)
	else
		local text
		if state == "finished" then
			local spare = course.late - result.time
			text = string.format("%s in %s\n%s", course.to, exact(result.time), spare >= 0 and "On time, " .. clock(spare) .. " early" or "Late by " .. clock(-spare))
			if result.of > 1 then text = text .. string.format("\n%s of %d", th(result.place), result.of) end
			if result.time < course.record then text = text .. "\nFaster than the pace of a 39 minute commute" end
			if result.best then
				text = text .. (not result.before and "\nYour first time here" or result.best < result.before and "\nNew best, it was " .. exact(result.before / 1000) or "\nYour best is " .. exact(result.best / 1000))
			end
			if Race.items then text = text .. "\nNo best times with item boxes" end
		else
			text = OVER[result] or "This race is over"
		end
		local room = Race.room
		if Race.host() and not room.racing then
			status.show(text, options, { "Race again", function() event:FireServer("start") end }, { "Lobby", toLobby })
		else
			status.show(text .. (room and room.racing and "\nOthers are still riding" or ""), options, { "Lobby", toLobby })
		end
	end
end

local ITEMS = { boxes = true, box = true, item = true, used = true, slowed = true, blocked = true, trap = true, untrap = true }
local function hear(what, a, b, c, d)
	local course = Race.course
	if what == "grid" then
		course = Courses.get(a)
		Race.course, Race.clear, Race.items, nextCheck, place, result = course, b, c, 1, nil, nil
		card.Visible = false
		given.ride(course.ride, course.first)
		set("loading")
	elseif what == "room" then
		Race.room = a
		if not a and Race.state then -- to free roam
			Race.course = nil
			set(nil)
		end
		call(rooms, a)
	elseif what == "lobbies" then
		call(lists, a, b)
	elseif what == "going" then
		call(travels, a)
	elseif what == "failed" then
		call(travels, nil, a)
	elseif what == "board" then
		local calls = waiting[a] or {}
		waiting[a] = nil
		call(calls, b, c)
		if Race.state == "finished" and listOf(course, Race.clear) == a and not result.best then
			result.best, result.before = c, d
			showTimes(course, Race.clear, b, c)
		end
	elseif not course then
		return -- left already
	elseif what == "count" then
		goAt = a
		set("count")
	elseif what == "pass" then
		nextCheck = a
	elseif what == "place" then
		place, of = a, b
	elseif ITEMS[what] then
		Items.hear(what, a, b, c)
	elseif what == "finish" then
		result = { time = a, place = b, of = c }
		set("finished")
	elseif what == "out" then
		result = a
		set("out")
	end
	if what ~= "board" then showGate() end
end

function Race.start(lent)
	given = lent
	event = ReplicatedStorage:WaitForChild("RaceEvent")
	status = Hud.status("Race", 8, 230)
	Hud.item(4, "Race lobbies", function() given.menu() end)
	leaveItem = Hud.item(1, "Leave the race", toLobby)
	leaveItem.set("Leave the race", false)
	Race.onChange(function(state) leaveItem.set("Leave the race", state ~= nil) end)
	Hud.onScreen(fitCard)
	event.OnClientEvent:Connect(hear)
	local drawn, asked = 0, 0
	Items.start(function() event:FireServer("use") end)
	RunService.Heartbeat:Connect(function(dt)
		local t = now()
		if Race.state == "run" and Race.items then Items.step(dt, given.spot()) end
		if Race.state == "count" and t >= goAt then
			set("run")
			showGate()
		end
		if Race.held() and os.clock() - asked > 0.25 then -- told again and again: a new motorbike may still come
			asked = os.clock()
			if given.ready() then event:FireServer("ready") end
		end
		if os.clock() - drawn < 0.1 then return end
		drawn = os.clock()
		if gate and sign and Race.state == "run" then
			local check = Courses.checks(Race.course)[nextCheck]
			sign.Text = check and (check.finish and "Finish" or "Checkpoint " .. nextCheck) or ""
		end
		draw()
	end)
end

return Race
