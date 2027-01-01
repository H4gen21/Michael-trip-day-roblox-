-- The map of the main menu where the player picks the start: move the cursor over the map and a marker runs along the ride
-- below it, a click pins it there. Any spot on a ride will do for a motorbike; a bus starts at one of its stops.
-- The list on the left has the same rides and their known places, for a phone and for the keys.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Look = require(ReplicatedStorage:WaitForChild("MenuLook"))
local Sounds = require(ReplicatedStorage:WaitForChild("MenuSounds"))
local RoadMap = require(ReplicatedStorage:WaitForChild("RoadMap"))
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local SpawnMap = {}

local MOST = 700 -- lines on the map at once
local NEAR = 90 -- units from the cursor to a ride that still count
local STOP = 13 -- this close to a known place it goes there
local CLOSEST, WIDEST = 3, 260 -- studs per unit
local LIST = 320 -- width of the list
local REDRAW = 0.08

-- hooks.go(start), hooks.back()
function SpawnMap.new(page, hooks)
	local this = {}
	local area = Instance.new("TextButton")
	area.Name, area.Text, area.AutoButtonColor, area.BackgroundColor3, area.BorderSizePixel = "Map", "", false, Color3.fromRGB(11, 17, 48), 0
	area.ClipsDescendants, area.Parent = true, page
	local canvas = Look.box(area, 0, 0, 0, 0)
	canvas.Size = UDim2.fromScale(1, 1)
	local map = RoadMap.view(canvas, MOST, true, { road = Color3.fromRGB(44, 58, 122), big = Color3.fromRGB(86, 106, 190), ride = Look.Amber })

	-- The marker under the cursor, and the pin where it was clicked
	local function marker(colour, size)
		local m = Look.box(canvas, 0, 0, size, size, colour)
		m.AnchorPoint, m.ZIndex, m.Visible = Vector2.new(0.5, 0.5), 12, false
		Hud.round(m, size)
		local edge = Instance.new("UIStroke")
		edge.Thickness, edge.Color, edge.Parent = 3, Look.Ink, m
		return m
	end
	local ring = marker(Look.Amber, 18)
	ring.BackgroundTransparency, ring.ZIndex = 1, 11
	ring.UIStroke.Color = Look.Amber
	local hover, pin = marker(Look.Paper, 16), marker(Look.Amber, 22)
	pin.ZIndex = 13
	local tag = Look.strip(canvas, 0, 0, 240, 50, Look.Paper)
	tag.Name, tag.ZIndex, tag.Visible = "Tag", 14, false
	local tagName, tagMore = Look.text(tag, "", 17, Look.Ink, Look.Heavy), Look.text(tag, "", 14, Look.Ink, Look.Plain)
	Look.put(tagName, 24, 5, 200, 22)
	Look.put(tagMore, 18, 26, 200, 18)
	tagName.ZIndex, tagMore.ZIndex = 15, 15

	local panel = Look.box(page, 0, 0, LIST, 100, Look.Ink)
	panel.BackgroundTransparency, panel.Active = 0.06, true
	local title = Look.strip(page, 0, 0, 270, 44, Look.Paper)
	local titleText = Look.text(title, "WHERE TO START", 24, Look.Ink, Look.Heavy, Enum.TextXAlignment.Center)
	titleText.Size = UDim2.fromScale(1, 1)
	local rides = Instance.new("ScrollingFrame")
	rides.Name, rides.Parent = "Rides", page
	local stops = Instance.new("ScrollingFrame")
	stops.Name, stops.Parent = "Starts", page
	for _, s in ipairs({ rides, stops }) do
		s.BackgroundTransparency, s.BorderSizePixel, s.ScrollBarThickness, s.ScrollBarImageColor3 = 1, 0, 4, Look.Amber
		s.ScrollingDirection, s.CanvasSize = Enum.ScrollingDirection.Y, UDim2.new()
	end
	local ridesTitle, stopsTitle = Look.text(page, "RIDE", 15, Look.Mist, Look.Heavy), Look.text(page, "START", 15, Look.Mist, Look.Heavy)

	-- What is picked, at the bottom right
	local card = Look.strip(page, 0, 0, 460, 74, Look.Ink)
	card.Active = true
	local cardName, cardMore = Look.text(card, "", 24, Look.Paper, Look.Heavy), Look.text(card, "", 15, Look.Mist, Look.Plain)
	Look.put(cardName, 34, 12, 390, 30)
	Look.put(cardMore, 26, 42, 400, 20)
	local go = Look.labelled(page, "GO", "main", function() if this.start then hooks.go(this.start) end end)
	local back = Look.labelled(page, "BACK", nil, function() hooks.back() end, "back")
	local hint = Look.text(page, "", 14, Look.Paper, Look.Bold, Enum.TextXAlignment.Right)
	hint.TextStrokeTransparency, hint.TextStrokeColor3 = 0.4, Look.Ink

	local racing = false -- whether a race is picked: then the whole ride, from its first start
	local lines, line = {}, 1 -- the rides to pick from: { ride, to, stops = starts, along, total }; the number of the one in use
	local centre, scale, dirty, drawn = { 0, 0 }, 40, true, 0
	local rows, chips = {}, {}
	local size = { 100, 100 }

	local function measure(l)
		if l.along then return end
		local p = l.ride.points
		l.along = { 0 }
		for i = 2, #p do l.along[i] = l.along[i - 1] + math.sqrt((p[i].x - p[i - 1].x) ^ 2 + (p[i].z - p[i - 1].z) ^ 2) end
		l.total = l.along[#p]
	end
	local function left(l, point)
		measure(l)
		return string.format("%.1f km to %s", (l.total - l.along[math.min(point, #l.along)]) / Route.StudsPerMetre / 1000, l.ride.finish)
	end
	local function spot(ride, point) -- where a point is on the map, in units from its middle
		local p = ride.points[point]
		return (p.x - centre[1]) / scale, (p.z - centre[2]) / scale
	end
	local function putAt(object, x, y) object.Position = UDim2.new(0.5, x, 0.5, y) end
	local function place()
		pin.Visible, ring.Visible = this.start ~= nil, this.start ~= nil
		if not this.start then return end
		local x, y = spot(this.start.ride, this.start.point)
		putAt(pin, x, y)
		putAt(ring, x, y)
	end
	local function marks()
		local l, list = lines[line], {}
		local last = l.ride.points[#l.ride.points]
		list[1] = { l.ride.finish, last.x, last.z, Look.Ember }
		for _, s in ipairs(l.stops) do
			local p = l.ride.points[s.point]
			list[#list + 1] = { s.name, p.x, p.z, Look.Sky }
		end
		return list
	end
	local function draw()
		drawn, dirty = os.clock(), false
		canvas.Position = UDim2.new()
		map.draw(centre[1], centre[2], scale, lines[line].ride, marks())
		map.point({ 1e9, 1e9, 0 }, 0, 0, 1) -- no arrow: nobody is on the map yet
		place()
	end
	-- So that all of the ride shows, beside the list
	local function whole()
		local x, u, z, v = math.huge, -math.huge, math.huge, -math.huge
		for _, p in ipairs(lines[line].ride.points) do x, u, z, v = math.min(x, p.x), math.max(u, p.x), math.min(z, p.z), math.max(v, p.z) end
		scale = math.clamp(math.max((u - x) / math.max(size[1] - 160, 60), (v - z) / math.max(size[2] - 210, 60)), CLOSEST, WIDEST)
		centre = { (x + u) / 2, (z + v) / 2 }
		dirty = true
	end

	local function showCard()
		local s = this.start
		if racing then
			cardName.Text, cardMore.Text = "To " .. s.ride.finish, left(lines[line], s.point):match("^%S+ km") .. " from " .. s.name
			cardName.TextSize = #cardName.Text > 26 and 18 or 24
			return
		end
		cardName.TextSize = s and #s.name > 26 and 18 or 24
		cardName.Text = s and s.name or "Point at the road"
		cardMore.Text = s and left(lines[line], s.point) or "Then click where you want to start"
		for i, r in ipairs(rows) do r.mark(s ~= nil and lines[line].stops[i].point == s.point) end
	end
	local pickLine
	local function choose(start)
		this.start = start
		showCard()
		place()
		pin.Size = UDim2.fromOffset(44, 44)
		Look.move(pin, 0.3, { Size = UDim2.fromOffset(22, 22) }, Enum.EasingStyle.Back)
		hover.Visible, tag.Visible = false, false
	end
	local function look(start) -- brings a start from the list into view
		local x, y = spot(start.ride, start.point)
		if math.abs(x) > size[1] / 2 - 60 or math.abs(y) > size[2] / 2 - 110 then
			local p = start.ride.points[start.point]
			centre = { p.x, p.z }
			draw()
		end
	end

	local function option(list, y, h, words, more, press)
		local strip = Look.strip(list, 0, y, LIST - 44, h, Look.Dusk)
		strip.Name = words
		local a = Look.text(strip, words, 16, Look.Paper, Look.Heavy)
		Look.put(a, 20, more and 4 or (h - 22) / 2, LIST - 84, 22)
		local b = more and Look.text(strip, more, 14, Look.Mist, Look.Plain)
		if b then Look.put(b, 15, 24, LIST - 80, 18) end
		local o, on = { strip = strip, y = y, h = h }, false
		local function show(lit)
			local bright = on or lit
			Look.move(strip, 0.12, { BackgroundColor3 = on and Look.Amber or lit and Look.Paper or Look.Dusk, Position = UDim2.fromOffset(bright and 8 or 0, y) })
			a.TextColor3 = bright and Look.Ink or Look.Paper
			if b then b.TextColor3 = bright and Look.Ink or Look.Mist end
		end
		function o.mark(now)
			if on ~= now then
				on = now
				show(false)
			end
		end
		local button = Look.button(strip, "Button", show, function()
			Sounds.play("pick")
			press()
		end)
		button.button.Size = UDim2.fromScale(1, 1)
		return o
	end
	function pickLine(n, keep)
		line = n
		this.last = lines[n].ride
		for i, c in ipairs(chips) do c.mark(i == n) end
		for _, r in ipairs(rows) do r.strip:Destroy() end
		rows = {}
		for i, s in ipairs(racing and {} or lines[n].stops) do
			rows[i] = option(stops, (i - 1) * 50, 46, s.name, left(lines[n], s.point), function()
				choose(s)
				look(s)
			end)
		end
		stops.CanvasSize, stops.CanvasPosition = UDim2.fromOffset(0, #rows * 50), Vector2.new()
		if not keep then
			this.start = lines[n].stops[1]
			whole()
		end
		dirty = true
		showCard()
	end

	function this.open(vehicle, mode)
		racing, lines = mode == "Race", {}
		titleText.Text, ridesTitle.Text, stopsTitle.Text = racing and "PICK A RACE" or "WHERE TO START", racing and "ROUTE" or "RIDE", racing and "" or "START"
		local known = {}
		for _, s in ipairs(vehicle.starts) do
			if not known[s.ride] then
				known[s.ride] = { ride = s.ride, stops = {} }
				table.insert(lines, known[s.ride])
			end
			table.insert(known[s.ride].stops, s)
		end
		for _, c in ipairs(chips) do c.strip:Destroy() end
		chips = {}
		for i, l in ipairs(lines) do
			local words = l.ride.line and l.ride.line.route .. " to " .. l.ride.line.to or "To " .. l.ride.finish
			chips[i] = option(rides, (i - 1) * 50, 46, words, racing and left(l, l.stops[1].point):match("^%S+ km") .. " from " .. l.stops[1].name or "from " .. l.stops[1].name, function() pickLine(i) end)
		end
		rides.CanvasSize = UDim2.fromOffset(0, #chips * 50)
		-- The same ride as last time, if this vehicle has it
		local same = 1
		for i, l in ipairs(lines) do if this.last == l.ride then same = i end end
		pickLine(same)
	end

	function this.fit(w, h, unit, upright)
		this.unit = unit
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local stopsOnly = #lines > 0 and lines[1].ride.line ~= nil -- a bus
		local spot = stopsOnly and "a stop" or "the road"
		hint.Visible = not upright
		hint.Text = racing and (touch and "Tap a route to pick it. Drag to move the map." or "Click a route to pick it.   Drag: move.   Wheel: zoom.   Enter: go.") or touch and "Tap " .. spot .. " to start there. Drag to move the map." or "Click " .. spot .. " to start there.   Drag: move.   Wheel: zoom.   Enter: go."
		Look.put(title, 20, 14)
		if upright then
			local top = h * 0.46
			Look.put(area, 0, 70, w, top - 70)
			Look.put(panel, 0, top, w, h - top)
			Look.put(ridesTitle, 24, top + 10, 100, 20)
			Look.put(rides, 16, top + 34, w / 2 - 20, h - top - 200)
			Look.put(stopsTitle, w / 2 + 10, top + 10, 100, 20)
			Look.put(stops, w / 2 + 2, top + 34, w / 2 - 20, h - top - 200)
			Look.put(card, 10, h - 152, w - 20, 74)
			Look.put(back, 10, h - 66, 150, 52)
			Look.put(go, 170, h - 66, w - 184, 52)
			size = { w, top - 70 }
		else
			local strip = GuiService:GetGuiInset().Y / unit -- under Roblox's buttons as well
			Look.put(area, LIST, -strip, w - LIST, h + strip)
			Look.put(panel, 0, -strip, LIST, h + strip)
			Look.put(ridesTitle, 30, 72, 100, 20)
			local high = math.min(#lines * 50, (h - 190) * (racing and 1 or 0.42))
			Look.put(rides, 22, 96, LIST - 30, high)
			Look.put(stopsTitle, 30, 106 + high, 100, 20)
			Look.put(stops, 22, 130 + high, LIST - 30, h - 130 - high - 74)
			Look.put(back, 16, h - 62, LIST - 40, 46)
			Look.put(hint, LIST + 20, 16, w - LIST - 40, 20)
			Look.put(card, w - 660, h - 92, 460, 74)
			Look.put(go, w - 206, h - 92, 190, 74)
			size = { w - LIST, h + strip }
		end
		map.width, map.height = size[1], size[2]
		if #lines > 0 then whole() end
	end

	-- The start closest to the cursor: a known place, or any point of a ride
	local function under(x, y)
		if #lines == 0 then return nil end
		if racing and lines[line].ride.line then return nil end
		local now = lines[line]
		local best, found, of = NEAR, nil, nil
		for n, l in ipairs(lines) do
			if n == line or not now.ride.line then
				-- another ride has to be clearly closer, as many share a road
				local more = n == line and 0 or 10
				for i, p in ipairs(l.ride.points) do
					local dx, dy = (p.x - centre[1]) / scale - x, (p.z - centre[2]) / scale - y
					local d = dx * dx + dy * dy
					if d < (best + 20) ^ 2 then
						d = math.sqrt(d) + more
						if d < best and i < #l.ride.points and not l.ride.line then best, found, of = d, i, n end
					end
				end
			end
		end
		local l = lines[of or line]
		if racing then
			if found then return l.stops[1], of end
			return nil
		end
		local near, stop = now.ride.line and NEAR or STOP, nil
		for _, s in ipairs(l.stops) do
			local sx, sy = spot(l.ride, s.point)
			local d = math.sqrt((sx - x) ^ 2 + (sy - y) ^ 2)
			if d < near then near, stop = d, s end
		end
		if stop then return stop, of or line end
		if not found then return nil end
		local street = l.ride.points[found].name
		return {
			name = street and street ~= "" and street or "On the way to " .. l.ride.finish,
			to = l.stops[1].to, ride = l.ride, number = l.stops[1].number, point = found, id = l.stops[1].id,
		}, of
	end
	local pointed
	local function hoverAt(x, y)
		local start, n = under(x, y)
		if start and (not pointed or pointed.point ~= start.point or pointed.ride ~= start.ride) then
			tagName.Text, tagMore.Text = start.name, left(lines[n], start.point)
			if start == lines[n].stops[1] or table.find(lines[n].stops, start) then Sounds.play("hover") end
		end
		pointed = start
		hover.Visible, tag.Visible = start ~= nil, start ~= nil
		if not start then return end
		local sx, sy = spot(start.ride, start.point)
		putAt(hover, sx, sy)
		putAt(tag, math.clamp(sx + 18, -size[1] / 2 + 4, size[1] / 2 - 246), math.clamp(sy - 64, -size[2] / 2 + 44, size[2] / 2 - 60))
	end

	local held, moved, cursor
	local function units(position)
		local at, unit = area.AbsolutePosition, this.unit
		return (position.X - at.X) / unit - size[1] / 2, (position.Y - at.Y) / unit - size[2] / 2
	end
	local function zoom(by, x, y)
		local now = math.clamp(scale * by, CLOSEST, WIDEST)
		-- What is under the cursor stays there
		centre = { centre[1] + x * (scale - now), centre[2] + y * (scale - now) }
		scale, dirty = now, true
		hover.Visible, tag.Visible = false, false
	end
	local fingers = {}
	area.InputBegan:Connect(function(input)
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if touch then fingers[input] = input.Position end
		if touch or input.UserInputType == Enum.UserInputType.MouseButton1 then held, moved = { input, input.Position }, 0 end
	end)
	area.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			local x, y = units(input.Position)
			zoom(input.Position.Z > 0 and 1 / 1.25 or 1.25, x, y)
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			cursor = input.Position
		end
	end)
	area.MouseLeave:Connect(function()
		cursor, pointed = nil, nil
		hover.Visible, tag.Visible = false, false
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not page.Visible or not held then return end
		local mouse = held[1].UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement
		if fingers[input] then
			local other
			for f, at in pairs(fingers) do if f ~= input then other = at end end
			if other then -- two fingers zoom
				local was, now = (fingers[input] - other).Magnitude, (input.Position - other).Magnitude
				fingers[input], moved = input.Position, 100
				if now > 10 then zoom(was / now, units((input.Position + other) / 2)) end
				held[2] = input.Position
				return
			end
			fingers[input] = input.Position
		end
		if not mouse and input ~= held[1] then return end
		local dx, dy = (input.Position.X - held[2].X) / this.unit, (input.Position.Y - held[2].Y) / this.unit
		moved = moved + math.abs(dx) + math.abs(dy)
		if moved < 8 then return end
		held[2] = input.Position
		centre = { centre[1] - dx * scale, centre[2] - dy * scale }
		canvas.Position = canvas.Position + UDim2.fromOffset(dx, dy) -- at once, and drawn again a moment later
		hover.Visible, tag.Visible, dirty = false, false, true
	end)
	UserInputService.InputEnded:Connect(function(input)
		fingers[input] = nil
		if not held or input ~= held[1] and input.UserInputType ~= held[1].UserInputType then return end
		held = nil
		if moved >= 8 or not page.Visible then return end
		if dirty then draw() end
		local start, n = under(units(input.Position))
		if not start then return end
		Sounds.play("pick")
		if n ~= line then pickLine(n, true) end
		this.last = start.ride
		choose(start)
	end)

	local seen, beat = nil, 0
	function this.step(dt)
		if #lines == 0 then return end
		if dirty and os.clock() - drawn > REDRAW then
			draw()
			seen = nil
		end
		if cursor and not (held and moved >= 8) and cursor ~= seen and not dirty then
			seen = cursor
			hoverAt(units(cursor))
		end
		beat = (beat + dt) % 1.4
		ring.Size = UDim2.fromOffset(22 + beat * 34, 22 + beat * 34)
		ring.UIStroke.Transparency = math.min(beat / 1.4, 1)
	end
	function this.key(way)
		if way == "go" then
			if not this.start then return end
			Sounds.play("pick")
			hooks.go(this.start)
		elseif way == "back" then
			Sounds.play("back")
			hooks.back()
		elseif way == "left" or way == "right" then
			Sounds.play("hover")
			pickLine((line - 1 + (way == "right" and 1 or -1)) % #lines + 1)
		else
			local list, at = lines[line].stops, 0
			for i, s in ipairs(list) do if this.start and s.point <= this.start.point then at = i end end
			at = (at - 1 + (way == "down" and 1 or -1)) % #list + 1
			Sounds.play("hover")
			choose(list[at])
			look(list[at])
			stops.CanvasPosition = Vector2.new(0, math.max((at - 2) * 50, 0) * this.unit)
		end
	end
	return this
end

return SpawnMap
