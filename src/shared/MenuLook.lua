-- How the menus look: a city at night in ink and cobalt, with slanted strips of white paper and street-lamp amber.
-- The loading screen, the main menu, the garage and the map to pick a start are all made of these pieces.
-- Everything is laid out in units: MenuLook.units() says how many fit on the screen, and a UIScale makes them fill it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Sounds = require(ReplicatedStorage:WaitForChild("MenuSounds"))
local Look = {}

local rgb = Color3.fromRGB
Look.Ink, Look.Night, Look.Dusk, Look.Cobalt, Look.Sky = rgb(7, 10, 26), rgb(13, 22, 66), rgb(30, 44, 118), rgb(28, 74, 224), rgb(112, 208, 255)
Look.Paper, Look.Amber, Look.Ember, Look.Mist = rgb(246, 247, 250), rgb(255, 176, 32), rgb(255, 104, 44), rgb(160, 174, 214)
local function font(weight, italic)
	return Font.new("rbxasset://fonts/families/Montserrat.json", weight, italic and Enum.FontStyle.Italic or Enum.FontStyle.Normal)
end
Look.Heavy = font(Enum.FontWeight.Heavy, true) -- titles and options
Look.Bold = font(Enum.FontWeight.Bold, false)
Look.Plain = font(Enum.FontWeight.Medium, false)
local LEAN = math.rad(18) -- how far the ends of a strip lean over

-- Width and height of the screen in units, and how many pixels one unit is
function Look.units()
	local w, h = Hud.size()
	local upright = w < h * 0.8
	local phone = not upright and h < 480 -- fewer units on a phone lying down, so that the words stay large enough to read
	local unit = upright and math.clamp(w / 540, 0.5, 1.6) or math.clamp(math.min(w / (phone and 1060 or 1120), h / (phone and 540 or 630)), 0.5, 2)
	return w / unit, h / unit, unit, upright
end

function Look.box(parent, x, y, w, h, colour)
	local f = Instance.new("Frame")
	f.Position, f.Size, f.BorderSizePixel = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), 0
	f.BackgroundColor3, f.BackgroundTransparency = colour or Look.Ink, colour and 0 or 1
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

-- Gives a box slanted ends, like a strip cut out of paper. It is drawn by three pieces that take its colour: a plain middle and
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
-- Text over Roblox's limit of 100: drawn this many times larger. Its box has to be that much smaller.
function Look.enlarge(label, times)
	local s = label:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	s.Scale, s.Parent = times, label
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
	b.Parent = parent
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
-- A slanted button with words. look: "main" in amber, or nothing for a dark one. Returns the strip, its label and the button.
function Look.labelled(parent, words, look, press, sound)
	local main = look == "main"
	local rest, over = main and Look.Amber or Look.Dusk, Look.Paper
	local strip = Look.strip(parent, 0, 0, 100, 48, rest)
	strip.Name = words
	local label = Look.text(strip, words, 20, main and Look.Ink or Look.Paper, Look.Heavy, Enum.TextXAlignment.Center)
	label.Size = UDim2.fromScale(1, 1)
	local b = Look.button(strip, "Button", function(on)
		Look.move(strip, 0.12, { BackgroundColor3 = on and over or rest })
		label.TextColor3 = (on or main) and Look.Ink or Look.Paper
	end, function()
		Sounds.play(sound or "pick")
		press()
	end)
	b.button.Size = UDim2.fromScale(1, 1)
	return strip, label, b
end

