-- The loading screen and the main menu: which vehicle and its colour, where to start, and Low or High graphics.
-- BikeClient starts it and says what there is to pick; this only draws and asks. Both cover the whole screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Graphics = require(ReplicatedStorage:WaitForChild("Graphics"))
local MainMenu = {}

local DARK, ACCENT, TILE = Color3.fromRGB(20, 24, 30), Color3.fromRGB(40, 110, 190), Color3.fromRGB(60, 66, 76)
local TITLE = "Commute game"
local GIVE_UP = 30 -- seconds: after this the loading screen goes away whatever is still missing
local SETTLE = 1 -- seconds the road has to be there, in which the street is drawn
local GAP = 8

local back = Hud.gui("MainMenuBack") -- under Roblox's own buttons as well
back.ScreenInsets, back.DisplayOrder, back.Enabled = Enum.ScreenInsets.None, 100, false
local cover = Instance.new("TextButton") -- a button, so that no tap reaches the game behind it
cover.Name, cover.Text, cover.AutoButtonColor, cover.Modal = "Cover", "", false, true
cover.Size, cover.BackgroundColor3, cover.BorderSizePixel = UDim2.new(1, 0, 1, 0), DARK, 0
cover.Parent = back
local front = Hud.gui("MainMenu")
front.DisplayOrder, front.Enabled = 101, false

local function label(parent, text, size, colour)
	local l = Hud.text("TextLabel", parent, UDim2.new(1, 0, 0, size + 8), size)
	l.BackgroundTransparency, l.Text, l.TextXAlignment = 1, text, Enum.TextXAlignment.Left
	if colour then l.TextColor3 = colour end
	return l
end
local function put(object, x, y, w, h)
	object.Position, object.Size = UDim2.new(0, x, 0, y), UDim2.new(0, w, 0, h)
end
local GREY = Color3.fromRGB(170, 178, 190)

-- Loading -------------------------------------------------------------------------------------------
local loading = Instance.new("Frame")
loading.Name, loading.BackgroundTransparency, loading.Visible = "Loading", 1, false
loading.AnchorPoint, loading.Position, loading.Size = Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.5, 0), UDim2.new(1, -48, 0, 150)
local limit = Instance.new("UISizeConstraint")
limit.MaxSize = Vector2.new(420, 150)
limit.Parent = loading
label(loading, TITLE, 30)
local step = label(loading, "", 15)
step.Name, step.Position = "Step", UDim2.new(0, 0, 0, 48)
local track = Instance.new("Frame")
track.Position, track.Size = UDim2.new(0, 0, 0, 78), UDim2.new(1, 0, 0, 8)
track.BackgroundColor3, track.BorderSizePixel = TILE, 0
Hud.round(track, 4)
track.Parent = loading
local bar = Instance.new("Frame")
bar.Name, bar.Size, bar.BackgroundColor3, bar.BorderSizePixel = "Bar", UDim2.new(0, 0, 1, 0), ACCENT, 0
Hud.round(bar, 4)
bar.Parent = track
local tip = label(loading, "", 13, GREY)
tip.Position, tip.Size = UDim2.new(0, 0, 0, 96), UDim2.new(1, 0, 0, 40)
loading.Parent = front

-- Menu ----------------------------------------------------------------------------------------------
local menu = Instance.new("Frame")
menu.Name, menu.BackgroundTransparency, menu.Visible = "Menu", 1, false
menu.Size = UDim2.new(1, 0, 1, 0)
menu.Parent = front
local title = label(menu, TITLE, 26)
local vehicleTitle, startTitle, graphicsTitle = label(menu, "Vehicle", 14, GREY), label(menu, "Where to start", 14, GREY), label(menu, "Graphics", 14, GREY)
local shelf = Instance.new("ScrollingFrame") -- the vehicles side by side; more of them than fit are found by scrolling
shelf.Name, shelf.BackgroundTransparency, shelf.BorderSizePixel, shelf.ScrollBarThickness = "Vehicles", 1, 0, 4
shelf.ScrollingDirection, shelf.Parent = Enum.ScrollingDirection.X, menu
local list = Instance.new("ScrollingFrame")
list.Name, list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness = "Starts", 1, 0, 6
list.AutomaticCanvasSize, list.CanvasSize = Enum.AutomaticSize.Y, UDim2.new(0, 0, 0, 0)
local layout = Instance.new("UIListLayout")
layout.SortOrder, layout.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 4)
layout.Parent = list
list.Parent = menu
local play = Hud.text("TextButton", menu, UDim2.new(0, 100, 0, 48), 18)
play.Name, play.Text, play.BackgroundColor3, play.BackgroundTransparency = "Play", "Play", Color3.fromRGB(38, 140, 80), 0

