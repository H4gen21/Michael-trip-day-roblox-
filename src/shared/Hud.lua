-- The one screen layout for the bike, the trains and the buses, so that they never cover each other or the road.
-- Everything lives in the strip along the top where Roblox has its own buttons: a small status on the right and one
-- Menu button. The lower half of the screen stays free for the view and for Roblox's touch stick and jump button.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TextService = game:GetService("TextService")
local Keys = require(game:GetService("ReplicatedStorage"):WaitForChild("Keys"))
local Hud = {}

-- The same colours and narrow letters as in the main menu (MenuLook)
local DARK, LIGHT, ACCENT = Color3.fromRGB(8, 10, 16), Color3.fromRGB(244, 245, 248), Color3.fromRGB(255, 183, 27)
local MIST = Color3.fromRGB(160, 166, 184)
local LETTERS = Font.fromEnum(Enum.Font.RobotoCondensed)
local BOLD = Font.new(LETTERS.Family, Enum.FontWeight.Bold)
local ROW = 36 -- height of a button, large enough for a thumb
local MENU_WIDTH = 240

local guis, covered = {}, false
function Hud.gui(name)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.Enabled = not covered
	guis[#guis + 1] = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end
-- Hides everything but these, while the loading screen or the main menu covers the game
function Hud.cover(on, but)
	covered = on
	for _, g in ipairs(guis) do
		if not table.find(but, g) and g.Name ~= "ScreenSize" then g.Enabled = not on end
	end
end
function Hud.round(object, radius)
	local corner = object:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 0)
	corner.Parent = object
end
function Hud.text(class, parent, size, textSize)
	local l = Instance.new(class)
	l.Size = size
	l.BackgroundColor3, l.BackgroundTransparency, l.BorderSizePixel = DARK, 0.25, 0
	l.TextColor3, l.FontFace, l.TextSize, l.TextWrapped = LIGHT, BOLD, math.floor(textSize * 1.2 + 0.5), true -- narrow letters need a little more height
	Hud.round(l)
	l.Parent = parent
	return l
end
local function stacked(parent, gap)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
	return layout
end

local gui = Hud.gui("Hud")
gui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets -- the free part of Roblox's top strip
gui.DisplayOrder = 5
-- Roblox's player list would open in the same corner
task.spawn(function()
	pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) end)
end)

-- Status ------------------------------------------------------------------------------------------
local stack = Instance.new("Frame")
stack.Name = "Status"
stack.AnchorPoint, stack.Position = Vector2.new(1, 0), UDim2.new(1, -64, 0, 8)
stack.Size, stack.BackgroundTransparency = UDim2.new(1, -64, 0, 0), 1
stack.Parent = gui
stacked(stack, 4).HorizontalAlignment = Enum.HorizontalAlignment.Right

local chips = {}
local function arrange()
	local alone, busy
	for _, chip in ipairs(chips) do
		if chip.text and chip.alone then alone = alone or chip end
		if chip.text and not chip.filler and not chip.below then busy = true end
	end
	for _, chip in ipairs(chips) do
		chip.box.Visible = chip.text ~= nil and (alone == nil or alone == chip) and not (chip.filler and busy)
	end
end
-- Whether another status than the ones that only fill up is on the screen
function Hud.busy()
	for _, chip in ipairs(chips) do
		if chip.text and not chip.filler and not chip.below then return true end
	end
	return false
