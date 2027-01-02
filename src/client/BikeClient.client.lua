-- Rides the motorbike, or drives a car or the Transjakarta bus, and shows speed, time and distance left.
-- How the motorbike feels is tuned in Riding, a car in Driving and its camera in CarView, and what each model can do in VehicleSpecs.
-- These are for the bus; how it speeds up is in VehicleSpecs too. grip: the most sideways pull in a bend, wheels: metres between the axles,
-- turn: how far the front wheels turn, in degrees, and how fast, in degrees per second
local BUS = { top = 102, braking = 21, coasting = 2, reverse = 8, grip = 11, wheels = 6, turn = 42, steering = 70 }
local DOOR_SECONDS = 1.1 -- the bus waits this long for its doors to close
local AT_STOP = 14 -- metres from the middle of a stop that still count as being there

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PromptService = game:GetService("ProximityPromptService")
local MainMenu = require(ReplicatedStorage:WaitForChild("MainMenu"))
MainMenu.loading() -- before the map's data, which takes a while to read
local Graphics = require(ReplicatedStorage:WaitForChild("Graphics"))
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Crash = require(ReplicatedStorage:WaitForChild("Crash"))
local BusDrive = require(ReplicatedStorage:WaitForChild("BusDrive"))
local HeldHorn = require(ReplicatedStorage:WaitForChild("HeldHorn"))
local Engines = require(ReplicatedStorage:WaitForChild("Engines"))
local Gauges = require(ReplicatedStorage:WaitForChild("Gauges"))
local Places = require(ReplicatedStorage:WaitForChild("Places"))
local RoadMap = require(ReplicatedStorage:WaitForChild("RoadMap"))
local TurnSignals = require(ReplicatedStorage:WaitForChild("TurnSignals"))
local Sidewalks = require(ReplicatedStorage:WaitForChild("Sidewalks"))
local RiderView = require(ReplicatedStorage:WaitForChild("RiderView"))
local RiderPose = require(ReplicatedStorage:WaitForChild("RiderPose"))
local Pillion = require(ReplicatedStorage:WaitForChild("Pillion"))
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Riding = require(ReplicatedStorage:WaitForChild("Riding"))
local RaceClient = require(ReplicatedStorage:WaitForChild("RaceClient"))
local Driving = require(ReplicatedStorage:WaitForChild("Driving"))
local Gearbox = require(ReplicatedStorage:WaitForChild("Gearbox"))
local CarView = require(ReplicatedStorage:WaitForChild("CarView"))
local event = ReplicatedStorage:WaitForChild("BikeEvent")
local player = Players.LocalPlayer