local close = Hud.text("TextButton", menu, UDim2.new(0, 72, 0, 32), 13) -- only when there is a ride to go back to
close.Name, close.Text, close.BackgroundColor3, close.Visible = "Close", "Close", TILE, false

local levels = {}
for i, level in ipairs(Graphics.Levels) do
	local b = Hud.text("TextButton", menu, UDim2.new(0, 80, 0, 36), 14)
	b.Name, b.Text, b.BackgroundTransparency = level, level, 0
	b.Activated:Connect(function() Graphics.set(level) end)
	levels[i] = b
end

local colourName = label(menu, "", 13, GREY)
colourName.Name, colourName.TextWrapped, colourName.TextTruncate = "Colour", false, Enum.TextTruncate.AtEnd

local options -- what BikeClient gave to start()
local tiles, rows, dabs = {}, {}, {} -- dabs: the round buttons with the colours
local vehicle, place = 1, {} -- the numbers of what is picked; place: one for each vehicle
local function paint()
	for i, tile in ipairs(tiles) do tile.BackgroundColor3 = i == vehicle and ACCENT or TILE end
	for i, row in ipairs(rows) do row.BackgroundColor3 = i == place[vehicle] and ACCENT or TILE end
	local v = options.vehicles[vehicle]
	local number = #v.paints > 0 and v.painted()
	for i, dab in ipairs(dabs) do dab.Edge.Transparency = i == number and 0 or 1 end
	colourName.Text = number and v.paints[number].Name or ""
end
local arrange
local function pickVehicle(i)
	vehicle = i
	place[i] = place[i] or 1
	for _, row in ipairs(rows) do row:Destroy() end
	rows = {}
	for _, dab in ipairs(dabs) do dab:Destroy() end
	dabs = {}
	for k, p in ipairs(options.vehicles[i].paints) do
		local dab = Hud.text("TextButton", menu, UDim2.new(0, 32, 0, 32), 14)
		dab.Name, dab.Text, dab.BackgroundTransparency = "Colour " .. p.Name, "", 0
		dab.BackgroundColor3 = Color3.fromRGB(p.paint[1], p.paint[2], p.paint[3])
		Hud.round(dab, 16)
		local edge = Instance.new("UIStroke")
		edge.Name, edge.Thickness, edge.Color, edge.ApplyStrokeMode = "Edge", 3, Color3.new(1, 1, 1), Enum.ApplyStrokeMode.Border
		edge.Parent = dab
		dab.Activated:Connect(function()
			options.vehicles[i].paint(k)
			paint()
		end)
		dabs[k] = dab
	end
	for k, start in ipairs(options.vehicles[i].starts) do
		local row = Hud.text("TextButton", list, UDim2.new(1, -10, 0, 44), 14)
		row.Name, row.Text, row.LayoutOrder, row.BackgroundTransparency = "Start", "", k, 0
		local name = label(row, start.name, 14)
		name.Position, name.Size = UDim2.new(0, 10, 0, 3), UDim2.new(1, -20, 0, 20)
		local to = label(row, start.to, 12, Color3.fromRGB(205, 212, 222))
		to.Position, to.Size, to.Font = UDim2.new(0, 10, 0, 22), UDim2.new(1, -20, 0, 18), Enum.Font.Gotham
		for _, l in ipairs({ name, to }) do l.TextWrapped, l.TextTruncate = false, Enum.TextTruncate.AtEnd end
		row.Activated:Connect(function()
			place[vehicle] = k
			paint()
		end)
		rows[k] = row
	end
	list.CanvasPosition = Vector2.new(0, 0)
	paint()
	arrange()
end

