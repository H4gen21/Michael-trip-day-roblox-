-- The garage of the main menu: the vehicle on a turntable, its colours, what it can do, and the other vehicles in a row below.
-- It takes any number of vehicles; see MainMenu.start for what each of them has to bring.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Look = require(ReplicatedStorage:WaitForChild("MenuLook"))
local Sounds = require(ReplicatedStorage:WaitForChild("MenuSounds"))
local Graphics = require(ReplicatedStorage:WaitForChild("Graphics"))
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Garage = {}

local CARD_W, CARD_H = 164, 104
local TURN = 14 -- degrees per second that the turntable turns by itself, on High graphics
local FACING = 38 -- degrees: the front of the vehicle half towards the player

-- Puts a vehicle in a view, with the camera so that all of it shows. Returns aim(degrees, closer), which turns the camera.
function Garage.stand(view, vehicle, stage)
	local world = view:FindFirstChildOfClass("WorldModel") or Instance.new("WorldModel")
	world:ClearAllChildren()
	world.Parent = view
	local low, high = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in ipairs(vehicle.build()) do
		p.Anchored, p.Parent = true, world
		local half = p.Size / 2
		local c = p.CFrame
		local reach = Vector3.new(
			math.abs(c.RightVector.X) * half.X + math.abs(c.UpVector.X) * half.Y + math.abs(c.LookVector.X) * half.Z,
			math.abs(c.RightVector.Y) * half.X + math.abs(c.UpVector.Y) * half.Y + math.abs(c.LookVector.Y) * half.Z,
			math.abs(c.RightVector.Z) * half.X + math.abs(c.UpVector.Z) * half.Y + math.abs(c.LookVector.Z) * half.Z
		)
		low, high = low:Min(c.Position - reach), high:Max(c.Position + reach)
	end
	if low.X > high.X then low, high = Vector3.new(-2, 0, -2), Vector3.new(2, 3, 2) end
	local middle, size = (low + high) / 2, high - low
	local flat = math.sqrt(size.X ^ 2 + size.Z ^ 2) / 2
	if stage then
		-- A round floor with a bright edge, and the shadow under the vehicle
		for _, d in ipairs({ { flat * 1.3, 0.3, 0.22, Look.Amber }, { flat * 1.26, 0.3, 0.2, Color3.fromRGB(24, 32, 78) }, { flat * 0.98, 0.02, 0.19, Color3.fromRGB(12, 16, 44) } }) do
			local disc = Instance.new("Part")
			disc.Shape, disc.Anchored, disc.Material = Enum.PartType.Cylinder, true, Enum.Material.SmoothPlastic
			disc.Color, disc.Size = d[4], Vector3.new(d[2], d[1] * 2, d[1] * 2)
			disc.CFrame = CFrame.new(middle.X, low.Y - d[3] + (d[2] < 0.1 and 0.2 or 0), middle.Z) * CFrame.Angles(0, 0, math.pi / 2)
			disc.Parent = world
		end
	end
	local camera = view.CurrentCamera or Instance.new("Camera")
	camera.FieldOfView, camera.Parent, view.CurrentCamera = 24, view, camera
	view.Ambient, view.LightColor, view.LightDirection = Color3.fromRGB(150, 156, 178), Color3.fromRGB(255, 246, 232), Vector3.new(-0.6, -1, 0.5)
	if stage then -- room for the floor as well
		local under = flat * 0.27 + 0.3
		middle, size = middle - Vector3.new(0, under / 2, 0), size + Vector3.new(0, under, 0)
	end
	-- low: the vehicle stands at the lower edge of the view instead of in the middle
	return function(degrees, closer, low)
		local box = view.AbsoluteSize
		local wide = box.Y > 0 and box.X / box.Y or 1.6
		local lens = math.tan(math.rad(camera.FieldOfView / 2))
		local away = math.max(flat * (stage and 1.3 or 1) / (lens * wide), (size.Y / 2 + flat * (stage and 0.06 or 0.2)) / lens) * 1.08 / (closer or 1) + flat * 0.4
		local a = math.rad(degrees)
		local middle = low and middle + Vector3.new(0, math.max((away - flat * 0.7) * lens - size.Y / 2 - flat * 0.14, 0), 0) or middle
		local from = middle + Vector3.new(math.sin(a) * math.cos(0.2), math.sin(0.2), -math.cos(a) * math.cos(0.2)) * away
		camera.CFrame = CFrame.lookAt(from, middle)
	end
