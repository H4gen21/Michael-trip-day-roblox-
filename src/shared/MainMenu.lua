-- The loading screen and the main menu. Play asks for a mode, then shows the garage (the vehicle and its colour), and then for
-- free roam the map to pick where to start, for a race the lobbies (LobbyMenu). Settings has the graphics and the sound.
-- Home, the modes, the settings and the credits lie over the real street, with the camera on the player's own vehicle.
-- BikeClient starts it and says what there is to pick; this only draws and asks.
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
local Gauges = require(ReplicatedStorage:WaitForChild("Gauges"))
local RideFeel = require(ReplicatedStorage:WaitForChild("RideFeel"))
local RaceClient -- read in start(): it needs the data of the map, and the loading screen has to come first
local MainMenu = {}

local TITLE = "MICHAEL'S DAY TRIP"
local GIVE_UP = 30 -- seconds: after this the loading screen no longer waits for the road
local MODELS = 120 -- and after this not for the vehicle and the avatar either
local NOTICE = 15 -- seconds to read that Roblox refuses the models; then it goes on by itself
local RACE = 10 -- seconds it waits for those before a race: the other riders wait too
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
front.ClipToDeviceSafeArea = false -- the white bar comes from the very edge, also beside a notch
local top = gui("MainMenuSweep", 102, Enum.ScreenInsets.None)
local root = Look.box(front, 0, 0, 0, 0)
root.Name = "Units"
local scaler = Instance.new("UIScale")
scaler.Parent = root
-- Ink over the street, so that the words can be read: from the left, and a little from below
local shades = Look.box(back, 0, 0, 0, 0)
shades.Name, shades.Size, shades.Visible = "Shades", UDim2.fromScale(1, 1), false
local sideShade, footShade = Look.shade(shades, 0, 0.92, 0), Look.shade(shades, 270, 0.6, 0)
footShade.Size, footShade.Position = UDim2.fromScale(1, 0.4), UDim2.fromScale(0, 0.6)

local pages, current, open, busy = {}, nil, false, false
local options, vehicle, mode, garage, map, lobby -- options: what BikeClient gave to start()
local function page(name)
	local f = Look.box(root, 0, 0, 0, 0)
	f.Name, f.Size, f.Visible = name, UDim2.fromScale(1, 1), false
	pages[name] = { frame = f }
	return pages[name], f
end

-- The view behind ---------------------------------------------------------------------------------------
-- The street a little blue, so that white and amber stand out, but the rider keeps their own colours
local tint = Instance.new("ColorCorrectionEffect")
tint.Name, tint.Enabled = "MenuTint", false
tint.TintColor, tint.Saturation, tint.Contrast, tint.Brightness = Color3.fromRGB(206, 218, 255), -0.2, 0.06, 0
local lamp = Instance.new("Part") -- lights the vehicle from the side of the camera, also at night
lamp.Name, lamp.Anchored, lamp.CanCollide, lamp.CanQuery, lamp.CanTouch, lamp.Transparency, lamp.Size = "MenuLamp", true, false, false, false, 1, Vector3.new(0.2, 0.2, 0.2)
local beam = Instance.new("SpotLight")
beam.Face, beam.Angle, beam.Brightness, beam.Color, beam.Shadows, beam.Parent = Enum.NormalId.Front, 60, 5, Color3.fromRGB(255, 236, 210), false, lamp
local was -- the field of view before the menu opened
local hidden = {} -- names over the street, which would lie behind the menu
local STREET = { Home = true, Modes = true, Settings = true, Credits = true, Lobbies = true, LobbyForm = true, Room = true }
local clock, reach = 0, nil
local unveil -- the ink that leaves
local seen = false -- whether the street shows behind the words; until the vehicle and its rider have loaded it is only ink
local function filming(on)
	local camera = workspace.CurrentCamera
	if on and not was then
		was = camera.FieldOfView
		tint.Parent = camera
	elseif not on and was then
		camera.FieldOfView, camera.CameraType = was, Enum.CameraType.Custom
		was, tint.Enabled, lamp.Parent = nil, false, nil
	end