end
-- A status with up to two buttons under it: chip.show(text, options, { name, action }, { name, action }).
-- No text hides it. options.alone hides the others meanwhile, options.filler shows it only when there is no other,
-- options.below shows it with the others, without hiding a filler.
function Hud.status(name, order, width)
	local chip = { buttons = {} }
	local box = Instance.new("Frame")
	box.Name, box.LayoutOrder = name, order
	box.Size = UDim2.new(1, 0, 0, 0)
	box.BackgroundTransparency, box.Visible = 1, false
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(width, math.huge)
	limit.Parent = box
	stacked(box, 4)
	box.Parent = stack
	local label = Hud.text("TextLabel", box, UDim2.new(1, 0, 0, 0), 13)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	pad.Parent = label
	local row = Instance.new("Frame")
	row.Size, row.BackgroundTransparency, row.LayoutOrder, row.Visible = UDim2.new(1, 0, 0, ROW), 1, 1, false
	row.Parent = box
	local choices = {}
	for i = 1, 2 do
		local b = Hud.text("TextButton", row, UDim2.new(1, 0, 1, 0), 13)
		b.BackgroundColor3, b.BackgroundTransparency, b.TextColor3, b.Visible = ACCENT, 0, DARK, false
		b.Activated:Connect(function() if choices[i] then choices[i]() end end)
		chip.buttons[i] = b
	end
	chip.box, chip.label = box, label
	-- The heights are set here: Roblox's automatic size kept a wrapped status at one line.
	local function fit()
		local wide = box.AbsoluteSize.X > 0 and box.AbsoluteSize.X or width
		local high = TextService:GetTextSize(label.Text, label.TextSize, Enum.Font.RobotoCondensed, Vector2.new((wide - 16) * 0.93, 1000)).Y + 12
		label.Size = UDim2.new(1, 0, 0, high)
		box.Size = UDim2.new(1, 0, 0, high + (row.Visible and ROW + 4 or 0))
	end
	box:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	function chip.show(text, options, ...)
		local list = { ... }
		local alone, filler = options ~= nil and options.alone == true, options ~= nil and options.filler == true
		local changed = (chip.text ~= nil) ~= (text ~= nil) or chip.alone ~= alone or chip.filler ~= filler
		local below = options ~= nil and options.below == true
		changed = changed or (chip.below == true) ~= below
		chip.text, chip.alone, chip.filler, chip.below = text, alone, filler, below
		local before, rowBefore = label.Text, row.Visible
		label.Text = text or ""
		for i, b in ipairs(chip.buttons) do
			local choice = list[i]
			choices[i] = choice and choice[2]
			b.Visible = choice ~= nil
			if choice then b.Text = choice[1] end
		end
		row.Visible = #list > 0
		if #list > 0 then
			chip.buttons[1].Size = UDim2.new(1 / #list, #list > 1 and -2 or 0, 1, 0)
			chip.buttons[2].Size, chip.buttons[2].Position = UDim2.new(0.5, -2, 1, 0), UDim2.new(0.5, 2, 0, 0)
		end
		if changed or label.Text ~= before or row.Visible ~= rowBefore then fit() end
		if changed then arrange() end
	end
	chips[#chips + 1] = chip
	return chip
end

-- Menu --------------------------------------------------------------------------------------------
local button = Hud.text("TextButton", gui, UDim2.new(0, 52, 0, 40), 13)
button.Name = "Menu"
button.AnchorPoint, button.Position = Vector2.new(1, 0), UDim2.new(1, -8, 0, 8)
local panel = Instance.new("ScrollingFrame")
panel.Name = "Panel"
panel.AnchorPoint, panel.Position = Vector2.new(1, 0), UDim2.new(1, -8, 0, 52)
panel.BackgroundColor3, panel.BackgroundTransparency, panel.BorderSizePixel = DARK, 0.12, 0
panel.AutomaticCanvasSize, panel.CanvasSize = Enum.AutomaticSize.Y, UDim2.new(0, 0, 0, 0)
panel.ScrollBarThickness, panel.ZIndex, panel.Visible = 2, 5, false
Hud.round(panel)
stacked(panel, 0)
panel.Parent = gui
-- Over the lower edge of a menu that is longer than the screen has room for, until its end is reached. A tap scrolls on.
local more = Hud.text("TextButton", gui, UDim2.new(0, MENU_WIDTH, 0, 20), 12)
more.Name, more.Text = "More", "▼  More"
more.AnchorPoint, more.BackgroundColor3, more.BackgroundTransparency = Vector2.new(1, 1), ACCENT, 0.1
more.TextColor3, more.ZIndex, more.Visible = DARK, 7, false
local tall, high = 0, 0 -- the height of all lines, and of the part that shows
local function showMore() more.Visible = panel.Visible and panel.CanvasPosition.Y + high < tall - 8 end
panel:GetPropertyChangedSignal("CanvasPosition"):Connect(showMore)
more.Activated:Connect(function()
	panel.CanvasPosition = Vector2.new(0, math.min(panel.CanvasPosition.Y + high - ROW, tall - high))
	showMore()
end)

-- Covers the whole usable screen, only to know its size
local screen = Instance.new("Frame")
screen.Name, screen.Size, screen.BackgroundTransparency = "Screen", UDim2.new(1, 0, 1, 0), 1
screen.Parent = Hud.gui("ScreenSize")
-- A phone, where Roblox's touch buttons are smaller than on a tablet
function Hud.small() return math.min(screen.AbsoluteSize.X, screen.AbsoluteSize.Y) <= 500 end
-- The width and height of the usable screen, in pixels
function Hud.size() return screen.AbsoluteSize.X, screen.AbsoluteSize.Y end
-- Runs now and whenever the screen changes size
function Hud.onScreen(action)
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(action)
	action()
end
-- The key for something (its id in Keys), for a button's text; nothing on a touch screen
function Hud.key(id) return UserInputService.TouchEnabled and "" or "  (" .. Keys.label(id) .. ")" end

local rows, page = {}, nil -- page: the list that is open, nil for the first page
Hud.rows = rows
local function draw()
	button.Text = panel.Visible and "Close" or "Menu"
	stack.Visible = not panel.Visible -- the open menu takes the place of the status
	if not panel.Visible then
		more.Visible = false
		return
	end
	local count = 0
	for _, r in ipairs(rows) do
		r.button.Visible = r.page == page and r.shown
		if r.button.Visible then count = count + 1 end
	end
	-- Down to Roblox's jump button on a touch screen, measured each time because screens turn and change
	local top = button.AbsolutePosition.Y + 44
	local bottom = screen.AbsolutePosition.Y + screen.AbsoluteSize.Y - 12
	if UserInputService.TouchEnabled then
		local touch = Players.LocalPlayer.PlayerGui:FindFirstChild("TouchGui")
		local jump = touch and touch:FindFirstChild("JumpButton", true)
		if jump and jump.AbsoluteSize.Y > 0 then
			bottom = jump.AbsolutePosition.Y - 8
		else
			bottom = bottom - (Hud.small() and 88 or 208)
		end
	end
	local step, room = ROW, math.max(bottom - top, 120)
	tall = count * step
	-- Lines that do not all fit end in a half one, so that it shows that there are more
	high = tall <= room and tall or (math.floor(room / step - 0.5) + 0.5) * step
	panel.Size = UDim2.new(0, MENU_WIDTH, 0, high)
	panel.CanvasPosition = Vector2.new(0, 0)
	more.Position = UDim2.new(1, -8, 0, 52 + high)
	showMore()
end
-- Whether the menu or the credits are open, so that the mouse is needed
function Hud.open() return panel.Visible or Hud.credits.Visible end
function Hud.closeMenu()
	Keys.cancel()
	panel.Visible, page = false, nil
	draw()
end
local function toggle()
	Keys.cancel()
	panel.Visible, page = not panel.Visible, nil
	draw()
end
local function addRow(of, order, text, action)
	local r = { page = of, shown = true }
	local b = Hud.text("TextButton", panel, UDim2.new(1, 0, 0, ROW), 14)
	r.button = b
	b.LayoutOrder, b.ZIndex, b.Visible, b.AutoButtonColor = order, 6, false, false
	b.BackgroundColor3, b.BackgroundTransparency, b.TextXAlignment, b.TextWrapped = LIGHT, 1, Enum.TextXAlignment.Left, false
	b.TextTruncate = Enum.TextTruncate.AtEnd
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.Parent = UDim.new(0, 14), UDim.new(0, 40), b
	local side = Hud.text("TextLabel", b, UDim2.new(0, 110, 1, 0), 12) -- the key for it, or that a list follows
	side.Name, side.AnchorPoint, side.Position, side.BackgroundTransparency, side.ZIndex = "Key", Vector2.new(1, 0), UDim2.new(1, 26, 0, 0), 1, 7
	side.TextColor3, side.TextXAlignment = MIST, Enum.TextXAlignment.Right
	local line = Instance.new("Frame")
	line.Name, line.BackgroundColor3, line.BackgroundTransparency, line.BorderSizePixel, line.ZIndex = "Line", LIGHT, 0.88, 0, 7
	line.Position, line.Size, line.Parent = UDim2.new(0, 0, 1, -1), UDim2.new(1, 26, 0, 1), b
	local function write(words)
		local name, key = words:match("^(.-)%s+%(([^()]+)%)$")
		if not name then name, key = words:match("^(.-)%s+(>)$") end
		b.Text, side.Text = name or words, key or ""
	end
	local marked = false
	local function light(on)
		b.BackgroundColor3, on = marked and ACCENT or LIGHT, on or marked
		b.BackgroundTransparency, b.TextColor3, side.TextColor3 = on and 0 or 1, on and DARK or LIGHT, on and DARK or MIST
	end
	write(text)
	b.MouseEnter:Connect(function() light(true) end)
	b.MouseLeave:Connect(function() light(false) end)
	b:GetPropertyChangedSignal("Visible"):Connect(function() light(false) end)
	b.Activated:Connect(action)
	function r.mark(on) -- in amber, for a line that waits for something
		if marked == on then return end
		marked = on
		light(false)
	end
	function r.set(name, shown)
		write(name)
		if shown ~= nil and shown ~= r.shown then
			r.shown = shown
			draw()
		end
	end
	rows[#rows + 1] = r
	return r
end
-- A line in the menu that does something. row.set(text, shown) changes it later.
function Hud.item(order, text, action)
	return addRow(nil, order, text, function()
		Hud.closeMenu()
		action()
	end)
end
-- A line in the menu that opens a list of names to pick from; pick gets the number of the name.
function Hud.list(order, title, names, pick)
	local id = {}
	addRow(nil, order, title .. "  >", function()
		page = id
		draw()
	end)
	addRow(id, 0, "<  Back", function()
		page = nil
		draw()
	end)
	for i, name in ipairs(names) do
		addRow(id, i, name, function()
			Hud.closeMenu()
			pick(i)
		end)
	end
end
-- The page to change the keys: pick a line, then press the new key. Only with a keyboard
if UserInputService.KeyboardEnabled ~= false then
	local id, lines = {}, {}
	local function paint()
		for of, r in pairs(lines) do
			local waits = Keys.asking() == of.id
			r.set(of.name .. "  (" .. (waits and "press a key" or Keys.label(of.id)) .. ")")
			r.mark(waits)
		end
	end
	addRow(nil, 11, "Change the keys  >", function()
		page = id
		draw()
	end)
	addRow(id, 0, "<  Back", function()
		Keys.cancel()
		page = nil
		draw()
	end)
	for i, k in ipairs(Keys.List) do
		lines[k] = addRow(id, i, "", function()
			if Keys.asking() == k.id then Keys.cancel() else Keys.ask(k.id, paint) end
			paint()
		end)
	end
	addRow(id, #Keys.List + 1, "All keys as they were", function()
		Keys.cancel()
		Keys.reset()
	end)
	Keys.onChange(paint)
	paint()
end
-- The credits, over the middle of the screen until they are closed
local credits = Instance.new("Frame")
credits.Name = "Credits"
Hud.credits = credits
credits.AnchorPoint, credits.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 6)
credits.BackgroundColor3, credits.BackgroundTransparency, credits.Visible = DARK, 0.05, false
credits.Active = true -- a tap on the card does not reach the game behind it
Hud.round(credits)
local creditsTitle = Hud.text("TextLabel", credits, UDim2.new(1, -96, 0, ROW), 16)
creditsTitle.Position, creditsTitle.BackgroundTransparency, creditsTitle.Text = UDim2.new(0, 12, 0, 6), 1, "Credits"
creditsTitle.TextXAlignment = Enum.TextXAlignment.Left
local closeCredits = Hud.text("TextButton", credits, UDim2.new(0, 72, 0, ROW), 13)
closeCredits.AnchorPoint, closeCredits.Position = Vector2.new(1, 0), UDim2.new(1, -8, 0, 6)
closeCredits.BackgroundColor3, closeCredits.BackgroundTransparency, closeCredits.TextColor3, closeCredits.Text = ACCENT, 0, DARK, "Close"
closeCredits.Activated:Connect(function() credits.Visible = false end)
local body = Instance.new("ScrollingFrame")
body.Name, body.Position, body.Size = "Text", UDim2.new(0, 12, 0, 48), UDim2.new(1, -16, 1, -56)
body.BackgroundTransparency, body.BorderSizePixel, body.ScrollBarThickness = 1, 0, 2
body.Parent = credits
local words = Hud.text("TextLabel", body, UDim2.new(1, -10, 0, 0), 14)
words.BackgroundTransparency, words.Font, words.Text = 1, Enum.Font.RobotoCondensed, ""
words.TextXAlignment, words.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
credits.Parent = Hud.gui("CreditsCard")
credits.Parent.DisplayOrder = 10 -- over the card to pick a motorbike
local function fitCredits()
	local wide, tall = math.min(screen.AbsoluteSize.X - 24, 560), screen.AbsoluteSize.Y - 24
	if UserInputService.TouchEnabled then -- clear of Roblox's jump button: beside it, or above it on an upright screen
		local side = Hud.small() and 110 or 180
		if screen.AbsoluteSize.X - 2 * side >= 300 then
			wide = math.min(wide, screen.AbsoluteSize.X - 2 * side)
		else
			tall = tall - side
		end
	end
	local high = TextService:GetTextSize(words.Text, words.TextSize, words.Font, Vector2.new(math.max(wide - 26, 50), 100000)).Y + 16
	credits.Size = UDim2.new(0, wide, 0, math.min(math.max(tall, 120), 480))
	words.Size, body.CanvasSize = UDim2.new(1, -10, 0, high), UDim2.new(0, 0, 0, high)
end
Hud.item(20, "Credits", function()
	words.Text = require(game:GetService("ReplicatedStorage"):WaitForChild("Credits"))
	credits.Visible = true
	fitCredits()
end)
Hud.onScreen(fitCredits)
button.Activated:Connect(toggle)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and Keys.is(input, "Menu") then toggle() end
end)
Hud.onScreen(draw)

return Hud