local KMH = Route.StudsPerMetre / 3.6
local M = Route.StudsPerMetre
local function bus() return Bikes.bus(player:GetAttribute("Bike")) end
-- The rides to pick from: the one this map is made for, then any others on it
local rides = { { name = Route.Name, finish = Route.Finish, points = Route.Points, sections = Route.Sections or {} } }
for _, ride in ipairs(Route.Rides or {}) do table.insert(rides, ride) end
local chosen = 1 -- the last one picked of these
local ride -- the one in use: one of these, or a bus line
local points, along, total, sections
local lastSegment = 1
local function useRide(new)
	ride = new
	points, along, lastSegment = ride.points, { 0 }, 1
	sections = ride.line and ride.sections or Places.sections(points, ride.sections or {})
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		along[i] = along[i - 1] + math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
	end
	total = along[#points]
end
useRide(rides[1])

-- Each bus line is a ride as well, from its first stop to its last, with a section for every stop
local busRides = {}
if event:GetAttribute("Buses") then
	local data = require(ReplicatedStorage:WaitForChild("BusData"))
	for _, line in ipairs(data.Lines) do
		local first, last = line.stops[1], line.stops[#line.stops]
		local r = { line = line, name = line.route .. " to " .. line.to .. ": " .. first.name .. " to " .. last.name, finish = last.name, points = {}, sections = {} }
		for i = first.point, math.min(last.point + 1, #line.track / 6) do -- one more, so that the last stop has a direction
			table.insert(r.points, { x = line.track[i * 6 - 5], y = line.track[i * 6 - 4], z = line.track[i * 6 - 3], name = line.route })
		end
		for i, stop in ipairs(line.stops) do r.sections[i] = { name = stop.name, point = stop.point - first.point + 1, right = stop.right } end
		table.insert(busRides, r)
	end
end

-- Closest spot on a line of points: distance along it, sideways distance, segment, x, z, y
local function closest(line, pos, from, to)
	local best, bs, bi, bx, bz, by = math.huge, 0, 1, line[1].x, line[1].z, line[1].y
	for i = from or 1, to or #line - 1 do
		local a, b = line[i], line[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local len2 = dx * dx + dz * dz
		if len2 > 0 then
			local t = math.clamp(((pos.X - a.x) * dx + (pos.Z - a.z) * dz) / len2, 0, 1)
			local x, z = a.x + dx * t, a.z + dz * t
			local d = math.sqrt((pos.X - x) ^ 2 + (pos.Z - z) ^ 2)
			if d < best then best, bs, bi, bx, bz, by = d, math.sqrt(len2) * t, i, x, z, a.y + (b.y - a.y) * t end
		end
	end
	return bs, best, bi, bx, bz, by
end

-- Closest spot on the route. Looks near the last spot first, so a place where the
-- route passes close to itself does not make the distance jump.
local function locate(pos)
	local from, to = lastSegment, lastSegment
	while from > 1 and along[lastSegment] - along[from] < 1200 do from = from - 1 end
	while to < #points - 1 and along[to] - along[lastSegment] < 1200 do to = to + 1 end
	local s, away, i, x, z, y = closest(points, pos, from, to)
	if away > 150 then s, away, i, x, z, y = closest(points, pos) end
	lastSegment = i
	return along[i] + s, away, i, x, z, y
end

-- The shortcut the bike is on, if that is closer than the route
local function onShortcut(pos, away)
	if ride.line then return nil end
	for _, line in ipairs(Route.Shortcuts or {}) do
		local _, d, i, x, z, y = closest(line, pos)
		if d < away - 5 then return line, i, x, z, y end
	end
	return nil
end

-- The name of the street under the bike when it has left the route: the streets come with the street detail, cell by cell
local streetCell, streets, streetName, namedAt, onRideAt = nil, {}, nil, 0, 0
local function streetsAround(pos)
	local cells, size = Route.Street, Route.StreetCell
	if not cells then return streets end
	local ci, cj = math.floor(pos.X / size), math.floor(pos.Z / size)
	if streetCell ~= ci .. "," .. cj then
		streetCell, streets = ci .. "," .. cj, {}
		for i = ci - 1, ci + 1 do
			for j = cj - 1, cj + 1 do
				local cell = cells[i .. "," .. j]
				for x, z, u, v, half, name in string.gmatch(cell and cell[2] or "", "Q (%S+) %S+ (%S+) (%S+) (%S+) (%S+) |([^\n]*)") do
					table.insert(streets, { { x = tonumber(x), y = 0, z = tonumber(z) }, { x = tonumber(u), y = 0, z = tonumber(v) }, half = tonumber(half), name = name })
				end
			end
		end
	end
	return streets
end
-- own, side: the name of the ride's road here, and how far off its middle the bike is. On a wide road that is still the same
-- road, so an alley beside it does not take over, and a link without a name counts only well away from the ride. A wide bend or
-- a cut corner is short: the name changes only after 2 s away from the ride
local function sideStreet(pos, own, side)
	if side <= 15 * Route.StudsPerMetre then onRideAt = os.clock() end
	if os.clock() - onRideAt < 2 then return own end
	if os.clock() - namedAt < 0.4 then return streetName end
	namedAt = os.clock()
	streetsAround(pos)
	local best = 6
	streetName = nil
	for _, s in ipairs(streets) do
		local _, d = closest(s, pos)
		local unnamed = s.name == "Small street" or s.name == "Unnamed road"
		if s.name == own and d - s.half < 2 * Route.StudsPerMetre then
			streetName = own
			break
		elseif d - s.half < best and not (unnamed and side < 60 * Route.StudsPerMetre) then
			best, streetName = d - s.half, s.name
		end
	end
	return streetName
end

local status = Hud.status("Bike", 9, 210) -- under that of a station or a bus stop

-- The card to change the motorbike or the bus during a ride, from the menu or with its key. At the start MainMenu asks.
local picker = Instance.new("Frame")
picker.Name = "Pick a bike"
picker.AnchorPoint, picker.Position, picker.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 6), UDim2.new(0, 324, 0, 178)
picker.BackgroundColor3, picker.BackgroundTransparency, picker.Visible = Color3.fromRGB(20, 24, 30), 0.2, false
Hud.round(picker)
local tiles = {}
local function currentBike() return player:GetAttribute("Bike") or Bikes.Default end
local heading, linePage, shelf
local function openPicker(lines) -- lines: the page with the bus lines
	shelf.Visible = not lines
	if linePage then linePage.Visible = lines == true end
	heading.Text = lines and "Which bus do you drive?" or #busRides > 0 and "Pick your vehicle, or drive the bus" or "Pick your vehicle"
	picker.Visible = true
end
local bikeItem = Hud.item(3, "", function() openPicker(false) end)
if #busRides > 0 then Hud.item(3, "Drive the bus", function() openPicker(true) end) end
local function showBike()
	bikeItem.set((Bikes.kind(currentBike()) ~= "bike" and "You drive: " or "Motorbike: ") .. Bikes.name(currentBike()) .. Hud.key("Vehicle"))
	for id, tile in pairs(tiles) do
		tile.BackgroundColor3 = (id == currentBike() or id == "Bus" and bus()) and Color3.fromRGB(176, 122, 14) or Color3.fromRGB(46, 51, 66)
	end
end
-- What was picked. Only from one motorbike to another no new vehicle is needed; `arrive` puts the player on it (set further down).
local arrive, picked
local function choose(id)
	picker.Visible = false
	picked = true
	if id == currentBike() then arrive(id, true) else event:FireServer("choose bike", id) end
end
heading = Hud.text("TextLabel", picker, UDim2.new(1, 0, 0, 28), 14)
heading.BackgroundTransparency = 1
-- One more tile for the bus, on a map that has lines
local shownTiles = table.move(Bikes.Order, 1, #Bikes.Order, 1, {})
if #busRides > 0 then table.insert(shownTiles, "Bus") end
local wide = math.max(math.floor((324 - 16 - (#shownTiles - 1) * 4) / #shownTiles), 92)
shelf = Instance.new("ScrollingFrame") -- the tiles side by side; more of them than fit are found by scrolling
shelf.Name, shelf.BackgroundTransparency, shelf.BorderSizePixel, shelf.ScrollBarThickness = "Vehicles", 1, 0, 4
shelf.ScrollingDirection, shelf.Position, shelf.Size = Enum.ScrollingDirection.X, UDim2.new(0, 8, 0, 28), UDim2.new(1, -16, 0, 148)
shelf.CanvasSize = UDim2.new(0, #shownTiles * (wide + 4) - 4, 0, 0)
shelf.Parent = picker
-- The name and the looks of a vehicle on a button
local function drawVehicle(tile, id)
	local isBus = id == "Bus"
	local name = Hud.text("TextLabel", tile, UDim2.new(1, 0, 0, 26), 14)
	name.Position, name.BackgroundTransparency, name.Text = UDim2.new(0, 0, 1, -28), 1, isBus and "Drive the bus" or Bikes.name(id)
	local view = Instance.new("ViewportFrame")
	view.Size, view.BackgroundTransparency, view.Active = UDim2.new(1, 0, 1, -26), 1, false
	view.Ambient, view.LightColor = Color3.fromRGB(170, 170, 175), Color3.fromRGB(255, 255, 255)
	if isBus then
		local Model = require(ReplicatedStorage:WaitForChild("BusModel"))
		local set = Model.new(Model.Shape, "Bus")
		Model.paint(set, busRides[1].line)
		for k, p in ipairs(set.parts) do
			p.CFrame = Model.spot(set.list[k], 0, 0)
			p.Parent = view
		end
	else
		local function fill()
			for _, p in ipairs(view:GetChildren()) do if p:IsA("BasePart") then p:Destroy() end end
			for _, made in ipairs(Bikes.parts(id, Bikes.paint(player, id))) do
				made[1].Anchored, made[1].CFrame = true, made[2]
				made[1].Parent = view
			end
		end
		fill()
		Bikes.later(id, fill)
		player:GetAttributeChangedSignal(Bikes.paintKey(id)):Connect(fill)
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView, camera.CFrame = 30, CFrame.lookAt(Vector3.new(9.5, 4.5, -8) * (isBus and 5.5 or Bikes.car(id) and 2.35 or 1.12), Vector3.new(0, isBus and 5.5 or Bikes.car(id) and 2.4 or 1.8, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = tile
end
for i, id in ipairs(shownTiles) do
	local isBus = id == "Bus"
	local tile = Hud.text("TextButton", shelf, UDim2.new(0, wide, 0, 142), 14)
	tile.Position, tile.Text = UDim2.new(0, (i - 1) * (wide + 4), 0, 0), ""
	tile.BackgroundTransparency = 0.2
	drawVehicle(tile, id)
	tile.Activated:Connect(function() if isBus then openPicker(true) else choose(id) end end)
	tiles[id] = tile
end
if #busRides > 0 then
	linePage = Instance.new("Frame")
	linePage.Name, linePage.BackgroundTransparency, linePage.Visible = "Lines", 1, false
	linePage.Position, linePage.Size = UDim2.new(0, 8, 0, 28), UDim2.new(1, -16, 1, -28)
	for i, r in ipairs(busRides) do
		local b = Hud.text("TextButton", linePage, UDim2.new(1, 0, 0, 34), 13)
		b.Position, b.Text, b.BackgroundColor3 = UDim2.new(0, 0, 0, (i - 1) * 36), r.name, Color3.fromRGB(58, 64, 82)
		b.Activated:Connect(function() choose("Bus/" .. r.line.id) end)
	end
	linePage.Parent = picker
end
player:GetAttributeChangedSignal("Bike"):Connect(showBike)
showBike()
picker.Parent = Hud.gui("BikePicker")

local seat, root, lv, ao
local speed, yaw, lean, pitch = 0, 0, 0, 0
local bike = Riding.new() -- the lean, the front wheel and the hands on the gas of the motorbike
local wagon = Driving.new() -- the same of a car
local gearbox = Gearbox.new() -- automatic or manual, for the vehicles that have gears
local startedAt, finishedIn
local skipped = false
local started = false -- whether this body has been on the road yet
local rescuedAt = -10
local wheels = 0 -- how far the front wheels of the bus are turned, in degrees, positive to the right
local doorSide, doorsShut = 0, 0 -- the doors of the bus that are open: 1 right, -1 left, 0 none; and from when they are shut again
local served = {} -- the stops of the line where the doors were opened
local renew = false -- the next place needs a new vehicle: the old one is of the other kind
local pushing, stuckFor = false, 0 -- stuckFor: seconds of pushing without getting anywhere

local function yawOf(cf)
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

-- The ground or bridge under the bike: nil until it has loaded here. Looks from just above the bike,
-- so the road over an underpass does not count.
local params, busParams
local function driving() return root ~= nil and root.Parent ~= nil and root.Parent:FindFirstChild("Body") ~= nil end
-- The hidden box of the car the player drives, or nil
local function shell() return root ~= nil and root.Parent ~= nil and root.Parent:FindFirstChild("Shell") or nil end
-- far: also what lies deep below, for a bus
local function groundUnder(pos, far)
	if driving() and not far then
		-- The flyovers of the bus lines are not in Ground but drawn near the player, in Scenery. Looks less far down, so
		-- that the land below a flyover that is still loading is not taken for the road.
		local these = busParams
		if not these then
			local ground, scenery = workspace:FindFirstChild("Ground"), workspace:FindFirstChild("Scenery")
			if not ground then return nil end
			these = RaycastParams.new()
			these.FilterType = Enum.RaycastFilterType.Include
			these.FilterDescendantsInstances = scenery and { ground, scenery } or { ground }
			if scenery then busParams = these end -- or looks for it again next time
		end
		return workspace:Raycast(pos + Vector3.new(0, 7, 0), Vector3.new(0, -14, 0), these)
	end
	if not params then
		local ground = workspace:FindFirstChild("Ground")
		if not ground then return nil end
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { ground }
	end
	return workspace:Raycast(pos + Vector3.new(0, 7, 0), Vector3.new(0, -60, 0), params)
end

-- Rumble strips are only drawn on the road: how far the nose dips on one right now, in radians. The bus feels less of it.
local SHAKE = 0.022
-- Speed bumps make you slow down. Faster than easy (km/h) over one costs a jolt and keep: this part of what you had too much.
local OVER = { bump = { easy = 22, keep = 0.4 }, tall = { easy = 8, keep = 0.15 } }
local JOLT = 0.2 -- radians the nose is thrown up at most
local jolt, joltedBy = 0, nil
local strips = {}
for _, b in ipairs(Route.Bumps or {}) do
	local key = math.floor(b.x / 64) .. "," .. math.floor(b.z / 64)
	strips[key] = strips[key] or {}
	table.insert(strips[key], b)
end
-- The bump or strip under this spot, reach metres to both sides of its middle
local function bumpUnder(pos, reach, rumbling)
	local cx, cz = math.floor(pos.X / 64), math.floor(pos.Z / 64)
	for ix = cx - 1, cx + 1 do
		for iz = cz - 1, cz + 1 do
			for _, b in ipairs(strips[ix .. "," .. iz] or {}) do
				local dx, dz = pos.X - b.x, pos.Z - b.z
				local along, across = dx * b.ux + dz * b.uz, dx * b.uz - dz * b.ux
				if (b.kind == "rumble") == rumbling and math.abs(along) < reach * M and math.abs(across) < b.half + 1 and math.abs(pos.Y - b.y) < 12 then return b end
			end
		end
	end
	return nil
end
local function rumble(pos)
	if math.abs(speed) < 8 * KMH or not bumpUnder(pos, 2, true) then return 0 end
	return math.sin(os.clock() * 75) * SHAKE * (driving() and 0.25 or shell() and 0.35 or 1)
end
-- Too fast over a speed bump: most of the extra speed is gone at once, and the nose is thrown up
local function overBump(pos, dt)
	jolt = jolt * math.max(1 - 5 * dt, 0)
	local b = bumpUnder(pos, 3, false)
	local over = b and OVER[b.kind]
	if not over then
		joltedBy = nil
		return
	end
	local easy, now = over.easy * KMH, math.abs(speed)
	if now > easy and joltedBy ~= b then
		jolt = math.min((now - easy) / (60 * KMH), 1) * JOLT * (driving() and 0.2 or shell() and 0.35 or 1)
		speed = (easy + (now - easy) * over.keep) * (speed < 0 and -1 or 1)
	end
	joltedBy = b
end

-- Puts the bike at a spot with the player on it. parked: only brings the bike, the player stays where they are.
local function placeAt(x, y, z, heading, parked)
	Crash.standUp()
	if parked then
		renew = false
		event:FireServer("park bike", x, y, z, heading)
		return
	end
	yaw = heading
	speed, lean, pitch, stuckFor, wheels = 0, 0, 0, 0, 0
	bike:rest()
	wagon:rest()
	gearbox:fit(currentBike(), 0)
	if doorSide ~= 0 then
		doorSide = 0
		event:FireServer("doors", 0)
	end
	if renew or not root or not root.Parent or (root.Position - Vector3.new(x, y, z)).Magnitude > 250 then
		-- Off the bike, or going far: ask for a new one there. It waits until the ground has loaded.
		renew = false
		event:FireServer("new bike", x, y, z, yaw)
		return
	end
	root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
	root.Parent:PivotTo(CFrame.new(x, y + 2.4, z) * CFrame.Angles(0, yaw, 0))
end
local function place(x, y, z, i, line, parked)
	line = line or points
	i = math.min(i, #line - 1)
	local a, b = line[i], line[i + 1]
	placeAt(x, y, z, math.atan2(-(b.x - a.x), -(b.z - a.z)), parked)
end

-- The road closest to a spot, whichever it is, not only the ride: away, x, y, z, yaw. Nothing if there is none within reach.
local REACH = 420 -- studs, about 120 m
local ROAD_FOLDERS = { "Roads", "Side streets", "Rail roads", "Scenery" }
-- In the map with everything in it, Scenery draws the roads: flat, wide, dark blocks without a name of their own. The darkest asphalt is 82, 83, 87 (map/builder/finish.py)
local function isRoad(p)
	if p.Name == "Road" then return true end
	return p.Name == "B" and not p.CanCollide and p.Size.Y < 0.3 and p.Size.X > 6 and p.Size.Z > 10 and p.Color.R < 0.33 and p.Color.G < 0.33 and p.Color.B < 0.345
end
local function nearestRoad(pos, facing)
	local best, bx, by, bz, dx, dz, half = REACH, nil, nil, nil, nil, nil, 0
	local oneWay = false -- a bus line is only driven in its own direction, in its own lane
	local function try(line, wide, flat)
		local _, away, i, x, z, y = closest(line, pos)
		if away >= best then return end
		if flat then
			-- the streets have no heights of their own
			local ground = groundUnder(Vector3.new(x, pos.Y + 8, z), true)
			if not ground then return end
			y = ground.Position.Y
		elseif math.abs(y - pos.Y) > 60 then
			return -- on a bridge far above, or under one
		end
		best, bx, by, bz, half, oneWay = away, x, y, z, wide, line == points and ride.line ~= nil
		dx, dz = line[i + 1].x - line[i].x, line[i + 1].z - line[i].z
	end
	for _, r in ipairs(rides) do try(r.points, 0) end
	if ride.line then try(points, 0) end
	for _, line in ipairs(Route.Shortcuts or {}) do try(line, 0) end
	for _, s in ipairs(streetsAround(pos)) do try(s, s.half, true) end
	for _, name in ipairs(ROAD_FOLDERS) do
		local folder = workspace:FindFirstChild(name)
		for _, p in ipairs(folder and folder:GetChildren() or {}) do
			if isRoad(p) and (p.Position - pos).Magnitude < REACH + p.Size.X / 2 then
				local a, b = (p.CFrame * CFrame.new(-p.Size.X / 2, p.Size.Y / 2, 0)).Position, (p.CFrame * CFrame.new(p.Size.X / 2, p.Size.Y / 2, 0)).Position
				try({ { x = a.X, y = a.Y, z = a.Z }, { x = b.X, y = b.Y, z = b.Z } }, p.Size.Z / 2)
			end
		end
	end
	if not bx then return nil end
	local length = math.sqrt(dx * dx + dz * dz)
	dx, dz = dx / length, dz / length
	-- The way the player looks, on the left side of the road
	if not oneWay and dx * -math.sin(facing) + dz * -math.cos(facing) < 0 then dx, dz = -dx, -dz end
	local side = math.min(half / 2, 7)
	return best, bx + dz * side, by, bz - dx * side, math.atan2(-dx, -dz)
end
local FETCH = 40 * M -- on foot with no road this close, the bike comes right beside the player
local safe -- the last spot with ground under the bike, or under the player on foot
-- parked: bring the bike to the player, instead of the player to the road
local function returnTo(pos, parked)
	local _, away, i, x, z, y = locate(pos)
	local line, li, lx, lz, ly = onShortcut(pos, away)
	if line then
		x, y, z, i = lx, ly, lz, li
		away = math.sqrt((pos.X - lx) ^ 2 + (pos.Z - lz) ^ 2)
	end
	local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local facing = body and yawOf(body.CFrame) or yaw
	if away < 60 and math.abs(y - pos.Y) < 60 and not parked then
		place(x, y, z, i, line)
		return
	end
	-- Away from the ride, also after its end: the road right here, never a jump to the ride
	local near, rx, ry, rz, heading = nearestRoad(pos, facing)
	if near and parked and near > FETCH then near = nil end
	if not near then
		-- No road here: at the player's feet, or on the last ground that was under the bike
		local ground = not parked and groundUnder(pos, true)
		local spot = ground and ground.Position or (not parked and safe) or pos - Vector3.new(0, 3, 0)
		rx, ry, rz, heading = spot.X, spot.Y, spot.Z, facing
	end
	local clear = bus() and 30 or Bikes.car(currentBike()) and 14 or 8 -- a bus is 43 studs long, a car 16
	if parked and math.sqrt((rx - pos.X) ^ 2 + (rz - pos.Z) ^ 2) < clear - 2 then
		local all = RaycastParams.new()
		all.FilterType = Enum.RaycastFilterType.Exclude
		all.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild(player.Name .. "_Motor") }
		-- not on top of the player: ahead, or where the ground goes on, as on a platform
		for _, turn in ipairs({ 0, math.pi, math.pi / 2, -math.pi / 2 }) do
			local sx, sz = rx - math.sin(heading + turn) * clear, rz - math.cos(heading + turn) * clear
			local ground = workspace:Raycast(Vector3.new(sx, ry + 5, sz), Vector3.new(0, -8, 0), all)
			if ground and math.abs(ground.Position.Y - ry) < 2 then
				rx, ry, rz = sx, ground.Position.Y, sz
				break
			end
		end
	end
	placeAt(rx, ry, rz, heading, parked)
end
Crash.back = returnTo
-- The bike standing somewhere without its rider: how far from the player, in studs
local function parkedAway()
	local bike = workspace:FindFirstChild(player.Name .. "_Motor")
	local r, body = bike and bike:FindFirstChild("Root"), player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return r and body and (r.Position - body.Position).Magnitude or math.huge
end
-- The bus or motorbike of another player that the player rides along on, or nil
local function alongIn()
	local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
	local on = humanoid and humanoid.SeatPart
	return on and on:IsA("Seat") and on.Parent and (on.Name == "Pillion" or on.Name == "Passenger" or on.Parent:FindFirstChild("Body")) and on.Parent or nil
end
local function mount() return bus() and 40 or 30 end -- studs: from this close you can get on
local function backToRoad()
	if Crash.isDown() or alongIn() or RaceClient.held() then return end -- lying on the road: Crash brings the player back
	if root and root.Parent then
		returnTo(root.Position)
	elseif parkedAway() < mount() then
		event:FireServer("get on")
	else
		local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if body then returnTo(body.Position, true) end
	end
end
local function startOver()
	startedAt, finishedIn, skipped, lastSegment = nil, nil, false, 1
	table.clear(served)
	place(points[1].x, points[1].y, points[1].z, 1)
end
local roadItem = Hud.item(1, "Back to road" .. Hud.key("Road"), backToRoad)
Hud.item(2, "Restart ride", function() if not RaceClient.again() then startOver() end end)
if #rides > 1 then
	local names = {}
	for i, ride in ipairs(rides) do names[i] = ride.name end
	Hud.list(4, "Change ride", names, function(n)
		RaceClient.leave()
		chosen = n
		useRide(rides[n])
		startOver()
	end)
end
-- On to the vehicle that was picked. again: it is the one they have
local going -- the start picked in the main menu, until the vehicle for it is there
arrive = function(id, again)
	local line = Bikes.bus(id)
	if going then
		local start = going
		going = nil
		renew = renew or not again and (line ~= nil or ride.line ~= nil)
		chosen = start.number or chosen
		useRide(start.ride)
		startedAt, finishedIn, skipped, lastSegment = nil, nil, start.point > 1, start.point
		table.clear(served)
		local p = points[start.point]
		place(p.x, p.y, p.z, start.point)
	elseif line then
		RaceClient.leave()
		for _, r in ipairs(busRides) do if r.line == line then useRide(r) end end
		renew = renew or not again
		startOver()
	elseif ride.line then -- from the bus back to a motorbike, on the closest road of the last ride
		useRide(rides[chosen])
		startedAt, finishedIn, skipped = nil, nil, false
		renew = true
		local body = root and root.Parent and root or (player.Character and player.Character:FindFirstChild("HumanoidRootPart"))
		if body then returnTo(body.Position) end
	elseif renew then -- to or from a car: a new one where the player is
		local body = root and root.Parent and root or (player.Character and player.Character:FindFirstChild("HumanoidRootPart"))
		if body then returnTo(body.Position) end
	end
end
local wasBus, wasKind = bus() ~= nil, Bikes.kind(currentBike())
player:GetAttributeChangedSignal("Bike"):Connect(function()
	local isBus, kind = bus() ~= nil, Bikes.kind(currentBike())
	if picked then
		if wasBus and not isBus or kind ~= wasKind or kind == "car" then renew = true end
		arrive(currentBike(), false)
	elseif wasBus and not isBus and ride.line then -- the server gives a motorbike after a new start
		useRide(rides[chosen])
	end
	picked, wasBus, wasKind = false, isBus, kind
end)

-- Jump to the start of the next section, for testing one part without riding there
local function nextSection()
	for _, section in ipairs(sections) do
		if section.point > lastSegment + 1 then return section end
	end
	return sections[2] and sections[1]
end
local skip = Hud.item(5, "Skip ahead", function()
	local section = nextSection()
	if not section or RaceClient.active() then return end
	lastSegment, skipped, finishedIn = section.point, true, nil
	local p = points[section.point]
	place(p.x, p.y, p.z, section.point)
end)
skip.set("Skip ahead", #sections > 1)
UserInputService.InputBegan:Connect(function(input, typing)
	if typing then return end
	if Keys.is(input, "Road") then backToRoad() end
	if Keys.is(input, "Vehicle") then
		if picker.Visible then picker.Visible = false else openPicker(false) end
	end
end)

-- The bus: its doors, its stops and the view from the driver's seat
-- The stop the bus is at, or the next one when it is between two: its number and the metres to go
local function nextStop(done)
	for i, stop in ipairs(ride.sections) do
		local left = (along[stop.point] - done) / M
		if left > -AT_STOP then return i, left end
	end
	return nil
end
local function useDoors()
	if not driving() or root.Anchored then return end
	if doorSide ~= 0 then
		doorSide, doorsShut = 0, os.clock() + DOOR_SECONDS
	else
		if math.abs(speed) > 0.6 * M then return end
		speed, doorSide = 0, -1
		if ride.line then
			local done, side = locate(root.Position)
			local i, left = nextStop(done)
			if i and left < AT_STOP and side < 4 * M then
				served[i] = true
				if ride.sections[i].right then doorSide = 1 end
				if i == #ride.sections and not finishedIn then finishedIn = startedAt and os.clock() - startedAt or 0 end
			end
		end
	end
	event:FireServer("doors", doorSide)
end
local inside = false
local before -- the zoom limits as they were
local viewRun
local busView = false -- the camera was set for the bus, and has to come back after it
-- The limits are narrow only for a moment: that moves the camera, and after it the player zooms as they like
local function setView(fromSeat)
	inside, busView = fromSeat, driving()
	local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
	if humanoid then BusDrive.view(root and root.Parent, humanoid, inside and driving()) end
	before = before or { player.CameraMinZoomDistance, player.CameraMaxZoomDistance }
	local mine = {}
	viewRun = mine
	player.CameraMinZoomDistance, player.CameraMaxZoomDistance = before[1], before[2]
	if inside then
		player.CameraMaxZoomDistance = before[1]
		return
	end
	-- The whole bus, or the usual distance on foot and on the motorbike
	if driving() then player.CameraMinZoomDistance = 58 else player.CameraMinZoomDistance, player.CameraMaxZoomDistance = 12, 16 end
	task.delay(0.4, function()
		if viewRun == mine then player.CameraMinZoomDistance, player.CameraMaxZoomDistance = before[1], before[2] end
	end)
end
-- The view from the driver's seat of the bus, or from the rider's eyes on the motorbike
local function switchView()
	if driving() then setView(not inside) elseif shell() then CarView.toggle() elseif root and root.Parent then RiderView.toggle() end
end
local viewItem = Hud.item(6, "", switchView)
-- On/off switch in the menu for overhead player names (local to this player)
local showNames = true
local function applyNames(character)
	local h = character and character:FindFirstChild("Humanoid")
	if h then h.NameDisplayDistance = showNames and 100 or 0 end
end
local function watchNames(who)
	if who.Character then applyNames(who.Character) end
	who.CharacterAdded:Connect(function(ch)
		applyNames(ch)
		if ch.ChildAdded then ch.ChildAdded:Connect(function(c) if c.Name == "Humanoid" then applyNames(ch) end end) end
	end)
end
if Players.GetPlayers then for _, who in ipairs(Players:GetPlayers()) do watchNames(who) end end
Players.PlayerAdded:Connect(watchNames)
local namesItem
namesItem = Hud.item(8, "Player names: on", function()
	showNames = not showNames
	namesItem.set("Player names: " .. (showNames and "on" or "off"))
	if Players.GetPlayers then for _, who in ipairs(Players:GetPlayers()) do applyNames(who.Character) end end
end)
local graphicsItem = Hud.item(9, "", function() Graphics.set(Graphics.get() == "Low" and "High" or "Low") end)
Graphics.onChange(function(level) graphicsItem.set("Graphics: " .. level) end)
Graphics.start()
do
	local item = Hud.item(9, "", function() Gauges.set(not Gauges.shown()) end)
	Gauges.onChange(function() item.set("Speed and revs: " .. (Gauges.shown() and "on" or "off")) end)
end
viewItem.set("Driver's view", false)
RiderPose.start() -- hands on the grips and feet on the floorboard, for every player
RiderView.start(function() return root and root.Parent and not driving() and not shell() and not Crash.isDown() and root or nil end, function() return picker.Visible or Hud.open() or MainMenu.isOpen() end)
CarView.start(function() return shell() and root or nil end, MainMenu.isOpen)
UserInputService.InputBegan:Connect(function(input, typing)
	if typing then return end
	if Keys.is(input, "Doors") then useDoors() end
	if Keys.is(input, "View") then switchView() end
end)

-- Automatic or manual (M), and the gears up and down (E and Q), for a car and for a motorbike with a clutch
local gearItem
local notice, noticeUntil = "", 0
local function tell(text) notice, noticeUntil = text, os.clock() + 2 end
local function seated() return root ~= nil and root.Parent ~= nil and not driving() and not Crash.isDown() end
local function showGearbox()
	gearItem.set("Gearbox: " .. (gearbox.manual and "manual" or "automatic") .. Hud.key("Manual"), not UserInputService.TouchEnabled and seated() and Gearbox.has(currentBike()))
end
local function switchGearbox()
	if not seated() then return end
	if gearbox:toggle(currentBike(), speed / KMH) then
		tell(gearbox.manual and string.format("Manual: %s up, %s down", Keys.label("GearUp"), Keys.label("GearDown")) or "Automatic")
	else
		tell("This one has no gears")
	end
	showGearbox()
end
gearItem = Hud.item(6, "", switchGearbox)
showGearbox()
local function shift(by)
	if not seated() or not Gearbox.has(currentBike()) then return end
	if not gearbox.manual then
		tell(string.format("Press %s for manual", Keys.label("Manual")))
	elseif not gearbox:shift(currentBike(), speed / KMH, by) and by < 0 and gearbox.gear > 1 then
		tell("Too fast for gear " .. gearbox.gear - 1)
	end
end
-- The status on the road. The speed and the gear are in it only when the dials (Gauges) are hidden
local function riding(road, rest)
	local id, line = currentBike(), {}
	if not Gauges.shown() then table.insert(line, string.format("%d km/h", math.floor(math.abs(speed) / KMH + 0.5))) end
	if rest then table.insert(line, rest) end
	if gearbox:on(id) and seated() and not Gauges.shown() then
		local hint = gearbox:hint(id, speed / KMH)
		table.insert(line, (speed < -0.3 and "R" or "gear " .. gearbox.gear) .. (hint > 0 and " ▲" or hint < 0 and " ▼" or ""))
	end
	return road .. (#line > 0 and "\n" .. table.concat(line, "   ") or "") .. (os.clock() < noticeUntil and "\n" .. notice or "")
end
UserInputService.InputBegan:Connect(function(input, typing)
	if typing then return end
	if Keys.is(input, "Manual") then switchGearbox() end
	if Keys.is(input, "GearUp") then shift(1) end
	if Keys.is(input, "GearDown") then shift(-1) end
end)
local function showView() viewItem.set(((driving() or shell()) and "Driver's view" or "Rider's view") .. Hud.key("View"), root ~= nil) end
Keys.onChange(function()
	roadItem.set("Back to road" .. Hud.key("Road"))
	showBike()
	showView()
	showGearbox()
end)

-- The horn: H, or the round button on a touch screen. Held it is one long honk, tapped it beeps as fast as you can tap.
-- The attribute "Horn" on the player tells the traffic about it.
local myHorn
local function readyHorn()
	local id = Bikes.horn(currentBike())
	if myHorn and myHorn.id == id then return end
	if myHorn then myHorn.destroy() end
	myHorn = HeldHorn.new(id, nil, true)
end
local honking = false
local function honk(on)
	on = on and root ~= nil and root.Parent ~= nil
	if on == honking then return end
	honking = on
	player:SetAttribute("Horn", on)
	if on then
		readyHorn()
		myHorn.press()
	else
		myHorn.release()
	end
	event:FireServer("horn", on)
end
player:GetAttributeChangedSignal("Bike"):Connect(function()
	honk(false)
	gearbox:fit(currentBike(), speed / KMH) -- another motorbike under the rider
	showGearbox()
	readyHorn()
end)
task.spawn(readyHorn)
-- Other players' horns
local theirs = {}
event.OnClientEvent:Connect(function(what, who, on)
	if what ~= "horn" or who == player then return end
	local bike = workspace:FindFirstChild(who.Name .. "_Motor")
	local body = bike and bike:FindFirstChild("Root")
	local id, horn = Bikes.horn(who:GetAttribute("Bike") or Bikes.Default), theirs[who]
	if horn and (horn.id ~= id or horn.sound.Parent ~= body or not body) then
		horn.destroy()
		horn, theirs[who] = nil, nil
	end
	if on and body then
		horn = horn or HeldHorn.new(id, body, false)
		theirs[who] = horn
		horn.press()
	elseif horn then
		horn.release()
	end
end)
Players.PlayerRemoving:Connect(function(who) theirs[who] = nil end)
-- In a crash the rider's side tells who sits behind that they come off as well
Crash.thrown = function(flight, force) event:FireServer("thrown", flight, force) end
event.OnClientEvent:Connect(function(what, flight, force)
	local on = what == "thrown" and alongIn()
	if on and on:FindFirstChild("Pillion") then Crash.throwOff(flight, force) end
end)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and Keys.is(input, "Horn") then honk(true) end
end)
UserInputService.InputEnded:Connect(function(input)
	if Keys.is(input, "Horn") then honk(false) end
end)
UserInputService.WindowFocusReleased:Connect(function() honk(false) end)
local hornButton
if UserInputService.TouchEnabled then
	hornButton = Hud.text("TextButton", Hud.gui("HornButton"), UDim2.new(0, 56, 0, 56), 13)
	hornButton.AnchorPoint = Vector2.new(1, 1)
	hornButton.Text, hornButton.Visible = "Horn", false
	-- Just left of Roblox's jump button, which is larger and higher up on tablets
	Hud.onScreen(function()
		local small = Hud.small()
		local size = small and 56 or 80
		hornButton.Size = UDim2.new(0, size, 0, size)
		hornButton.Position = UDim2.new(1, small and -107 or -186, 1, small and -26 or -110)
		Hud.round(hornButton, size / 2)
	end)
	hornButton.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then honk(true) end
	end)
	hornButton.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then honk(false) end
	end)
end

-- A fast bike can get ahead of the ground that is still loading. Then a hidden floor carries it at the height of the
-- road, and it slows down until the ground is there. Returns the height of the floor while it is in use.
local floor = Instance.new("Part")
floor.Name, floor.Size = "Safety floor", Vector3.new(24, 2, 40)
floor.Anchored, floor.Transparency, floor.CanQuery, floor.CanTouch = true, 1, false, false
floor.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0, 100, 100)
local FLOOR_AWAY = CFrame.new(0, -5000, 0)
floor.CFrame = FLOOR_AWAY
floor.Parent = workspace
local lastGround -- where the ground was last seen: { position, normal, when, root }
local floorUsed = false
local function carry(ground, heading)
	local pos = root.Position
	if ground then lastGround = { ground.Position, ground.Normal, os.clock(), root } end
	local big = driving()
	local soon = pos + heading * (math.max(speed * 0.12, 0) + (big and 3 * M or 0))
	local height
	if not (ground and groundUnder(soon)) and lastGround and lastGround[4] == root then
		local at, normal = lastGround[1], lastGround[2]
		local _, away, _, _, _, y = locate(pos)
		local line, _, _, _, ly = onShortcut(pos, away)
		if line then y, away = ly, 0 end
		if away < 60 then
			height = y
		elseif os.clock() - lastGround[3] < 5 then
			height = at.Y - (normal.X * (pos.X - at.X) + normal.Z * (pos.Z - at.Z)) / math.max(normal.Y, 0.9)
		end
		-- far below: it fell off something, and gets put back on the road. Far above: it is on a bridge.
		if height and (pos.Y < height - 4 or pos.Y > height + 12) then height = nil end
	end
	if height then
		floor.Size = big and Vector3.new(24, 2, 60) or Vector3.new(24, 2, 40)
		floor.CFrame = CFrame.new(pos.X, height - 1.05, pos.Z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(big and pitch or 0, 0, 0)
	elseif floorUsed then
		floor.CFrame = FLOOR_AWAY
	end
	floorUsed = height ~= nil
	return height
end

local function onSeated(humanoid, active, seatPart)
	if active and seatPart and seatPart:IsA("VehicleSeat") then
		local r = seatPart.Parent:WaitForChild("Root", 10)
		local v, u = r and r:WaitForChild("Velocity", 10), r and r:WaitForChild("Upright", 10)
		if not v or not u or humanoid.SeatPart ~= seatPart or root == r then return end
		seat, root, lv, ao = seatPart, r, v, u
		speed, lean, pitch, yaw, wheels = 0, 0, 0, yawOf(r.CFrame), 0
		bike:rest()
		wagon:rest()
		doorSide = 0
		if driving() then event:FireServer("doors", 0) end -- as they may have been left open
		if driving() or shell() then BusDrive.balls(r.Parent, false) end
		showView()
		gearbox:fit(currentBike(), 0)
		showGearbox()
		if driving() or busView then setView(false) end
		while r.Parent and r.Anchored do
			if groundUnder(r.Position) then event:FireServer("ground ready") end
			task.wait(0.25)
		end
	elseif not active then
		honk(false)
		if lv then lv.VectorVelocity = Vector3.new(0, 0, 0) end
		if lv and (driving() or shell()) then
			lv.MaxAxesForce = Vector3.new(lv.MaxAxesForce.X, 0, lv.MaxAxesForce.Z)
			BusDrive.balls(root.Parent, true)
		end
		viewItem.set("Driver's view", false)
		seat, root, lv, ao = nil, nil, nil, nil
		showGearbox()
		if busView then setView(false) end -- after root is empty: on foot now
	end
end
local function onCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	seat, root, lv, ao = nil, nil, nil, nil
	if ride.line or not started then startedAt, finishedIn, skipped, lastSegment = nil, nil, false, 1 end
	humanoid.Seated:Connect(function(active, seatPart) onSeated(humanoid, active, seatPart) end)
	-- Seated can fire before the bike has loaded here, with no seat; try again once the seat arrives.
	local lastBus -- the bus they sit in, as its driver or a passenger
	local behind -- the motorbike they sit on behind its rider
	local side -- of the car they sit in: where they get out
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		local on = humanoid.SeatPart and humanoid.SeatPart.Parent
		if not humanoid.SeatPart and lastBus and lastBus.Parent then BusDrive.getOff(lastBus, humanoid, side) end
		lastBus = on and (on:FindFirstChild("Body") or on:FindFirstChild("Shell")) and on or nil
		if lastBus and on:FindFirstChild("Root") then side = on.Root.CFrame:PointToObjectSpace(humanoid.SeatPart.Position).X > 0 and 1 or -1 end
		if not humanoid.SeatPart and behind and not Crash.isDown() then Pillion.getOff(behind, humanoid) end
		behind = on and humanoid.SeatPart.Name == "Pillion" and on or nil
		if humanoid.SeatPart then onSeated(humanoid, true, humanoid.SeatPart) end
	end)
	if humanoid.SeatPart then onSeated(humanoid, true, humanoid.SeatPart) end
	-- A new body after a reset or a fall: on where the last one was, not back at the start of the ride
	local spot = started and safe
	started = false -- the start of the map, where the new body stands for a moment, is not a spot to remember
	if not spot then return end
	character:WaitForChild("HumanoidRootPart")
	task.wait(0.7) -- the server has made the bus a motorbike again by then
	if player.Character == character then returnTo(spot + Vector3.new(0, 3, 0)) end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then task.spawn(onCharacter, player.Character) end

-- The status while driving a bus line, and its buttons
local function showLine(done, side, stuck)
	local kmh = math.floor(math.abs(speed) / KMH + 0.5)
	local still = math.abs(speed) <= 0.6 * M
	local doors = (doorSide ~= 0 or still) and { (doorSide ~= 0 and "Close doors" or "Open doors") .. Hud.key("Doors"), useDoors } or nil
	local count = 0
	for _ in pairs(served) do count = count + 1 end
	local stops = string.format("%d of %d stops served", count, #ride.sections)
	if finishedIn then
		status.show(string.format("%s, last stop, in %d:%02d%s\n%s", ride.finish, math.floor(finishedIn / 60), math.floor(finishedIn % 60), skipped and " (skipped ahead)" or "", stops),
			nil, { "Drive again", startOver }, doors)
		return
	end
	local i, left = nextStop(done)
	local text = string.format("%s to %s", ride.line.route, ride.line.to) .. (Gauges.shown() and "\n" or string.format("   %d km/h\n", kmh))
	if not i then
		text = text .. "Past the last stop"
	else
		local name = ride.sections[i].name
		if left > AT_STOP then
			text = text .. string.format(left < 950 and "Next: %s, %d m" or "Next: %s, %.1f km", name, left < 950 and math.floor(left / 10) * 10 or left / 1000)
		elseif side > 4 * M then
			text = text .. name .. ": pull up closer to the stop"
		elseif doorSide ~= 0 then
			text = text .. name .. ": doors open"
		else
			text = text .. name .. (served[i] and ": drive on" or still and ": open the doors" or ": stop here")
		end
	end
	status.show(text .. "\n" .. stops, nil, doors or stuck, doors and stuck)
end

-- Fly mode for testing, G: only where the server says this player may (BikeServer). W A S D where the camera looks, Space up,
-- Ctrl down, Shift faster. Turning it off puts you down on whatever is below.
local flying, flyPart, flyWalker -- where the flyer is now, or nil
local function flown() -- what moves: the motorbike while sitting on it, else the character. Not the bus
	local walker = player.Character and player.Character:FindFirstChild("Humanoid")
	if walker and seat and walker.SeatPart == seat and root and root.Parent and not driving() then return root.Parent, root, walker end
	local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if walker and body and not walker.SeatPart then return player.Character, body, walker end
end
local function stopFly()
	if flyPart and flyPart.Parent then flyPart.Anchored = false end
	if flyWalker and flyWalker.Parent and flyWalker.SetStateEnabled then pcall(function() flyWalker:SetStateEnabled(Enum.HumanoidStateType.Jumping, true) end) end
	flying, flyPart, flyWalker = nil, nil, nil
end
UserInputService.InputBegan:Connect(function(input, typing)
	if typing or input.KeyCode ~= Enum.KeyCode.G or not player:GetAttribute("Dev") then return end
	local model, part, walker = flown()
	if not model or (not flying and part.Anchored) or Crash.isDown() then return end
	if not flying then
		flying, flyPart, flyWalker = part.Position + Vector3.new(0, 10, 0), part, walker
		part.Anchored = true
		part.AssemblyLinearVelocity, speed = Vector3.new(0, 0, 0), 0
		if walker and walker.SetStateEnabled then pcall(function() walker:SetStateEnabled(Enum.HumanoidStateType.Jumping, false) end) end
		return
	end
	local at = flying
	stopFly()
	local ignore = RaycastParams.new()
	ignore.FilterType, ignore.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { model, player.Character }
	local below = workspace:Raycast(at, Vector3.new(0, -4000, 0), ignore)
	if below then model:PivotTo(CFrame.new(below.Position + Vector3.new(0, 3, 0)) * CFrame.Angles(0, yaw, 0)) end
	part.AssemblyLinearVelocity, speed = Vector3.new(0, 0, 0), 0
	safe = below and below.Position or safe
end)
local function fly(dt)
	local model, part, walker = flown()
	if not model or Crash.isDown() then
		stopFly()
		return false
	end
	if flyPart ~= part then
		if flyPart and flyPart.Parent then flyPart.Anchored = false end
		flyPart, part.Anchored = part, true
	end
	if flyWalker ~= walker then
		if flyWalker and flyWalker.Parent and flyWalker.SetStateEnabled then pcall(function() flyWalker:SetStateEnabled(Enum.HumanoidStateType.Jumping, true) end) end
		flyWalker = walker
		if walker and walker.SetStateEnabled then pcall(function() walker:SetStateEnabled(Enum.HumanoidStateType.Jumping, false) end) end
	end
	local cam = workspace.CurrentCamera
	local look = cam and cam.CFrame.LookVector or Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local flat = Vector3.new(look.X, 0, look.Z)
	local forward = flat.Magnitude > 0.001 and flat.Unit or Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local function held(key) return UserInputService:IsKeyDown(Enum.KeyCode[key]) and 1 or 0 end
	local up = held("Space") - math.max(held("LeftControl"), held("RightControl"))
	local way = forward * (held("W") - held("S")) + right * (held("D") - held("A")) + Vector3.new(0, up, 0)
	if way.Magnitude > 1 then way = way.Unit end
	local fast = math.max(held("LeftShift"), held("RightShift")) == 1
	flying = flying + way * ((fast and 600 or 150) * M / 3.6 * dt)
	yaw = math.atan2(-forward.X, -forward.Z)
	model:PivotTo(CFrame.new(flying.X, flying.Y, flying.Z) * CFrame.Angles(0, yaw, 0))
	part.AssemblyLinearVelocity, speed = Vector3.new(0, 0, 0), 0
	if lv then lv.VectorVelocity = Vector3.new(0, 0, 0) end
	if ao then ao.CFrame = CFrame.Angles(0, yaw, 0) end
	status.show("Fly mode (G to land)")
	return true
end

local runEngine = Engines.own()
local lookedAt = 0 -- when the ground under a player on foot was last looked for
RunService.Heartbeat:Connect(function(dt)
	-- The engine runs while you sit on the bike and dies when you fall
	local on = root ~= nil and root.Parent ~= nil and not Crash.isDown() and not MainMenu.isOpen()
	-- "Get on" and the like: not for who already sits somewhere, and not behind a menu or the loading screen
	local body = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	PromptService.Enabled = body ~= nil and body.SeatPart == nil and not (MainMenu.isOpen() or Hud.open() or picker.Visible)
	local held = on and gearbox:on(currentBike()) and gearbox.gear or nil
	local revs, gear = runEngine(dt, Bikes.engine(currentBike()), on and speed / KMH or 0, on and not root.Anchored and math.max((Keys.drive(seat.ThrottleFloat, 0)), 0) or 0, on, player:GetAttribute("Horn"), held)
	if on and shell() then CarView.engine(revs, gear, held ~= nil) end
	RiderView.engine(Bikes.engine(currentBike()), revs, gear, held ~= nil)
	Gauges.run(on and not flying and Bikes.engine(currentBike()) or nil, speed / KMH, revs, gear, held ~= nil, gearbox:hint(currentBike(), speed / KMH), driving() and BUS.top or nil)
	if hornButton then hornButton.Visible = root ~= nil and root.Parent ~= nil end
	if flying and fly(dt) then return end
	if Crash.isDown() then
		status.show(string.format("You crashed at %d km/h", math.floor(Crash.lastHit + 0.5)))
		return
	end
	if not root or not root.Parent then
		local host = alongIn()
		if host then
			local kmh = host.Root.AssemblyLinearVelocity.Magnitude / KMH
			if host:FindFirstChild("Pillion") then
				status.show(string.format("On the back of a motorbike   %d km/h\nJump to get off", math.floor(kmh + 0.5)))
				return
			end
			status.show(string.format(host:FindFirstChild("Shell") and "Passenger in a car   %d km/h\nJump to get out" or "Passenger in the bus   %d km/h\nJump to get off", math.floor(kmh + 0.5)), nil, { "Next seat", function() event:FireServer("next seat") end })
			return
		end
		-- On foot. A station or bus stop close by has the status instead.
		local walker = player.Character and player.Character:FindFirstChild("Humanoid")
		local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if body and walker and walker.Health > 0 and not walker.SeatPart and os.clock() - lookedAt > 0.5 then
			lookedAt = os.clock()
			local ground = groundUnder(body.Position, true)
			if started and ground and body.Position.Y - ground.Position.Y < 12 then safe = ground.Position end
		end
		local away, what = parkedAway(), Bikes.word(currentBike())
		local parked = away < 400 and string.format("Your %s is parked %d m away", what, math.floor(away / Route.StudsPerMetre + 0.5))
		local action = (away < mount() and "Get on" or "Get my " .. what) .. Hud.key("Road")
		if Hud.busy() and walker and walker.SeatPart then
			status.show(nil) -- on a seat in a train or a bus
		elseif Hud.busy() and not UserInputService.TouchEnabled then
			-- a station or a bus stop has its own status and buttons: only a line under it
			status.show(parked and parked .. "\n" .. action or action, { below = true })
		else
			status.show(parked or "On foot", { below = true }, { action, backToRoad })
		end
		return
	end
	if root.Anchored then
		status.show(RaceClient.held() and "At the start of the race" or "Loading the road...")
		return
	end
	-- A bike sitting this low has sunk into the ground: lift it back out.
	local ground = groundUnder(root.Position)
	local box = shell()
	local car = box and Bikes.car(currentBike())
	if ground and root.Position.Y < ground.Position.Y + (driving() and -1 or box and 0.2 or 0.9) then
		local v, p = root.AssemblyLinearVelocity, root.Position
		root.Parent:PivotTo(CFrame.new(p.X, ground.Position.Y + 2.4, p.Z) * CFrame.Angles(0, yaw, 0))
		root.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
	end
	if ground then safe, started = ground.Position, true end
	-- Fallen through or off the map: back onto the road at the same spot, with the ride still running.
	if not ground and os.clock() - rescuedAt > 2 then
		if safe and root.Position.Y < safe.Y - 45 then
			rescuedAt = os.clock()
			-- at the height of the last ground, or no road would be close enough
			returnTo(Vector3.new(root.Position.X, safe.Y + 2, root.Position.Z))
			return
		end
	end
	-- Small edges in the road can kick a fast bike into the air: take away any climb the road does not have.
	if ground and not driving() and not box and ground.Normal.Y > 0.94 and root.Position.Y < ground.Position.Y + 5 then
		local v = root.AssemblyLinearVelocity
		local climb = math.max(-(v.X * ground.Normal.X + v.Z * ground.Normal.Z) / ground.Normal.Y, 0) + 4
		if v.Y > climb then root.AssemblyLinearVelocity = Vector3.new(v.X, climb, v.Z) end
	end
	local big = driving()
	local throttle, steer = Riding.stick(Keys.drive(seat.ThrottleFloat, seat.SteerFloat))
	local model = Bikes.engine(currentBike())
	if big then
		-- Pressing the gas closes the doors first
		if doorSide ~= 0 and throttle ~= 0 then useDoors() end
		if doorSide ~= 0 or os.clock() < doorsShut then throttle, speed = 0, 0 end
	end
	local look = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))

	local late = carry(ground, look)
	-- Hitting traffic: how hard decides what happens to both.
	local hit = Crash.ride(dt, root, look * speed, big and Crash.BUS or box and Crash.carOf(box) or nil)
	if Crash.isDown() then return end
	if box and hit and hit.speed then
		speed = hit.speed -- pushed on from behind as well, or backwards
	elseif hit and hit.speed then speed = big and speed < 0 and math.max(speed, hit.speed) or math.min(speed, hit.speed) end

	local before = speed
	-- Hitting something: lose the speed instead of pushing against the wall.
	local actual = root.AssemblyLinearVelocity:Dot(look)
	if speed > actual + 15 then
		if box and speed - actual > 8 * M then CarView.ride(speed, wagon.wheel, wagon.hands, wagon.gas, wagon.brake, 0.8) end -- into a wall
		speed = math.max(actual, 0)
	elseif box and speed < actual - 15 then
		speed = math.min(actual, 0)
	end
	-- Riding off closes the card. Pushing without getting anywhere brings up the way back to the road.
	if throttle > 0 and not pushing then picker.Visible = false end
	pushing = throttle > 0
	if math.abs(actual) > 6 then stuckFor = 0 elseif throttle ~= 0 then stuckFor = stuckFor + dt end

	if big then
		if throttle > 0 then
			speed = math.min(speed + (speed < 0 and BUS.braking or VehicleSpecs.pull(model, speed / KMH) * M) * throttle * dt, BUS.top * KMH)
			if not startedAt and not finishedIn then startedAt = os.clock() end
		elseif throttle < 0 then
			speed = math.max(speed - (speed > 0 and BUS.braking or VehicleSpecs.of(model).launch * M) * -throttle * dt, -BUS.reverse)
		elseif speed > 0 then
			speed = math.max(speed - BUS.coasting * dt, 0)
		else
			speed = math.min(speed + BUS.coasting * dt, 0)
		end
	else
		speed = (box and wagon or bike):drive(dt, model, speed / M, throttle, pitch, gearbox) * M
		speed = RaceClient.ride(speed, VehicleSpecs.of(model).top * KMH, throttle, dt) -- the item boxes of a race
		if throttle > 0 and not startedAt and not finishedIn then startedAt = os.clock() end
	end

	-- The bus stands against someone: no gas in that direction
	if hit and hit.held == 1 then speed = math.min(speed, math.max(before, 0)) elseif hit and hit.held then speed = math.max(speed, math.min(before, 0)) end
	if late then speed = math.min(speed, math.max(speed - 2 * (big and BUS.braking or VehicleSpecs.of(model).brakes * M) * dt, 20)) end

	overBump(root.Position, dt)
	if not big then speed = Sidewalks.ride(root.Position, speed, dt) end

	local swing = 0 -- how fast the bus turns, in radians per second to the left
	if big then
		-- The front wheels turn it round its rear axle, at speed no tighter than the tyres hold
		local most = math.min(BUS.turn, math.deg(math.atan(BUS.grip * BUS.wheels * M / math.max(speed * speed, 1))))
		wheels = wheels + math.clamp(steer * most - wheels, -BUS.steering * dt, BUS.steering * dt)
		swing = -speed * math.tan(math.rad(wheels)) / (BUS.wheels * M)
		yaw = yaw + swing * dt
	elseif box then
		swing = wagon:steer(dt, model, speed / M, steer)
		yaw = yaw + swing * dt
		lean = wagon.lean
	else
		yaw = yaw + bike:steer(dt, model, speed / M, steer) * dt
		lean = bike.lean
	end

	look = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	-- Nose up or down with the slope of the road
	local wantPitch = pitch
	local rise -- of the bus, in studs per second
	if not ground then
		wantPitch = big and pitch or 0
	elseif big then -- from the road under both axles
		-- looks from just above the road, not from above things that hang over it
		local from = root.Position - Vector3.new(0, 4.5, 0)
		local front, back = groundUnder(from + look * (2.6 * M)), groundUnder(from - look * (3.4 * M))
		rise = BusDrive.rise(root, front and front.Position.Y, back and back.Position.Y, late or nil, pitch, speed, dt)
		if front and back then wantPitch = math.clamp(math.atan((front.Position.Y - back.Position.Y) / (6 * M)), -0.3, 0.3) end
	elseif car then
		local from, half = root.Position - Vector3.new(0, 4.5, 0), car.axles / 2
		local front, back = groundUnder(from + look * half), groundUnder(from - look * half)
		-- what lies deep below, as beside a bridge, is not under the wheels
		if front and front.Position.Y < ground.Position.Y - 3 then front = nil end
		if back and back.Position.Y < ground.Position.Y - 3 then back = nil end
		rise = BusDrive.rise(root, front and front.Position.Y, back and back.Position.Y, late or ground.Position.Y, pitch, speed, dt, half / M, half / M)
		if front and back then wantPitch = math.clamp(math.atan((front.Position.Y - back.Position.Y) / car.axles), -0.3, 0.3) end
	elseif ground.Normal.Y > 0.94 then -- a steeper face is the side of something, not the road
		wantPitch = -math.asin(math.clamp(ground.Normal:Dot(look), -0.4, 0.4))
	end
	pitch = pitch + (wantPitch - pitch) * math.min(dt * 10, 1)
	local force = root.AssemblyMass * 400
	if (big or box) and not ground then rise = BusDrive.rise(root, nil, nil, late, pitch, speed, dt) end
	lv.MaxAxesForce = Vector3.new(force, rise and force or 0, force)
	lv.VectorVelocity = hit and look * speed + hit.push or look * speed
	if big then
		lean = 0
		if rise then lv.VectorVelocity = lv.VectorVelocity + Vector3.new(0, rise, 0) end
		lv.VectorVelocity = lv.VectorVelocity + Vector3.new(look.Z, 0, -look.X) * (swing * 3.4 * M) -- its middle is ahead of the rear axle
	elseif car then
		lv.VectorVelocity = lv.VectorVelocity + Vector3.new(0, rise or 0, 0) + Vector3.new(look.Z, 0, -look.X) * (swing * car.axles / 2)
	end
	ao.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch + (big and 0 or box and wagon.nose + Sidewalks.shake() * 0.5 or bike.nose + Sidewalks.shake()) + jolt + rumble(root.Position), 0, hit and lean + hit.lean or lean)

	if box then
		CarView.ride(speed, wagon.wheel, wagon.hands, wagon.gas, wagon.brake, hit and (hit.speed and 0.7 or hit.bump and 0.45) or nil)
	elseif not big then
		-- At speed the front wheel hardly turns; the handlebar shows it larger than it is
		RiderView.ride(speed, math.clamp(bike.wheel * 2.5, -0.5, 0.5), hit and lean + hit.lean or lean, bike.gas, bike.brake)
	end

	local done, side, i = locate(root.Position)
	local left = total - done
	if ride.line then
		local following = nextSection()
		skip.set(following and "Skip to " .. following.name or "Skip ahead", true)
		showLine(done, side, stuckFor > 1.5 and { "Back to road" .. Hud.key("Road"), backToRoad } or nil)
		return
	end
	if startedAt and not finishedIn and left < 25 and side < 40 then finishedIn = os.clock() - startedAt end
	local t = finishedIn or (startedAt and os.clock() - startedAt) or 0
	local clock = string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60))
	local line, li = onShortcut(root.Position, side)
	local road = line and line[li].name or sideStreet(root.Position, points[i].name, side) or points[i].name
	if box then CarView.road(road) end
	local following = nextSection()
	skip.set(following and "Skip to " .. following.name or "Skip ahead", #sections > 1 and not RaceClient.active())
	if RaceClient.active() then
		-- The race has its own status with the clock and the way left
		status.show(riding(road), nil, stuckFor > 1.5 and { "Back to road" .. Hud.key("Road"), backToRoad } or nil)
	elseif finishedIn and side > 100 then
		-- Riding on after the end
		status.show(riding(road), nil, stuckFor > 1.5 and { "Back to road" .. Hud.key("Road"), backToRoad } or nil)
	elseif finishedIn then
		status.show("You reached " .. ride.finish .. " in " .. clock .. (skipped and " (skipped ahead)" or ""), nil, { "Ride again", startOver })
	else
		status.show(riding(road, string.format("%s   %.1f km", clock, left / Route.StudsPerMetre / 1000)),
			nil, stuckFor > 1.5 and { "Back to road" .. Hud.key("Road"), backToRoad }
			or big and (doorSide ~= 0 or math.abs(speed) <= 0.6 * M) and { (doorSide ~= 0 and "Close doors" or "Open doors") .. Hud.key("Doors"), useDoors } or nil)
	end
end)

-- The map: where the player is, and the bike if that stands somewhere else
RoadMap.start(function()
	local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not body then return ride, sections end
	local bike = not root and workspace:FindFirstChild(player.Name .. "_Motor")
	local r = bike and bike:FindFirstChild("Root")
	return ride, sections, { body.Position.X, body.Position.Z, root and yaw or yawOf(body.CFrame) }, r and { r.Position.X, r.Position.Z }
end)

TurnSignals.start(function() return root ~= nil and root.Parent ~= nil and not Crash.isDown() end, function(side) event:FireServer("signal", side) end)

-- Floating street and place names
for _, s in ipairs(Route.Labels) do
	local p = Instance.new("Part")
	p.Name = "Label"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = Vector3.new(s.x, s.y, s.z)
	p.Parent = workspace
	local b = Instance.new("BillboardGui")
	b.Size = UDim2.new(0, 220, 0, 30)
	b.MaxDistance = 260
	b.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.Text = s.text
	l.TextColor3 = s.road and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(255, 225, 140)
	l.TextStrokeTransparency = 0.3
	l.Font = Enum.Font.GothamBold
	l.TextSize = 16
	l.Parent = b
end

-- The race mode: RaceServer puts the motorbike at the start, this makes the ride and the map fit
local goal -- where the player was sent from the menu, or by a race
RaceClient.start({
	menu = function() MainMenu.race() end,
	ride = function(number, point)
		Crash.standUp()
		picker.Visible = false
		chosen = number
		useRide(rides[number])
		local p = points[point]
		goal, going = Vector3.new(p.x, p.y, p.z), nil
		startedAt, finishedIn, skipped, lastSegment = nil, nil, false, point
	end,
	ready = function() return root ~= nil and root.Parent ~= nil and root.Anchored and not MainMenu.isOpen() and groundUnder(root.Position) ~= nil end,
	spot = function()
		local body = root and root.Parent and root or player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		return body and body.Position
	end,
})

-- The main menu: every vehicle with the places it can start from
local vehicles, starts, stops = {}, {}, {}
for n, r in ipairs(rides) do
	local list = Places.sections(r.points, r.sections or {})
	if #list == 0 then list = { { name = r.name:match("^(.-) to ") or r.name, point = 1 } } end
	for _, s in ipairs(list) do table.insert(starts, { name = s.name, to = "to " .. r.finish, ride = r, number = n, point = s.point }) end
end
for _, r in ipairs(busRides) do
	for i = 1, #r.sections - 1 do -- nothing is left to drive from the last stop
		local s = r.sections[i]
		table.insert(stops, { name = s.name, to = r.line.route .. " to " .. r.line.to, ride = r, point = s.point, id = "Bus/" .. r.line.id })
	end
end
-- New parts of a vehicle, standing where they belong, for the garage
local function partsOf(id)
	local list = {}
	if id == "Bus" then
		local Model = require(ReplicatedStorage:WaitForChild("BusModel"))
		local set = Model.new(Model.Shape, "Bus")
		Model.paint(set, busRides[1].line)
		for k, p in ipairs(set.parts) do
			p.CFrame = Model.spot(set.list[k], 0, 0)
			list[k] = p
		end
		return list
	end
	for k, made in ipairs(Bikes.parts(id, Bikes.paint(player, id))) do
		made[1].CFrame = made[2]
		list[k] = made[1]
	end
	return list
end
for _, id in ipairs(shownTiles) do
	table.insert(vehicles, {
		id = id, name = id == "Bus" and "Transjakarta bus" or Bikes.name(id), kind = id == "Bus" and "Bus" or Bikes.kind(id) == "car" and "Car" or "Motorbike", engine = id, long = id == "Bus" or Bikes.kind(id) == "car", top = id == "Bus" and BUS.top or nil,
		starts = id == "Bus" and stops or starts, build = function() return partsOf(id) end,
		later = function(call) if id ~= "Bus" then Bikes.later(id, call) end end,
		coming = function() return id ~= "Bus" and Bikes.coming(id) end,
		paints = id == "Bus" and {} or Bikes.paints(id),
		painted = function() return Bikes.paint(player, id) end,
		paint = function(number)
			player:SetAttribute(Bikes.paintKey(id), number) -- at once here
			event:FireServer("paint", id, number)
		end,
	})
end
local shown = MainMenu.start({
	vehicles = vehicles, now = bus() and "Bus" or currentBike(),
	-- Where the vehicle is, for the view behind the menu, and half its length in studs
	body = function()
		if not root or not root.Parent then return nil end
		local big, car = bus(), Bikes.car(currentBike())
		return root.CFrame, big and 21 or car and car.length / 2 or 3.6, root.Parent
	end,
	-- How much of its detailed model the vehicle has, and whether the player wears their own clothes: the server does both.
	-- And whether Roblox refuses to give the model
	dressed = function()
		local model, character = root and root.Parent, player.Character
		local part = model and (bus() and 1 or model:GetAttribute("Looks") == currentBike() and model:GetAttribute("Loaded")) or 0
		return part, character ~= nil and character:GetAttribute("Dressed") == true, model ~= nil and model:GetAttribute("Refused") == true
	end,
	state = function()
		local character = player.Character
		if not character or not character:FindFirstChild("HumanoidRootPart") then return 0.2, "Loading your character" end
		if going or not root or not root.Parent then return 0.4, "Getting your vehicle" end
		if goal and (root.Position - goal).Magnitude > 100 then return 0.5 end
		if root.Anchored and not RaceClient.held() or not groundUnder(root.Position) then return 0.7, "Loading the road" end
		return 1, "Drawing the street"
	end,
	wear = function(vehicle) if vehicle.id ~= currentBike() then choose(vehicle.id) end end,
	-- To free roam. The mode is the attribute "Mode" of the player: "FreeRoam", or "Race" from the start of a race to its end
	go = function(vehicle, start)
		event:FireServer("mode", "FreeRoam")
		local id, p = start.id or vehicle.id, start.ride.points[start.point]
		goal, going = Vector3.new(p.x, p.y, p.z), start
		choose(id)
	end,
})
if shown then Hud.item(10, "Main menu", MainMenu.show) else openPicker(false) end -- without a menu the card asks