end
local function names(shown)
	if shown then
		for g in pairs(hidden) do g.Enabled = true end
		hidden = {}
		return
	end
	for _, p in ipairs(workspace:GetChildren()) do
		local g = p:IsA("BasePart") and p:FindFirstChildOfClass("BillboardGui")
		if g and g.Enabled then
			g.Enabled, hidden[g] = false, true
		end
	end
end
-- Slowly from side to side in front of the vehicle, which stands in the right half of the screen
local function street(dt)
	local at, half, model = options.body()
	if not at then return nil end
	clock = clock + dt
	local w, h = back.AbsoluteSize.X, math.max(back.AbsoluteSize.Y, 1)
	local upright = w < h * 0.8
	local field = upright and 50 or 36
	local lens = math.tan(math.rad(field / 2))
	local yaw = math.atan2(-at.LookVector.X, -at.LookVector.Z) + math.rad(48 + math.sin(clock * 0.12) * 10)
	local away = (half * 1.05 + 1.6) / (lens * (upright and w / h * 0.92 or w / h * 0.46)) * 0.9
	local target = at.Position + Vector3.new(0, 0.3, 0)
	local way = Vector3.new(-math.sin(yaw), 0.14, -math.cos(yaw)).Unit
	local look = RaycastParams.new()
	look.FilterType = Enum.RaycastFilterType.Exclude
	look.FilterDescendantsInstances = { model, game:GetService("Players").LocalPlayer.Character }
	local hit = workspace:Raycast(target + Vector3.new(0, 1, 0), way * away, look)
	local free = hit and math.max(hit.Distance - 0.6, half + 1) or away
	reach = reach and reach + (free - reach) * math.min(dt * 3, 1) or free
	local view = CFrame.lookAt(target + Vector3.new(0, 1, 0) + way * reach, target)
	lamp.CFrame, beam.Range = CFrame.lookAt(view.Position + view.RightVector * half * 1.2 + Vector3.new(0, half * 0.8, 0), target), math.min(reach * 2.2, 60)
	local aside, down = upright and 0 or 0.25, upright and (current == "Home" and -0.08 or -0.2) or 0.04 -- parts of the screen from its middle
	return view * CFrame.new(-aside * 2 * lens * reach * w / h, down * 2 * lens * reach, 0), field
end
RunService:BindToRenderStep("MainMenuCamera", Enum.RenderPriority.Last.Value, function(dt)
	if not open or not was or not options then return end
	local at, field
	if current == "Garage" then at, field = garage.camera() elseif STREET[current] then at, field = street(dt) end
	if not at then return end
	local camera = workspace.CurrentCamera
	if camera.CameraType ~= Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Scriptable end
	camera.CFrame, camera.FieldOfView = at, field
end)

-- The vehicle and its rider ---------------------------------------------------------------------------
-- Everything in them that has to be fetched, a few at a time. Gives how much of it is there, from 0 to 1
local PICTURED = { MeshPart = true, SpecialMesh = true, Decal = true, Texture = true, SurfaceAppearance = true, Shirt = true, Pants = true, ShirtGraphic = true }
local fetched = setmetatable({}, { __mode = "k" })
local function fetch(thing)
	local f = fetched[thing]
	if not f then
		f = { list = {}, at = 0, done = 0, failed = 0 }
		fetched[thing] = f
		for _, d in ipairs(thing:GetDescendants()) do
			if PICTURED[d.ClassName] then table.insert(f.list, d) end
		end
		for _ = 1, 8 do
			task.spawn(function()
				while f.at < #f.list do
					f.at = f.at + 1
					local one = f.list[f.at]
					for try = 1, 2 do
						local fine = true
						pcall(function()
							ContentProvider:PreloadAsync({ one }, function(_, status) if status ~= Enum.AssetFetchStatus.Success then fine = false end end)
						end)
						if fine then break end
						if try == 1 then task.wait(0.5) else f.failed = f.failed + 1 end
					end
					f.done = f.done + 1
				end
			end)
		end
	end
	return #f.list > 0 and f.done / #f.list or 1, f.failed > #f.list * 0.3
