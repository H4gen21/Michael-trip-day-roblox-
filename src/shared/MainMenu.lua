-- The loading screen and the main menu. Play asks for a mode, then shows the garage (the vehicle and its colour), and then for
-- free roam the map to pick where to start, for a race the lobbies (LobbyMenu). Settings has the graphics and the sound.
-- BikeClient starts it and says what there is to pick; this only draws and asks. All of it covers the whole screen.
-- How it looks comes from MenuLook; the larger screens are in Garage, SpawnMap and LobbyMenu.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Look = require(ReplicatedStorage:WaitForChild("MenuLook"))
local Sounds = require(ReplicatedStorage:WaitForChild("MenuSounds"))
local Graphics = require(ReplicatedStorage:WaitForChild("Graphics"))
local RaceClient -- read in start(): it needs the data of the map, and the loading screen has to come first
local MainMenu = {}

local TITLE = { "COMMUTE", "GAME" }
local GIVE_UP = 30 -- seconds: after this the loading screen goes away whatever is still missing
local SETTLE = 1 -- seconds the road has to be there, in which the street is drawn
local PICTURES = 6 -- seconds at most to wait for the pictures and models that are still on their way after that

local function gui(name, order, insets)
	local g = Hud.gui(name)
	g.DisplayOrder, g.Enabled, g.ZIndexBehavior = order, false, Enum.ZIndexBehavior.Sibling
	if insets then g.ScreenInsets = insets end
	return g
end
local back = gui("MainMenuBack", 100, Enum.ScreenInsets.None) -- under Roblox's own buttons as well
local cover = Instance.new("TextButton") -- a button, so that no tap reaches the game behind it
cover.Name, cover.Text, cover.AutoButtonColor, cover.Modal = "Cover", "", false, true
cover.Size, cover.BackgroundColor3, cover.BorderSizePixel = UDim2.fromScale(1, 1), Look.Ink, 0
cover.Parent = back
local front = gui("MainMenu", 101)
local top = gui("MainMenuSweep", 102, Enum.ScreenInsets.None)
local scene = Look.scene(back)
local root = Look.box(front, 0, 0, 0, 0)
root.Name = "Units"
local scaler = Instance.new("UIScale")
scaler.Parent = root

local pages, current, open, busy = {}, nil, false, false
local options, vehicle, mode, garage, map, lobby -- options: what BikeClient gave to start()
local function page(name)
	local f = Look.box(root, 0, 0, 0, 0)
	f.Name, f.Size, f.Visible = name, UDim2.fromScale(1, 1), false
	pages[name] = { frame = f }
	return pages[name], f
end

-- A tall slab of ink on the left that leans like everything else, with an amber edge. It lies behind the page.
local slab = Look.box(back, 0, 0, 0, 0)
slab.Name, slab.Size = "Slab", UDim2.fromScale(1, 1)
local slabEdge, slabBody = Look.slant(Look.box(slab, 0, 0, 0, 0, Look.Amber)), Look.slant(Look.box(slab, 0, 0, 0, 0, Look.Ink))
local WIDE = { Settings = 0.82, Credits = 1.14 } -- how much of the screen it takes up at the top; 0.56 on the home screen
local function fitSlab()
	local w, h = back.AbsoluteSize.X, back.AbsoluteSize.Y
	local lean = h * 0.325
	local wide = w < h * 0.8 and w * (current == "Home" and 1.1 or 1.4) or w * (WIDE[current] or 0.56)
	Look.put(slabBody, -2 * lean, 0, wide + 2 * lean, h)
	Look.put(slabEdge, -2 * lean, 0, wide + 2 * lean + math.max(w * 0.012, 6), h)
end