end

-- Seconds from 0 to this many km/h, with the numbers the game drives with
local function seconds(id, kmh)
	local v, t = 0, 0
	while v * 3.6 < kmh and t < 60 do
		v, t = v + VehicleSpecs.pull(id, v * 3.6) * 0.05, t + 0.05
	end
	return t
end

-- hooks.next(number), hooks.back()
function Garage.new(back, page, hooks)
	local this = { picked = 1 }
	local vehicles = {}

	-- Behind everything: ink, a wide slanted band in cobalt and a thin one in the colour of the vehicle
	local wall = Look.box(back, 0, 0, 0, 0, Look.Ink)
	wall.Name, wall.Size, wall.Visible, wall.ClipsDescendants = "Garage", UDim2.fromScale(1, 1), false, true
	local band = Look.slant(Look.box(wall, 0, 0, 0, 0, Look.Cobalt))
	band.Position, band.Size = UDim2.fromScale(0.3, 0), UDim2.fromScale(0.62, 1)
	local depth = Look.slant(Look.box(wall, 0, 0, 0, 0, Look.Night))
	depth.Position, depth.Size = UDim2.fromScale(0.72, 0), UDim2.fromScale(0.6, 1)
	local streak = Look.slant(Look.box(wall, 0, 0, 0, 0, Look.Amber))
	streak.Position, streak.Size = UDim2.fromScale(0.26, 0), UDim2.fromScale(0.24, 1)
	local ghost = Look.text(wall, "", 100, Look.Paper, Look.Heavy, Enum.TextXAlignment.Center) -- its name once more, very large
	ghost.TextTransparency, ghost.TextTruncate, ghost.Rotation = 0.86, Enum.TextTruncate.None, -8
	ghost.Size, ghost.Position = UDim2.fromScale(1.2, 0.5), UDim2.fromScale(-0.02, 0.14)

	local view = Instance.new("ViewportFrame")
	view.Name, view.BackgroundTransparency, view.Parent = "Turntable", 1, page
	local touchpad = Instance.new("TextButton") -- takes the dragging
	touchpad.Name, touchpad.Text, touchpad.BackgroundTransparency, touchpad.AutoButtonColor = "Drag", "", 1, false
	touchpad.Parent = page

	local title = Look.strip(page, 0, 0, 190, 44, Look.Paper)
	local titleText = Look.text(title, "GARAGE", 28, Look.Ink, Look.Heavy, Enum.TextXAlignment.Center)
	titleText.Size = UDim2.fromScale(1, 1)
	local count = Look.text(page, "", 18, Look.Mist, Look.Heavy)
	local name = Look.text(page, "", 54, Look.Paper, Look.Heavy)
	name.Name = "Name"
	local shade = Look.box(page, 0, 0, 0, 0, Look.Ink) -- behind the colours and the numbers on an upright screen
	shade.BackgroundTransparency = 0.2
	local colourTitle = Look.text(page, "COLOUR", 15, Look.Mist, Look.Heavy)
	local colourName = Look.text(page, "", 18, Look.Paper, Look.Bold)
	colourName.Name = "Colour"
	local turnHint = Look.text(page, "", 14, Look.Mist, Look.Plain, Enum.TextXAlignment.Right)

	-- What it can do
	local sheet = Look.box(page, 0, 0, 290, 190)
	sheet.Name = "Specs"
	local lines = {}
	for i, label in ipairs({ "TOP SPEED", "0 TO 60 KM/H", "BRAKES" }) do
		local y = (i - 1) * 62
		local l = Look.text(sheet, label, 15, Look.Paper, Look.Heavy)
		Look.put(l, 10, y, 180, 20)
		local value = Look.text(sheet, "", 22, Look.Paper, Look.Heavy, Enum.TextXAlignment.Right)
		Look.put(value, 120, y - 6, 166, 28)
		local track = Look.strip(sheet, 0, y + 24, 290, 14, Look.Ink)
		track.BackgroundTransparency = 0.35
		local bar = Look.strip(sheet, 0, y + 24, 20, 14, Look.Amber)
		lines[i] = { value = value, bar = bar }
	end

	local row = Instance.new("ScrollingFrame")
	row.Name, row.BackgroundTransparency, row.BorderSizePixel, row.ScrollBarThickness = "Vehicles", 1, 0, 3
	row.ScrollBarImageColor3, row.ScrollingDirection, row.CanvasSize = Look.Amber, Enum.ScrollingDirection.X, UDim2.new()
	row.Parent = page
	local cards, dabs = {}, {}

	local backStrip = Look.labelled(page, "BACK", nil, function() hooks.back() end, "back")
	local nextStrip, nextLabel = Look.labelled(page, "CHOOSE START", "main", function() hooks.next(this.picked) end)

	local aim, angle, rested, dirty = nil, FACING, 0, false
	local function stand()
		aim = Garage.stand(view, vehicles[this.picked], true)
		dirty = true
	end
	local function paintDabs()
		local v = vehicles[this.picked]
		local n = #v.paints > 0 and v.painted()
		for i, d in ipairs(dabs) do d.mark(i == n) end
		colourName.Text = n and v.paints[n].Name or "The colours of its line"
		local p = n and v.paints[n].paint
		Look.move(streak, 0.25, { BackgroundColor3 = p and Color3.fromRGB(p[1], p[2], p[3]) or Look.Sky })
	end
	local function paint(n)
		local v = vehicles[this.picked]
		if not v.paints[n] then return end
		v.paint(n)
		paintDabs()
		stand()
		this.card(this.picked)
	end

	local arrangeDabs
	local function fitGhost() -- a long name is smaller, so that all of it is on the screen
		local w = back.AbsoluteSize.X
		local times = math.max(math.min(math.clamp(w / 700, 1, 3), w * 1.1 / (math.max(#ghost.Text, 1) * 78)), 0.5)
		Look.enlarge(ghost, times)
		ghost.Size = UDim2.fromScale(1.2 / times, 0.5 / times)
	end
	local nextWords = "CHOOSE START"
	function this.say(words) nextLabel.Text = words end -- until another vehicle is picked
	function this.pick(i, quiet)
		if not vehicles[i] then return end
		nextLabel.Text = nextWords
		local before = this.picked
		this.picked = i
		local v = vehicles[i]
		name.Text, ghost.Text, count.Text = v.name:upper(), v.name:upper(), string.format("%d / %d", i, #vehicles)
		fitGhost()
		for k, c in ipairs(cards) do c.mark(k == i) end
		for _, d in ipairs(dabs) do d.strip:Destroy() end
		dabs = {}
		for k, p in ipairs(v.paints) do
			local edge = Look.strip(page, 0, 0, 50, 44, Look.Paper)
			edge.Name = "Colour " .. p.Name
			local fill = Look.strip(edge, 5, 4, 40, 36, Color3.fromRGB(p.paint[1], p.paint[2], p.paint[3]))
			local d = { strip = edge, x = 0, y = 0 }
			local on = false
			function d.mark(now)
				on = now
				edge.BackgroundColor3 = now and Look.Amber or Look.Paper
				edge.BackgroundTransparency = now and 0 or 0.65
				Look.move(edge, 0.12, { Position = UDim2.fromOffset(d.x, d.y - (now and 5 or 0)) })
			end
			local b = Look.button(fill, "Button", function(lit)
				edge.BackgroundTransparency = (lit or on) and 0 or 0.65
			end, function()
				Sounds.play("pick")
				paint(k)
			end)
			b.button.Size = UDim2.fromScale(1, 1)
			dabs[k] = d
		end
		arrangeDabs()
		paintDabs()
		stand()
		-- It comes in from the side it was on in the row
		if not quiet and before ~= i then
			local side = i > before and 1 or -1
			local home = this.viewAt
			view.Position = UDim2.fromOffset(home[1] + side * 260, home[2])
			view.ImageTransparency = 1
			Look.move(view, 0.35, { Position = UDim2.fromOffset(home[1], home[2]), ImageTransparency = 0 })
			angle, rested = FACING, 0
		end
		local top, time, brakes = v.top or VehicleSpecs.of(v.engine).top, seconds(v.engine, 60), VehicleSpecs.of(v.engine).brakes
		for k, now in ipairs({
			{ string.format("%d km/h", math.floor(top + 0.5)), top / 200 },
			{ string.format("%.1f s", time), 1 - (time - 1.5) / 14 },
			{ string.format("%.1f m/s²", brakes), brakes / 10 },
		}) do
			lines[k].value.Text = now[1]
			Look.move(lines[k].bar, 0.4, { Size = UDim2.fromOffset(290 * math.clamp(now[2], 0.08, 1), 14) })
		end
		local x = (i - 1) * (CARD_W + 8)
		local wide = row.Size.X.Offset
		if x < row.CanvasPosition.X / this.unit or x + CARD_W > row.CanvasPosition.X / this.unit + wide then
			Look.move(row, 0.25, { CanvasPosition = Vector2.new(math.max(x - (wide - CARD_W) / 2, 0) * this.unit, 0) })
		end
	end

	-- The picture on a card, made once and again after a new colour
	function this.card(i)
		local c, v = cards[i], vehicles[i]
		c.aim = Garage.stand(c.view, v, false)
		c.aim(FACING, v.long and 1.12 or 1.45) -- a motorbike leaves more room around it
	end
	function this.fill(list)
		vehicles = list
		for i, v in ipairs(list) do
			local strip = Look.strip(row, (i - 1) * (CARD_W + 8), 8, CARD_W, CARD_H, Look.Dusk)
			strip.Name = "Vehicle " .. v.name
			local picture = Instance.new("ViewportFrame")
			picture.BackgroundTransparency, picture.Position, picture.Size = 1, UDim2.fromOffset(18, 2), UDim2.fromOffset(CARD_W - 32, CARD_H - 30)
			picture.Parent = strip
			local label = Look.text(strip, v.name, 14, Look.Paper, Look.Heavy, Enum.TextXAlignment.Center)
			Look.put(label, 10, CARD_H - 28, CARD_W - 26, 22)
			local on = false
			local c = { view = picture }
			function c.mark(now)
				on = now
				Look.move(strip, 0.15, { BackgroundColor3 = now and Look.Amber or Look.Dusk, Position = UDim2.fromOffset((i - 1) * (CARD_W + 8), now and 0 or 8) })
				label.TextColor3 = now and Look.Ink or Look.Paper
			end
			local b = Look.button(strip, "Button", function(lit)
				if on then return end
				Look.move(strip, 0.12, { BackgroundColor3 = lit and Look.Paper or Look.Dusk })
				label.TextColor3 = lit and Look.Ink or Look.Paper
			end, function()
				Sounds.play("pick")
				this.pick(i)
			end)
			b.button.Size = UDim2.fromScale(1, 1)
			cards[i] = c
			v.later(function() -- the store model has arrived
				if c.aim then this.card(i) end
				if wall.Visible and this.picked == i then stand() end
			end)
		end
		row.CanvasSize = UDim2.fromOffset(#list * (CARD_W + 8), 0)
	end

	function this.fit(w, h, unit, upright)
		this.unit = unit
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		turnHint.Text = touch and "Drag to look around it" or "Drag to look around it.   Arrow keys: vehicle and colour.   Enter: choose start."
		local foot = h - CARD_H - 34
		Look.put(title, 28, 14)
		Look.put(count, 232, 24, 100, 24)
		shade.Visible, turnHint.Visible = upright, not upright
		if upright then
			name.TextSize = 40
			Look.put(shade, 0, 120 + h * 0.36, w, foot - 76 - 120 - h * 0.36)
			Look.put(name, 28, 68, w - 56, 50)
			this.viewAt = { 0, 120 }
			Look.put(view, 0, 120, w, h * 0.36)
			local y = 130 + h * 0.36
			Look.put(colourTitle, 32, y, 90, 20)
			Look.put(colourName, 128, y - 2, w - 160, 24)
			this.dabsAt = { 28, y + 32, w - 56 }
			Look.put(sheet, 32, y + 96)
			Look.put(row, 16, foot - 66, w - 32, CARD_H + 18)
			Look.put(backStrip, 20, h - 62, 130, 50)
			Look.put(nextStrip, 160, h - 62, w - 180, 50)
		else
			name.TextSize = 54
			Look.put(name, 28, 66, w * 0.62, 66)
			this.viewAt = { w * 0.16, 74 }
			Look.put(view, w * 0.16, 74, w * 0.62, foot - 74)
			Look.put(colourTitle, 36, 150, 120, 20)
			Look.put(colourName, 36, 170, 230, 24)
			this.dabsAt = { 30, 206, 176 }
			Look.put(sheet, w - 326, 150)
			Look.put(turnHint, w - 660, 26, 630, 20)
			Look.put(row, 20, foot, w - 300, CARD_H + 18)
			Look.put(nextStrip, w - 264, foot + 8, 240, 56)
			Look.put(backStrip, w - 264, foot + 72, 240, 40)
		end
		Look.put(touchpad, view.Position.X.Offset, view.Position.Y.Offset, view.Size.X.Offset, view.Size.Y.Offset)
		fitGhost()
		arrangeDabs()
		dirty = true
	end
	function arrangeDabs()
		local at = this.dabsAt
		if not at then return end
		local across = math.max(math.floor(at[3] / 56), 1)
		for k, d in ipairs(dabs) do
			d.x, d.y = at[1] + ((k - 1) % across) * 56 - math.floor((k - 1) / across) * 15, at[2] + math.floor((k - 1) / across) * 52
			Look.put(d.strip, d.x, d.y)
		end
	end

	-- Turning it by hand
	local held
	touchpad.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then held = { input, input.Position.X } end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if held and (input == held[1] or held[1].UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
			angle, rested, dirty = angle - (input.Position.X - held[2]) * 0.45, 0, true
			held[2] = input.Position.X
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if held and input.UserInputType == held[1].UserInputType then held = nil end
	end)

	function this.step(dt)
		rested = rested + dt
		if not held and rested > 2.5 and Graphics.get() == "High" then angle, dirty = angle + TURN * dt, true end
		if aim and dirty then
			aim(angle, 1)
			dirty = false
		end
	end
	function this.show(on, mode)
		wall.Visible = on
		nextWords = mode == "Race" and "TO THE LOBBY" or "CHOOSE START"
		nextLabel.Text = nextWords
		if not on then
			held = nil
			return
		end
		this.pick(this.picked, true)
		-- One picture at a time, so that the screen does not stand still
		task.spawn(function()
			for i, c in ipairs(cards) do
				if not c.aim then
					task.wait()
					this.card(i)
				end
			end
		end)
	end
	function this.key(way)
		if way == "left" or way == "right" then
			Sounds.play("hover")
			this.pick((this.picked - 1 + (way == "right" and 1 or -1)) % #vehicles + 1)
		elseif way == "up" or way == "down" then
			local v = vehicles[this.picked]
			if #v.paints == 0 then return end
			Sounds.play("hover")
			paint((v.painted() - 1 + (way == "down" and 1 or -1)) % #v.paints + 1)
		elseif way == "go" then
			Sounds.play("pick")
			hooks.next(this.picked)
		elseif way == "back" then
			Sounds.play("back")
			hooks.back()
		end
	end
	return this
end

return Garage