end
local opened = os.clock()
local REFUSED = "Roblox is not giving the game its models"
-- How much of both is there, what is being loaded, and whether it is refused
local function models()
	local _, _, model = options.body()
	local part, clothes, refused = options.dressed()
	local looks = model and model:FindFirstChild("Looks")
	if not looks or part < 1 then return part * 0.5, refused and REFUSED or "Loading your vehicle", refused end
	local pictures, none = fetch(looks)
	if pictures >= 1 and none then return 0.5, REFUSED, true end
	if pictures < 1 then return 0.5 + pictures * 0.2, "Loading your vehicle" end
	local character = game:GetService("Players").LocalPlayer.Character
	if not character or not clothes then return 0.7, "Loading your avatar" end
	return 0.7 + fetch(character) * 0.3, "Loading your avatar"
end
-- Whether they can be shown: never a stand-in for the vehicle, and an avatar without its clothes only if those do not come
local function presentable()
	if not options or not options.body() then return false end
	local part, _, refused = models()
	if refused then return false end
	if seen and part >= 0.5 then return true end -- only another colour, or a new body after a fall
	return part >= 1 or part >= 0.7 and os.clock() - opened > MODELS
end

-- Loading -------------------------------------------------------------------------------------------
local loading, loadingFrame = page("Loading")
local loadWord = Look.text(loadingFrame, "", 16, Look.Mist, Look.Plain)
loadWord.Name = "Word"
local placeName = Look.text(loadingFrame, "", 44, Look.Paper, Look.Heavy)
local step = Look.text(loadingFrame, "", 16, Look.Mist, Look.Plain)
step.Name = "Step"
local percent = Look.text(loadingFrame, "0%", 16, Look.Paper, Look.Bold, Enum.TextXAlignment.Right)
percent.Name = "Percent"
local track = Look.box(loadingFrame, 0, 0, 100, 2, Look.Paper, 0.84)
local bar = Look.box(loadingFrame, 0, 0, 1, 2, Look.Amber)
bar.Name = "Bar"
local tip = Look.text(loadingFrame, "", 15, Look.Mist, Look.Plain)
tip.Name, tip.TextWrapped, tip.TextYAlignment = "Tip", true, Enum.TextYAlignment.Top
local skippable, skipped = false, false
local function skip() skipped = skippable end
local skipKeys = Look.keys(loadingFrame, { { "Enter", "Skip", skip, touch = true } })
skipKeys.row.Visible = false
local function offer(on)
	skippable, skipKeys.row.Visible = on, on
end
local shown = 0
local function showPart(part)
	shown = part
	percent.Text = string.format("%d%%", math.floor(part * 100 + 0.5))
	bar.Size = UDim2.fromOffset(track.Size.X.Offset * part, 2)
end
function loading.fit(w, h, _, upright, side)
	local wide = w - 2 * side
	Look.put(loadWord, side, h - 196, wide, 22)
	Look.put(placeName, side, h - 174, wide, 54)
	placeName.TextSize = upright and 34 or 44
	Look.put(step, side, h - 106, wide - 80, 22)
	Look.put(percent, side + wide - 80, h - 106, 80, 22)
	Look.put(track, side, h - 76, wide, 2)
	Look.put(bar, side, h - 76)
	Look.put(tip, side, h - 62, wide - 110, 58)
	skipKeys.fit(0, 0)
	local long = 0 -- at the right end
	for _, b in ipairs(skipKeys.row:GetChildren()) do
		if b:IsA("Frame") then
			long = math.max(long, b.Size.X.Offset)
			b.Size = UDim2.fromOffset(b.Size.X.Offset, 46) -- room for a thumb
		end
	end
	Look.put(skipKeys.row, side + wide - long, h - 62)
	showPart(shown)
end