-- Loading -------------------------------------------------------------------------------------------
local loading, loadingFrame = page("Loading")
local loadWord = Look.text(loadingFrame, "LOADING", 76, Look.Paper, Look.Heavy)
loadWord.Name = "Word"
local placeStrip = Look.strip(loadingFrame, 0, 0, 480, 46, Look.Paper)
local placeName = Look.text(placeStrip, "", 24, Look.Ink, Look.Heavy)
local percent = Look.text(loadingFrame, "0", 100, Look.Paper, Look.Heavy, Enum.TextXAlignment.Right)
percent.Name = "Percent"
Look.enlarge(percent, 1.7)
local track = Look.strip(loadingFrame, 0, 0, 100, 16, Look.Ink)
track.BackgroundTransparency = 0.25
local bar = Look.strip(loadingFrame, 0, 0, 16, 16, Look.Amber)
bar.Name = "Bar"
local step = Look.text(loadingFrame, "", 20, Look.Paper, Look.Bold)
step.Name = "Step"
local tip = Look.text(loadingFrame, "", 16, Look.Mist, Look.Plain)
tip.Name, tip.TextWrapped, tip.TextYAlignment = "Tip", true, Enum.TextYAlignment.Top
local shown = 0
local function showPart(part)
	shown = part
	percent.Text = string.format("%d", math.floor(part * 100 + 0.5))
	bar.Size = UDim2.fromOffset(math.max(track.Size.X.Offset * part, 24), 16)
end
function loading.fit(w, h, _, upright)
	Look.put(loadWord, 40, upright and h * 0.16 or h * 0.2, w - 60, 96)
	loadWord.TextSize = upright and 64 or 84
	Look.put(placeStrip, 30, loadWord.Position.Y.Offset + 100, math.min(w - 60, 520), 46)
	Look.put(placeName, 30, 0, math.min(w - 120, 460), 46)
	Look.put(track, 30, h - 118, w - 60, 16)
	Look.put(bar, 30, h - 118)
	Look.put(step, 36, h - 158, w * 0.6, 28)
	Look.put(tip, 26, h - 88, w - 60, 48)
	Look.put(percent, w - 380, h - 310, 200, 100)
	showPart(shown)
end

-- Options that lean to the left going down, as the slab does ------------------------------------------
local function list(frame)
	local this = { items = {}, at = 0 }
	function this.focus(n, quiet)
		if this.at == n or not this.items[n] then return end
		local before = this.items[this.at]
		this.at = n
		if before then before.mark(false) end
		this.items[n].mark(true)
		if not quiet then Sounds.play("hover") end
		if this.changed then this.changed(this.items[n]) end
	end
	function this.step(by)
		local n = this.at
		for _ = 1, #this.items do
			n = (n - 1 + by) % #this.items + 1
			if this.items[n].box.Visible then break end
		end
		this.focus(n)
	end
	function this.add(words, size, press)
		local item = { words = words, press = press }
		local n = #this.items + 1
		local box = Instance.new("TextButton")
		box.Name, box.Text, box.AutoButtonColor, box.BackgroundTransparency = words, "", false, 1
		box.Parent = frame
		local shade, paper = Look.strip(box, 0, 0, 1, 1, Look.Amber), Look.strip(box, 0, 0, 1, 1, Look.Paper)
		shade.Visible, paper.Visible = false, false
		local label = Look.text(box, words, size, Look.Paper, Look.Heavy)
		label.Name = "Label"
		item.box, item.label = box, label
		function item.fit(x, y, w, h)
			item.wide, item.high = w, h
			Look.put(box, x, y, w, h)
			Look.put(label, 26, 0, w - 30, h)
			item.mark(this.at == n)
		end
		function item.mark(on)
			local h = item.high or 10
			local reach = math.min(label.TextBounds.X / math.max(scaler.Scale, 0.01) + 92, item.wide or 100)
			shade.Visible, paper.Visible = on, on
			label.TextColor3 = on and Look.Ink or Look.Paper
			if on then
				Look.put(paper, -30, 3, 40, h - 6)
				Look.put(shade, -30, 11, 40, h - 6)
				Look.move(paper, 0.16, { Size = UDim2.fromOffset(reach, h - 6) })
				Look.move(shade, 0.26, { Size = UDim2.fromOffset(reach + 20, h - 6) })
			end
			Look.move(label, 0.16, { Position = UDim2.fromOffset(on and 40 or 26, 0) })
		end
		box.MouseEnter:Connect(function() if not busy then this.focus(n) end end)
		box.Activated:Connect(function()
			if busy then return end
			this.focus(n, true)
			press(item)
		end)
		this.items[n] = item
		return item
	end
	function this.go()
		local item = this.items[this.at]
		if item then item.press(item) end
	end
	return this
