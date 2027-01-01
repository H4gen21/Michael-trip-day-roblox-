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
local LIST = 300 -- width of the list
local ROW = 44 -- height of a line in it
local REDRAW = 0.08

-- hooks.go(start), hooks.back()
function SpawnMap.new(page, hooks)
	local this = {}
	local area = Instance.new("TextButton")
	area.Name, area.Text, area.AutoButtonColor, area.BackgroundColor3, area.BorderSizePixel = "Map", "", false, Color3.fromRGB(13, 15, 22), 0
	area.BackgroundTransparency = 1 -- the ink behind the page is the land
	area.ClipsDescendants, area.Parent = true, page
	local canvas = Look.box(area, 0, 0, 0, 0)
	canvas.Size = UDim2.fromScale(1, 1)
	local map = RoadMap.view(canvas, MOST, true, { road = Color3.fromRGB(38, 42, 54), big = Color3.fromRGB(70, 76, 94), ride = Look.Amber, font = Look.Bold, thin = true })

	-- The marker under the cursor, and the pin where it was clicked
	local function marker(colour, size)
		local m = Look.box(canvas, 0, 0, size, size, colour)
		m.AnchorPoint, m.ZIndex, m.Visible = Vector2.new(0.5, 0.5), 12, false
		Hud.round(m, size)
		local edge = Instance.new("UIStroke")
		edge.Thickness, edge.Color, edge.Parent = 2, Look.Ink, m
		return m
	end
	local ring = marker(Look.Amber, 18)
	ring.BackgroundTransparency, ring.ZIndex = 1, 11
	ring.UIStroke.Color = Look.Amber
	local hover, pin = marker(Look.Paper, 12), marker(Look.Amber, 16)
	pin.ZIndex = 13
	local tag = Look.box(canvas, 0, 0, 200, 46, Look.Paper)
	tag.Name, tag.ZIndex, tag.Visible = "Tag", 14, false
	local tagName, tagMore = Look.text(tag, "", 16, Look.Ink, Look.Bold), Look.text(tag, "", 14, Look.Ink, Look.Plain)
	Look.put(tagName, 12, 4, 180, 20)
	Look.put(tagMore, 12, 23, 180, 18)
	tagName.ZIndex, tagMore.ZIndex = 15, 15

	local panel = Look.box(page, 0, 0, LIST, 100, Look.Ink, 0.04)
	panel.Active = true
	local header = Look.header(page, "Play", "Start")
	local rides = Instance.new("ScrollingFrame")
	rides.Name, rides.Parent = "Rides", page
	local stops = Instance.new("ScrollingFrame")
	stops.Name, stops.Parent = "Starts", page
	for _, s in ipairs({ rides, stops }) do
		s.BackgroundTransparency, s.BorderSizePixel, s.ScrollBarThickness, s.ScrollBarImageColor3 = 1, 0, 4, Look.Amber
		s.ScrollingDirection, s.CanvasSize = Enum.ScrollingDirection.Y, UDim2.new()
	end
	local ridesTitle, stopsTitle = Look.text(page, "Ride", 15, Look.Mist, Look.Plain), Look.text(page, "Start", 15, Look.Mist, Look.Plain)

	-- What is picked, at the bottom right
	local card = Look.box(page, 0, 0, 460, 70, Look.Ink, 0.04)
	card.Active = true
	local cardName, cardMore = Look.text(card, "", 24, Look.Paper, Look.Bold), Look.text(card, "", 15, Look.Mist, Look.Plain)
	local go, goLabel = Look.labelled(card, "Start here", "main", function() if this.start then hooks.go(this.start) end end)
	local keys = Look.keys(page, {
		{ "Enter", "Select", function() if this.start then hooks.go(this.start) end end },
		{ "Backspace", "Back", function() hooks.back() end, touch = true, sound = "back" },
	})
	local hint = Look.text(page, "", 15, Look.Mist, Look.Plain, Enum.TextXAlignment.Right)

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
		list[1] = { l.ride.finish, last.x, last.z, Look.Paper }
		for _, s in ipairs(l.stops) do
			local p = l.ride.points[s.point]
			list[#list + 1] = { s.name, p.x, p.z, Look.Mist }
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
			return
		end
		cardName.Text = s and s.name or "Point at the road"
		cardMore.Text = s and left(lines[line], s.point) or "Then click where you want to start"
		for i, r in ipairs(rows) do r.mark(s ~= nil and lines[line].stops[i].point == s.point) end
	end
	local pickLine
	local function choose(start)
		this.start = start
		showCard()
		place()
		pin.Size = UDim2.fromOffset(32, 32)
		Look.move(pin, 0.3, { Size = UDim2.fromOffset(16, 16) }, Enum.EasingStyle.Back)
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

	local function option(list, n, words, more, press, from)
		local wide = this.rowWide or LIST - 32
		local box = Look.box(list, 0, (n - 1) * ROW, wide, ROW, Look.Paper)
		box.Name, box.BackgroundTransparency = words, 1
		local a = Look.text(box, words, 16, Look.Paper, Look.Plain)
		Look.put(a, 12, 0, wide - 84, from and 27 or ROW)
		local c = from and Look.text(box, "From " .. from, 13, Look.Mist, Look.Plain)
		if c then Look.put(c, 12, 23, wide - 84, 17) end
		local b = Look.text(box, more, 14, Look.Mist, Look.Plain, Enum.TextXAlignment.Right)
		Look.put(b, wide - 90, 0, 80, ROW)
		Look.line(box)
		local o, on = { strip = box }, false
		local function show(lit)
			box.BackgroundTransparency = on and 0 or lit and 0.9 or 1
			a.TextColor3, a.FontFace, b.TextColor3 = on and Look.Ink or Look.Paper, on and Look.Bold or Look.Plain, on and Look.Ink or Look.Mist
			if c then c.TextColor3 = b.TextColor3 end
		end
		function o.mark(now)
			if on ~= now then
				on = now
				show(false)
			end
		end
		Look.button(box, "Button", show, function()
			Sounds.play("pick")
			press()
		end)
		return o
	end
	function pickLine(n, keep)
		line = n
		this.last = lines[n].ride
		for i, c in ipairs(chips) do c.mark(i == n) end
		for _, r in ipairs(rows) do r.strip:Destroy() end
		rows = {}
		for i, s in ipairs(racing and {} or lines[n].stops) do
			rows[i] = option(stops, i, s.name, left(lines[n], s.point):match("^%S+ km"), function()
				choose(s)
				look(s)
			end)
		end
		stops.CanvasSize, stops.CanvasPosition = UDim2.fromOffset(0, #rows * ROW), Vector2.new()
		if not keep then
			this.start = lines[n].stops[1]
			whole()
		end
		dirty = true
		showCard()
	end

	function this.open(vehicle, mode)
		racing, lines = mode == "Race", {}
		this.vehicle, this.built = vehicle, this.rowWide
		header.set("Play   /   " .. (racing and "Race" or "Free roam"), racing and "Route" or "Start")
		ridesTitle.Text, stopsTitle.Text = racing and "Route" or "Ride", racing and "" or "Start from"
		goLabel.Text = racing and "Pick this route" or "Start here"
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
			chips[i] = option(rides, i, words, left(l, l.stops[1].point):match("^%S+ km"), function() pickLine(i) end, not l.ride.line and l.stops[1].name or nil)
		end
		rides.CanvasSize = UDim2.fromOffset(0, #chips * ROW)
		-- The same ride as last time, if this vehicle has it
		local same = 1
		for i, l in ipairs(lines) do if this.last == l.ride then same = i end end
		pickLine(same)
	end

	function this.fit(w, h, unit, upright, side)
		this.unit = unit
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local stopsOnly = #lines > 0 and lines[1].ride.line ~= nil -- a bus
		local what = racing and "a route" or stopsOnly and "a stop" or "the road"
		hint.Visible = not upright
		hint.Text = (touch and "Tap " or "Click ") .. what .. (racing and " to pick it" or " to start there") .. (touch and ".  Drag to move the map." or ".  Drag to move, wheel to zoom.")
		header.fit(side, 12)
		for _, s in ipairs({ rides, stops }) do s.ScrollBarThickness = 2 end
		if upright then
			local top, half = h * 0.42, (w - 2 * side - 12) / 2
			Look.put(area, 0, 44, w, top - 44)
			Look.put(panel, 0, top, w, h - top)
			Look.put(ridesTitle, side, top + 10, 100, 20)
			Look.put(rides, side, top + 34, racing and w - 2 * side or half, h - top - 190)
			Look.put(stopsTitle, side + half + 12, top + 10, 100, 20)
			Look.put(stops, side + half + 12, top + 34, half, h - top - 190)
			Look.put(card, 0, h - 138, w, 92)
			Look.put(cardName, side, 0, w - 2 * side - 150, 30)
			Look.put(cardMore, side, 28, w - 2 * side - 150, 20)
			Look.put(go, w - side - 140, 4, 140, 46)
			size = { w, top - 44 }
			this.rowWide = racing and w - 2 * side or half
		else
			local strip = GuiService:GetGuiInset().Y / unit -- under Roblox's buttons as well
			local wide = LIST + side
			Look.put(area, wide, -strip, w - wide, h + strip)
			Look.put(panel, -200, -strip, wide + 200, h + strip) -- to the edge of the screen, past a notch
			Look.put(ridesTitle, side, 52, 100, 20)
			local high = racing and h - 76 - 60 or math.min(#lines * ROW, (h - 190) * 0.42)
			Look.put(rides, side, 76, LIST - 24, high)
			Look.put(stopsTitle, side, 100 + high, 100, 20)
			Look.put(stops, side, 124 + high, LIST - 24, h - 124 - high - 60)
			Look.put(hint, wide + 20, 12, w - wide - 20 - math.min(side, 40), 24)
			local across = math.min(w - wide - 40, 540)
			Look.put(card, w - across - 20, h - 90, across, 70)
			Look.put(cardName, 18, 10, across - 190, 30)
			Look.put(cardMore, 18, 39, across - 190, 20)
			Look.put(go, across - 162, 12, 150, 46)
			size = { w - wide, h + strip }
			this.rowWide = LIST - 28
		end
		keys.fit(side, h - 42)
		map.width, map.height = size[1], size[2]
		if #lines > 0 then
			if this.built ~= this.rowWide then -- the lines of the lists have another width now
				local start = this.start
				this.open(this.vehicle, racing and "Race" or "FreeRoam")
				if start and not racing then choose(start) end
			end
			whole()
		end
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
		putAt(tag, math.clamp(sx + 18, -size[1] / 2 + 4, size[1] / 2 - 206), math.clamp(sy - 58, -size[2] / 2 + 44, size[2] / 2 - 60))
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
		ring.Size = UDim2.fromOffset(16 + beat * 24, 16 + beat * 24)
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
			stops.CanvasPosition = Vector2.new(0, math.max((at - 2) * ROW, 0) * this.unit)
		end
	end
	return this
end

return SpawnMap
