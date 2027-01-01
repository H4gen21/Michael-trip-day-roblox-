-- How the menus look: the real street or a lit studio behind, and little on top of it. One narrow font, thin lines, white on ink,
-- and one accent, the amber of road paint, for what goes on. What is picked is a white bar. Everything keeps to the same margins.
-- Everything is laid out in units: MenuLook.units() says how many fit on the screen, and a UIScale makes them fill it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Sounds = require(ReplicatedStorage:WaitForChild("MenuSounds"))
local Look = {}

local rgb = Color3.fromRGB
Look.Ink, Look.Panel, Look.Paper, Look.Mist, Look.Amber = rgb(9, 11, 17), rgb(17, 20, 29), rgb(245, 246, 248), rgb(164, 171, 188), rgb(255, 184, 28)
local function font(weight, italic)
	return Font.new("rbxasset://fonts/families/RobotoCondensed.json", weight, italic and Enum.FontStyle.Italic or Enum.FontStyle.Normal)
end
Look.Heavy = font(Enum.FontWeight.ExtraBold) -- titles and options
Look.Bold = font(Enum.FontWeight.Bold)
Look.Plain = font(Enum.FontWeight.Regular)
local LEAN = math.rad(14) -- how far the ends of a slanted bar lean over

-- Width and height of the screen in units, how many pixels one unit is, whether it is upright, and the margin at the sides
function Look.units()
	local w, h = Hud.size()
	local upright = w < h * 0.8
	local phone = not upright and h < 400 -- fewer units on a phone lying down, so that the words stay large enough to read
	local unit = upright and math.clamp(w / 440, 0.5, 2) or math.clamp(math.min(w / (phone and 900 or 1180), h / (phone and 470 or 640)), 0.5, 2.5)
	return w / unit, h / unit, unit, upright, upright and 24 or phone and 24 or 56
end

function Look.box(parent, x, y, w, h, colour, see)
	local f = Instance.new("Frame")
	f.Position, f.Size, f.BorderSizePixel = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), 0
	f.BackgroundColor3, f.BackgroundTransparency = colour or Look.Ink, colour and (see or 0) or 1
	f.Parent = parent
	return f
end
function Look.put(object, x, y, w, h)
	object.Position = UDim2.fromOffset(x, y)
	if w then object.Size = UDim2.fromOffset(w, h) end
end
function Look.text(parent, words, size, colour, face, side)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency, l.Text, l.TextSize, l.TextColor3 = 1, words, size, colour or Look.Paper
	l.FontFace, l.TextXAlignment = face or Look.Plain, side or Enum.TextXAlignment.Left
	l.Size, l.TextTruncate = UDim2.fromOffset(300, math.ceil(size * 1.3)), Enum.TextTruncate.AtEnd
	l.Parent = parent
	return l
end
-- A hairline
function Look.line(parent) -- along the bottom of a box, always one pixel high
	local f = Look.box(parent, 0, 0, 0, 0, Look.Paper, 0.86)
	f.Name, f.AnchorPoint, f.Position = "Line", Vector2.new(0, 1), UDim2.fromScale(0, 1)
	local function fit() f.Size = UDim2.fromScale(1, 1 / math.max(parent.AbsoluteSize.Y, 1)) end
	parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return f
end
-- A thin border around an object. Returns the stroke, to switch it on and off
function Look.edge(object, thick, colour)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode, s.LineJoinMode = Enum.ApplyStrokeMode.Border, Enum.LineJoinMode.Miter
	s.Thickness, s.Color, s.Parent = thick or 2, colour or Look.Paper, object
	return s
