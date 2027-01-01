-- The player's side of the race mode: what it asks the server (RaceServer), the gate at the next checkpoint, the countdown,
-- the status and the card with the best times. The server decides everything that counts; this only shows it.
--
-- For a menu:
--   RaceClient.courses()          every course: { id, name, from, to, ride, length (metres), late, record (seconds) }
--   RaceClient.join(key, alone)   key: an id, or the name of a ride. alone: a time trial, nobody else can join
--   RaceClient.leave()            back to free roam, on the spot
--   RaceClient.again()            the same course once more; false when there is none
--   RaceClient.times(key, call)   the best times: call(rows, mine), rows = { { name, ms, user } }, mine in milliseconds or nil
--   RaceClient.state              nil, or "open" "loading" "count" "run" "finished" "out"
--   RaceClient.onChange(call)     runs after every change of it
local LATE_SOON = 300 -- seconds before you are late in which the status counts down in red

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Courses = require(ReplicatedStorage:WaitForChild("RaceCourses"))
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local player = Players.LocalPlayer
local Race = { state = nil, course = nil }

local given, event -- given by BikeClient: ride(number, point), ready(), spot()
local function now() return workspace:GetServerTimeNow() end
local clock = Courses.clock
local function exact(seconds) return string.format("%d:%06.3f", seconds // 60, seconds % 60) end
local function th(n)
	local last = n % 10
	return n .. ((n % 100 < 11 or n % 100 > 13) and ({ "st", "nd", "rd" })[last] or "th")
end

local lobby = {} -- count, ends, opener
local goAt, nextCheck, place, of = 0, 1, nil, nil
local result -- { time, place, of, best, before } or the reason it is over
local invite -- { id, who, ends }
local changed = {}
local function set(state)
	Race.state = state
	for _, call in ipairs(changed) do task.spawn(call, state) end
end
function Race.onChange(call) table.insert(changed, call) end
-- On a course, or looking at how it ended
function Race.active() return Race.state ~= nil end
-- At the start, where the motorbike has to stand still
function Race.held() return Race.state == "open" or Race.state == "loading" or Race.state == "count" end

function Race.courses() return Courses.list() end
function Race.join(key, alone)
	local course = Courses.get(key)
	if course and event then
		Race.alone = alone == true
		event:FireServer("join", course.id, Race.alone)
	end
	return course ~= nil
end
function Race.leave()
	if not Race.state then return end
	Race.course = nil
	set(nil)
	event:FireServer("leave")
end
function Race.again()
	if not Race.course then return false end
	event:FireServer("join", Race.course.id, Race.alone == true)
	return true
end
local waiting = {} -- by course id: who wants to know the best times
function Race.times(key, call)
	local course = Courses.get(key)
	if not course or not event then return end
	waiting[course.id] = waiting[course.id] or {}
	table.insert(waiting[course.id], call)
	event:FireServer("board", course.id)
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
local function showTimes(course, rows, mine)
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
	heading.Text = "Best times\n" .. course.name
	left.Text, right.Text = table.concat(a, "\n"), table.concat(b, "\n")
	local high = shownRows * 20
	left.Size, right.Size, lines.CanvasSize = UDim2.new(1, -110, 0, high), UDim2.new(0, 96, 0, high), UDim2.new(0, 0, 0, high)
	fitCard()
	card.Visible = true
end
function Race.showTimes(key)
	local course = Courses.get(key)
	if course then Race.times(key, function(rows, mine) showTimes(course, rows, mine) end) end
end

-- The status ------------------------------------------------------------------------------------------
local OVER = {
	jump = "The motorbike jumped ahead, so this race does not count",
	vehicle = "You changed vehicle, so this race is over",
	load = "You were not on your motorbike at the start",
	forever = "Time is up, this race is over",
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
		if invite and t < invite.ends then
			local id = invite.id
			status.show(string.format("%s starts a race\n%s\n%d s left to join", invite.who, Courses.get(id).name, math.ceil(invite.ends - t)), { below = true },
				{ "Join", function()
					invite = nil
					Race.join(id)
				end }, { "No", function() invite = nil end })
		else
			invite = nil
			status.show(nil)
		end
		return
	end
	local options, leave = { below = true }, { "Leave", Race.leave }
	if state == "open" then
		local riders = lobby.count == 1 and "only you so far" or (lobby.count or 1) .. " riders"
		local text = string.format("Race: %s\nStarts in %d s, %s", course.name, math.max(math.ceil((lobby.ends or t) - t), 0), riders)
		if lobby.opener == player then status.show(text, options, { "Start now", function() event:FireServer("start") end }, leave) else status.show(text, options, leave) end
	elseif state == "loading" or state == "count" then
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
			if result.time < course.record then text = text .. "\nFaster than a 39 minute commute" end
			if result.best then
				text = text .. (not result.before and "\nYour first time here" or result.best < result.before and "\nNew best, it was " .. exact(result.before / 1000) or "\nYour best is " .. exact(result.best / 1000))
			end
		else
			text = OVER[result] or "This race is over"
		end
		status.show(text, options, { "Race again", Race.again }, { "Done", Race.leave })
	end
end

local function hear(what, a, b, c, d)
	local course = Race.course
	if what == "grid" then
		course = Courses.get(a)
		Race.course, lobby, nextCheck, place, result, invite = course, {}, 1, nil, nil, nil
		card.Visible = false
		given.ride(course.ride, course.first)
		set("open")
	elseif what == "open" then
		if b ~= player then invite = { id = a, who = b.DisplayName or b.Name, ends = c } end
	elseif what == "closed" then
		if invite and invite.id == a then invite = nil end
	elseif what == "board" then
		local calls = waiting[a] or {}
		waiting[a] = nil
		for _, call in ipairs(calls) do task.spawn(call, b, c) end
		if Race.state == "finished" and course.id == a and not result.best then
			result.best, result.before = c, d
			showTimes(course, b, c)
		end
	elseif what == "left" then -- the main menu went to free roam
		Race.course = nil
		if Race.state then set(nil) end
	elseif not course then
		return -- left already
	elseif what == "lobby" then
		lobby = { count = a, ends = b, opener = c }
	elseif what == "loading" then
		set("loading")
	elseif what == "count" then
		goAt = a
		set("count")
	elseif what == "pass" then
		nextCheck = a
	elseif what == "place" then
		place, of = a, b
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
	local names, courses = {}, Courses.list()
	for i, course in ipairs(courses) do names[i] = string.format("%s, %.1f km", course.name, course.length / 1000) end
	Hud.list(4, "Race", names, function(i) Race.join(courses[i].id) end)
	leaveItem = Hud.item(1, "Leave the race", Race.leave)
	leaveItem.set("Leave the race", false)
	Race.onChange(function(state) leaveItem.set("Leave the race", state ~= nil) end)
	Hud.onScreen(fitCard)
	event.OnClientEvent:Connect(hear)
	local drawn, asked = 0, 0
	RunService.Heartbeat:Connect(function()
		local t = now()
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