-- A list of options. The one that is picked has a white bar behind it, which comes from the edge of the screen --------
local function list(frame, size, high)
	local this = { items = {}, at = 0, high = high }
	local bar = Look.strip(frame, 0, 0, 10, high, Look.Paper)
	bar.Name = "Picked"
	local function aim(quick)
		local item = this.items[this.at]
		bar.Visible = item ~= nil
		if not item then return end
		local goal = { Position = UDim2.fromOffset(-400, item.y), Size = UDim2.fromOffset(400 + this.x + item.label.TextBounds.X / math.max(scaler.Scale, 0.01) + 34, high) }
		if quick then bar.Position, bar.Size = goal.Position, goal.Size else Look.move(bar, 0.16, goal) end
	end
	function this.focus(n, quiet)
		if this.at == n or not this.items[n] then return end
		this.at = n
		for i, item in ipairs(this.items) do item.label.TextColor3 = i == n and Look.Ink or Look.Paper end
		aim(quiet)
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
	function this.add(words, press)
		local n = #this.items + 1
		local box = Instance.new("TextButton")
		box.Name, box.Text, box.AutoButtonColor, box.BackgroundTransparency, box.ZIndex = words, "", false, 1, 2
		box.Parent = frame
		local label = Look.text(box, words, size, Look.Paper, Look.Heavy)
		label.Name, label.Size = "Label", UDim2.fromScale(1, 1)
		label:GetPropertyChangedSignal("TextBounds"):Connect(function() if this.at == n then aim(true) end end)
		local item = { words = words, press = press, box = box, label = label, y = 0 }
		box.MouseEnter:Connect(function() if not busy then this.focus(n) end end)
		box.Activated:Connect(function()
			if busy then return end
			this.focus(n, true)
			press(item)
		end)
		this.items[n] = item
		return item
	end
	-- From x on, with the last one ending at the height foot
	function this.fit(x, foot, wide)
		this.x = x
		local count = 0
		for _, item in ipairs(this.items) do if item.box.Visible then count = count + 1 end end
		local y = foot - count * high
		for _, item in ipairs(this.items) do
			if item.box.Visible then
				item.y = y
				Look.put(item.box, x, y, wide, high)
				y = y + high
			end
		end
		aim(true)
		return foot - count * high
	end
	function this.go()
		local item = this.items[this.at]
		if item then item.press(item) end
	end
	return this
end

local show
-- To another screen. Over the same street the words only slide in; to another place the screen is covered for a moment.
local function turn(name, before, sound)
	if busy then return end
	busy = true
	if sound then Sounds.play(sound) end
	if STREET[name] and STREET[current] then
		if before then before() end
		show(name)
		local f = pages[name].frame
		f.Position = UDim2.fromOffset(-28, 0)
		Look.move(f, 0.22, { Position = UDim2.new() })
	else
		Look.sweep(top, function()
			if before then before() end
			show(name)
		end)
	end
	busy = false
end

-- Home ------------------------------------------------------------------------------------------------
local home, homeFrame = page("Home")
local title = Look.text(homeFrame, TITLE, 30, Look.Paper, Look.Heavy)
title.Name = "Title"
local dash = Look.box(homeFrame, 0, 0, 44, 3, Look.Amber)
local about = Look.text(homeFrame, "", 17, Look.Paper, Look.Plain)
about.Name = "About"
local coming = Look.text(homeFrame, "", 15, Look.Mist, Look.Plain, Enum.TextXAlignment.Right) -- while the vehicle still loads
coming.Name = "Coming"
local choices = list(homeFrame, 42, 50)
local homeKeys = Look.keys(homeFrame, { { "Enter", "Select", function() choices.go() end, sound = false }, { "Arrows", "Move" } })
local resume
local ABOUT = {
	Continue = "Back to where you were riding",
	Play = "Free roam or a race",
	Settings = "Graphics and sound",
	Credits = "Maps, sounds and models in this game",
}
choices.changed = function(item) about.Text = ABOUT[item.words] end
function home.fit(w, h, _, upright, side)
	Look.put(title, side, upright and 40 or 12, 400, 38)
	Look.put(dash, side, (upright and 40 or 12) + 42)
	choices.fit(side, h - 104, 300)
	Look.put(about, side, h - 92, math.min(w - 2 * side, 420), 24)
	homeKeys.fit(side, h - 42)
	coming.TextXAlignment = upright and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right
	Look.put(coming, upright and side or w - side - 260, upright and 92 or h - 42, upright and w - 2 * side or 260, 30)
end
function home.enter()
	resume.box.Visible = options.riding == true
	local last = choices.at
	choices.at = 0
	choices.focus(last > (options.riding and 0 or 1) and last or options.riding and 1 or 2, true)
end
function home.key(way)
	if way == "up" then choices.step(-1) elseif way == "down" then choices.step(1) elseif way == "go" then choices.go() end