end

local show
-- To another screen, behind a sweep. quick: without one
local function turn(name, before, sound)
	if busy then return end
	busy = true
	if sound then Sounds.play(sound) end
	Look.sweep(top, function()
		if before then before() end
		show(name)
	end)
	busy = false
end

-- Home ------------------------------------------------------------------------------------------------
local home, homeFrame = page("Home")
local first, second = Look.text(homeFrame, TITLE[1], 88, Look.Paper, Look.Heavy), nil
first.Name = "Title"
local badge = Look.strip(homeFrame, 0, 0, 170, 48, Look.Amber)
second = Look.text(badge, TITLE[2], 36, Look.Ink, Look.Heavy, Enum.TextXAlignment.Center)
second.Size = UDim2.fromScale(1, 1)
local about = Look.text(homeFrame, "", 18, Look.Paper, Look.Bold)
about.Name, about.TextWrapped, about.TextYAlignment = "About", true, Enum.TextYAlignment.Bottom
local keys = Look.text(homeFrame, "", 14, Look.Mist, Look.Plain)
-- The vehicle of the player, on the road of the scene
local hero = Instance.new("ViewportFrame")
hero.Name, hero.BackgroundTransparency, hero.Parent = "Vehicle", 1, homeFrame
local heroAt = { 0, 0 }
local choices = list(homeFrame)
local resume
local ABOUT = {
	CONTINUE = "Back to where you were riding.",
	PLAY = "Free roam or a race. Then pick your vehicle.",
	SETTINGS = "Graphics and sound.",
	CREDITS = "The maps, sounds and models this game is made with.",
}
choices.changed = function(item) about.Text = ABOUT[item.words] end
function home.fit(w, h, _, upright)
	first.TextSize = upright and 80 or 92
	Look.put(first, 44, upright and 60 or 28, 560, 104)
	Look.put(badge, upright and 300 or 352, upright and 156 or 126)
	local short = not upright and h < 600
	local y, size = upright and 300 or short and 190 or 236, upright and 74 or short and 62 or 72
	local n = 0
	for _, item in ipairs(choices.items) do
		if item.box.Visible then
			item.fit((upright and 66 or 92) - n * 22, y + n * size, 430, size - 6)
			n = n + 1
		end
	end
	Look.put(about, 40, h - 96, upright and w * 0.44 or 300, 50)
	Look.put(keys, 24, h - 38, 360, 20)
	heroAt = upright and { w * 0.2, h * 0.58, w * 0.78, h * 0.26 } or { w * 0.5, h * 0.36, w * 0.48, h * 0.56 }
	Look.put(hero, heroAt[1], heroAt[2], heroAt[3], heroAt[4])
	if home.aim then home.aim(62, upright and 1.1 or 1, true) end
end
function home.enter()
	resume.box.Visible = options.riding
	choices.at = 0
	choices.focus(options.riding and 1 or 2, true)
	home.aim = garage.stand(hero, options.vehicles[vehicle], false)
end
local clock = 0
function home.step(dt)
	clock = clock + dt
	hero.Position = UDim2.fromOffset(heroAt[1], heroAt[2] + math.sin(clock * 9) * 1.1 + math.sin(clock * 2.3) * 1.4)
end
function home.key(way)
	if way == "up" then choices.step(-1) elseif way == "down" then choices.step(1) elseif way == "go" then choices.go() end
end

