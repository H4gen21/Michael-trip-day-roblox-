-- The screens of the race lobbies, in the look of the main menu: the list of lobbies, the form to make or change one, and the
-- lobby itself with who is in it. MainMenu shows them; RaceClient talks to the server (RaceLobby).
local AGAIN = 6 -- seconds between two looks at the list
local ROW = 56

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
	-- The list --------------------------------------------------------------------------------------------
	local lobbies, lobbiesFrame = menu.page("Lobbies")
	local lobbiesHeader = Look.header(lobbiesFrame, "Play   /   Race", "Lobbies")
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name, scroll.BackgroundTransparency, scroll.BorderSizePixel = "List", 1, 0
	scroll.ScrollBarThickness, scroll.ScrollBarImageColor3 = 2, Look.Paper
	scroll.ScrollingDirection, scroll.CanvasSize, scroll.Parent = Enum.ScrollingDirection.Y, UDim2.new(), lobbiesFrame
	local empty = Look.text(lobbiesFrame, "Looking for lobbies...", 18, Look.Mist, Look.Plain)
	empty.Name, empty.TextWrapped, empty.TextYAlignment = "Empty", true, Enum.TextYAlignment.Top
	local problem = Look.text(lobbiesFrame, "", 16, Look.Amber, Look.Plain)
	problem.Name, problem.TextWrapped = "Problem", true
	local rows, rowItems, picked, wide, since = {}, {}, 0, 100, 0
	local function newLobby()
		this.edit(nil)
		turn("LobbyForm")
	end
	local newStrip, _, newButton = Look.labelled(lobbiesFrame, "Create lobby", "main", newLobby)
	local function light(n)
		picked = n
		newButton.light(n == 0, true)
		for i, r in ipairs(rowItems) do r.mark(i == n) end
	end
	local function join(room)
		problem.Text = ""
		RaceClient.lobby("enter", room.id, menu.vehicle())
	end
	local lobbiesKeys = Look.keys(lobbiesFrame, {
		{ "Enter", "Select", function() if picked == 0 then newLobby() else join(rows[picked]) end end },
		{ "Backspace", "Back", function() turn("Garage") end, touch = true, sound = "back" },
		{ "Arrows", "Move" },
	})
	local function fillRows()
		for _, r in ipairs(rowItems) do r.strip:Destroy() end
		rowItems = {}
		for i, room in ipairs(rows) do
			local full, course = room.count >= room.max, courses[byId[room.course]]
			local box = Look.box(scroll, 0, (i - 1) * ROW, wide - 8, ROW, Look.Paper, 1)
			box.Name = "Lobby " .. i
			local name = Look.text(box, room.host .. "'s lobby", 18, Look.Paper, Look.Bold)
			Look.put(name, 12, 6, wide - 150, 24)
			local more = Look.text(box, string.format("%s, %s, %s%s", course.name, km(course), traffic(room):lower(), room.items and ", item boxes" or ""), 14, Look.Mist, Look.Plain)
			Look.put(more, 12, 29, wide - 130, 19)
			local count = Look.text(box, room.count .. " / " .. room.max, 18, Look.Paper, Look.Bold, Enum.TextXAlignment.Right)
			Look.put(count, wide - 120, 6, 100, 24)
			local state = Look.text(box, full and "Full" or room.racing and "Racing" or "Open", 14, Look.Mist, Look.Plain, Enum.TextXAlignment.Right)
			Look.put(state, wide - 120, 29, 100, 19)
			Look.line(box)
			local r = { strip = box }
			function r.mark(on)
				box.BackgroundTransparency = on and 0 or 1
				name.TextColor3, count.TextColor3 = on and Look.Ink or Look.Paper, on and Look.Ink or Look.Paper
				more.TextColor3, state.TextColor3 = on and Look.Ink or Look.Mist, on and Look.Ink or Look.Mist
			end
			Look.button(box, "Button", function(on) if on then light(i) end end, function()
				Sounds.play("pick")
				join(room)
			end)
			rowItems[i] = r
		end
		scroll.CanvasSize = UDim2.fromOffset(0, #rows * ROW)
		empty.Visible = #rows == 0
		light(math.min(picked, #rows))
	end
	RaceClient.onLobbies(function(found, broken)
		rows = {}
		for _, room in ipairs(found) do if byId[room.course] then table.insert(rows, room) end end
		empty.Text = broken and "The list of lobbies did not load. You can still create one." or "No lobbies are open right now.\nCreate one. You can also race alone."
		fillRows()
	end)
	function lobbies.fit(w, h, _, _, side)
		lobbiesHeader.fit(side, 12)
		wide = math.min(w - 2 * side, 620)
		Look.put(scroll, side, 52, wide, h - 52 - 116)
		Look.put(empty, side, 60, wide, 80)
		Look.put(newStrip, side, h - 100, 190, 44)
		Look.put(problem, side + 206, h - 100, wide - 206, 44)
		lobbiesKeys.fit(side, h - 42)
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
			scroll.CanvasPosition = Vector2.new(0, math.max((picked - 3) * ROW, 0))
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
	local formHeader = Look.header(frame, "Play   /   Race   /   Lobbies", "New lobby")
	local form = Look.form(frame)
	local short = 1 -- to begin with the shortest whole ride
	for i, c in ipairs(courses) do if c.first == 1 and c.last == #c.points and c.length < courses[short].length then short = i end end
	local want, old = { course = courses[short].id, max = 4, npc = true, items = true }, nil -- old: the lobby that is changed
	local function course() return courses[byId[want.course]] end
	local note = Look.text(frame, "", 15, Look.Mist, Look.Plain)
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
	form.pick("Route", function() return course().name end, function(by) set("course")(courses[(byId[want.course] - 1 + by) % #courses + 1].id) end, menu.pickRoute)
	form.add("Max players", { "1", "2", "3", "4", "5", "6", "7", "8", "9", "10" }, function() return want.max end, function(n) set("max")(math.max(n, old and #old.members or 1)) end)
	form.add("NPC traffic", { "Off", "On" }, function() return want.npc and 2 or 1 end, function(n) set("npc")(n == 2) end)
	form.add("Item boxes", { "Off", "On" }, function() return want.items and 2 or 1 end, function(n) set("items")(n == 2) end)
	local function done()
		if old then
			RaceClient.lobby("settings", want)
			turn("Room")
		else
			RaceClient.lobby("create", want, menu.vehicle())
		end
	end
	local doneStrip, doneLabel = Look.labelled(frame, "Create", "main", done)
	local function cancel(sound) turn(old and "Room" or "Lobbies", nil, sound) end
	local formKeys = Look.keys(frame, {
		{ "Enter", "Done", done },
		{ "Backspace", "Back", function() cancel() end, touch = true, sound = "back" },
		{ "Arrows", "Move and change" },
	})
	-- room: the lobby to change, nil for a new one
	function this.edit(room)
		old = room
		if room then want = { course = room.course, max = room.max, npc = room.npc, items = room.items } end
		formHeader.set("Play   /   Race   /   Lobbies", room and "Change lobby" or "New lobby")
		doneLabel.Text = room and "Save" or "Create"
	end
	function this.editing() return old ~= nil end
	-- From the map: the name of a ride
	function this.route(name)
		for _, c in ipairs(courses) do if c.name == name then want.course = c.id end end
	end
	function page.fit(w, h, _, upright, side)
		formHeader.fit(side, 12)
		local wide = math.min(w - 2 * side, 520)
		local y = form.fit(side, math.max(h - (upright and 194 or 174) - #form.rows * Look.ROW, 46), wide)
		Look.put(note, side + 12, y + 10, wide - 24, upright and 62 or 42)
		Look.put(doneStrip, side, h - 100, 190, 44)
		formKeys.fit(side, h - 42)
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
	local roomHeader = Look.header(roomFrame, "Play   /   Race", "Lobby")
	local riders, details = Look.box(roomFrame, 0, 0, 10, 10), Look.box(roomFrame, 0, 0, 10, 10)
	local ridersTitle, routeTitle, timesTitle = Look.text(riders, "", 15, Look.Mist, Look.Plain), Look.text(details, "Route", 15, Look.Mist, Look.Plain), Look.text(details, "Best times", 15, Look.Mist, Look.Plain)
	local route, about = Look.text(details, "", 24, Look.Paper, Look.Heavy), Look.text(details, "", 15, Look.Mist, Look.Plain)
	route.TextWrapped, route.TextYAlignment, about.TextYAlignment = true, Enum.TextYAlignment.Top, Enum.TextYAlignment.Top
	local names, clocks = Look.text(details, "", 16, Look.Paper, Look.Plain), Look.text(details, "", 16, Look.Paper, Look.Bold, Enum.TextXAlignment.Right)
	names.TextYAlignment, clocks.TextYAlignment = Enum.TextYAlignment.Top, Enum.TextYAlignment.Top
	names.LineHeight, clocks.LineHeight = 1.25, 1.25
	local slots, slotSize = {}, { 100, 36, 1 } -- width, height, columns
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
	local start = add("Start race", "main", begin)
	local change = add("Change", nil, function()
		if not RaceClient.host() or RaceClient.room.racing then return end
		this.edit(RaceClient.room)
		turn("LobbyForm")
	end)
	local vehicle = add("Vehicle", nil, function() turn("Garage") end)
	local toMenu = add("Menu", nil, function() turn("Home") end)
	local leave = add("Leave", nil, function()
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
			local s = Look.box(riders, column * (slotSize[1] + 16), 26 + line * slotSize[2], slotSize[1], slotSize[2])
			s.Name = "Slot " .. i
			Look.line(s)
			if who and who.user == me.UserId then Look.box(s, 0, 9, 3, slotSize[2] - 18, Look.Amber) end
			local l = Look.text(s, who and who.name or "Free", 17, who and Look.Paper or Look.Mist, who and Look.Bold or Look.Plain)
			l.TextTransparency = who and 0 or 0.45
			Look.put(l, 12, 0, slotSize[1] - 70, slotSize[2])
			if who and who.user == now.host then Look.put(Look.text(s, "Host", 14, Look.Mist, Look.Plain, Enum.TextXAlignment.Right), slotSize[1] - 60, 0, 52, slotSize[2]) end
			slots[i] = s
			if who and who.user == now.host then host = who.name end
		end
		roomHeader.set("Play   /   Race", (host or "Race") .. "'s lobby")
		ridersTitle.Text = string.format("Riders   %d / %d", #now.members, now.max)
		route.Text = course.name
		about.Text = string.format("%s, late after %s\n%s%s", km(course), RaceClient.clock(course.late), traffic(now), now.items and ", item boxes" or "")
		local mine = RaceClient.host()
		start.label.Text = now.racing and (mine and "End the race" or "They are racing") or mine and "Start race" or "Waiting for host"
		change.label.TextTransparency = mine and not now.racing and 0 or 0.6
		timesTitle.Text = now.npc and "Best times" or "Best times, empty roads"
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
	local function below() -- what comes under the name of the route, which takes one or two lines
		local _, _, unit = Look.units()
		local y = 20 + math.clamp(route.TextBounds.Y / unit, 28, 62) + 4
		Look.put(about, 0, y, details.Size.X.Offset, 42)
		Look.put(timesTitle, 0, y + 58, details.Size.X.Offset, 20)
		names.Position, clocks.Position = UDim2.fromOffset(0, y + 80), UDim2.fromOffset(clocks.Position.X.Offset, y + 80)
	end
	route:GetPropertyChangedSignal("TextBounds"):Connect(below)
	local roomKeys = Look.keys(roomFrame, {
		{ "Enter", "Select", function() buttons[lit].press() end },
		{ "Backspace", "Menu", function() turn("Home") end, sound = "back" },
		{ "Arrows", "Move" },
	})
	function room.fit(w, h, _, upright, side)
		roomHeader.fit(side, 12)
		local now, touch = RaceClient.room, game:GetService("UserInputService").PreferredInput == Enum.PreferredInput.Touch
		local wide = math.min(w - 2 * side, 740)
		local foot = touch and h - 58 or h - 100 -- the top of the row of buttons
		local across
		if upright then
			foot = h - 58
			slotSize = { (wide - 16) / 2, 36, 2 }
			Look.put(riders, side, 52, wide, 220)
			Look.put(details, side, 290, wide, 300)
			Look.put(start.strip, side, foot - 54, wide, 46)
			for i = 2, #buttons do Look.put(buttons[i].strip, side + (i - 2) * (wide + 8) / 4, foot, (wide + 8) / 4 - 8, 42) end
			across = wide
		else
			local half = (wide - 48) / 2
			local two = (now and now.max or 4) * 36 > foot - 52 - 40
			slotSize = { two and (half - 16) / 2 or half, 36, two and 2 or 1 }
			Look.put(riders, side, 52, half, foot - 60)
			Look.put(details, side + half + 48, 52, half, foot - 60)
			Look.put(start.strip, side, foot, 190, 44)
			for i = 2, #buttons do Look.put(buttons[i].strip, side + 198 + (i - 2) * 112, foot, 104, 44) end
			across = half
		end
		roomKeys.row.Visible = not touch and not upright
		roomKeys.fit(side, h - 42)
		Look.put(ridersTitle, 0, 0, 200, 20)
		Look.put(routeTitle, 0, 0, 200, 20)
		Look.put(route, 0, 20, across, 62)
		Look.put(names, 0, 0, across - 100, 150)
		Look.put(clocks, across - 110, 0, 110, 150)
		below()
		draw()
	end
	function room.enter()
		timesOf = nil -- may be better by now
		focus(1)
	end
	function room.key(way)
		if way == "left" or way == "right" or way == "up" or way == "down" then
			Sounds.play("hover")
			focus((lit - 1 + ((way == "right" or way == "down") and 1 or -1)) % #buttons + 1)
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