end

-- The two modes -----------------------------------------------------------------------------------------
local modes, modesFrame = page("Modes")
local modesHeader = Look.header(modesFrame, nil, "Play")
local MODES = {
	{ id = "FreeRoam", words = "Free roam", more = "Start anywhere on the map and ride where you like." },
	{ id = "Race", words = "Race", more = "Short and long routes. Join a lobby or create your own." },
}
local tiles, lit = {}, 0
local function light(n, quiet)
	if lit == n then return end
	lit = n
	if not quiet then Sounds.play("hover") end
	for i, t in ipairs(tiles) do t.mark(i == n) end
end
local function pickMode(n)
	mode = MODES[n].id
	turn("Garage", nil, "pick")
end
for i, m in ipairs(MODES) do
	local f = Look.box(modesFrame, 0, 0, 1, 1, Look.Ink, 0.2)
	f.Name, f.ClipsDescendants = m.words, true
	local art = Look.box(f, 0, 0, 0, 0) -- the map of the game, or one of its routes
	art.Name, art.Size, art.ClipsDescendants = "Art", UDim2.new(1, 0, 1, -84), true
	local words, more = Look.text(f, m.words, 28, Look.Paper, Look.Heavy), Look.text(f, m.more, 15, Look.Mist, Look.Plain)
	more.TextWrapped, more.TextYAlignment = true, Enum.TextYAlignment.Top
	local edge = Look.edge(f, 2)
	local button = Instance.new("TextButton")
	button.Name, button.Text, button.BackgroundTransparency, button.AutoButtonColor, button.Size, button.ZIndex = "Button", "", 1, false, UDim2.fromScale(1, 1), 20
	button.Parent = f
	button.MouseEnter:Connect(function() if not busy then light(i) end end)
	button.Activated:Connect(function() pickMode(i) end)
	local t = { art = art }
	function t.fit(x, y, w, h)
		Look.put(f, x, y, w, h)
		Look.put(words, 18, h - 78, w - 36, 34)
		Look.put(more, 18, h - 42, w - 36, 36)
		if t.draw then t.draw(w, h - 84) end
	end
	function t.mark(on)
		edge.Color, edge.Transparency, edge.Thickness = Look.Paper, on and 0 or 0.8, on and 2 or 1
		Look.move(f, 0.15, { BackgroundTransparency = on and 0.06 or 0.35 })
		more.TextColor3 = on and Look.Paper or Look.Mist
	end
	tiles[i] = t
