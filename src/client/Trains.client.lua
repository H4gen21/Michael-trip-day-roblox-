-- Runs the commuter trains between Jatake and Tanah Abang on each player's own screen.
-- Every train follows a fixed timetable, so only the cars near the camera need to exist.
local BRING_SECONDS = 8 -- "Bring the next train" lets it arrive this many seconds from now
local DETAIL_METRES, SIMPLE_METRES = 130, 1100 -- how far away cars are drawn with doors and seats, and as plain boxes
local DETAIL_CARS, SIMPLE_CARS = 12, 40

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rail = require(ReplicatedStorage:WaitForChild("RailData"))
local event = ReplicatedStorage:WaitForChild("RailEvent")
local player = Players.LocalPlayer
local M = Rail.StudsPerMetre
local CARS, CAR = Rail.Cars, Rail.CarLength
local V, A = Rail.TopSpeed, Rail.Acceleration
local FLOOR = Rail.PlatformHeight

-- Tracks -----------------------------------------------------------------------------------------
local function newTrack(flat)
	local t = { x = {}, y = {}, z = {}, s = { 0 }, last = 1 }
	for i = 1, #flat, 3 do
		local n = #t.x + 1
		t.x[n], t.y[n], t.z[n] = flat[i], flat[i + 1], flat[i + 2]
		if n > 1 then t.s[n] = t.s[n - 1] + math.sqrt((t.x[n] - t.x[n - 1]) ^ 2 + (t.y[n] - t.y[n - 1]) ^ 2 + (t.z[n] - t.z[n - 1]) ^ 2) end
	end
	t.length = t.s[#t.s]
	return t
end
local function at(t, s)
	local lo, hi = 1, #t.s - 1
	while lo < hi do
		local mid = math.floor((lo + hi + 1) / 2)
		if t.s[mid] <= s then lo = mid else hi = mid - 1 end
	end
	local w = (s - t.s[lo]) / (t.s[lo + 1] - t.s[lo])
	return Vector3.new(t.x[lo] + (t.x[lo + 1] - t.x[lo]) * w, t.y[lo] + (t.y[lo + 1] - t.y[lo]) * w, t.z[lo] + (t.z[lo + 1] - t.z[lo]) * w)
end
local function nearest(t, p)
	local best, bs = math.huge, 0
	for i = 1, #t.x - 1 do
		local dx, dz = t.x[i + 1] - t.x[i], t.z[i + 1] - t.z[i]
		local w = math.clamp(((p.X - t.x[i]) * dx + (p.Z - t.z[i]) * dz) / (dx * dx + dz * dz), 0, 1)
		local d = (p.X - t.x[i] - dx * w) ^ 2 + (p.Z - t.z[i] - dz * w) ^ 2
		if d < best then best, bs = d, t.s[i] + (t.s[i + 1] - t.s[i]) * w end
	end
	return bs, math.sqrt(best)
end

-- Timetable --------------------------------------------------------------------------------------
-- One entry per stretch between two stops: when it starts, how long it takes, where it runs from and to.
local function runTime(distance)
	if distance >= V * V / A then return distance / V + V / A end
	return 2 * math.sqrt(distance / A)
end
local function travelled(distance, t)
	local total = runTime(distance)
	t = math.clamp(t, 0, total)
	local peak = math.min(V, math.sqrt(distance * A))
	local ramp = peak / A
	if t < ramp then return A * t * t / 2, A * t end
	if t > total - ramp then return distance - A * (total - t) ^ 2 / 2, A * (total - t) end
	return peak * ramp / 2 + peak * (t - ramp), peak
end
local half = CARS * CAR / 2
local lines = {}
for name, l in pairs(Rail.Lines) do
	local east = name:sub(1, 4) == "east"
	local line = { name = name, east = east, track = newTrack(l.track), stops = l.stops, legs = {}, arrive = {}, leave = {} }
	local t, s = 0, half + 1
	if not east then
		-- the way back starts at the platform the train came in on
		s, line.arrive[1], line.leave[1] = l.stops[1].s, -Rail.Turnaround, 0
	end
	for i = east and 1 or 2, #l.stops + (east and 0 or 1) do
		local to = l.stops[i] and l.stops[i].s or line.track.length - half - 1
		local time = runTime(to - s)
		line.legs[#line.legs + 1] = { from = s, to = to, start = t, stop = t + time, index = i }
		t, s = t + time, to
		if l.stops[i] then
			line.arrive[i] = t
			t = t + (east and i == #l.stops and Rail.Turnaround or Rail.Dwell)
			line.leave[i] = t
		end
	end
	line.total = t
	lines[name] = line
end
local offset = 0
local function clock() return workspace:GetServerTimeNow() % 86400 + 86400 + offset end

-- Where train number k is. Trains leave the west end every headway, turn round at Tanah Abang and go back.
local function state(k, now)
	local t = now - k * Rail.Headway
	local suffix = k % 2 == 0 and "5" or "6"
	local line = lines["east" .. suffix]
	if t < 0 then return nil end
	if t >= line.total then
		t = t - line.total
		line = lines["west" .. suffix]
		if t >= line.total then return nil end
	end
	local o = { line = line, t = t, speed = 0, doors = 0 }
	for _, leg in ipairs(line.legs) do
		if t < leg.start then break end
		if t < leg.stop then
			local d, v = travelled(leg.to - leg.from, t - leg.start)
			o.s, o.speed, o.next, o.at = leg.from + d, v, leg.index, nil
			return o
		end
		o.s, o.at, o.next = leg.to, leg.index, leg.index
	end
	if not o.s then o.s, o.at, o.next = line.legs[1].from, 1, 1 end
	local since, left = t - (line.arrive[o.at] or 0), (line.leave[o.at] or 0) - t
	if o.at == #line.stops and not line.east then left = line.leave[o.at] - t end
	o.doors = math.clamp(math.min((since - 1) / 1.5, (left - 2) / 1.5), 0, 1)
	o.left = line.stops[o.at].left
	o.closes = left - 2
	return o
end
local function trains(now)
	local out = {}
	local life = lines.east5.total + lines.west5.total + 60
	for k = math.floor((now - life) / Rail.Headway), math.floor(now / Rail.Headway) do
		local o = state(k, now)
		if o then o.k = k out[#out + 1] = o end
	end
	return out
end
-- Car 1 leads towards Tanah Abang. The car's front (-Z) always points to the car 1 end.
local function carFrame(o, c)
	local way = o.line.east and 1 or -1
	local middle = o.s + way * (CARS / 2 + 0.5 - c) * CAR
	local reach = CAR * 0.35
	local a, b = at(o.line.track, middle + way * reach), at(o.line.track, middle - way * reach)
	local p = (a + b) / 2
	return CFrame.lookAt(p, p + (a - b))
end
-- Seconds until a train stops at a station, for one direction
local function nextArrival(east, station, now)
	local best, bestK
	for _, suffix in ipairs({ "5", "6" }) do
		local line = lines[(east and "east" or "west") .. suffix]
		for i, stop in ipairs(line.stops) do
			if stop.name == station then
				local base = (east and 0 or lines["east" .. suffix].total)
				local arrive, leave = base + line.arrive[i], base + line.leave[i]
				for k = math.floor((now - leave) / Rail.Headway), math.floor((now - leave) / Rail.Headway) + 3 do
					if (k % 2 == 0) == (suffix == "5") and k * Rail.Headway + leave - 4 > now then
						local wait = k * Rail.Headway + arrive - now
						if not best or wait < best then best, bestK = wait, k end
					end
				end
			end
		end
	end
	return best, bestK
end

-- Cars -------------------------------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = "Trains"
folder.Parent = workspace
local PARKED = CFrame.new(0, 9000, 0)
local SILVER, RED, YELLOW, DARK = Color3.fromRGB(196, 200, 204), Color3.fromRGB(200, 34, 40), Color3.fromRGB(246, 196, 34), Color3.fromRGB(44, 48, 54)
local WINDOW, GREY, SEAT = Color3.fromRGB(96, 124, 140), Color3.fromRGB(206, 206, 202), Color3.fromRGB(196, 40, 60)
-- Sizes and positions in metres, measured from the top of the rails: x to the right, y up, z towards the back.
local shape = {}
local function add(w, h, l, x, y, z, color, o)
	o = o or {}
	shape[#shape + 1] = { size = Vector3.new(w, h, l) * M, offset = Vector3.new(x, y, z) * M, color = color, solid = o.solid, clear = o.clear, side = o.side, slide = o.slide, material = o.material }
end
local F = FLOOR / M
add(2.8, 0.2, 20, 0, F - 0.1, 0, GREY, { solid = true })
add(2.3, 0.45, 18.6, 0, F - 0.45, 0, DARK)
add(2.1, 0.6, 3.2, 0, 0.42, -6.9, DARK)
add(2.1, 0.6, 3.2, 0, 0.42, 6.9, DARK)
add(2.8, 0.22, 19.6, 0, F + 2.65, 0, SILVER, { solid = true })
add(1.9, 0.35, 4.2, 0, F + 2.93, -4.8, GREY)
add(1.9, 0.35, 4.2, 0, F + 2.93, 4.8, GREY)
add(0.25, 0.05, 18, 0, F + 2.5, 0, Color3.fromRGB(255, 252, 240), { material = Enum.Material.Neon })
for _, side in ipairs({ -1, 1 }) do
	local x = side * 1.38
	for _, p in ipairs({ { -9.8, -7.85 }, { -6.55, -3.05 }, { -1.75, 1.75 }, { 3.05, 6.55 }, { 7.85, 9.8 } }) do
		local z, l = (p[1] + p[2]) / 2, p[2] - p[1]
		add(0.1, 0.9, l, x, F + 0.45, z, SILVER, { solid = true })
		add(0.13, 0.2, l, x, F + 0.72, z, RED)
		add(0.06, 0.95, l, x, F + 1.375, z, WINDOW, { solid = true, clear = 0.55 })
		if l > 3 then add(0.45, 0.42, l - 0.2, side * 1.08, F + 0.21, z, SEAT, { solid = true }) end
	end
	add(0.1, 0.7, 19.6, x, F + 2.2, 0, SILVER, { solid = true })
	add(0.13, 0.16, 19.6, x, F + 2.32, 0, RED)
	add(0.13, 0.08, 19.6, x, F + 2.18, 0, YELLOW)
	add(0.05, 0.05, 18.4, side * 0.75, F + 2.05, 0, Color3.fromRGB(230, 230, 230))
	for _, z in ipairs({ -7.2, -2.4, 2.4, 7.2 }) do
		for _, leaf in ipairs({ -1, 1 }) do
			add(0.07, 1.86, 0.65, x, F + 0.93, z + leaf * 0.325, SILVER, { solid = true, side = side, slide = leaf * 0.62 * M })
		end
	end
	for _, z in ipairs({ -9.75, 9.75 }) do add(0.9, 2.5, 0.08, side * 0.93, F + 1.25, z, GREY, { solid = true }) end
end
-- The driver's end, facing -Z
local cab = {}
for _, p in ipairs({
	{ 2.8, 2.75, 0.12, 0, F + 1.25, -9.92, SILVER }, { 2.5, 1.05, 0.06, 0, F + 1.75, -9.99, DARK }, { 2.8, 0.42, 0.06, 0, F + 0.75, -9.99, RED },
	{ 2.8, 0.14, 0.07, 0, F + 0.48, -9.99, YELLOW }, { 0.35, 0.22, 0.08, -0.95, F + 0.2, -10, Color3.fromRGB(255, 250, 225), true }, { 0.35, 0.22, 0.08, 0.95, F + 0.2, -10, Color3.fromRGB(255, 250, 225), true },
	{ 1.2, 0.24, 0.07, 0, F + 2.42, -9.99, Color3.fromRGB(255, 170, 40), true },
}) do
	cab[#cab + 1] = { size = Vector3.new(p[1], p[2], p[3]) * M, offset = Vector3.new(p[4], p[5], p[6]) * M, color = p[7], solid = #cab == 0, material = p[8] and Enum.Material.Neon }
end
local simple = {
	{ size = Vector3.new(2.8, 3.2, 19.6) * M, offset = Vector3.new(0, F + 1.1, 0) * M, color = SILVER },
	{ size = Vector3.new(2.84, 0.95, 19) * M, offset = Vector3.new(0, F + 1.375, 0) * M, color = WINDOW },
	{ size = Vector3.new(2.86, 0.2, 19.6) * M, offset = Vector3.new(0, F + 0.72, 0) * M, color = RED },
}
local function make(list)
	local set = { parts = {}, list = list }
	for i, d in ipairs(list) do
		local p = Instance.new("Part")
		p.Name = "Train"
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, d.solid or false, false, d.solid or false, false
		p.Size, p.Color, p.Transparency = d.size, d.color, d.clear or 0
		p.Material = d.material or Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CFrame = PARKED
		p.Parent = folder
		set.parts[i] = p
	end
	return set
end
local function newPool(list, size)
	local pool = { free = {}, used = {}, size = size, list = list, made = 0 }
	function pool.get(key)
		local set = pool.used[key]
		if not set then
			set = table.remove(pool.free)
			if not set and pool.made < size then
				set = make(list)
				pool.made = pool.made + 1
			end
			pool.used[key] = set
		end
		if set then set.seen = true end
		return set
	end
	return pool
end
local detailPool, simplePool, cabPool = newPool(shape, DETAIL_CARS), newPool(simple, SIMPLE_CARS), newPool(cab, 6)
local moveParts, moveFrames = {}, {}
local function put(set, cf, doors, doorSide)
	for i, d in ipairs(set.list) do
		local offsetNow = d.offset
		if d.slide and d.side == doorSide and doors > 0 then offsetNow = offsetNow + Vector3.new(d.side * 0.05 * M, 0, d.slide * doors) end
		moveParts[#moveParts + 1] = set.parts[i]
		moveFrames[#moveFrames + 1] = cf * CFrame.new(offsetNow)
	end
end
local function tidy(pool)
	for key, set in pairs(pool.used) do
		if set.seen then
			set.seen = false
		else
			for _, p in ipairs(set.parts) do
				moveParts[#moveParts + 1] = p
				moveFrames[#moveFrames + 1] = PARKED
			end
			pool.used[key] = nil
			pool.free[#pool.free + 1] = set
		end
	end
end

-- Level crossings and sleepers near the camera ---------------------------------------------------
local gates = {}
for i, g in ipairs(Rail.Gates) do
	local p = Instance.new("Part")
	p.Name = "Crossing gate"
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
	p.Size = Vector3.new(0.4, 0.4, g.length)
	p.Color = Color3.fromRGB(230, 60, 50)
	p.Material = Enum.Material.SmoothPlastic
	local hinge = Vector3.new(g.x, g.y, g.z)
	p.Parent = folder
	gates[i] = { part = p, data = g, hinge = CFrame.lookAt(hinge, Vector3.new(g.tx, g.y, g.tz)), open = 1, shown = nil, position = hinge }
end
local function moveGates(list, camera, dt)
	for _, g in ipairs(gates) do
		if (g.position - camera).Magnitude < 1500 or not g.shown then
			local closed = false
			for _, o in ipairs(list) do
				-- both directions, as a distance along the eastbound track
				local s = o.line.east and o.s or lines.east5.track.length - o.s
				local ahead = (g.data.s - s) * (o.line.east and 1 or -1)
				if ahead > -half - 20 and ahead < half + 330 * M then closed = true end
			end
			g.open = math.clamp(g.open + (closed and -dt or dt) / 4, 0, 1)
			if g.open ~= g.shown then
				g.shown = g.open
				g.part.CFrame = g.hinge * CFrame.Angles(math.rad(82) * g.open, 0, 0) * CFrame.new(0, 0, -g.data.length / 2)
			end
		end
	end
end
local SLEEPERS, GAP = 130, 1.3 * M
local sleepers, sleeperSpot = {}, nil
for i = 1, SLEEPERS * 2 do
	local p = Instance.new("Part")
	p.Name = "Sleeper"
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
	p.Size, p.Color, p.Material = Vector3.new(2.1 * M, 0.12 * M, 0.24 * M), Color3.fromRGB(158, 154, 146), Enum.Material.Concrete
	p.CFrame = PARKED
	p.Parent = folder
	sleepers[i] = p
end
local function moveSleepers(camera)
	if sleeperSpot and (sleeperSpot - camera).Magnitude < 14 * M then return end
	sleeperSpot = camera
	local n = 0
	for _, name in ipairs({ "east5", "west5" }) do
		local track = lines[name].track
		local s, away = nearest(track, camera)
		local first = math.floor((s - SLEEPERS / 2 * GAP) / GAP)
		for i = first, first + SLEEPERS - 1 do
			n = n + 1
			local d = i * GAP
			moveParts[#moveParts + 1] = sleepers[n]
			if away < 150 * M and d > 2 and d < track.length - 4 then
				local a, b = at(track, d), at(track, d + 2)
				moveFrames[#moveFrames + 1] = CFrame.lookAt(a, b) * CFrame.new(0, -0.19 * M, 0)
			else
				moveFrames[#moveFrames + 1] = PARKED
			end
		end
	end
end

-- Screen -----------------------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "TrainHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local function widget(class, parent, position, size, textSize)
	local l = Instance.new(class)
	l.Position, l.Size = position, size
	l.BackgroundColor3, l.BackgroundTransparency = Color3.fromRGB(20, 24, 30), 0.25
	l.TextColor3, l.Font, l.TextSize = Color3.fromRGB(255, 255, 255), Enum.Font.GothamBold, textSize
	l.Parent = parent
	return l
end
local status = widget("TextLabel", gui, UDim2.new(0.5, -200, 1, -118), UDim2.new(0, 400, 0, 54), 17)
local action = widget("TextButton", gui, UDim2.new(0.5, -110, 1, -58), UDim2.new(0, 220, 0, 30), 14)
local menu = widget("TextButton", gui, UDim2.new(0, 10, 0.5, -170), UDim2.new(0, 130, 0, 28), 14)
menu.Text = "Stations"
local list = Instance.new("Frame")
list.Position, list.Size = UDim2.new(0, 10, 0.5, -138), UDim2.new(0, 130, 0, #Rail.Stations * 26)
list.BackgroundTransparency, list.Visible = 1, false
list.Parent = gui
for i, station in ipairs(Rail.Stations) do
	local b = widget("TextButton", list, UDim2.new(0, 0, 0, (i - 1) * 26), UDim2.new(1, 0, 0, 24), 13)
	b.Text = station.name
	b.Activated:Connect(function()
		list.Visible = false
		event:FireServer(station.name)
	end)
end
menu.Activated:Connect(function() list.Visible = not list.Visible end)

local riding -- { k, car, frame } of the car the player stands in
local platform -- the station the player is at, and the direction of the nearer track
action.Activated:Connect(function()
	local now = clock()
	if riding then
		local o = state(riding.k, now)
		if o and o.next and o.line.arrive[o.next] and not o.at then
			offset = offset + math.max(0, o.line.arrive[o.next] - o.t - BRING_SECONDS)
		elseif o and o.at then
			offset = offset + math.max(0, o.closes - 3)
		end
	elseif platform then
		local wait = nextArrival(platform.east, platform.name, now)
		if wait then offset = offset + math.max(0, wait - BRING_SECONDS) end
	end
end)
local function minutes(t)
	t = math.max(0, math.floor(t))
	return string.format("%d:%02d", math.floor(t / 60), t % 60)
end
local function showStatus(now, position)
	platform = nil
	if riding then
		local o = state(riding.k, now)
		if not o then return end
		local last = o.line.stops[#o.line.stops].name
		local stop = o.line.stops[o.next]
		if o.at then
			status.Text = string.format("Commuter Line to %s\n%s, doors close in %s", last, stop.name, minutes(o.closes))
			action.Text = "Leave now"
		elseif stop then
			status.Text = string.format("Commuter Line to %s\nNext: %s in %s   %d km/h", last, stop.name, minutes(o.line.arrive[o.next] - o.t), math.floor(o.speed / M * 3.6 + 0.5))
			action.Text = "Skip to " .. stop.name
		else
			status.Text = "This train leaves the map here"
		end
		status.Visible, action.Visible = true, stop ~= nil
		return
	end
	for _, station in ipairs(Rail.Stations) do
		if (Vector3.new(station.x, position.Y, station.z) - position).Magnitude < 170 * M then
			local _, e = nearest(lines.east5.track, position)
			local _, w = nearest(lines.west5.track, position)
			if station.name == "Jatake" then w = math.huge end
			if station.name == "Tanah Abang" then e = math.huge end
			platform = { name = station.name, east = e < w }
			local a, b = nextArrival(true, station.name, now), nextArrival(false, station.name, now)
			local text = "Stasiun " .. station.name
			local function wait(t) return t <= 0 and "at the platform" or minutes(t) end
			if station.name ~= "Tanah Abang" then text = text .. "\nTo Tanah Abang: " .. wait(a) end
			if station.name ~= "Jatake" then text = text .. (station.name == "Tanah Abang" and "\n" or "     ") .. "To Jatake: " .. wait(b) end
			status.Text = text
			action.Text = "Bring the next train"
			status.Visible, action.Visible = true, true
			return
		end
	end
	status.Visible, action.Visible = false, false
end

-- Every frame ------------------------------------------------------------------------------------
local poses, sinceStatus, leaving = {}, 1, false
local function inside(cf, p)
	local l = cf:PointToObjectSpace(p)
	return math.abs(l.X) < 1.5 * M and math.abs(l.Z) <= CAR / 2 and l.Y > FLOOR and l.Y < FLOOR + 2.6 * M
end
RunService.PreSimulation:Connect(function(dt)
	local now = clock()
	local character = player.Character
	local body = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChild("Humanoid")
	local camera = workspace.CurrentCamera.CFrame.Position
	local here = body and body.Position or camera

	-- The car the player stands in was found with the positions of the last frame.
	local was = riding
	riding = nil
	if body and humanoid and humanoid.Health > 0 and not humanoid.SeatPart then
		for key, pose in pairs(poses) do
			if inside(pose.frame, here) then riding = { k = pose.k, car = pose.car, frame = pose.frame } break end
		end
	end
	if (riding ~= nil) ~= (was ~= nil) then player:SetAttribute("OnTrain", riding ~= nil) end

	local list_ = trains(now)
	local near = {}
	for _, o in ipairs(list_) do
		local p = at(o.line.track, o.s)
		if (p - camera).Magnitude < SIMPLE_METRES * M + half or (riding and riding.k == o.k) then
			for c = 1, CARS do
				local cf = carFrame(o, c)
				near[#near + 1] = { o = o, k = o.k, car = c, frame = cf }
			end
		end
	end

	-- Carry the player along with the car.
	if riding then
		local found = false
		for _, n in ipairs(near) do
			if n.k == riding.k and n.car == riding.car then
				found = true
				if (n.frame.Position - riding.frame.Position).Magnitude > 0.0005 then body.CFrame = n.frame * riding.frame:Inverse() * body.CFrame end
			end
		end
		if not found and not leaving then
			-- the train went off the west end of the map
			leaving = true
			event:FireServer("Jatake")
			task.delay(3, function() leaving = false end)
		end
	end

	-- Nearest cars first, measured from where the player is now.
	if body then here = body.Position end
	for _, n in ipairs(near) do n.away = (n.frame.Position - here).Magnitude end
	table.sort(near, function(a, b) return a.away < b.away end)

	moveParts, moveFrames = {}, {}
	poses = {}
	local detailed, plain = 0, 0
	for _, n in ipairs(near) do
		local key = n.k .. "/" .. n.car
		if detailed < DETAIL_CARS and n.away < DETAIL_METRES * M then
			local set = detailPool.get(key)
			if set then
				detailed = detailed + 1
				-- doors open on the platform's side; going back, the car's right is the train's left
				local side
				if n.o.at then side = (n.o.left == n.o.line.east) and -1 or 1 end
				put(set, n.frame, n.o.doors, side)
				poses[key] = n
				n.done = true
			end
		end
		if not n.done and plain < SIMPLE_CARS then
			local set = simplePool.get(key)
			if set then
				plain = plain + 1
				put(set, n.frame, 0)
			end
		end
		if (n.car == 1 or n.car == CARS) and n.away < 500 * M then
			local set = cabPool.get(key)
			if set then put(set, n.car == 1 and n.frame or n.frame * CFrame.Angles(0, math.pi, 0), 0) end
		end
	end
	tidy(detailPool)
	tidy(simplePool)
	tidy(cabPool)
	moveSleepers(camera)
	if #moveParts > 0 then workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged) end
	moveGates(list_, camera, dt)
	sinceStatus = sinceStatus + dt
	if sinceStatus > 0.25 then
		sinceStatus = 0
		showStatus(now, here)
	end
end)

-- Names of stations and buildings
for _, s in ipairs(Rail.Labels) do
	local p = Instance.new("Part")
	p.Name = "Label"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size, p.Position = Vector3.new(1, 1, 1), Vector3.new(s.x, s.y, s.z)
	p.Parent = folder
	local b = Instance.new("BillboardGui")
	b.Size, b.MaxDistance = UDim2.new(0, 220, 0, 30), 420
	b.Parent = p
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency, l.Text = UDim2.new(1, 0, 1, 0), 1, s.text
	l.TextColor3, l.TextStrokeTransparency = Color3.fromRGB(255, 225, 140), 0.3
	l.Font, l.TextSize = Enum.Font.GothamBold, 16
	l.Parent = b
end
