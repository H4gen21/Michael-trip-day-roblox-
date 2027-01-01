-- The map on the screen: a small one that follows the player, and a large one to drag and zoom, with all the roads of
-- the game, the ride in blue and the places on the way. North is up. Drawn from the street lists that the map already has.
-- The lines are plain Frames that are used again, and only what is in view is drawn, to keep it light.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local RoadMap = {}

local SMALL_SCALE = 11 -- studs per pixel of the small map
local CLOSEST, WIDEST = 3, 100 -- the same for the large map, zoomed in and out
local MOST = { small = 260, large = 800 } -- most lines at once; the narrowest streets are left out first
local MAIN = 16 -- studs from the middle to the edge: zoomed out, only roads at least this wide are drawn
local ZOOMED_OUT = 30 -- studs per pixel from where that counts

local LAND, ROAD, BIG, RIDE = Color3.fromRGB(34, 40, 48), Color3.fromRGB(112, 120, 130), Color3.fromRGB(190, 196, 204), Color3.fromRGB(70, 150, 255)
local YOU, BIKE, PLACE, FINISH = Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 205, 60), Color3.fromRGB(150, 200, 255), Color3.fromRGB(255, 95, 85)

-- The streets of one cell, read when it first comes into view: { x, z, u, v, half, name }
local read, cell = {}, Route.StreetCell
local function streetsIn(key)
	local list = read[key]
	if list then return list end
	list = {}
	local c = Route.Street and Route.Street[key]
	for x, z, u, v, half, name in string.gmatch(c and c[2] or "", "Q (%S+) %S+ (%S+) (%S+) (%S+) (%S+) |([^\n]*)") do
		list[#list + 1] = { tonumber(x), tonumber(z), tonumber(u), tonumber(v), tonumber(half), name }
	end
	read[key] = list
	return list
end
local mains
local function mainRoads(rest) -- rest: called after every few cells, to spread the work
	if not mains then
		local found, done = {}, 0
		for _, c in pairs(Route.Street or {}) do
			for x, z, u, v, half, name in string.gmatch(c[2] or "", "Q (%S+) %S+ (%S+) (%S+) (%S+) (%S+) |([^\n]*)") do
				if tonumber(half) >= MAIN then found[#found + 1] = { tonumber(x), tonumber(z), tonumber(u), tonumber(v), tonumber(half), name } end
			end
			done = done + 1
			if rest and done % 25 == 0 then rest() end
		end
		mains = found
	end
	return mains
end
-- Reads the large roads while a loading screen is up, so that the first map that is zoomed out opens at once
function RoadMap.prepare() mainRoads(task.wait) end

local others = { Route.Points }
for _, r in ipairs(Route.Rides or {}) do others[#others + 1] = r.points end
for _, points in ipairs(Route.Shortcuts or {}) do others[#others + 1] = points end

-- The part of a line inside a box around 0, 0 that reaches w and h to each side; nil if it is all outside
local function clip(x, y, u, v, w, h)
	local dx, dy, from, to = u - x, v - y, 0, 1
	for _, side in ipairs({ { -dx, x + w }, { dx, w - x }, { -dy, y + h }, { dy, h - y } }) do
		local p, q = side[1], side[2]
		if p == 0 then
			if q < 0 then return nil end
		elseif p < 0 then
			from = math.max(from, q / p)
		else
			to = math.min(to, q / p)
		end
	end
	if from >= to then return nil end
	return x + dx * from, y + dy * from, x + dx * to, y + dy * to
end
RoadMap.clip = clip

-- A map in a box: view.draw(x, z, scale) shows the surroundings of a spot. look: other colours than usual, { road, big, ride }
-- look.font: another font for the names, look.thin: thinner rides and smaller dots
local function newView(box, most, names, look)
	local thin = look ~= nil and look.thin == true
	local ROAD, BIG, RIDE = look and look.road or ROAD, look and look.big or BIG, look and look.ride or RIDE
	local view = { width = 10, height = 10 }
	local lines, used = {}, 0
	local words, said = {}, 0
	local function line(x, y, u, v, thick, color, layer)
		x, y, u, v = clip(x, y, u, v, view.width / 2, view.height / 2)
		if not x then return end
		used = used + 1
		local f = lines[used]
		if not f then
			f = Instance.new("Frame")
			f.AnchorPoint, f.BorderSizePixel = Vector2.new(0.5, 0.5), 0
			f.Parent = box
			lines[used] = f
		end
		f.Position = UDim2.new(0.5, (x + u) / 2, 0.5, (y + v) / 2)
		f.Size = UDim2.new(0, math.sqrt((u - x) ^ 2 + (v - y) ^ 2) + thick / 2, 0, thick)
		f.Rotation = math.deg(math.atan2(v - y, u - x))
		f.BackgroundColor3, f.ZIndex, f.Visible = color, layer, true
	end
	-- A long line of points, leaving out those closer than 3 pixels to the last one drawn
	local function path(points, x, z, scale, thick, color, layer)
		local last = points[1]
		for i = 2, #points do
			local p = points[i]
			if i == #points or (p.x - last.x) ^ 2 + (p.z - last.z) ^ 2 > (3 * scale) ^ 2 then
				line((last.x - x) / scale, (last.z - z) / scale, (p.x - x) / scale, (p.z - z) / scale, thick, color, layer)
				last = p
			end
		end
	end
	local taken = {}
	local function say(text, x, y, color, dot)
		if math.abs(x) > view.width / 2 - 8 or math.abs(y) > view.height / 2 - 8 then return end
		local room = not dot or names
		for _, t in ipairs(taken) do
			if math.abs(t[1] - x) < 110 and math.abs(t[2] - y) < 18 then room = false end
		end
		if not room and not dot then return end
		said = said + 1
		local w = words[said]
		if not w then
			w = {}
			w.dot = Instance.new("Frame")
			w.dot.AnchorPoint, w.dot.Size, w.dot.BorderSizePixel = Vector2.new(0.5, 0.5), UDim2.new(0, 9, 0, 9), 0
			Hud.round(w.dot, 5)
			w.dot.ZIndex, w.dot.Parent = 6, box
			w.label = Hud.text("TextLabel", box, UDim2.new(0, 150, 0, 16), 11)
			w.label.BackgroundTransparency, w.label.TextWrapped, w.label.TextStrokeTransparency = 1, false, 0.3
			w.label.ZIndex = 7
			if thin then w.dot.Size, w.label.TextSize = UDim2.new(0, 6, 0, 6), 13 end
			if look and look.font then w.label.FontFace = look.font end
			words[said] = w
		end
		w.dot.Visible, w.label.Visible = dot == true, room == true
		w.dot.Position, w.dot.BackgroundColor3 = UDim2.new(0.5, x, 0.5, y), color
		w.label.AnchorPoint, w.label.Position = Vector2.new(0.5, 0.5), UDim2.new(0.5, x, 0.5, y - (dot and 13 or 0))
		w.label.Text, w.label.TextColor3 = text, color
		if room then taken[#taken + 1] = { x, y - (dot and 13 or 0) } end
	end
	local arrow = Hud.text("TextLabel", box, UDim2.new(0, 22, 0, 22), 18)
	arrow.BackgroundTransparency, arrow.AnchorPoint, arrow.ZIndex = 1, Vector2.new(0.5, 0.5), 9
	arrow.Text, arrow.TextColor3, arrow.TextStrokeTransparency = "▲", YOU, 0
	-- you: { x, z, yaw }
	function view.point(you, x, z, scale)
		local px, py = (you[1] - x) / scale, (you[2] - z) / scale
		arrow.Visible = math.abs(px) < view.width / 2 and math.abs(py) < view.height / 2
		arrow.Position, arrow.Rotation = UDim2.new(0.5, px, 0.5, py), -math.deg(you[3])
	end
	function view.draw(x, z, scale, ride, marks)
		local before, saidBefore = used, said
		used, said = 0, 0
		table.clear(taken)
		local w, h = view.width / 2 * scale, view.height / 2 * scale
		local seen = {}
		local function find(list)
			for _, s in ipairs(list) do
				if math.max(s[1], s[3]) > x - w and math.min(s[1], s[3]) < x + w and math.max(s[2], s[4]) > z - h and math.min(s[2], s[4]) < z + h then
					seen[#seen + 1] = s
				end
			end
		end
		if scale >= ZOOMED_OUT or not cell then
			find(mainRoads())
		else
			for i = math.floor((x - w) / cell) - 1, math.floor((x + w) / cell) + 1 do
				for j = math.floor((z - h) / cell) - 1, math.floor((z + h) / cell) + 1 do find(streetsIn(i .. "," .. j)) end
			end
		end
		if #seen > most then table.sort(seen, function(a, b) return a[5] > b[5] end) end
		local longest = {}
		for i = 1, math.min(#seen, most) do
			local s = seen[i]
			local big = s[5] >= 12
			line((s[1] - x) / scale, (s[2] - z) / scale, (s[3] - x) / scale, (s[4] - z) / scale, math.clamp(2 * s[5] / scale, 1, 14), big and BIG or ROAD, big and 3 or 2)
			if names and s[6] ~= "" and s[6] ~= "Small street" and s[6] ~= "Unnamed road" then
				local long = (s[1] - s[3]) ^ 2 + (s[2] - s[4]) ^ 2
				if not longest[s[6]] or long * s[5] > longest[s[6]][1] then longest[s[6]] = { long * s[5], s } end
			end
		end
		-- The roads of the other rides, which are not in the street lists, and the ride itself on top
		for _, points in ipairs(others) do
			if points ~= ride.points then path(points, x, z, scale, 2, BIG, 3) end
		end
		path(ride.points, x, z, scale, names and not thin and 4 or 3, RIDE, 4)
		for _, m in ipairs(marks) do say(m[1], (m[2] - x) / scale, (m[3] - z) / scale, m[4], true) end
		if names then
			local order = {}
			for name, l in pairs(longest) do order[#order + 1] = { l[1], name, l[2] } end
			table.sort(order, function(a, b) return a[1] > b[1] end)
			for i = 1, math.min(#order, 24) do
				local s = order[i][3]
				say(order[i][2], ((s[1] + s[3]) / 2 - x) / scale, ((s[2] + s[4]) / 2 - z) / scale, YOU)
			end
		end
		for i = used + 1, before do lines[i].Visible = false end
		for i = said + 1, saidBefore do words[i].dot.Visible, words[i].label.Visible = false, false end
		view.lines = used
	end
	return view
end
RoadMap.view = newView

-- get() returns the ride in use, its sections, where the player is ({ x, z, yaw }, nil before the start) and where the
-- parked bike is ({ x, z }, or nil)
function RoadMap.start(get)
	local gui = Hud.gui("RoadMap")
	gui.DisplayOrder = -1 -- under the card to pick a motorbike
	local small = Hud.text("TextButton", gui, UDim2.new(0, 150, 0, 150), 11)
	small.Name, small.Text, small.AutoButtonColor, small.ClipsDescendants = "Small", "", false, true
	small.BackgroundColor3, small.BackgroundTransparency = LAND, 0.25
	local smallView = newView(small, MOST.small, false)

	local card = Instance.new("Frame")
	card.Name, card.AnchorPoint, card.Position = "Large", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 6)
	card.BackgroundColor3, card.BackgroundTransparency, card.Visible, card.Active = LAND, 0.05, false, true
	Hud.round(card)
	card.Parent = Hud.gui("LargeMap")
	card.Parent.DisplayOrder = 8
	local area = Instance.new("Frame")
	area.Name, area.Position, area.Size = "Area", UDim2.new(0, 6, 0, 46), UDim2.new(1, -12, 1, -52)
	area.BackgroundTransparency, area.ClipsDescendants, area.Active = 1, true, true
	area.Parent = card
	local largeView = newView(area, MOST.large, true)

	local centre, scale, follow, dirty = { 0, 0 }, 16, true, true
	local function marks()
		local ride, sections, _, bike = get()
		local list = {}
		local last = ride.points[#ride.points]
		if bike then list[1] = { "Your motorbike", bike[1], bike[2], BIKE } end
		list[#list + 1] = { ride.finish or "Finish", last.x, last.z, FINISH }
		for _, s in ipairs(sections) do
			local p = ride.points[s.point]
			list[#list + 1] = { s.name, p.x, p.z, PLACE }
		end
		return ride, list
	end
	local function zoom(by)
		scale, dirty = math.clamp(scale * by, CLOSEST, WIDEST), true
	end
	local function button(name, text, right, wide, action)
		local b = Hud.text("TextButton", card, UDim2.new(0, wide, 0, 36), 14)
		b.Name, b.Text, b.AnchorPoint, b.Position = name, text, Vector2.new(1, 0), UDim2.new(1, -right, 0, 6)
		b.BackgroundColor3, b.BackgroundTransparency = Color3.fromRGB(58, 64, 82), 0
		b.Activated:Connect(action)
	end
	button("Close", "Close", 6, 64, function() card.Visible = false end)
	button("Out", "-", 74, 40, function() zoom(1.6) end)
	button("In", "+", 118, 40, function() zoom(1 / 1.6) end)
	button("Me", "Me", 162, 44, function() follow, dirty = true, true end)
	local function open()
		card.Visible = not card.Visible
		follow, dirty = true, true
	end
	small.Activated:Connect(open)
	local item = Hud.item(7, "Map" .. Hud.key("Map"), open)
	Keys.onChange(function() item.set("Map" .. Hud.key("Map")) end)
	UserInputService.InputBegan:Connect(function(input, typing)
		if not typing and Keys.is(input, "Map") then open() end
	end)

	-- Dragging the large map, and the mouse wheel to zoom
	local held, heldAt
	area.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then held, heldAt = input, input.Position end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not card.Visible then return end
		if held and (input == held or held.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then
			local at = input.Position
			centre[1], centre[2] = centre[1] - (at.X - heldAt.X) * scale, centre[2] - (at.Y - heldAt.Y) * scale
			heldAt, follow, dirty = at, false, true
		end
	end)
	area.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then zoom(input.Position.Z > 0 and 1 / 1.25 or 1.25) end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if held and (input == held or input.UserInputType == held.UserInputType) then held = nil end
	end)

	Hud.onScreen(function()
		local wide, high = Hud.size()
		local touch = UserInputService.TouchEnabled
		-- Top left on a touch screen, away from Roblox's stick; bottom left otherwise, away from the chat
		local side = touch and (Hud.small() and 92 or 140) or 160
		small.Size = UDim2.new(0, side, 0, side)
		small.AnchorPoint, small.Position = Vector2.new(0, touch and 0 or 1), UDim2.new(0, 8, touch and 0 or 1, touch and 6 or -8)
		smallView.width, smallView.height = side, side
		local w, h = math.max(math.min(wide - 24, 1100), 240), math.max(math.min(high - 16, 760), 160)
		card.Size = UDim2.new(0, w, 0, h)
		largeView.width, largeView.height = w - 12, h - 52
		dirty = true
	end)

	local drawn, waited = nil, 0
	RunService.Heartbeat:Connect(function(dt)
		waited = waited + dt
		if waited < 0.1 then return end
		waited = 0
		local ride, _, you, bike = get()
		if not you then return end
		if card.Visible then
			if follow and (dirty or math.abs(you[1] - centre[1]) + math.abs(you[2] - centre[2]) > 12 * scale) then
				centre[1], centre[2], dirty = you[1], you[2], true
			end
			if dirty then
				local r, list = marks()
				largeView.draw(centre[1], centre[2], scale, r, list)
				dirty = false
			end
			largeView.point(you, centre[1], centre[2], scale)
			return -- it covers the small one
		end
		local key = ride
		if not drawn or drawn[3] ~= key or drawn[4] ~= (bike ~= nil) or dirty or math.abs(you[1] - drawn[1]) + math.abs(you[2] - drawn[2]) > SMALL_SCALE * 2 then
			local r, list = marks()
			smallView.draw(you[1], you[2], SMALL_SCALE, r, list)
			drawn, dirty = { you[1], you[2], key, bike ~= nil }, false
		end
		smallView.point(you, drawn[1], drawn[2], SMALL_SCALE)
	end)
	RoadMap.views = { small = smallView, large = largeView }
end
return RoadMap