end
local modesKeys = Look.keys(modesFrame, {
	{ "Enter", "Select", function() pickMode(lit) end, sound = false },
	{ "Backspace", "Back", function() turn("Home") end, touch = true, sound = "back" },
})
function modes.fit(w, h, _, upright, side)
	modesHeader.fit(side, 12)
	if upright then
		local each = math.min((h - 130) / 2, 230)
		for i, t in ipairs(tiles) do t.fit(side, h - 60 - (3 - i) * (each + 12), w - 2 * side, each) end
	else
		local wide, high = math.min((w - 2 * side - 16) / 2, 340), math.min(h - 120, 250)
		for i, t in ipairs(tiles) do t.fit(side + (i - 1) * (wide + 16), h - 64 - high, wide, high) end
	end
	modesKeys.fit(side, h - 42)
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
local settingsHeader = Look.header(settingsFrame, nil, "Settings")
local form = Look.form(settingsFrame)
form.add("Graphics", { "Low", "High" }, function() return table.find(Graphics.Levels, Graphics.get()) end, function(n) Graphics.set(Graphics.Levels[n]) end)
form.add("Speed and revs", { "Hide", "Show" }, function() return Gauges.shown() and 2 or 1 end, function(n) Gauges.set(n == 2) end)
form.add("Camera kick", { "Off", "Soft", "Full" }, function() return math.floor(RideFeel.strength() * 2 + 1.5) end, function(n) RideFeel.set(n - 1) end)
form.add("Sound", { "Off", "On" }, function() return Sounds.muted() and 1 or 2 end, function(n) Sounds.set(Sounds.loudness(), n == 1) end)
form.slide("Volume", function() return Sounds.muted() and 0 or Sounds.loudness() end, function(n) Sounds.set(n, n == 0) end)
local settingsNote = Look.text(settingsFrame, "Low runs smoother on a weak PC or phone. The volume is only that of this game.", 15, Look.Mist, Look.Plain)
settingsNote.TextWrapped, settingsNote.TextYAlignment = true, Enum.TextYAlignment.Top
local settingsKeys = Look.keys(settingsFrame, {
	{ "Backspace", "Back", function() turn("Home") end, touch = true, sound = "back" },
	{ "Arrows", "Move and change" },
})
function settings.fit(w, h, _, _, side)
	settingsHeader.fit(side, 12)
	local wide = math.min(w - 2 * side, 440)
	local y = form.fit(side, math.max(h - 120 - #form.rows * Look.ROW, 50), wide)
	Look.put(settingsNote, side + 12, y + 12, wide - 24, 40)
	settingsKeys.fit(side, h - 42)
end
function settings.enter() form.at(1) end
function settings.key(way)
	if way == "back" then turn("Home", nil, "back") else form.key(way) end
end

-- Credits -------------------------------------------------------------------------------------------------
local credits, creditsFrame = page("Credits")
local creditsHeader = Look.header(creditsFrame, nil, "Credits")
local sheet = Instance.new("ScrollingFrame")
sheet.Name, sheet.BackgroundTransparency, sheet.BorderSizePixel = "Text", 1, 0
sheet.ScrollBarThickness, sheet.ScrollBarImageColor3, sheet.Parent = 2, Look.Paper, creditsFrame
sheet.ScrollingDirection, sheet.AutomaticCanvasSize, sheet.CanvasSize = Enum.ScrollingDirection.Y, Enum.AutomaticSize.None, UDim2.new()
local sheetText = Look.text(sheet, "", 16, Look.Paper, Look.Plain)
sheetText.TextWrapped, sheetText.TextYAlignment, sheetText.TextTruncate, sheetText.LineHeight = true, Enum.TextYAlignment.Top, Enum.TextTruncate.None, 1.15
local creditsKeys = Look.keys(creditsFrame, {
	{ "Backspace", "Back", function() turn("Home") end, touch = true, sound = "back" },
	{ "Arrows", "Scroll" },
})
local function fitText()
	local unit = math.max(scaler.Scale, 0.01)
	local high = sheetText.TextBounds.Y / unit + 30
	sheetText.Size = UDim2.fromOffset(sheetText.Size.X.Offset, math.max(high, 100))
	sheet.CanvasSize = UDim2.fromOffset(0, high + 20)
end
function credits.fit(w, h, _, _, side)
	creditsHeader.fit(side, 12)
	local wide = math.min(w - 2 * side, 520)
	Look.put(sheet, side, 56, wide, h - 116)
	sheetText.Position, sheetText.Size = UDim2.fromOffset(0, 0), UDim2.fromOffset(wide - 20, 5000)
	task.defer(fitText)
	creditsKeys.fit(side, h - 42)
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
resume = choices.add("Continue", function() MainMenu.close() end)
choices.add("Play", function() turn(RaceClient.room and "Room" or "Modes", nil, "pick") end)
choices.add("Settings", function() turn("Settings", nil, "pick") end)
choices.add("Credits", function() turn("Credits", nil, "pick") end)

-- Around them all -----------------------------------------------------------------------------------------
local SHADE = { Home = 0.62, Modes = 0.8, Settings = 0.75, Credits = 0.95, Lobbies = 1, LobbyForm = 1, Room = 1.35 } -- how far the ink reaches from the left
local lastFit
local function fit(force)
	local w, h, unit, upright, side = Look.units()
	local key = table.concat({ w, h, unit, back.AbsoluteSize.X, back.AbsoluteSize.Y }, " ")
	if not force and key == lastFit then return end
	lastFit = key
	root.Size, scaler.Scale = UDim2.fromOffset(w, h), unit
	sideShade.Size = UDim2.fromScale(upright and 1.3 or SHADE[current] or 0.6, 1)
	footShade.Size, footShade.Position = UDim2.fromScale(1, upright and 0.75 or 0.4), UDim2.fromScale(0, upright and 0.25 or 0.6)
	-- On an upright screen the words lie over the vehicle itself
	if STREET[current] and seen then cover.BackgroundTransparency = upright and current ~= "Home" and 0.35 or 1 end
	if current and pages[current].fit then pages[current].fit(w, h, unit, upright, side) end
end
function show(name)
	for other, p in pairs(pages) do
		p.frame.Visible = other == name
		if p.leave and other == current and other ~= name then p.leave() end
	end
	pages[name].frame.Position = UDim2.new()
	current = name
	local behind = STREET[name] == true
	seen = behind and presentable()
	shades.Visible, tint.Enabled, lamp.Parent = behind, behind, seen and workspace or nil
	if unveil then unveil:Cancel() end
	cover.BackgroundColor3 = name == "Map" and Color3.fromRGB(13, 15, 22) or Look.Ink
	cover.BackgroundTransparency = (seen or name == "Garage") and 1 or 0
	filming(name ~= "Loading" and name ~= "Map")
	names(not behind)
	coming.Visible = behind and not seen
	reach = nil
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
	if open and current == "Loading" and skippable and KEYS[input.KeyCode.Name] == "go" then return skip() end
	if not open or busy or not current or UserInputService:GetFocusedTextBox() then return end
	local way = KEYS[input.KeyCode.Name]
	if way and pages[current].key then pages[current].key(way) end
end)
local looked = 0
RunService.RenderStepped:Connect(function(dt)
	if open and current and pages[current].step then pages[current].step(dt) end
	-- The street comes in as soon as the vehicle and the avatar are there, and goes when another one has to load
	if open and options and STREET[current] and os.clock() - looked > 0.1 then
		looked = os.clock()
		if presentable() ~= seen then
			seen = not seen
			coming.Visible, lamp.Parent = not seen, seen and workspace or nil
			local _, _, _, upright = Look.units()
			unveil = Look.move(cover, seen and 0.5 or 0.1, { BackgroundTransparency = seen and (upright and current ~= "Home" and 0.35 or 1) or 0 })
		end
		if not seen then
			local part, text, refused = models()
			coming.Text = refused and text or string.format("%s  %d%%", text, math.floor(part * 100))
		end
	end
end)
local function hold(on)
	if on == open then return end
	open = on
	back.Enabled, front.Enabled, top.Enabled = on, on, on
	Hud.cover(on, { back, front, top })
	GuiService.TouchControlsEnabled = not on
	if on then
		game:GetService("ProximityPromptService").Enabled = false -- BikeClient brings them back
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
		filming(false)
		names(true)
	end)
	task.wait(0.34) -- the ink leaves over the game
	hold(false)
	busy = false