-- The two modes -----------------------------------------------------------------------------------------
local modes, modesFrame = page("Modes")
local modesTitle = Look.strip(modesFrame, 0, 0, 290, 48, Look.Paper)
local modesText = Look.text(modesTitle, "PICK A MODE", 28, Look.Ink, Look.Heavy, Enum.TextXAlignment.Center)
modesText.Size = UDim2.fromScale(1, 1)
local MODES = {
	{ id = "FreeRoam", words = "FREE ROAM", more = "Start anywhere on the map and ride where you like. No clock to beat.", colour = Look.Cobalt },
	{ id = "Race", words = "RACE", more = "Join a lobby or create your own, and be the first at the finish.", colour = Look.Ember },
}
local tall, lit = {}, 0
local function light(n, quiet)
	if lit == n then return end
	lit = n
	if not quiet then Sounds.play("hover") end
	for i, t in ipairs(tall) do t.mark(i == n) end
end
local function pickMode(n)
	mode = MODES[n].id
	turn("Garage", nil, "pick")
end
for i, m in ipairs(MODES) do
	local edge, body = Look.strip(modesFrame, 0, 0, 1, 1, Look.Paper), Look.strip(modesFrame, 0, 0, 1, 1, m.colour)
	body.Name = m.words
	local number = Look.text(body, tostring(i), 100, Look.Paper, Look.Heavy, Enum.TextXAlignment.Right)
	number.TextTransparency, number.TextTruncate = 0.82, Enum.TextTruncate.None
	Look.enlarge(number, 2.8)
	local words = Look.text(body, m.words, 58, Look.Paper, Look.Heavy)
	local more = Look.text(body, m.more, 18, Look.Paper, Look.Bold)
	more.TextWrapped, more.TextYAlignment, more.TextTruncate = true, Enum.TextYAlignment.Top, Enum.TextTruncate.None
	local button = Instance.new("TextButton")
	button.Name, button.Text, button.BackgroundTransparency, button.AutoButtonColor, button.Size = "Button", "", 1, false, UDim2.fromScale(1, 1)
	button.Parent = body
	button.MouseEnter:Connect(function() if not busy then light(i) end end)
	button.Activated:Connect(function() pickMode(i) end)
	local t = {}
	function t.fit(x, y, w, h)
		t.at = { x, y, w, h }
		local lean = h * 0.325
		Look.put(number, w - lean * 0.9 - 340, h - 300, 110, 110)
		Look.put(words, lean * 0.7 + 34, h * 0.22, w - lean, 76)
		Look.put(more, lean * 0.55 + 34, h * 0.22 + 80, w - lean - 60, 80)
		t.mark(lit == i)
	end
	function t.mark(on)
		local x, y, w, h = t.at[1], t.at[2], t.at[3], t.at[4]
		local up = on and 14 or 0
		Look.move(body, 0.18, { Position = UDim2.fromOffset(x, y - up), Size = UDim2.fromOffset(w, h), BackgroundColor3 = on and m.colour or m.colour:Lerp(Look.Ink, 0.55) })
		Look.move(edge, 0.18, { Position = UDim2.fromOffset(x + (on and 14 or 4), y - up + (on and 14 or 4)), Size = UDim2.fromOffset(w, h) })
		edge.BackgroundColor3 = on and Look.Amber or Look.Ink
	end
	tall[i] = t
end
local modesBack = Look.labelled(modesFrame, "BACK", nil, function() turn("Home") end, "back")
function modes.fit(w, h, _, upright)
	Look.put(modesTitle, 28, 16)
	if upright then
		local each = (h - 220) / 2
		for i, t in ipairs(tall) do t.fit(20, 90 + (i - 1) * (each + 24), w - 50, each) end
	else
		local lean = (h - 190) * 0.325
		local wide = (w - 80 + lean) / 2
		for i, t in ipairs(tall) do t.fit(30 + (i - 1) * (wide - lean + 22), 92, wide - 10, h - 190) end
	end
	Look.put(modesBack, 24, h - 66, 190, 48)
end
function modes.enter()
	lit = 0
	light(mode == "Race" and 2 or 1, true)
end
function modes.key(way)
	if way == "go" then pickMode(lit) elseif way == "back" then turn("Home", nil, "back") else light(3 - lit) end
end