-- Rows of choices, each with a name on the left: of the settings, and of a race lobby. The keys go through them.
function Look.form(parent)
	local form, rows, row = { rows = {} }, nil, 1
	rows = form.rows
	-- get() is the number of the choice in use, set(number) another one
	function form.add(words, names, get, set)
		local r = { buttons = {} }
		local mark = Look.strip(parent, 0, 0, 10, 54, Look.Cobalt)
		local label = Look.text(parent, words, 26, Look.Paper, Look.Heavy)
		local n = #rows + 1
		for i, name in ipairs(names) do
			local b = { }
			b.strip = Look.strip(parent, 0, 0, 10, 10, Look.Night)
			b.strip.Name = words .. " " .. name
			b.label = Look.text(b.strip, name, 20, Look.Paper, Look.Heavy, Enum.TextXAlignment.Center)
			b.label.Size = UDim2.fromScale(1, 1)
			local button = Look.button(b.strip, "Button", function(on)
				if on then form.at(n) end
				b.over = on
				r.paint()
			end, function()
				Sounds.play("pick")
				set(i)
			end)
			button.button.Size = UDim2.fromScale(1, 1)
			r.buttons[i] = b
		end
		function r.paint()
			local now = get()
			for i, b in ipairs(r.buttons) do
				local on = r.upTo and i <= now or not r.upTo and i == now
				b.strip.BackgroundColor3 = b.over and Look.Paper or on and Look.Amber or Look.Night
				b.label.TextColor3 = (b.over or on) and Look.Ink or Look.Paper
			end
			mark.Visible = row == n
		end
		function r.step(by)
			local to = math.clamp(get() + by, r.upTo and 0 or 1, #names)
			if to == get() then return end
			set(to)
			Sounds.play("hover")
		end
		function r.fit(x, y, w, upright)
			Look.put(mark, x - 14, y, upright and w + 20 or 250, 54)
			Look.put(label, x + 16, y, 240, 54)
			local from, line = upright and x or x + 262, upright and y + 62 or y
			local each = (upright and w or w - 262) / #names
			local gap = r.upTo and 2 or -4
			for i, b in ipairs(r.buttons) do Look.put(b.strip, from + (i - 1) * each, line, each + (r.upTo and 6 or 0) - gap, 54) end
		end
		rows[n] = r
		return r
	end
	-- A row with one long value: its ends step to another one, step(-1) or step(1), and the middle runs press()
	function form.pick(words, get, step, press)
		local r = form.add(words, { "<", "", ">" }, function() return 2 end, function(i)
			if i == 2 then press() else step(i - 2) end
			form.at(row)
		end)
		local paint = r.paint
		function r.paint()
			r.buttons[2].label.Text = get()
			paint()
		end
		function r.step(by)
			Sounds.play("hover")
			step(by)
			form.at(row)
		end
		r.press = press
		local fit = r.fit
		function r.fit(x, y, w, upright)
			fit(x, y, w, upright)
			local from, line, wide = upright and x or x + 262, upright and y + 62 or y, upright and w or w - 262
			Look.put(r.buttons[1].strip, from, line, 62, 54)
			Look.put(r.buttons[2].strip, from + 48, line, wide - 96, 54)
			Look.put(r.buttons[3].strip, from + wide - 62, line, 62, 54)
		end
		return r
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

-- The background: a low sun behind a skyline, an elevated line with a train on it, and the road rushing by in front.
-- scene.step(dt) moves it; scene.fit() after the screen changed; scene.busy(part) speeds the road up, for loading
function Look.scene(parent)
	local scene, speed = {}, 1
	local sky = Look.box(parent, 0, 0, 0, 0, Look.Paper)
	sky.Name, sky.Size, sky.ClipsDescendants = "Scene", UDim2.fromScale(1, 1), true
	local fade = Instance.new("UIGradient")
	fade.Rotation = 90
	fade.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(9, 14, 44)), ColorSequenceKeypoint.new(0.45, rgb(24, 46, 150)),
		ColorSequenceKeypoint.new(0.72, rgb(86, 84, 190)), ColorSequenceKeypoint.new(1, rgb(255, 138, 72)),
	})
	fade.Parent = sky
	local far, near, front = Look.box(sky, 0, 0, 0, 0), Look.box(sky, 0, 0, 0, 0), Look.box(sky, 0, 0, 0, 0)
	for _, layer in ipairs({ far, near, front }) do layer.Size = UDim2.fromScale(1, 1) end
	local dashes, train, width, high, road = {}, nil, 0, 0, 0
	function scene.fit()
		width, high = sky.AbsoluteSize.X, sky.AbsoluteSize.Y
		if width < 2 then return end
		for _, layer in ipairs({ far, near, front }) do layer:ClearAllChildren() end
		dashes = {}
		local u = high / 630
		road = high * 0.84
		-- The sun, with the cuts of a shutter
		local sun = Look.box(far, width * 0.66, high * 0.3, 250 * u, 250 * u, Look.Amber)
		Hud.round(sun, 125 * u)
		local glow = Instance.new("UIGradient")
		glow.Rotation, glow.Color = 90, ColorSequence.new(rgb(255, 206, 92), rgb(255, 92, 52))
		glow.Parent = sun
		-- Two rows of buildings. The same city every time.
		local chance = Random.new(7)
		for row = 1, 2 do
			local layer, x = row == 1 and far or near, -20 * u
			local colour = row == 1 and rgb(40, 48, 140) or rgb(14, 20, 64)
			while x < width + 20 * u do
				local w = chance:NextInteger(38, 92) * u
				local h = chance:NextInteger(row == 1 and 130 or 70, row == 1 and 270 or 190) * u
				Look.box(layer, x, road - h, w + 1, h, colour)
				if chance:NextNumber() < 0.3 then Look.box(layer, x + w * 0.5, road - h - 26 * u, math.max(2 * u, 1), 26 * u, colour) end
				if row == 2 then
					for _ = 1, 4 do
						local lit = Look.box(layer, x + chance:NextInteger(6, math.max(math.floor(w / u) - 12, 7)) * u, road - h + chance:NextInteger(10, 60) * u, 5 * u, 7 * u, Look.Amber)
						lit.BackgroundTransparency = 0.25
					end
				end
				x = x + w
			end
		end
		-- The elevated line
		local deck = road - 46 * u
		Look.box(front, 0, deck, width, 9 * u, Look.Ink)
		for x = 40 * u, width, 150 * u do Look.box(front, x, deck, 10 * u, road - deck, Look.Ink) end
		train = Look.box(front, -400 * u, deck - 22 * u, 330 * u, 20 * u, rgb(222, 228, 242))
		for i = 0, 17 do Look.box(train, (8 + i * 18) * u, 5 * u, 12 * u, 7 * u, rgb(255, 214, 120)) end
		for i = 1, 2 do Look.box(train, i * 110 * u, 0, 2 * u, 20 * u, Look.Ink) end
		-- The road, its edge line and its dashes
		Look.box(front, 0, road, width, high - road + 2, Look.Ink)
		Look.box(front, 0, road, width, 3 * u, Look.Amber)
		for i = 1, math.ceil(width / (150 * u)) + 1 do
			dashes[i] = Look.strip(front, (i - 1) * 150 * u, road + (high - road) * 0.5, 84 * u, 6 * u, Look.Paper)
			dashes[i].BackgroundTransparency = 0.1
		end
	end
	local at = 0
	function scene.step(dt)
		if width < 2 or #dashes == 0 then return end
		local u = high / 630
		at = at + dt
		for i, d in ipairs(dashes) do
			local x = d.Position.X.Offset - 330 * u * speed * dt
			if x < -100 * u then x = x + #dashes * 150 * u end
			d.Position = UDim2.fromOffset(x, d.Position.Y.Offset)
		end
		train.Position = UDim2.fromOffset(width + 100 * u - (at * 120 % 2000) / 2000 * (width + 560 * u), train.Position.Y.Offset)
	end
	function scene.busy(now) speed = now and 3 or 1 end
	-- The layers shift a little with the cursor: x, y from -1 to 1
	function scene.lean(x, y)
		far.Position, near.Position = UDim2.fromOffset(-x * 5, -y * 2), UDim2.fromOffset(-x * 11, -y * 3)
	end
	return scene