end

-- The first thing on the screen, before the game's data is read
function MainMenu.loading(place)
	hold(true)
	show("Loading")
	loadWord.Text, placeName.Text = place and "On the way to" or "Loading", place or TITLE
	step.Text = "Loading the map"
	showPart(0)
	offer(false)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	tip.Text = touch and "Menu, at the top right, brings you back to the road and to this menu."
		or string.format("W A S D rides, %s honks, %s changes the view, %s brings you back to the road, %s opens the menu.", Keys.label("Horn"), Keys.label("View"), Keys.label("Road"), Keys.label("Menu"))
end
-- Until state() says 1 and the vehicle and the avatar are there. state gives how far it is, from 0 to 1, and what is being loaded.
-- early: Skip works at once, else only when the road is there. most: seconds for the vehicle and the avatar
local function wait(state, early, most)
	local began, since, told = os.clock(), nil, false
	skipped = false
	while os.clock() - began < GIVE_UP or since do
		local far, text = state()
		if far < 1 then since = nil else since = since or os.clock() end
		local part, what, refused = models()
		if refused and far >= 1 and not told then
			told = os.clock()
			tip.Text = "Studio may be signed out, or Roblox has a problem. You can go on without them: vehicles then look simple, and the game keeps trying."
		end
		if far >= 1 and part < 1 then text = what end
		if text then step.Text = text end
		offer(early or far >= 1)
		-- the last part is for the street around, and for the pictures that are still on their way
		local there = since and os.clock() - since or 0
		local queue = ContentProvider.RequestQueueSize
		local goal = (far < 1 and far * 0.85 or 0.85 + 0.15 * math.min(there / SETTLE, queue > 10 and 0.8 or 1)) * 0.5 + part * 0.5
		showPart(math.max(shown, shown + (goal - shown) * 0.35))
		if skipped then return offer(false) end
		if since and there >= SETTLE and (part >= 1 and (queue <= 10 or there >= PICTURES) or there >= (most or MODELS) or told and os.clock() - told > NOTICE) then
			offer(false)
			showPart(1)
			task.wait(0.15)
			return
		end
		task.wait(0.05)
	end
	offer(false)
	warn("The loading screen gave up waiting: " .. step.Text)