-- Settings ----------------------------------------------------------------------------------------------
local settings, settingsFrame = page("Settings")
local settingsTitle = Look.text(settingsFrame, "SETTINGS", 72, Look.Paper, Look.Heavy)
local form = Look.form(settingsFrame)
local rows, setting = form.rows, form.add
setting("GRAPHICS", { "LOW", "HIGH" }, function() return table.find(Graphics.Levels, Graphics.get()) end, function(n) Graphics.set(Graphics.Levels[n]) end)
setting("SOUND", { "OFF", "ON" }, function() return Sounds.muted() and 1 or 2 end, function(n) Sounds.set(Sounds.loudness(), n == 1) end)
local loud = setting("VOLUME", { "", "", "", "", "", "", "", "", "", "" }, function() return Sounds.muted() and 0 or Sounds.loudness() end, function(n) Sounds.set(n, n == 0) end)
loud.upTo = true
for i, b in ipairs(loud.buttons) do b.strip.Name = "VOLUME " .. i end
local settingsNote = Look.text(settingsFrame, "", 16, Look.Mist, Look.Plain)
settingsNote.Text = "Low graphics runs smoother on a weak PC or phone. The volume is that of this game only."
settingsNote.TextWrapped, settingsNote.TextYAlignment = true, Enum.TextYAlignment.Top
local settingsBack = Look.labelled(settingsFrame, "BACK", nil, function() turn("Home") end, "back")
function settings.fit(w, h, _, upright)
	Look.put(settingsTitle, 44, upright and 50 or 30, 500, 90)
	local wide = upright and w - 70 or 640
	for i, r in ipairs(rows) do r.fit((upright and 30 or 74) - (upright and 0 or (i - 1) * 24), (upright and 180 or 160) + (i - 1) * (upright and 150 or 82), wide, upright) end
	Look.put(settingsNote, 36, upright and 640 or 396, math.min(w - 60, 430), 60)
	Look.put(settingsBack, 24, h - 74, 190, 52)
end
function settings.enter() form.at(1) end
function settings.key(way)
	if way == "back" then turn("Home", nil, "back") else form.key(way) end
end

-- Credits -------------------------------------------------------------------------------------------------
local credits, creditsFrame = page("Credits")
local creditsTitle = Look.text(creditsFrame, "CREDITS", 72, Look.Paper, Look.Heavy)
local sheet = Instance.new("ScrollingFrame")
sheet.Name, sheet.BackgroundColor3, sheet.BackgroundTransparency, sheet.BorderSizePixel = "Text", Look.Ink, 0.12, 0
sheet.ScrollBarThickness, sheet.ScrollBarImageColor3, sheet.Parent = 6, Look.Amber, creditsFrame
sheet.ScrollingDirection, sheet.AutomaticCanvasSize, sheet.CanvasSize = Enum.ScrollingDirection.Y, Enum.AutomaticSize.None, UDim2.new()
local sheetText = Look.text(sheet, "", 17, Look.Paper, Look.Plain)
sheetText.TextWrapped, sheetText.TextYAlignment, sheetText.TextTruncate = true, Enum.TextYAlignment.Top, Enum.TextTruncate.None
local creditsBack = Look.labelled(creditsFrame, "BACK", nil, function() turn("Home") end, "back")
local function fitText()
	local unit = math.max(scaler.Scale, 0.01)
	local high = sheetText.TextBounds.Y / unit + 30
	sheetText.Size = UDim2.fromOffset(sheetText.Size.X.Offset, math.max(high, 100))
	sheet.CanvasSize = UDim2.fromOffset(0, high + 20)
end
function credits.fit(w, h)
	Look.put(creditsTitle, 44, 30, 500, 90)
	local wide = math.min(w - 60, 900)
	Look.put(sheet, 34, 136, wide, h - 230)
	sheetText.Position, sheetText.Size = UDim2.fromOffset(22, 16), UDim2.fromOffset(wide - 50, 5000)
	task.defer(fitText)
	Look.put(creditsBack, 24, h - 74, 190, 52)
end
function credits.enter()
	sheetText.Text = require(ReplicatedStorage:WaitForChild("Credits"))
	sheet.CanvasPosition = Vector2.new()
	task.defer(fitText)