end
-- Ink that fades out, from one side of its box to the other. way: degrees, 0 from the left, 90 from the top, 270 from the bottom
function Look.shade(parent, way, most, least)
	local f = Look.box(parent, 0, 0, 0, 0, Look.Ink)
	f.Size = UDim2.fromScale(1, 1)
	local g = Instance.new("UIGradient")
	g.Rotation, g.Transparency = way, NumberSequence.new({ NumberSequenceKeypoint.new(0, 1 - most), NumberSequenceKeypoint.new(0.35, 1 - most * 0.72), NumberSequenceKeypoint.new(1, 1 - (least or 0)) })
	g.Parent = f
	return f
end

-- Gives a box slanted ends. It is drawn by three pieces that take its colour: a plain middle and
-- two ends, which are cut from corner to corner by a tilted gradient. One gradient over all of it does not work: Roblox ends
-- a tilted gradient where it leaves the box, and on a long strip that is far from its ends.
local HIDDEN = NumberSequence.new(1)
-- half: half the length of the step from one to the other, as a part of the gradient
local function cut(from, to, half) return NumberSequence.new({ NumberSequenceKeypoint.new(0, from), NumberSequenceKeypoint.new(0.5 - half, from), NumberSequenceKeypoint.new(0.5 + half, to), NumberSequenceKeypoint.new(1, to) }) end
function Look.slant(object)
	local hide = Instance.new("UIGradient") -- the box itself does not show, but keeps its colour for the pieces
	hide.Name, hide.Transparency, hide.Parent = "Slant", HIDDEN, object
	local pieces, tilts, soft = {}, {}, nil
	for i = 1, 3 do
		local p = Instance.new("Frame")
		p.Name, p.BorderSizePixel, p.ZIndex = "Piece", 0, 0
		if i ~= 2 then
			tilts[i] = Instance.new("UIGradient")
			tilts[i].Parent = p
		end
		p.Parent = object
		pieces[i] = p
	end
	local function fit()
		local size = object.AbsoluteSize
		if size.X < 1 or size.Y < 1 then return end
		local part = math.min(size.Y * math.tan(LEAN) / size.X, 0.5)
		pieces[1].Size = UDim2.fromScale(part, 1)
		pieces[2].Position, pieces[2].Size = UDim2.fromScale(part, 0), UDim2.fromScale(1 - 2 * part, 1)
		pieces[3].Position, pieces[3].Size = UDim2.fromScale(1 - part, 0), UDim2.fromScale(part, 1)
		local tilt = math.deg(math.atan2(part * size.X, size.Y))
		tilts[1].Rotation, tilts[3].Rotation = tilt, tilt
		-- The step is about a pixel and a half, whatever the size: sharp, but not jagged
		local half = math.clamp(0.8 / math.max(part * size.X * math.cos(math.rad(tilt)) + size.Y * math.sin(math.rad(tilt)), 1), 0.002, 0.04)
		if half ~= soft then
			soft = half
			tilts[1].Transparency, tilts[3].Transparency = cut(1, 0, half), cut(0, 1, half)
		end
	end
	local function paint()
		for _, p in ipairs(pieces) do p.BackgroundColor3, p.BackgroundTransparency = object.BackgroundColor3, object.BackgroundTransparency end
	end
	object:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	object:GetPropertyChangedSignal("BackgroundColor3"):Connect(paint)
	object:GetPropertyChangedSignal("BackgroundTransparency"):Connect(paint)
	fit()
	paint()
	return object
end
function Look.strip(parent, x, y, w, h, colour) return Look.slant(Look.box(parent, x, y, w, h, colour)) end

function Look.move(object, seconds, goal, style, direction)
	local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

-- A button without looks of its own. on(true) when the cursor is on it or the keys have picked it, on(false) after.
function Look.button(parent, name, on, press)
	local b = Instance.new("TextButton")
	b.Name, b.Text, b.AutoButtonColor, b.BackgroundTransparency, b.BorderSizePixel = name, "", false, 1, 0
	b.Size, b.Parent = UDim2.fromScale(1, 1), parent
	local lit = false
	local this = { button = b }
	function this.light(now, quiet)
		if lit == now then return end
		lit = now
		if now and not quiet then Sounds.play("hover") end
		on(now)
	end
	b.MouseEnter:Connect(function() this.light(true) end)
	b.MouseLeave:Connect(function() this.light(false) end)
	b.Activated:Connect(function() press() end)
	return this
