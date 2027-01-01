-- The screens of the race lobbies, in the look of the main menu: the list of lobbies, the form to make or change one, and the
-- lobby itself with who is in it. MainMenu shows them; RaceClient talks to the server (RaceLobby).
local AGAIN = 6 -- seconds between two looks at the list
local ROW = 66

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Look = require(ReplicatedStorage:WaitForChild("MenuLook"))
local Sounds = require(ReplicatedStorage:WaitForChild("MenuSounds"))
local RaceClient = require(ReplicatedStorage:WaitForChild("RaceClient"))
local LobbyMenu = {}

local function km(course) return string.format("%.1f km", course.length / 1000) end
local function traffic(room) return room.npc and "NPC traffic" or "Empty roads" end

-- menu: from MainMenu: page(name), turn(name, before, sound), vehicle() the id of the picked one, pickRoute() opens the map
function LobbyMenu.new(menu)
	local this = {}
	local courses = RaceClient.courses()
	local byId = {}
	for i, c in ipairs(courses) do byId[c.id] = i end
	local turn = menu.turn
	local function title(frame, words)
		local strip = Look.strip(frame, 0, 0, 300, 48, Look.Paper)
		local label = Look.text(strip, words, 26, Look.Ink, Look.Heavy, Enum.TextXAlignment.Center)
		label.Size = UDim2.fromScale(1, 1)
		return strip, label
	end
	local function panel(frame)
		local p = Look.box(frame, 0, 0, 10, 10, Look.Ink)
		p.BackgroundTransparency = 0.05
		return p
	end

	-- The list --------------------------------------------------------------------------------------------
	local lobbies, lobbiesFrame = menu.page("Lobbies")
	local lobbiesTitle = title(lobbiesFrame, "RACE LOBBIES")
	local sheet = panel(lobbiesFrame)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name, scroll.BackgroundTransparency, scroll.BorderSizePixel = "List", 1, 0
	scroll.ScrollBarThickness, scroll.ScrollBarImageColor3 = 5, Look.Amber
	scroll.ScrollingDirection, scroll.CanvasSize, scroll.Parent = Enum.ScrollingDirection.Y, UDim2.new(), sheet
	local empty = Look.text(sheet, "Looking for lobbies...", 20, Look.Paper, Look.Bold, Enum.TextXAlignment.Center)
	empty.Name, empty.TextWrapped = "Empty", true
	local problem = Look.text(lobbiesFrame, "", 17, Look.Amber, Look.Bold)
	problem.Name, problem.TextWrapped = "Problem", true
	local rows, rowItems, picked, wide, since = {}, {}, 0, 100, 0
	local function newLobby()
		this.edit(nil)
		turn("LobbyForm")
	end
	local newStrip, _, newButton = Look.labelled(lobbiesFrame, "CREATE LOBBY", "main", newLobby)
	local lobbiesBack = Look.labelled(lobbiesFrame, "BACK", nil, function() turn("Garage") end, "back")
	local function light(n)
		picked = n
		newButton.light(n == 0, true)
		for i, r in ipairs(rowItems) do r.mark(i == n) end
	end
	local function join(room)
		problem.Text = ""
		RaceClient.lobby("enter", room.id, menu.vehicle())
	end
	local function fillRows()
		for _, r in ipairs(rowItems) do r.strip:Destroy() end
		rowItems = {}
		for i, room in ipairs(rows) do
			local full, course = room.count >= room.max, courses[byId[room.course]]
			local strip = Look.strip(scroll, 4, (i - 1) * (ROW + 6) + 4, wide - 16, ROW, Look.Dusk)
			strip.Name = "Lobby " .. i
			local name = Look.text(strip, room.host:upper() .. "'S LOBBY", 21, Look.Paper, Look.Heavy)
			Look.put(name, 36, 7, wide - 210, 28)
			local more = Look.text(strip, string.format("%s, %s%s.  %s", km(course), traffic(room), room.items and ", item boxes" or "", course.name), 15, Look.Paper, Look.Plain)
			Look.put(more, 26, 36, wide - 200, 20)
			local count = Look.text(strip, room.count .. " / " .. room.max, 24, Look.Paper, Look.Heavy, Enum.TextXAlignment.Right)
			Look.put(count, wide - 166, 6, 110, 30)
			local state = Look.text(strip, full and "FULL" or room.racing and "RACING" or "JOIN", 15, Look.Amber, Look.Heavy, Enum.TextXAlignment.Right)
			Look.put(state, wide - 176, 37, 110, 20)
			local r = { strip = strip }
			function r.mark(on)
				strip.BackgroundColor3 = on and Look.Paper or Look.Dusk
				for _, l in ipairs({ name, more, count }) do l.TextColor3 = on and Look.Ink or Look.Paper end
				state.TextColor3 = on and Look.Cobalt or Look.Amber
			end
			local b = Look.button(strip, "Button", function(on) if on then light(i) end end, function()
				Sounds.play("pick")
				join(room)
			end)
			b.button.Size = UDim2.fromScale(1, 1)
			rowItems[i] = r
		end
		scroll.CanvasSize = UDim2.fromOffset(0, #rows * (ROW + 6) + 8)
		empty.Visible = #rows == 0
		light(math.min(picked, #rows))
	end
	RaceClient.onLobbies(function(found, broken)
		rows = {}
		for _, room in ipairs(found) do if byId[room.course] then table.insert(rows, room) end end
		empty.Text = broken and "The list of lobbies did not load. You can still create one." or "No lobbies are open right now.\nCreate one. You can also race alone."
		fillRows()
	end)
	function lobbies.fit(w, h, _, upright)
		Look.put(lobbiesTitle, 28, 16)
		local foot = upright and 190 or 100
		wide = math.min(w - 48, 1060)
		Look.put(sheet, 24, 80, wide, h - 80 - foot)
		Look.put(scroll, 0, 6, wide, h - 92 - foot)
		Look.put(empty, 20, (h - 80 - foot) / 2 - 50, wide - 40, 100)
		if upright then
			Look.put(problem, 30, h - 184, w - 60, 44)
			Look.put(newStrip, 20, h - 134, w - 40, 58)
			Look.put(lobbiesBack, 20, h - 66, 190, 48)
		else
			Look.put(problem, 240, h - 72, w - 560, 48)
			Look.put(newStrip, w - 310, h - 84, 280, 62)
			Look.put(lobbiesBack, 24, h - 74, 190, 48)
		end
		fillRows()
	end
	function lobbies.enter()
		picked, since = 0, 0
		RaceClient.lobby("list")
	end
	function lobbies.leave() problem.Text = "" end
	function lobbies.step(dt)
		since = since + dt
		if since > AGAIN then
			since = 0
			RaceClient.lobby("list")
		end
	end
	function lobbies.key(way)
		if way == "up" or way == "down" then
			Sounds.play("hover")
			light((picked + (way == "down" and 1 or -1)) % (#rows + 1))
			scroll.CanvasPosition = Vector2.new(0, math.max((picked - 3) * (ROW + 6), 0))
		elseif way == "go" then
			Sounds.play("pick")
			if picked == 0 then newLobby() else join(rows[picked]) end
		elseif way == "back" then
			turn("Garage", nil, "back")
		end
	end
	function this.say(words) problem.Text = words end

	-- The form --------------------------------------------------------------------------------------------
	local page, frame = menu.page("LobbyForm")
	local formTitle, formWords = title(frame, "NEW LOBBY")
	local formSheet = panel(frame)
	local form = Look.form(frame)
	local short = 1 -- to begin with the shortest whole ride
	for i, c in ipairs(courses) do if c.first == 1 and c.last == #c.points and c.length < courses[short].length then short = i end end
	local want, old = { course = courses[short].id, max = 4, npc = true, items = true }, nil -- old: the lobby that is changed
	local function course() return courses[byId[want.course]] end
	local note = Look.text(frame, "", 16, Look.Mist, Look.Plain)
	note.TextWrapped, note.TextYAlignment = true, Enum.TextYAlignment.Top
	local function tellForm()
		note.Text = string.format("%s, %s.  Late after %s.\n%s%s", course().name, km(course()), RaceClient.clock(course().late),
			want.npc and "With the cars and motorbikes of the city." or "No cars or motorbikes of the city. Buses and trains keep running." .. (want.items and "" or " It has its own best times."),
			want.items and " Random items on the way, so no best times." or "")
	end
	local function set(key)
		return function(value)
			want[key] = value
			form.at(select(2, form.now()))
			tellForm()
		end
	end
	form.pick("ROUTE", function() return course().name end, function(by) set("course")(courses[(byId[want.course] - 1 + by) % #courses + 1].id) end, menu.pickRoute)
	form.add("MAX PLAYERS", { "1", "2", "3", "4", "5", "6", "7", "8", "9", "10" }, function() return want.max end, function(n) set("max")(math.max(n, old and #old.members or 1)) end)
	form.add("NPC TRAFFIC", { "OFF", "ON" }, function() return want.npc and 2 or 1 end, function(n) set("npc")(n == 2) end)
	form.add("ITEM BOXES", { "OFF", "ON" }, function() return want.items and 2 or 1 end, function(n) set("items")(n == 2) end)
	local function done()
		if old then
			RaceClient.lobby("settings", want)
			turn("Room")
		else
			RaceClient.lobby("create", want, menu.vehicle())
		end
	end
	local doneStrip, doneLabel = Look.labelled(frame, "CREATE", "main", done)
	local function cancel(sound) turn(old and "Room" or "Lobbies", nil, sound) end
	local cancelStrip = Look.labelled(frame, "BACK", nil, function() cancel() end, "back")
	-- room: the lobby to change, nil for a new one
	function this.edit(room)
		old = room
		if room then want = { course = room.course, max = room.max, npc = room.npc, items = room.items } end
		formWords.Text, doneLabel.Text = room and "CHANGE LOBBY" or "NEW LOBBY", room and "SAVE" or "CREATE"
	end
	function this.editing() return old ~= nil end
	-- From the map: the name of a ride
	function this.route(name)
		for _, c in ipairs(courses) do if c.name == name then want.course = c.id end end
	end
	function page.fit(w, h, _, upright)
		Look.put(formTitle, 28, 16)
		local gap = upright and 132 or 72
		local across = upright and w - 80 or math.min(w - 120, 900)
		Look.put(formSheet, 24, 80, upright and w - 48 or across + 56, upright and #form.rows * gap + 130 or h - 180)
		for i, r in ipairs(form.rows) do r.fit(upright and 40 or 52, 96 + (i - 1) * gap, across, upright) end
		Look.put(note, upright and 44 or 66, 104 + #form.rows * gap, across - 30, 70)
		Look.put(cancelStrip, 24, h - 74, 170, 48)
		Look.put(doneStrip, upright and 204 or w - 310, h - 84, upright and w - 224 or 280, 62)
	end
	function page.enter()
		form.at(1)
		tellForm()
	end
	function page.key(way)
		if way == "go" then
			Sounds.play("pick")
			done()
		elseif way == "back" then
			cancel("back")
		else
			form.key(way)
		end
	end

	-- The lobby -------------------------------------------------------------------------------------------
	local room, roomFrame = menu.page("Room")
	local roomTitle, roomWords = title(roomFrame, "LOBBY")
	local riders, details = panel(roomFrame), panel(roomFrame)
	local ridersTitle, routeTitle, timesTitle = Look.text(riders, "", 16, Look.Mist, Look.Heavy), Look.text(details, "ROUTE", 16, Look.Mist, Look.Heavy), Look.text(details, "BEST TIMES", 16, Look.Mist, Look.Heavy)
	local route, about = Look.text(details, "", 24, Look.Paper, Look.Heavy), Look.text(details, "", 17, Look.Paper, Look.Plain)
	route.TextWrapped, route.TextYAlignment, about.TextYAlignment = true, Enum.TextYAlignment.Top, Enum.TextYAlignment.Top
	local names, clocks = Look.text(details, "", 17, Look.Paper, Look.Plain), Look.text(details, "", 17, Look.Paper, Look.Plain, Enum.TextXAlignment.Right)
	names.TextYAlignment, clocks.TextYAlignment = Enum.TextYAlignment.Top, Enum.TextYAlignment.Top
	local slots, slotSize = {}, { 100, 44, 2 } -- width, height, columns
	local timesOf -- the course and kind of the best times that are shown
	local me = Players.LocalPlayer
	local buttons, lit = {}, 1
	local function add(words, look, press, sound)
		local b = {}
		b.strip, b.label, b.button = Look.labelled(roomFrame, words, look, press, sound)
		b.press = press
		table.insert(buttons, b)
		return b
	end
	local function begin()
		local now = RaceClient.room
		if RaceClient.host() then RaceClient.lobby(now.racing and "stop" or "start") end
	end
	local start = add("START RACE", "main", begin)
	local change = add("CHANGE", nil, function()
		if not RaceClient.host() or RaceClient.room.racing then return end
		this.edit(RaceClient.room)
		turn("LobbyForm")
	end)
	local vehicle = add("VEHICLE", nil, function() turn("Garage") end)
	local toMenu = add("MENU", nil, function() turn("Home") end)
	local leave = add("LEAVE", nil, function()
		RaceClient.lobby("exit")
	end, "back")
	local function focus(n)
		lit = n
		for i, b in ipairs(buttons) do b.button.light(i == n, true) end
	end
	local function draw()
		local now = RaceClient.room
		if not now then return end
		local host, course = nil, courses[byId[now.course]]
		for _, s in ipairs(slots) do s:Destroy() end
		slots = {}
		for i = 1, now.max do
			local who = now.members[i]
			local column, line = (i - 1) % slotSize[3], (i - 1) // slotSize[3]
			local s = Look.strip(riders, 14 + column * (slotSize[1] + 4), 44 + line * (slotSize[2] + 6), slotSize[1], slotSize[2], who and (who.user == me.UserId and Look.Cobalt or Look.Dusk) or Look.Night)
			s.Name, s.BackgroundTransparency = "Slot " .. i, who and 0 or 0.5
			local l = Look.text(s, who and who.name .. (who.user == now.host and "  (host)" or "") or "Free", 18, who and Look.Paper or Look.Mist, who and Look.Heavy or Look.Plain)
			Look.put(l, 24, 0, slotSize[1] - 44, slotSize[2])
			slots[i] = s
			if who and who.user == now.host then host = who.name end
		end
		roomWords.Text = (host or "Race"):upper() .. "'S LOBBY"
		ridersTitle.Text = string.format("RIDERS  %d / %d", #now.members, now.max)
		route.Text = course.name
		about.Text = string.format("%s, late after %s\n%s%s", km(course), RaceClient.clock(course.late), traffic(now), now.items and ", item boxes" or "")
		local mine = RaceClient.host()
		start.label.Text = now.racing and (mine and "END THE RACE" or "THEY ARE RACING") or mine and "START RACE" or "WAITING FOR HOST"
		change.label.TextTransparency = mine and not now.racing and 0 or 0.6
		timesTitle.Text = now.npc and "BEST TIMES" or "BEST TIMES, EMPTY ROADS"
		local key = now.course .. tostring(now.npc)
		if timesOf ~= key then
			timesOf, names.Text, clocks.Text = key, "...", ""
			RaceClient.times(now.course, not now.npc, function(list, best)
				if timesOf ~= key then return end
				local a, b = {}, {}
				for i = 1, math.min(#list, 5) do a[i], b[i] = i .. ".  " .. list[i].name, RaceClient.exact(list[i].ms / 1000) end
				if best then
					table.insert(a, "You")
					table.insert(b, RaceClient.exact(best / 1000))
				end
				names.Text, clocks.Text = #a > 0 and table.concat(a, "\n") or "Nobody has finished yet", table.concat(b, "\n")
			end)
		end
	end
	function room.fit(w, h, _, upright)
		Look.put(roomTitle, 28, 16, math.min(w - 60, 460), 48)
		roomWords.TextSize = 24
		if upright then
			slotSize = { (w - 48 - 32) / 2, 42, 2 }
			Look.put(riders, 24, 80, w - 48, 300)
			Look.put(details, 24, 392, w - 48, h - 392 - 150)
			Look.put(start.strip, 20, h - 138, w - 40, 62)
			for i = 2, #buttons do Look.put(buttons[i].strip, 16 + (i - 2) * (w - 32) / 4, h - 66, (w - 32) / 4 + 4, 48) end
		else
			local half = (w - 60) * 0.54
			slotSize = { (half - 32) / 2, 46, 2 }
			Look.put(riders, 24, 80, half, h - 180)
			Look.put(details, 36 + half, 80, w - 60 - half, h - 180)
			Look.put(start.strip, w - 320, h - 84, 290, 62)
			for i = 2, #buttons do Look.put(buttons[i].strip, 24 + (#buttons - i) * 158, h - 76, 150, 48) end
		end
		local across = details.Size.X.Offset - 40
		Look.put(ridersTitle, 24, 12, 300, 22)
		Look.put(routeTitle, 20, 12, 200, 22)
		Look.put(route, 20, 36, across, 62)
		Look.put(about, 20, 102, across, 46)
		Look.put(timesTitle, 20, 162, across, 22)
		Look.put(names, 20, 188, across - 110, 130)
		Look.put(clocks, across - 90, 188, 110, 130)
		draw()
	end
	function room.enter()
		timesOf = nil -- may be better by now
		focus(1)
	end
	function room.key(way)
		if way == "left" or way == "right" or way == "up" or way == "down" then
			Sounds.play("hover")
			focus((lit - 1 + ((way == "left" or way == "down") and 1 or -1)) % #buttons + 1) -- from right to left on the screen
		elseif way == "go" then
			Sounds.play("pick")
			buttons[lit].press()
		elseif way == "back" then
			turn("Home", nil, "back")
		end
	end
	this.draw = draw
	return this
end

return LobbyMenu