end
function MainMenu.show()
	if busy then return end
	hold(true)
	choices.at = 0 -- Continue comes first during a ride
	show(RaceClient.room and "Room" or "Home")
end
-- To the lobbies, or the one the player is in
function MainMenu.race()
	if busy then return end
	mode = "Race"
	hold(true)
	show(RaceClient.room and "Room" or "Lobbies")
end

-- given.vehicles: { id, name, kind (in words), engine (its id in VehicleSpecs), long (a car or a bus), top (km/h, if the game lets it go less fast), build() -> its parts where they
--   belong, later(call) when they change, starts = { { name, to, ride, point, ... } }, paints = { { Name, paint } }, painted(), paint(number) }
-- given.body(): where the vehicle of the player stands, half its length, and its model; nil when there is none
-- given.dressed(): how much of its detailed model the vehicle has, from 0 to 1, whether the avatar has its clothes, and whether
--   Roblox refuses the model
-- given.wear(vehicle) puts the player on it where they are.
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
				garage.say("No buses in races")
			else
				if not RaceClient.active() then given.wear(given.vehicles[n]) end -- it stands behind the lobbies
				if RaceClient.room then RaceClient.lobby("vehicle", given.vehicles[n].id) end
				turn(RaceClient.room and "Room" or "Lobbies")
			end
		end,
		back = function() turn(RaceClient.room and "Room" or "Modes") end,
	})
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
		wait(given.state, false, RACE)
		busy = false
		given.riding = true
		MainMenu.close()
	end)
	-- To another server and its failures
	RaceClient.onTravel(function(name, problem)
		free()
		travelling = travelling + 1
		if not name then
			hold(true)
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
		turn(RaceClient.room and "Room" or "Lobbies")
		lobby.say("That took too long. Try again.")
	end)
	mapPage.fit, mapPage.step, mapPage.key = map.fit, map.step, map.key

	-- The pictures on the two modes: the roads of the whole map, and one route
	local RoadMap = require(ReplicatedStorage:WaitForChild("RoadMap"))
	for i, t in ipairs(tiles) do
		local view = RoadMap.view(t.art, 260, false, { road = Color3.fromRGB(52, 60, 82), big = Color3.fromRGB(70, 80, 108), ride = i == 2 and Look.Amber or Color3.fromRGB(150, 164, 200), thin = true })
		local ride = given.vehicles[1].starts[1].ride
		local x, u, z, v = math.huge, -math.huge, math.huge, -math.huge
		for _, p in ipairs(ride.points) do x, u, z, v = math.min(x, p.x), math.max(u, p.x), math.min(z, p.z), math.max(v, p.z) end
		local last = ride.points[#ride.points]
		local drawn
		function t.draw(w, h)
			if drawn == w * 10000 + h then return end
			drawn = w * 10000 + h
			view.width, view.height = w, h
			local scale = math.max((u - x) / (w - 50), (v - z) / (h - 30)) * (i == 1 and 0.55 or 1)
			view.draw((x + u) / 2, (z + v) / 2, scale, ride, i == 2 and { { "", ride.points[1].x, ride.points[1].z, Look.Paper }, { "", last.x, last.z, Look.Amber } } or {})
			view.point({ 1e9, 1e9, 0 }, 0, 0, 1)
		end
	end
	local function hints()
		fit(true)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(hints)
	hints()
	Graphics.onChange(function() form.rows[1].paint() end)
	Sounds.start()
	Sounds.onChange(function()
		form.rows[2].paint()
		form.rows[3].paint()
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
		end, true)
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