end
-- A button with words. look: "main" in amber, for the one thing the screen is for, or nothing for a quiet one.
-- Returns the box, its label and the button.
function Look.labelled(parent, words, look, press, sound)
	local main = look == "main"
	local f = Look.box(parent, 0, 0, 100, 44, main and Look.Amber or Look.Paper, main and 0 or 0.9)
	f.Name = words
	local label = Look.text(f, words, 19, main and Look.Ink or Look.Paper, Look.Bold, Enum.TextXAlignment.Center)
	label.Size = UDim2.fromScale(1, 1)
	local b = Look.button(f, "Button", function(on)
		Look.move(f, 0.12, { BackgroundColor3 = (on or not main) and Look.Paper or Look.Amber, BackgroundTransparency = (on or main) and 0 or 0.9 })
		label.TextColor3 = (on or main) and Look.Ink or Look.Paper
	end, function()
		Sounds.play(sound or "pick")
		press()
	end)
	return f, label, b
end

-- Rows with a name on the left and a choice on the right: of the settings, and of a race lobby. The keys go through them.
Look.ROW = 52
function Look.form(parent)
	local form, row = { rows = {} }, 1
	local rows = form.rows
	local function add(words, step)
		local n = #rows + 1
		local f = Look.box(parent, 0, 0, 100, Look.ROW, Look.Paper, 1)
		f.Name = words
		Look.button(f, "Row", function(on) if on then form.at(n) end end, function() end).button.Selectable = false
		local label = Look.text(f, words, 19, Look.Paper, Look.Plain)
		Look.line(f)
		local r = { box = f, step = step }
		function r.paint()
			f.BackgroundTransparency = row == n and 0.92 or 1
			label.FontFace = row == n and Look.Bold or Look.Plain
			r.draw()
		end
		function r.fit(x, y, w)
			Look.put(f, x, y, w, Look.ROW)
			Look.put(label, 12, 0, 120, Look.ROW)
			r.place(w)
		end
		rows[n] = r
		return r, f, n
	end
	-- get() is the number of the choice in use, set(number) another one
	function form.add(words, names, get, set)
		local parts = {}
		local r, f, n = add(words, function(by)
			local to = math.clamp(get() + by, 1, #names)
			if to == get() then return end
			set(to)
			Sounds.play("hover")
		end)
		function r.draw()
			local now = get()
			for i, b in ipairs(parts) do
				b.box.BackgroundTransparency = i == now and 0 or b.over and 0.85 or 1
				b.label.TextColor3, b.label.FontFace = i == now and Look.Ink or b.over and Look.Paper or Look.Mist, i == now and Look.Bold or Look.Plain
			end
		end
		function r.place(w)
			local each = math.floor(math.min(72, (w - 140) / #names))
			for i, b in ipairs(parts) do Look.put(b.box, w - 12 - (#names - i + 1) * each, 11, each, 30) end
		end
		for i, name in ipairs(names) do
			local b = Look.box(f, 0, 0, 72, 30, Look.Paper, 1)
			b.Name = words .. " " .. name
			local l = Look.text(b, name, 17, Look.Mist, Look.Plain, Enum.TextXAlignment.Center)
			l.Size = UDim2.fromScale(1, 1)
			parts[i] = { box = b, label = l }
			Look.button(b, "Button", function(on)
				if on then form.at(n) end
				parts[i].over = on
				r.paint()
			end, function()
				Sounds.play("pick")
				set(i)
			end)
		end
		return r
	end
	-- A slider from 0 to 10
	function form.slide(words, get, set)
		local r, f, n = add(words, function(by)
			local to = math.clamp(get() + by, 0, 10)
			if to == get() then return end
			set(to)
			Sounds.play("hover")
		end)
		local value = Look.text(f, "", 17, Look.Paper, Look.Bold, Enum.TextXAlignment.Right)
		local track = Look.box(f, 0, 0, 150, 2, Look.Paper, 0.7)
		local fill, knob = Look.box(track, 0, 0, 0, 2, Look.Paper), Look.box(track, 0, 0, 4, 16, Look.Paper)
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		local pad = Instance.new("TextButton")
		pad.Name, pad.Text, pad.BackgroundTransparency, pad.ZIndex, pad.Parent = "Slide", "", 1, 3, f
		local held
		local function slide(x)
			local part = (x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1)
			local to = math.clamp(math.floor(part * 10 + 0.5), 0, 10)
			if to == get() then return end
			set(to)
			Sounds.play("hover")
		end
		pad.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				held = input.UserInputType
				form.at(n)
				slide(input.Position.X)
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if held and (input.UserInputType == held or held == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then slide(input.Position.X) end
		end)
		UserInputService.InputEnded:Connect(function(input) if input.UserInputType == held then held = nil end end)
		function r.draw()
			local now = get()
			value.Text = tostring(now)
			fill.Size, knob.Position = UDim2.new(now / 10, 0, 0, 2), UDim2.new(now / 10, 0, 0.5, 0)
		end
		function r.place(w)
			Look.put(value, w - 42, 0, 30, Look.ROW)
			Look.put(track, w - 206, Look.ROW / 2 - 1, 150, 2)
			Look.put(pad, w - 216, 0, 170, Look.ROW)
		end
		return r
	end
	-- One long value between two arrows: step(-1) and step(1) go to another one, and the value itself runs press()
	function form.pick(words, get, step, press)
		local parts = {}
		local function to(by)
			Sounds.play("hover")
			step(by)
			form.at(row)
		end
		local r, f, n = add(words, to)
		for i, name in ipairs({ "<", "", ">" }) do
			local b = Look.box(f, 0, 0, 30, 30, Look.Paper, 1)
			b.Name = words .. " " .. i
			local l = Look.text(b, name, 17, Look.Paper, Look.Bold, Enum.TextXAlignment.Center)
			l.Size = UDim2.fromScale(1, 1)
			Look.button(b, "Button", function(on)
				if on then form.at(n) end
				b.BackgroundTransparency = on and 0.85 or 1
			end, function()
				if i == 2 then
					Sounds.play("pick")
					press()
				else
					to(i - 2)
				end
			end)
			parts[i] = { box = b, label = l }
		end
		function r.draw() parts[2].label.Text = get() end
		function r.place(w)
			local from = 132
			Look.put(parts[1].box, from, 11, 30, 30)
			Look.put(parts[2].box, from + 34, 11, w - from - 80, 30)
			Look.put(parts[3].box, w - 42, 11, 30, 30)
		end
		return r
	end
	function form.fit(x, y, w)
		for i, r in ipairs(rows) do r.fit(x, y + (i - 1) * Look.ROW, w) end
		return y + #rows * Look.ROW
	end
	function form.at(n)
		row = n
		for _, r in ipairs(rows) do r.paint() end
	end
	function form.now() return rows[row], row end
	function form.key(way)
		if way == "up" or way == "down" then
			Sounds.play("hover")
			form.at((row - 1 + (way == "down" and 1 or -1)) % #rows + 1)
		elseif way == "left" or way == "right" then
			rows[row].step(way == "right" and 1 or -1)
		end
	end
	return form
end

-- Where the player is, at the top left: "Play  /  Garage". fit(x, y)
function Look.header(parent, before, here)
	local l = Look.text(parent, "", 17, Look.Paper, Look.Bold)
	l.Name, l.RichText = "Header", true
	local this = { label = l }
	function this.set(path, name)
		l.Text = (path and path ~= "" and '<font color="#A4ABBC">' .. path .. "   /   </font>" or "") .. name
	end
	function this.fit(x, y) Look.put(l, x, y, 500, 24) end
	this.set(before, here)
	return this
end

-- The keys at the bottom, each of them a button as well: { { "Enter", "Select", action }, ... }. On a touch screen only those with
-- touch = true are left, as plain buttons. fit(x, y) puts them in a row from there
function Look.keys(parent, list)
	local row = Look.box(parent, 0, 0, 600, 30)
	row.Name = "Keys"
	local this = { row = row }
	local items = {}
	for i, k in ipairs(list) do
		local b = Look.box(row, 0, 0, 100, 30)
		b.Name = k[2]
		local cap = Look.text(b, k[1], 13, Look.Paper, Look.Bold, Enum.TextXAlignment.Center)
		local edge = Look.edge(cap, 1, Look.Paper)
		edge.Transparency = 0.45
		local label = Look.text(b, k[2], 15, Look.Mist, Look.Plain)
		if k[3] then
			Look.button(b, "Button", function(on) label.TextColor3 = on and Look.Paper or Look.Mist end, function()
				if k.sound ~= false then Sounds.play(k.sound or "pick") end
				k[3]()
			end)
		end
		items[i] = { box = b, cap = cap, label = label, key = k }
	end
	local function width(words, size, bold)
		local p = Instance.new("GetTextBoundsParams")
		p.Text, p.Size, p.Font, p.Width = words, size, bold and Look.Bold or Look.Plain, 1000
		local ok, got = pcall(function() return game:GetService("TextService"):GetTextBoundsAsync(p) end)
		return ok and math.ceil(got.X) or #words * size * 0.5
	end
	function this.fit(x, y)
		Look.put(row, x, y)
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local at = 0
		for _, k in ipairs(items) do
			k.box.Visible = not touch or k.key.touch == true
			if k.box.Visible then
				local cap, label = width(k.key[1], 13, true) + 14, width(k.key[2], touch and 18 or 15)
				k.cap.Visible = not touch
				k.label.TextSize = touch and 18 or 15
				Look.put(k.cap, 0, 5, cap, 20)
				Look.put(k.label, touch and 0 or cap + 9, touch and -6 or 0, label + 6, touch and 42 or 30)
				k.box.Size = UDim2.fromOffset((touch and 30 or cap + 9) + label, 30)
				Look.put(k.box, at, 0)
				at = at + (touch and 0 or cap + 9) + label + 28
			end
		end
	end
	return this
end

-- From one place to another: ink with a thin amber edge runs over the screen. half() runs while all is covered.
function Look.sweep(parent, half)
	local layer = Look.box(parent, 0, 0, 0, 0)
	layer.Name, layer.Size, layer.ZIndex = "Sweep", UDim2.fromScale(1, 1), 50
	local edge, ink = Look.slant(Look.box(layer, 0, 0, 0, 0, Look.Amber)), Look.slant(Look.box(layer, 0, 0, 0, 0, Look.Ink))
	edge.ZIndex, ink.ZIndex = 51, 52
	local w = math.max(parent.AbsoluteSize.X, 1)
	for _, b in ipairs({ edge, ink }) do b.Size, b.Position = UDim2.fromScale(1.6, 1.02), UDim2.fromScale(-1.7, -0.01) end
	edge.Size = UDim2.new(1.6, math.max(w * 0.004, 3), 1.02, 0)
	for _, b in ipairs({ edge, ink }) do Look.move(b, 0.26, { Position = UDim2.fromScale(-0.3, -0.01) }, Enum.EasingStyle.Quad) end
	Sounds.play("sweep")
	task.wait(0.28)
	half()
	task.wait(0.06)
	edge.Visible = false
	Look.move(ink, 0.28, { Position = UDim2.fromScale(1.1, -0.01) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.32, function() layer:Destroy() end)
end

return Look