-- Two columns on a wide screen, one on an upright phone
function arrange()
	if not options then return end
	local sw, sh = Hud.size()
	local w, h = math.min(sw - 32, 820), math.min(sh - 16, 520)
	local upright = sw < 560
	if upright then h = sh - 16 end
	local x, y = math.floor((sw - w) / 2), math.floor((sh - h) / 2)
	local left = upright and w or math.floor((w - 16) * 0.5)
	put(title, x, y, w - 80, 34)
	put(close, x + w - 72, y, 72, 32)
	local top, bottom = y + 40, y + h
	put(vehicleTitle, x, top, left, 20)
	-- From the bottom up: Play, then the graphics, which share a line where the screen is low
	put(play, x, bottom - 48, left, 48)
	local low = h < 380
	local buttons = bottom - 48 - GAP - 36
	put(graphicsTitle, x, low and buttons + 8 or buttons - 22, low and 76 or left, 20)
	local from = low and 76 or 0
	local each = math.floor((left - from - GAP * (#levels - 1)) / #levels)
	for i, b in ipairs(levels) do put(b, x + from + (i - 1) * (each + GAP), buttons, each, 36) end
	local free = (low and buttons or buttons - 22) - GAP
	local dab = 32 -- the colours go in a line under the vehicles
	local tall = upright and math.min(130, math.floor((free - top) * 0.35)) or math.min(free - top - 22 - dab - GAP, 230)
	local wide = math.max(math.floor((left - GAP * (#tiles - 1)) / #tiles), 104)
	tall = math.min(tall, math.floor(wide * 1.1) + 26) -- a narrower one cuts the vehicle off
	put(shelf, x, top + 22, left, tall + 6)
	shelf.CanvasSize = UDim2.new(0, #tiles * (wide + GAP) - GAP, 0, 0)
	for i, tile in ipairs(tiles) do put(tile, (i - 1) * (wide + GAP), 0, wide, tall) end
	local under = top + 22 + tall + GAP
	local apart = math.min(dab + GAP, math.floor(left / math.max(#dabs, 1)))
	for i, d in ipairs(dabs) do put(d, x + 2 + (i - 1) * apart, under, dab, dab) end
	put(colourName, x + #dabs * apart + 6, under, math.max(left - #dabs * apart - 6, 0), dab)
	if upright then
		local at = under + (#dabs > 0 and dab + GAP or 0)
		put(startTitle, x, at, w, 20)
		put(list, x, at + 22, w, free - at - 22)
	else
		put(startTitle, x + left + 16, top, w - left - 16, 20)
		put(list, x + left + 16, top + 22, w - left - 16, bottom - top - 22)
	end
end

-- While one of the two is open, keys and the touch stick do nothing in the game
local open = false
local function hold(on)
	if on == open then return end
	open = on
	back.Enabled, front.Enabled = on, on
	Hud.cover(on, { back, front })
	GuiService.TouchControlsEnabled = not on
	if on then
		ContextActionService:BindActionAtPriority("MainMenu", function() return Enum.ContextActionResult.Sink end, false, 10000, Enum.UserInputType.Keyboard)
	else
		ContextActionService:UnbindAction("MainMenu")
	end
end
function MainMenu.isOpen() return open end
close.Activated:Connect(function() hold(false) end)

-- The first thing on the screen, before the game's data is read
function MainMenu.loading(text)
	hold(true)
	menu.Visible, loading.Visible, cover.BackgroundTransparency = false, true, 0
	step.Text, bar.Size = text or "Loading the map", UDim2.new(0, 0, 1, 0)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	tip.Text = touch and "Menu, at the top right, brings you back to the road and to this menu."
		or "W A S D rides, H honks, V changes the view, R brings you back to the road, M opens the menu."
end
-- Until state() says 1. It gives how far it is, from 0 to 1, and what is being loaded.
local function wait(state)
	local began, since, shown = os.clock(), nil, 0
	while os.clock() - began < GIVE_UP do
		local far, text = state()
		if far < 1 then since = nil else since = since or os.clock() end
		if text then step.Text = text end
		-- the last tenth is for the street around
		shown = math.max(shown, far < 1 and far * 0.9 or 0.9 + 0.1 * math.min((os.clock() - since) / SETTLE, 1))
		bar.Size = UDim2.new(shown, 0, 1, 0)
		if since and os.clock() - since >= SETTLE then return end
		task.wait(0.1)
	end
	warn("The loading screen gave up waiting: " .. step.Text)
end
function MainMenu.show()
	hold(true)
	loading.Visible, menu.Visible, cover.BackgroundTransparency = false, true, 0.15
	arrange()
end
-- given.vehicles: { draw(parent), starts = { { name, to, ... } }, paints = { { Name, paint } }, painted(), paint(number) }; given.state: see wait;
-- given.go(vehicle, start) puts the player there. False if this map has no menu.
function MainMenu.start(given)
	options = given
	for i, v in ipairs(given.vehicles) do
		local tile = Hud.text("TextButton", shelf, UDim2.new(0, 100, 0, 100), 14)
		tile.Name, tile.Text, tile.BackgroundTransparency = "Vehicle", "", 0
		v.draw(tile)
		tile.Activated:Connect(function() pickVehicle(i) end)
		tiles[i] = tile
	end
	pickVehicle(1)
	Hud.onScreen(arrange)
	Graphics.onChange(function(level)
		for _, b in ipairs(levels) do b.BackgroundColor3 = b.Name == level and ACCENT or TILE end
	end)
	play.Activated:Connect(function()
		if not menu.Visible then return end
		local v = given.vehicles[vehicle]
		local start = v.starts[place[vehicle]]
		MainMenu.loading("Going to " .. start.name)
		given.go(v, start)
		wait(given.state)
		hold(false)
		close.Visible = true
	end)
	task.spawn(function()
		MainMenu.loading()
		wait(given.state)
		MainMenu.show()
	end)
	return true
end

return MainMenu