end

-- Slanted bars that sweep over the screen. half() runs while all is covered; then they leave on the other side.
function Look.sweep(parent, half)
	local layer = Look.box(parent, 0, 0, 0, 0)
	layer.Name, layer.Size, layer.ZIndex = "Sweep", UDim2.fromScale(1, 1), 50
	local colours = { Look.Amber, Look.Paper, Look.Cobalt, Look.Ink }
	local bars = {}
	for i, colour in ipairs(colours) do
		local bar = Look.slant(Look.box(layer, 0, 0, 0, 0, colour))
		bar.Size, bar.Position, bar.ZIndex = UDim2.fromScale(1.8, 1.02), UDim2.fromScale(-2, -0.01), 50 + i
		bars[i] = bar
		task.delay((i - 1) * 0.045, function() Look.move(bar, 0.3, { Position = UDim2.fromScale(-0.4, -0.01) }, Enum.EasingStyle.Quad) end)
	end
	Sounds.play("sweep")
	task.wait(0.46)
	half()
	task.wait(0.05)
	for i = #bars, 1, -1 do
		task.delay((#bars - i) * 0.045, function() Look.move(bars[i], 0.32, { Position = UDim2.fromScale(1.4, -0.01) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In) end)
	end
	task.delay(0.6, function() layer:Destroy() end)
end

return Look
