-- The one screen layout for the bike, the trains and the buses, so that they never cover each other or the road.
-- Everything lives in the strip along the top where Roblox has its own buttons: a small status on the right and one
-- Menu button. The lower half of the screen stays free for the view and for Roblox's touch stick and jump button.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TextService = game:GetService("TextService")
local Hud = {}

local DARK, LIGHT, ACCENT = Color3.fromRGB(20, 24, 30), Color3.fromRGB(255, 255, 255), Color3.fromRGB(40, 110, 190)
local ROW = 36 -- height of a button, large enough for a thumb
local MENU_WIDTH = 240

function Hud.gui(name)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end
function Hud.round(object, radius)
	local corner = object:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 8)
	corner.Parent = object
end
function Hud.text(class, parent, size, textSize)
	local l = Instance.new(class)
	l.Size = size
	l.BackgroundColor3, l.BackgroundTransparency, l.BorderSizePixel = DARK, 0.35, 0
	l.TextColor3, l.Font, l.TextSize, l.TextWrapped = LIGHT, Enum.Font.GothamBold, textSize, true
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
		if chip.text and not chip.filler then busy = true end
	end
	for _, chip in ipairs(chips) do
		chip.box.Visible = chip.text ~= nil and (alone == nil or alone == chip) and not (chip.filler and busy)
	end
end
-- A status with up to two buttons under it: chip.show(text, options, { name, action }, { name, action }).
-- No text hides it. options.alone hides the others meanwhile, options.filler shows it only when there is no other.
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
		b.BackgroundColor3, b.Visible = ACCENT, false
		b.Activated:Connect(function() if choices[i] then choices[i]() end end)
		chip.buttons[i] = b
	end
	chip.box, chip.label = box, label
	-- The heights are set here: Roblox's automatic size kept a wrapped status at one line.
	local function fit()
		local wide = box.AbsoluteSize.X > 0 and box.AbsoluteSize.X or width
		local high = TextService:GetTextSize(label.Text, label.TextSize, label.Font, Vector2.new(wide - 16, 1000)).Y + 12
		label.Size = UDim2.new(1, 0, 0, high)
		box.Size = UDim2.new(1, 0, 0, high + (row.Visible and ROW + 4 or 0))
	end
	box:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	function chip.show(text, options, ...)
		local list = { ... }
		local alone, filler = options ~= nil and options.alone == true, options ~= nil and options.filler == true
		local changed = (chip.text ~= nil) ~= (text ~= nil) or chip.alone ~= alone or chip.filler ~= filler
		chip.text, chip.alone, chip.filler = text, alone, filler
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
panel.BackgroundColor3, panel.BackgroundTransparency, panel.BorderSizePixel = DARK, 0.1, 0
panel.AutomaticCanvasSize, panel.CanvasSize = Enum.AutomaticSize.Y, UDim2.new(0, 0, 0, 0)
panel.ScrollBarThickness, panel.ZIndex, panel.Visible = 6, 5, false
Hud.round(panel)
stacked(panel, 2)
panel.Parent = gui

local rows, page = {}, nil -- page: the list that is open, nil for the first page
Hud.rows = rows
local function draw()
	button.Text = panel.Visible and "Close" or "Menu"
	stack.Visible = not panel.Visible -- the open menu takes the place of the status
	if not panel.Visible then return end
	local count = 0
	for _, r in ipairs(rows) do
		r.button.Visible = r.page == page and r.shown
		if r.button.Visible then count = count + 1 end
	end
	-- Never as low as Roblox's jump button, which is larger on tablets
	local camera = workspace.CurrentCamera
	local screen = camera and camera.ViewportSize or Vector2.new(1280, 720)
	local below = 12
	if UserInputService.TouchEnabled then below = math.min(screen.X, screen.Y) <= 500 and 100 or 220 end
	panel.Size = UDim2.new(0, MENU_WIDTH, 0, math.min(count * (ROW + 2), math.max(screen.Y - 60 - below, 120)))
	panel.CanvasPosition = Vector2.new(0, 0)
end
function Hud.closeMenu()
	panel.Visible, page = false, nil
	draw()
end
local function toggle()
	panel.Visible, page = not panel.Visible, nil
	draw()
end
local function addRow(of, order, text, action)
	local r = { page = of, shown = true }
	r.button = Hud.text("TextButton", panel, UDim2.new(1, -8, 0, ROW), 13)
	r.button.LayoutOrder, r.button.Text, r.button.ZIndex, r.button.Visible = order, text, 6, false
	r.button.BackgroundTransparency = 0.6
	r.button.Activated:Connect(action)
	function r.set(name, shown)
		r.button.Text = name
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
button.Activated:Connect(toggle)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.M then toggle() end
end)
draw()

return Hud