end
function credits.key(way)
	if way == "back" or way == "go" then turn("Home", nil, "back") end
	if way == "up" or way == "down" then sheet.CanvasPosition = sheet.CanvasPosition + Vector2.new(0, way == "down" and 90 or -90) end
end

-- The list on the home screen
resume = choices.add("CONTINUE", 50, function() MainMenu.close() end)
choices.add("PLAY", 50, function() turn(RaceClient.room and "Room" or "Modes", nil, "pick") end)
choices.add("SETTINGS", 50, function() turn("Settings", nil, "pick") end)
choices.add("CREDITS", 50, function() turn("Credits", nil, "pick") end)

-- Around them all -----------------------------------------------------------------------------------------
local BEHIND = { Home = "slab", Settings = "slab", Credits = "slab", Loading = "scene", Modes = "scene", Lobbies = "scene", LobbyForm = "scene", Room = "scene" } -- the others bring their own
local lastFit
local function fit(force)
	local w, h, unit, upright = Look.units()
	local key = table.concat({ w, h, unit, back.AbsoluteSize.X, back.AbsoluteSize.Y }, " ")
	if not force and key == lastFit then return end
	local changed = key ~= lastFit
	lastFit = key
	root.Size, scaler.Scale = UDim2.fromOffset(w, h), unit
	if changed then
		scene.fit()
	end
	fitSlab()
	if current and pages[current].fit then pages[current].fit(w, h, unit, upright) end
end
function show(name)
	for other, p in pairs(pages) do
		p.frame.Visible = other == name
		if p.leave and other == current and other ~= name then p.leave() end
	end
	current = name
	slab.Visible = BEHIND[name] == "slab"
	back.Scene.Visible = BEHIND[name] ~= nil
	fit(true)
	if pages[name].enter then
		pages[name].enter()
		fit(true) -- what came in may have changed the sizes
	end
end

Hud.onScreen(function() fit() end)
back:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() fit() end)

-- While it is open, keys, a gamepad and the touch stick do nothing in the game
local KEYS = {
	Up = "up", W = "up", DPadUp = "up", Down = "down", S = "down", DPadDown = "down", Left = "left", A = "left", DPadLeft = "left",
	Right = "right", D = "right", DPadRight = "right", Return = "go", KeypadEnter = "go", Space = "go", ButtonA = "go", Backspace = "back", ButtonB = "back",
}
UserInputService.InputBegan:Connect(function(input)
	if not open or busy or not current or UserInputService:GetFocusedTextBox() then return end
	local way = KEYS[input.KeyCode.Name]
	if way and pages[current].key then pages[current].key(way) end
end)
RunService.RenderStepped:Connect(function(dt)
	if not open or not current then return end
	if back.Scene.Visible then
		scene.step(dt)
		if current ~= "Loading" and UserInputService.MouseEnabled then
			local at, size = UserInputService:GetMouseLocation(), back.AbsoluteSize
			scene.lean(math.clamp(at.X / math.max(size.X, 1) * 2 - 1, -1, 1), math.clamp(at.Y / math.max(size.Y, 1) * 2 - 1, -1, 1))
		end
	end
	if pages[current].step then pages[current].step(dt) end
end)
local function hold(on)
	if on == open then return end
	open = on
	back.Enabled, front.Enabled, top.Enabled = on, on, on
	Hud.cover(on, { back, front, top })
	GuiService.TouchControlsEnabled = not on
	if on then
		ContextActionService:BindActionAtPriority("MainMenu", function() return Enum.ContextActionResult.Sink end, false, 10000, Enum.UserInputType.Keyboard, Enum.UserInputType.Gamepad1)
		fit()
	else
		ContextActionService:UnbindAction("MainMenu")
	end
end
function MainMenu.isOpen() return open end
function MainMenu.close()
	if busy then return end
	busy = true
	Look.sweep(top, function()
		for _, g in ipairs({ back, front }) do g.Enabled = false end
	end)
	task.wait(0.5) -- the bars leave over the game
	hold(false)
	busy = false
