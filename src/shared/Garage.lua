-- The garage of the main menu: the vehicle in a dark studio with real lights, what it can do and its colours on the right, and
-- the other vehicles in a row below. It takes any number of vehicles; see MainMenu.start for what each of them has to bring.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Look = require(ReplicatedStorage:WaitForChild("MenuLook"))
local Sounds = require(ReplicatedStorage:WaitForChild("MenuSounds"))
local Graphics = require(ReplicatedStorage:WaitForChild("Graphics"))
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Garage = {}

local CARD_W, CARD_H, GAP = 132, 82, 8
local PANEL = 290 -- width of what is on the right
local TURN = 9 -- degrees per second that the vehicle turns by itself, on High graphics
local FACING = 40 -- degrees: the front of the vehicle half towards the player
local FIELD = 28 -- of the camera, in degrees
local STUDIO = Vector3.new(0, 3000, 0) -- high over the map, where nothing else is

-- The parts of a vehicle around the middle of its wheels: { part, CFrame } each, and how large it is
local function gather(vehicle)
	local list = {}
	local low, high = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in ipairs(vehicle.build()) do
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		local half, c = p.Size / 2, p.CFrame
		local function reach(a) return math.abs(c.RightVector[a]) * half.X + math.abs(c.UpVector[a]) * half.Y + math.abs(c.LookVector[a]) * half.Z end
		local far = Vector3.new(reach("X"), reach("Y"), reach("Z"))
		if p.Transparency < 1 then low, high = low:Min(c.Position - far), high:Max(c.Position + far) end
		list[#list + 1] = { p, c }
	end
	if low.X > high.X then low, high = Vector3.new(-2, 0, -2), Vector3.new(2, 3, 2) end
	local foot = Vector3.new((low.X + high.X) / 2, low.Y, (low.Z + high.Z) / 2)
	for _, e in ipairs(list) do e[2] = CFrame.new(-foot) * e[2] end
	local size = high - low
	return list, size, math.sqrt(size.X ^ 2 + size.Z ^ 2) / 2
end

-- A small picture of a vehicle, from the side it is best known from
local function picture(view, vehicle)
	local world = view:FindFirstChildOfClass("WorldModel") or Instance.new("WorldModel")
	world:ClearAllChildren()
	local list, size, flat = gather(vehicle)
	if vehicle.coming() then list = {} end -- empty until its detailed model is there
	for _, e in ipairs(list) do e[1].CFrame, e[1].Parent = e[2], world end
	world.Parent = view
	local camera = view.CurrentCamera or Instance.new("Camera")
	camera.FieldOfView, camera.Parent, view.CurrentCamera = 20, view, camera
	view.Ambient, view.LightColor, view.LightDirection = Color3.fromRGB(140, 146, 164), Color3.fromRGB(255, 250, 240), Vector3.new(-0.5, -1, 0.6)
	local lens, a = math.tan(math.rad(10)), math.rad(62)
	local wide = (CARD_W - 20) / (CARD_H - 26)
	local away = math.max((size.Z / 2 * math.sin(a) + size.X / 2 * math.cos(a)) / (lens * wide), size.Y / 2 / lens) * 1.1 + flat * 0.5
	local middle = Vector3.new(0, size.Y / 2, 0)
	camera.CFrame = CFrame.lookAt(middle + Vector3.new(math.sin(a), 0.14, -math.cos(a)) * away, middle)
end

-- The studio: a floor and walls that keep the sun out, a round stand, and lamps. Its size follows the vehicle.
local function studio()
	local this, folder = {}, Instance.new("Folder")
	folder.Name = "MenuStudio"
	local function part(colour)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Locked = true, false, false, false, true
		p.Material, p.Color, p.TopSurface, p.BottomSurface = Enum.Material.SmoothPlastic, colour, Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = folder
		return p
	end
	local dark = Color3.fromRGB(30, 33, 42)
	local floor, wall, roof, front, left, right = part(Color3.fromRGB(38, 41, 51)), part(dark), part(dark), part(dark), part(dark), part(dark)
	-- The round stand under the vehicle, with a thin line of light around it
	local ring, stand = part(Look.Paper), part(Color3.fromRGB(52, 56, 68))
	ring.Material, ring.CastShadow, ring.Shape, stand.Shape = Enum.Material.Neon, false, Enum.PartType.Cylinder, Enum.PartType.Cylinder
	-- While the garage is open the light from everywhere is low (below), so that the lamps show the shape of a vehicle. They stay
	-- weak: strong ones turn every colour into white
	local lamps, level = {}, 1
	for i, l in ipairs({
		{ -1.5, 2.3, -2.1, Color3.fromRGB(255, 244, 228), 0.9, 75 }, -- the main one, from the front left
		{ 2.3, 1.5, -1.2, Color3.fromRGB(176, 200, 255), 0.35, 80 }, -- softer and cooler from the other side
		{ 0.6, 2.4, 2, Color3.fromRGB(255, 255, 255), 1, 80 }, -- from behind, for a bright edge
	}) do
		local p = part(dark)
		p.Transparency, p.CastShadow, p.Size = 1, false, Vector3.new(0.5, 0.5, 0.5)
		local s = Instance.new("SpotLight")
		s.Face, s.Color, s.Brightness, s.Angle, s.Shadows, s.Parent = Enum.NormalId.Front, l[4], l[5], l[6], i == 1, p
		lamps[i] = { p, s, l }
	end
	function this.fit(size, flat)
		local r = math.max(flat, 3)
		local function at(p, x, y, z, w, h, d) p.Size, p.CFrame = Vector3.new(w, h, d), CFrame.new(STUDIO + Vector3.new(x, y, z)) end
		at(wall, 0, r * 3, r * 2.6, r * 16, r * 7, 1)
		-- Long towards the camera, which stands far away on a small screen
		at(roof, 0, r * 6.5, -r * 12, r * 16, 1, r * 30)
		at(front, 0, r * 3, -r * 27, r * 16, r * 7, 1)
		at(left, -r * 8, r * 3, -r * 12, 1, r * 7, r * 30)
		at(right, r * 8, r * 3, -r * 12, 1, r * 7, r * 30)
		-- A cylinder lies on its side, so it is turned up; the vehicle stands at the height 0
		local across, thick = flat * 2.25, math.max(flat * 0.05, 0.12)
		local up = CFrame.Angles(0, 0, math.pi / 2)
		at(floor, 0, -0.5 - thick, -r * 12, r * 16, 1, r * 30)
		stand.Size, stand.CFrame = Vector3.new(thick, across, across), CFrame.new(STUDIO - Vector3.new(0, thick / 2, 0)) * up
		ring.Size, ring.CFrame = Vector3.new(thick * 0.3, across * 1.012, across * 1.012), CFrame.new(STUDIO - Vector3.new(0, thick * 0.55, 0)) * up
		for _, l in ipairs(lamps) do
			local spot = STUDIO + Vector3.new(l[3][1], l[3][2], l[3][3]) * r
			l[1].CFrame = CFrame.lookAt(spot, STUDIO + Vector3.new(0, size.Y * 0.4, 0))
			l[2].Range = math.min(r * 6, 60)
			l[2].Brightness = l[3][5] * (r < 5.5 and 1.6 or level) -- motorbikes are small and mostly black
		end
	end
	local parts, frames, goals = {}, {}, {}
	function this.stand(list)
		for _, p in ipairs(parts) do p:Destroy() end
		parts, frames, goals = {}, {}, {}
		local most = 0
		for i, e in ipairs(list) do
			local p = e[1]
			parts[i], frames[i], p.Parent = p, e[2], folder
			-- Black paint gets more light than white. The paint is the colour of the biggest part that has a gloss.
			local big = p.Size.X * p.Size.Y * p.Size.Z
			if big > most and p:FindFirstChild("Finish") then
				most, level = big, 1.9 - 1.6 * (0.3 * p.Color.R + 0.6 * p.Color.G + 0.1 * p.Color.B) ^ 0.6
			end
		end
		if most == 0 then level = 1 end
	end
	function this.turn(degrees)
		local spot = CFrame.new(STUDIO) * CFrame.Angles(0, math.rad(degrees), 0)
		for i, c in ipairs(frames) do goals[i] = spot * c end
		if #parts > 0 then workspace:BulkMoveTo(parts, goals, Enum.BulkMoveMode.FireCFrameChanged) end
	end
	local was -- the light from everywhere before the garage opened
	function this.show(on)
		folder.Parent = on and workspace or nil
		if on and not was then
			was = { Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.Brightness }
			Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.Brightness = Color3.fromRGB(52, 55, 64), Color3.fromRGB(52, 55, 64), 1.5
		elseif was and not on then
			Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.Brightness = was[1], was[2], was[3]
			was = nil
		end
	end
	return this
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
	local vehicles, room = {}, studio()

	local touchpad = Instance.new("TextButton") -- takes the dragging
	touchpad.Name, touchpad.Text, touchpad.BackgroundTransparency, touchpad.AutoButtonColor = "Drag", "", 1, false
	touchpad.Parent = page
	local header = Look.header(page, "Play", "Garage")

	-- On the right: the name, what it can do, the colours, and on to the next screen
	local panel = Look.box(page, 0, 0, PANEL, 360)
	panel.Name = "Panel"
	local shade = Look.box(panel, -20, -16, PANEL + 40, 100, Look.Ink, 0.25) -- on an upright screen
	shade.ZIndex = 0
	local kind = Look.text(panel, "", 15, Look.Mist, Look.Plain)
	local name = Look.text(panel, "", 40, Look.Paper, Look.Heavy)
	name.Name = "Name"
	local lines = {}
	for i, label in ipairs({ "Top speed", "0 to 60 km/h", "Braking" }) do
		local value = Look.text(panel, "", 18, Look.Paper, Look.Bold, Enum.TextXAlignment.Right)
		lines[i] = { label = Look.text(panel, label, 16, Look.Mist, Look.Plain), value = value, track = Look.box(panel, 0, 0, PANEL, 2, Look.Paper, 0.84), part = 0.05 }
		lines[i].bar = Look.box(lines[i].track, 0, 0, 0, 2, Look.Paper)
	end
	local colourTitle, colourName = Look.text(panel, "Colour", 16, Look.Mist, Look.Plain), Look.text(panel, "", 16, Look.Paper, Look.Bold, Enum.TextXAlignment.Right)
	colourName.Name = "Colour"
	local nextBox, nextLabel = Look.labelled(panel, "Choose start", "main", function() hooks.next(this.picked) end)
	local dabs, paintsAt = {}, 238 -- the colours, and their height
	-- tight: closer together, for a phone. Returns where it ends
	local function lay(wide, tight)
		local step, y = tight and 34 or 42, tight and 66 or 78
		Look.put(kind, 0, 0, wide, 20)
		Look.put(name, 0, 18, wide, 46)
		for _, l in ipairs(lines) do
			Look.put(l.label, 0, y, 160, 22)
			Look.put(l.value, 120, y, wide - 120, 22)
			Look.put(l.track, 0, y + 25, wide, 2)
			y = y + step
		end
		Look.put(colourTitle, 0, y, 80, 22)
		Look.put(colourName, 80, y, wide - 80, 22)
		paintsAt = y + (tight and 24 or 30)
		for _, d in ipairs(dabs) do d.box.Position = UDim2.fromOffset(d.box.Position.X.Offset, paintsAt) end
		local foot = paintsAt + (tight and 40 or 56)
		Look.put(nextBox, 0, foot, wide, tight and 42 or 46)
		return foot + (tight and 42 or 46)
	end

	local row = Instance.new("ScrollingFrame")
	row.Name, row.BackgroundTransparency, row.BorderSizePixel, row.ScrollBarThickness = "Vehicles", 1, 0, 0
	row.ScrollingDirection, row.CanvasSize, row.Parent = Enum.ScrollingDirection.X, UDim2.new(), page
	local count = Look.text(page, "", 15, Look.Mist, Look.Plain, Enum.TextXAlignment.Right)
	local keys = Look.keys(page, {
		{ "Enter", "Select", function() hooks.next(this.picked) end },
		{ "Backspace", "Back", function() hooks.back() end, touch = true, sound = "back" },
		{ "Arrows", "Vehicle and colour" },
		{ "Drag", "Turn it" },
	})
	local cards = {}

	local angle, rested, dirty, size, flat = FACING, 0, false, Vector3.new(4, 4, 8), 4
	local wait = Look.text(page, "Loading the model", 18, Look.Mist, Look.Plain, Enum.TextXAlignment.Center)
	wait.Visible = false
	local function stand()
		local list
		list, size, flat = gather(vehicles[this.picked])
		wait.Visible = vehicles[this.picked].coming()
		if wait.Visible then list = {} end -- the stand stays empty until the detailed model is there
		room.stand(list)
		room.fit(size, flat)
		dirty = true
	end
	local function paintDabs()
		local v = vehicles[this.picked]
		local n = #v.paints > 0 and v.painted()
		for i, d in ipairs(dabs) do d.mark(i == n) end
		colourName.Text = n and v.paints[n].Name or "Of its line"
	end
	local function paint(n)
		local v = vehicles[this.picked]
		if not v.paints[n] then return end
		v.paint(n)
		paintDabs()
		stand()
		this.card(this.picked)
	end

	local nextWords = "Choose start"
	function this.say(words) nextLabel.Text = words end -- until another vehicle is picked
	function this.pick(i, quiet)
		if not vehicles[i] then return end
		nextLabel.Text = nextWords
		local before = this.picked
		this.picked = i
		local v = vehicles[i]
		name.Text, kind.Text, count.Text = v.name, v.kind or "", i .. " of " .. #vehicles
		name.TextSize = #v.name > 14 and 32 or 40
		for k, c in ipairs(cards) do c.mark(k == i) end
		for _, d in ipairs(dabs) do d.box:Destroy() end
		dabs = {}
		for k, p in ipairs(v.paints) do
			local b = Look.box(panel, (k - 1) * 40, paintsAt, 30, 30, Color3.fromRGB(p.paint[1], p.paint[2], p.paint[3]))
			b.Name = "Colour " .. p.Name
			local edge, on = Look.edge(b, 1), false
			local d = { box = b }
			local function draw(lit)
				edge.Thickness, edge.Color = on and 3 or lit and 2 or 1, on and Look.Amber or Look.Paper
				edge.Transparency = (on or lit) and 0 or 0.6
			end
			function d.mark(now)
				on = now
				draw(false)
			end
			Look.button(b, "Button", draw, function()
				Sounds.play("pick")
				paint(k)
			end)
			dabs[k] = d
		end
		paintDabs()
		stand()
		if not quiet and before ~= i then angle, rested = FACING + (i > before and 24 or -24), 0 end
		this.goal = not quiet and FACING or nil -- it turns in to where it stands
		local top, time, brakes = v.top or VehicleSpecs.of(v.engine).top, seconds(v.engine, 60), VehicleSpecs.stop(v.engine)
		for k, now in ipairs({
			{ string.format("%d km/h", math.floor(top + 0.5)), top / 200 },
			{ string.format("%.1f s", time), 1 - (time - 1.5) / 14 },
			{ string.format("%.1f m/s²", brakes), brakes / 12 },
		}) do
			lines[k].value.Text = now[1]
			Look.move(lines[k].bar, 0.35, { Size = UDim2.new(math.clamp(now[2], 0.05, 1), 0, 0, 2) })
		end
		local x, unit = (i - 1) * (CARD_W + GAP), this.unit or 1
		local wide = row.Size.X.Offset
		if x < row.CanvasPosition.X / unit or x + CARD_W > row.CanvasPosition.X / unit + wide then
			Look.move(row, 0.25, { CanvasPosition = Vector2.new(math.max(x - (wide - CARD_W) / 2, 0) * unit, 0) })
		end
	end

	-- The picture on a card, made once and again after a new colour
	function this.card(i)
		picture(cards[i].view, vehicles[i])
		cards[i].made = true
	end
	function this.fill(list)
		vehicles = list
		for i, v in ipairs(list) do
			local box = Look.box(row, (i - 1) * (CARD_W + GAP) + 2, 2, CARD_W, CARD_H, Look.Ink, 0.4)
			box.Name = "Vehicle " .. v.name
			local view = Instance.new("ViewportFrame")
			view.BackgroundTransparency, view.Position, view.Size, view.Parent = 1, UDim2.fromOffset(10, 4), UDim2.fromOffset(CARD_W - 20, CARD_H - 28), box
			local label = Look.text(box, v.name, 14, Look.Mist, Look.Plain)
			Look.put(label, 10, CARD_H - 24, CARD_W - 16, 20)
			local edge, on = Look.edge(box, 2), false
			edge.Enabled = false
			local c = { view = view }
			function c.mark(now)
				on = now
				edge.Enabled, box.BackgroundTransparency = now, now and 0.15 or 0.4
				label.TextColor3, label.FontFace = now and Look.Paper or Look.Mist, now and Look.Bold or Look.Plain
			end
			Look.button(box, "Button", function(lit)
				if on then return end
				box.BackgroundTransparency, label.TextColor3 = lit and 0.15 or 0.4, lit and Look.Paper or Look.Mist
			end, function()
				Sounds.play("pick")
				this.pick(i)
			end)
			cards[i] = c
			local function again()
				if c.made then this.card(i) end
				if this.open and this.picked == i then stand() end
			end
			v.later(again) -- the store model has arrived
			-- Roblox does not give it: then the part-built one is better than nothing
			if v.coming() then task.delay(121, again) end -- a second after VehicleMeshes stops waiting
		end
		row.CanvasSize = UDim2.fromOffset(#list * (CARD_W + GAP), 0)
	end

	local free = { 0, 0, 1, 1 } -- the part of the screen that the vehicle has for itself, in units
	function this.fit(w, h, unit, upright, side)
		this.unit = unit
		header.fit(side, 12)
		local foot = h - 52 - CARD_H
		shade.Visible = false
		if upright then
			local high = lay(w - 2 * side, true)
			panel.Position = UDim2.fromOffset(side, foot - 22 - high)
			Look.put(row, side, foot - 6, w - 2 * side, CARD_H + 4)
			free = { 0, 44, w, foot - 22 - high - 60 }
		else
			local low = h < 560
			panel.Position = UDim2.fromOffset(w - side - PANEL, low and 8 or 44)
			lay(PANEL, low)
			Look.put(row, side - 2, foot - 2, w - 2 * side + 4, CARD_H + 4)
			free = { side, 40, w - 2 * side - PANEL - 20, foot - 60 }
		end
		count.Visible = not upright
		Look.put(count, w - side - 100, h - 38, 100, 22)
		keys.fit(side, h - 42)
		Look.put(touchpad, free[1], free[2], free[3], free[4])
		Look.put(wait, free[1], free[2] + free[4] * 0.45, free[3], 26)
		dirty = true
	end

	-- Turning it by hand
	local held
	touchpad.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then held = { input, input.Position.X } end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if held and (input == held[1] or held[1].UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
			angle, rested, dirty, this.goal = angle + (input.Position.X - held[2]) * 0.45, 0, true, nil
			held[2] = input.Position.X
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if held and input.UserInputType == held[1].UserInputType then held = nil end
	end)

	function this.step(dt)
		rested = rested + dt
		if this.goal then
			angle, dirty = angle + (this.goal - angle) * math.min(dt * 7, 1), true
			if math.abs(this.goal - angle) < 0.2 then this.goal = nil end
		elseif not held and rested > 3 and Graphics.get() == "High" then
			angle, dirty = angle + TURN * dt, true
		end
		if dirty then
			dirty = false
			room.turn(angle)
		end
	end
	-- Where the camera of the game stands while the garage is open: so that the vehicle fills its part of the screen
	function this.camera()
		local screen, top = back.AbsoluteSize, page.AbsolutePosition - back.AbsolutePosition
		local unit, lens = this.unit or 1, math.tan(math.rad(FIELD / 2))
		local each = math.min(free[3] * unit / (flat * 2.05), free[4] * unit / (size.Y + flat * 0.55)) -- pixels per stud
		local away = screen.Y / (2 * lens * each)
		local x, y = top.X + (free[1] + free[3] / 2) * unit - screen.X / 2, top.Y + (free[2] + free[4] / 2) * unit - screen.Y / 2
		local aim = CFrame.lookAt(STUDIO + Vector3.new(0, size.Y / 2 + away * 0.11, -away), STUDIO + Vector3.new(0, size.Y / 2, 0))
		return aim * CFrame.new(-x / each, y / each, 0), FIELD
	end
	function this.show(on, mode)
		this.open = on
		room.show(on)
		nextWords = mode == "Race" and "To the lobbies" or "Choose start"
		nextLabel.Text = nextWords
		header.set("Play   /   " .. (mode == "Race" and "Race" or "Free roam"), "Garage")
		if not on then
			held = nil
			return
		end
		this.pick(this.picked, true)
		-- One picture at a time, so that the screen does not stand still
		task.spawn(function()
			for i, c in ipairs(cards) do
				if not c.made then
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