end

-- The first thing on the screen, before the game's data is read
function MainMenu.loading(place)
	hold(true)
	show("Loading")
	scene.busy(true)
	scene.lean(0, 0)
	loadWord.Text = place and "ON THE WAY" or "LOADING"
	placeStrip.Visible, placeName.Text = true, place or "The road to campus"
	step.Text = "Loading the map"
	showPart(0)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	tip.Text = touch and "Menu, at the top right, brings you back to the road and to this menu."
		or string.format("W A S D rides, %s honks, %s changes the view, %s brings you back to the road, %s opens the menu.", Keys.label("Horn"), Keys.label("View"), Keys.label("Road"), Keys.label("Menu"))
end
-- Until state() says 1. It gives how far it is, from 0 to 1, and what is being loaded.
local function wait(state)
	local began, since = os.clock(), nil
	while os.clock() - began < GIVE_UP do
		local far, text = state()
		if far < 1 then since = nil else since = since or os.clock() end
		if text then step.Text = text end
		-- the last part is for the street around, and for the pictures that are still on their way
		local there = since and os.clock() - since or 0
		local queue = ContentProvider.RequestQueueSize
		local goal = far < 1 and far * 0.85 or 0.85 + 0.15 * math.min(there / SETTLE, queue > 10 and 0.8 or 1)
		showPart(math.max(shown, shown + (goal - shown) * 0.35))
		if since and there >= SETTLE and (queue <= 10 or there >= PICTURES) then
			showPart(1)
			task.wait(0.15)
			return
		end
		task.wait(0.05)
	end
	warn("The loading screen gave up waiting: " .. step.Text)
end
function MainMenu.show()
	if busy then return end
	hold(true)
	scene.busy(false)
	show(RaceClient.room and "Room" or "Home")
end
-- To the lobbies, or the one the player is in
function MainMenu.race()
	if busy then return end
	mode = "Race"
	hold(true)
	scene.busy(false)
	show(RaceClient.room and "Room" or "Lobbies")
end

-- given.vehicles: { id, name, engine (its id in VehicleSpecs), long (a car or a bus), top (km/h, if the game lets it go less fast), build() -> its parts where they
--   belong, later(call) when they change, starts = { { name, to, ride, point, ... } }, paints = { { Name, paint } }, painted(), paint(number) }
-- given.state: see wait. given.go(vehicle, start) puts the player there, in free roam.
function MainMenu.start(given)
	options, vehicle = given, 1
	RaceClient = require(ReplicatedStorage:WaitForChild("RaceClient"))
	local Garage = require(ReplicatedStorage:WaitForChild("Garage"))
	local SpawnMap = require(ReplicatedStorage:WaitForChild("SpawnMap"))
	local garagePage, garageFrame = page("Garage")
	local mapPage, mapFrame = page("Map")
	garage = Garage.new(back, garageFrame, {
		next = function(n)
			vehicle = n
			if mode ~= "Race" then
				turn("Map", function() map.open(given.vehicles[n], mode) end)
			elseif given.vehicles[n].id == "Bus" then
				garage.say("NO BUSES IN RACES")
			else
				if RaceClient.room then RaceClient.lobby("vehicle", given.vehicles[n].id) end
				turn(RaceClient.room and "Room" or "Lobbies")
			end
		end,
		back = function() turn(RaceClient.room and "Room" or "Modes") end,
	})
	garage.stand = Garage.stand
	garage.fill(given.vehicles)
	for i, v in ipairs(given.vehicles) do if v.id == given.now then vehicle = i end end
	garage.picked = vehicle
	garagePage.fit, garagePage.step, garagePage.key = garage.fit, garage.step, garage.key
	garagePage.enter, garagePage.leave = function() garage.show(true, mode) end, function()
		garage.show(false)
		vehicle = garage.picked
	end
	map = SpawnMap.new(mapFrame, {
		go = function(start)
			if busy then return end
			if mode == "Race" then return turn("LobbyForm", function() lobby.route(start.ride.name) end) end
			local v = given.vehicles[vehicle]
			busy = true
			Look.sweep(top, function() MainMenu.loading(start.name) end)
			given.go(v, start)
			wait(given.state)
			busy = false
			given.riding = true
			scene.busy(false)
			MainMenu.close()
		end,
		back = function() turn(mode == "Race" and "LobbyForm" or "Garage") end,
	})
	lobby = require(ReplicatedStorage:WaitForChild("LobbyMenu")).new({
		page = page, turn = turn,
		vehicle = function() return given.vehicles[vehicle].id end,
		pickRoute = function()
			turn("Map", function()
				-- a vehicle of the rides: a bus has only its own lines
				for _, v in ipairs(given.vehicles) do if v.id ~= "Bus" then return map.open(v, "Race") end end
			end)
		end,
	})
	local booting, travelling = true, 0
	local function free() while busy do task.wait(0.05) end end
	RaceClient.onRoom(function(room)
		if booting or not open then return end
		free()
		mode = "Race"
		if room and current == "Room" then
			lobby.draw()
		elseif room and (current == "Lobbies" or current == "LobbyForm" and room.host ~= game:GetService("Players").LocalPlayer.UserId) then
			turn("Room")
		elseif room and current == "LobbyForm" and not lobby.editing() then
			turn("Room")
		elseif not room and (current == "Room" or current == "LobbyForm") then
			turn("Lobbies")
		end
	end)
	-- A race begins: the road there has to load
	RaceClient.onChange(function(state)
		if state ~= "loading" or booting or not open then return end
		free()
		if not open or not RaceClient.held() then return end
		busy = true
		Look.sweep(top, function() MainMenu.loading(RaceClient.course.from) end)
		wait(given.state)
		busy = false
		given.riding = true
		scene.busy(false)
		MainMenu.close()
	end)
	-- To another server and its failures
	RaceClient.onTravel(function(name, problem)
		free()
		travelling = travelling + 1
		if not name then
			hold(true)
			scene.busy(false)
			mode = "Race"
			lobby.say(problem)
			if current ~= "Lobbies" then turn(RaceClient.room and "Room" or "Lobbies") end
			lobby.say(problem)
			return
		end
		local mine = travelling
		MainMenu.loading(name)
		step.Text = "Taking you to another server"
		for i = 1, 400 do -- 40 seconds; the teleport ends this script
			task.wait(0.1)
			if travelling ~= mine then return end
			showPart(0.9 * (1 - 0.97 ^ i))
		end
		scene.busy(false)
		turn(RaceClient.room and "Room" or "Lobbies")
		lobby.say("That took too long. Try again.")
	end)
	mapPage.fit, mapPage.step, mapPage.key = map.fit, map.step, map.key

	local function hints()
		keys.Text = UserInputService.PreferredInput == Enum.PreferredInput.Touch and "" or "Arrow keys: move.   Enter: pick.   Backspace: back."
		fit(true)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(hints)
	hints()
	Graphics.onChange(function() rows[1].paint() end)
	Sounds.start()
	Sounds.onChange(function()
		rows[2].paint()
		rows[3].paint()
	end)
	task.spawn(function()
		MainMenu.loading()
		local read = false
		task.spawn(function()
			require(ReplicatedStorage:WaitForChild("RoadMap")).prepare()
			read = true
		end)
		wait(function()
			local far, text = given.state()
			if far >= 1 and not read then return 0.9, "Reading the map of the city" end
			return far, text
		end)
		booting = false
		given.riding = RaceClient.room ~= nil
		if RaceClient.active() then return MainMenu.close() end -- the race began meanwhile
		local notice -- from the race server that sent the player back
		pcall(function() notice = game:GetService("TeleportService"):GetLocalPlayerTeleportData().notice end)
		busy = true
		Look.sweep(top, function()
			busy = false
			if type(notice) == "string" then MainMenu.race() else MainMenu.show() end
			busy = true
		end)
		busy = false
		if type(notice) == "string" then lobby.say(notice) end
	end)
	return true
end

return MainMenu
