-- The views of a car a player drives: from behind and above, as in racing games, and from the driver's eyes with the dashboard.
-- V changes between them, C looks back, the right mouse button, a finger or the right thumbstick looks around and the mouse
-- wheel sets how far away the camera is. It turns the wheels of all players' cars as well.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local player = Players.LocalPlayer
local CarView = {}

local GROUND = CFrame.new(0, -1.7, 0) -- the ground between the wheels, from the middle of the root
-- From behind, in metres and degrees. away: from the back of the car. over: what it looks at is this far above the roof
local CHASE = { away = 3.7, more = 1.3, over = 0.1, down = 13, nearest = 0.7, farthest = 2.2 }
local FIELD, FASTER, AT = 68, 12, 130 -- field of view standing still, how much wider it gets, and at how many km/h it is that wide
local FOLLOW, RISE = 5.5, 9 -- how quickly the camera swings round behind the car, and goes up and down with the road
local LOOK = { mouse = math.rad(0.32), touch = math.rad(0.35), stick = math.rad(150), rest = 1.2 } -- rest: seconds until it looks ahead again
local INSIDE_FIELD = 74
local GAUGES = 0.1 -- seconds between two looks at the speedometer
local FAR = 120 * M -- the wheels of cars further away stand still

local now = { speed = 0, wheel = 0, hands = 0, gas = 0, brake = 0, knock = 0 }
local inside, active = false, nil -- active: the root of the car whose view is on
local zoom = 1
local heading, height, wide = 0, nil, nil -- of the camera from behind; wide: what the field of view was before
local pulled = 1 -- how much of the distance is free of walls
local turned, tilted, touchedAt = 0, 0, -10
local stick, back = Vector3.new(0, 0, 0), false
local viewButton

-- The dashboard -------------------------------------------------------------------------------------------------
local cabin -- { folder, root, parts, at, frames, rim: numbers of the parts that turn with the steering wheel, write }
local function strip()
	if not cabin then return end
	cabin.folder:Destroy()
	cabin.gui:Destroy()
	for _, p in ipairs(cabin.hidden) do p.LocalTransparencyModifier = 0 end
	cabin = nil
end
local function skinOf()
	local character = player.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	return hand and hand.Color or Color3.fromRGB(190, 140, 105)
end
local function fit(root)
	strip()
	local id = player:GetAttribute("Bike")
	local car = Bikes.car(id)
	local looks = root.Parent:FindFirstChild("Looks")
	if not car or not looks then return end
	local folder = Instance.new("Folder")
	folder.Name = "Driver view"
	local this = { folder = folder, root = root, looks = looks, parts = {}, at = {}, frames = {}, rim = {}, hidden = {}, car = car }
	local DARK, SOFT, TRIM, LINING = Color3.fromRGB(30, 31, 34), Color3.fromRGB(44, 46, 50), Color3.fromRGB(120, 123, 128), Color3.fromRGB(150, 147, 140)
	-- Places in metres from the eye, x to the right, z to the back
	local eye = CFrame.new(car.eye)
	local function add(shape, size, color, frame, turns)
		local p = Instance.new(shape == "Wedge" and "WedgePart" or "Part")
		if shape ~= "Wedge" then p.Shape = Enum.PartType[shape] end
		p.Size, p.Color, p.Material = size * M, color, Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = folder
		table.insert(this.parts, p)
		table.insert(this.at, frame)
		if turns then table.insert(this.rim, #this.parts) end
		return p
	end
	local function at(x, y, z, rx, ry, rz)
		return eye * CFrame.new(x * M, y * M, z * M) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
	end
	-- From one point to another, like the pillars
	local function beam(from, to, thick, deep, color)
		local a, b = eye * (from * M), eye * (to * M)
		add("Block", Vector3.new(thick, deep, (from - to).Magnitude), color, CFrame.lookAt((a + b) / 2, b))
	end
	local half = car.width / M / 2 - 0.1 -- the inside, from the middle of the car
	local mid = -car.eye.X / M -- the middle of the car, from the eye
	local left, right = mid - half, mid + half
	local wide_ = right - left
	-- The top of the dashboard, its front towards the driver, and the part in the middle with the screen
	add("Block", Vector3.new(wide_, 0.05, 0.42), DARK, at(mid, -0.3, -0.83, -5))
	add("Cylinder", Vector3.new(wide_, 0.07, 0.07), DARK, at(mid, -0.315, -0.625))
	add("Block", Vector3.new(wide_, 0.2, 0.08), SOFT, at(mid, -0.42, -0.625, -14))
	add("Block", Vector3.new(wide_, 0.016, 0.085), TRIM, at(mid, -0.4, -0.618, -14))
	add("Block", Vector3.new(wide_, 0.3, 0.1), DARK, at(mid, -0.63, -0.66))
	add("Block", Vector3.new(0.27, 0.17, 0.03), Color3.fromRGB(14, 15, 18), at(mid, -0.3, -0.6, -10))
	add("Block", Vector3.new(0.24, 0.14, 0.032), Color3.fromRGB(26, 38, 54), at(mid, -0.3, -0.599, -10))
	for side = -1, 1, 2 do
		add("Block", Vector3.new(0.12, 0.07, 0.03), Color3.fromRGB(16, 17, 19), at(mid + side * 0.215, -0.345, -0.6, -12))
		add("Block", Vector3.new(0.11, 0.07, 0.03), Color3.fromRGB(16, 17, 19), at(side < 0 and left + 0.08 or right - 0.07, -0.345, -0.6, -12))
	end
	add("Block", Vector3.new(0.2, 0.3, 0.5), DARK, at(mid, -0.72, -0.4))
	add("Cylinder", Vector3.new(0.16, 0.022, 0.022), TRIM, at(mid, -0.55, -0.33, 0, 0, 80))
	add("Ball", Vector3.new(0.055, 0.055, 0.055), DARK, at(mid + 0.014, -0.46, -0.33))
	-- Pillars, the edge of the roof and the doors
	local roof = car.height / M - car.eye.Y / M - 0.07
	for side = -1, 1, 2 do
		local x = side < 0 and left or right
		beam(Vector3.new(x, -0.29, -1.0), Vector3.new(x - side * 0.12, roof, -0.28), 0.055, 0.05, LINING)
		beam(Vector3.new(x - side * 0.12, roof, -0.3), Vector3.new(x - side * 0.12, roof, 0.8), 0.06, 0.05, LINING)
		beam(Vector3.new(x + side * 0.01, -0.3, -0.7), Vector3.new(x + side * 0.01, -0.3, 0.8), 0.07, 0.06, DARK)
		beam(Vector3.new(x + side * 0.02, -0.5, -0.7), Vector3.new(x + side * 0.02, -0.5, 0.8), 0.06, 0.36, SOFT)
	end
	add("Block", Vector3.new(wide_ - 0.2, 0.04, 0.5), LINING, at(mid, roof + 0.02, -0.06))
	for _, x in ipairs({ -0.02, 2 * mid + 0.02 }) do add("Block", Vector3.new(0.34, 0.02, 0.13), LINING, at(x, roof - 0.02, -0.25, 24)) end
	add("Cylinder", Vector3.new(0.07, 0.015, 0.015), DARK, at(mid, roof - 0.03, -0.44, 0, 0, 90))
	add("Block", Vector3.new(0.2, 0.058, 0.025), DARK, at(mid, roof - 0.08, -0.44, 0, -22))
	add("Block", Vector3.new(0.186, 0.045, 0.027), Color3.fromRGB(120, 134, 146), at(mid, roof - 0.08, -0.439, 0, -22))
	-- The speedometer, under a hood behind the steering wheel
	add("Block", Vector3.new(0.34, 0.02, 0.15), DARK, at(0, -0.185, -0.68, -8))
	for side = -1, 1, 2 do add("Block", Vector3.new(0.02, 0.13, 0.13), DARK, at(side * 0.17, -0.24, -0.68, -8)) end
	local face = add("Block", Vector3.new(0.32, 0.125, 0.02), Color3.fromRGB(8, 9, 11), at(0, -0.247, -0.685, -14))
	local gui = Instance.new("SurfaceGui")
	gui.Name, gui.Face, gui.Adornee, gui.CanvasSize, gui.LightInfluence, gui.Brightness = "Car speedometer", Enum.NormalId.Back, face, Vector2.new(512, 200), 0, 1.4
	gui.ResetOnSpawn = false
	local function words(x, y, w, h, size, color, text)
		local l = Instance.new("TextLabel")
		l.Position, l.Size, l.BackgroundTransparency = UDim2.new(0, x, 0, y), UDim2.new(0, w, 0, h), 1
		l.Font, l.TextSize, l.TextColor3, l.Text = Enum.Font.GothamBold, size, color, text
		l.Parent = gui
		return l
	end
	local ICE, GREEN, DIM = Color3.fromRGB(226, 236, 244), Color3.fromRGB(70, 214, 110), Color3.fromRGB(38, 42, 48)
	local digits = words(146, 34, 220, 104, 108, ICE, "0")
	words(146, 136, 220, 30, 26, Color3.fromRGB(140, 152, 164), "km/h")
	local gear = words(396, 60, 90, 70, 62, ICE, "P")
	local arrows = { [-1] = words(20, 8, 60, 50, 50, DIM, "◀"), [1] = words(432, 8, 60, 50, 50, DIM, "▶") }
	local bars = {}
	for i = 1, 8 do -- how hard the engine works
		local b = Instance.new("Frame")
		b.Size, b.BorderSizePixel = UDim2.new(0, 11, 0, 20 + i * 9), 0
		b.Position = UDim2.new(0, 18 + i * 14, 0, 156 - i * 9)
		b.Parent = gui
		bars[i] = b
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	this.gui = gui
	function this.write(kmh, blink, gas)
		digits.Text = tostring(math.floor(kmh + 0.5))
		gear.Text = now.speed < -0.3 and "R" or now.speed > 0.3 and "D" or "N"
		for side, l in pairs(arrows) do l.TextColor3 = blink == side and GREEN or DIM end
		local lit = math.clamp(gas * 5 + kmh / 50, 0, 8)
		for i, b in ipairs(bars) do b.BackgroundColor3 = i <= lit and (i > 6 and Color3.fromRGB(240, 120, 50) or Color3.fromRGB(70, 160, 240)) or DIM end
	end
	-- The steering wheel and the hands on it, seen from its own middle: it stands in the plane of x and y, the driver at +z
	this.hub = CFrame.new(car.wheel) * CFrame.Angles(math.rad(-24), 0, 0)
	local R, SEGMENTS = 0.178, 20
	local long = 2 * math.pi * R / SEGMENTS * 1.12
	for i = 1, SEGMENTS do
		local a = i / SEGMENTS * 2 * math.pi
		add("Cylinder", Vector3.new(long, 0.03, 0.03), DARK, CFrame.Angles(0, 0, a) * CFrame.new(0, R * M, 0), true)
	end
	add("Cylinder", Vector3.new(0.035, 0.12, 0.12), SOFT, CFrame.new(0, 0, -0.01 * M) * CFrame.Angles(0, math.rad(90), 0), true)
	for side = -1, 1, 2 do
		add("Block", Vector3.new(0.13, 0.035, 0.018), SOFT, CFrame.new(side * 0.105 * M, 0, -0.008 * M), true)
		add("Block", Vector3.new(0.045, 0.02, 0.02), TRIM, CFrame.new(side * 0.085 * M, 0, -0.004 * M), true)
	end
	add("Block", Vector3.new(0.035, 0.13, 0.018), SOFT, CFrame.new(0, -0.105 * M, -0.008 * M), true)
	this.hands = {}
	local skin = skinOf()
	for side = -1, 1, 2 do
		local palm = add("Block", Vector3.new(0.05, 0.085, 0.06), skin, CFrame.new())
		local round = Instance.new("SpecialMesh")
		round.MeshType = Enum.MeshType.Sphere
		round.Scale = Vector3.new(1.15, 1.15, 1.15)
		round.Parent = palm
		local first = #this.parts
		for _ = 1, 3 do add("Cylinder", Vector3.new(0.045, 0.019, 0.019), skin, CFrame.new()) end
		add("Cylinder", Vector3.new(0.3, 0.07, 0.07), skin, CFrame.new())
		add("Cylinder", Vector3.new(0.2, 0.095, 0.095), Color3.fromRGB(52, 58, 70), CFrame.new())
		this.hands[side] = first
	end
	folder.Parent = workspace
	cabin = this
	-- What of the car itself would stand in the way: its windows, and the store models' own insides
	for _, p in ipairs(looks:GetChildren()) do
		if p:IsA("BasePart") and CarView.hides(p, root) then
			p.LocalTransparencyModifier = 1
			table.insert(this.hidden, p)
		end
	end
end
-- Whether a part of the car is in the way of the driver's eyes: only the bonnet, the lamps and the mirrors stay
function CarView.hides(p, root)
	local size = p.Size
	return p.Name ~= "Body" or math.max(size.X, size.Z) > 9
end
local function moveCabin(body)
	local this = cabin
	local turn = this.hub * CFrame.Angles(0, 0, now.hands * math.rad(115))
	for _, i in ipairs(this.rim) do this.frames[i] = body * turn * this.at[i] end
	for i, at in ipairs(this.at) do if not this.frames[i] or not this.turns[i] then this.frames[i] = body * at end end
	-- The hands hold on at a quarter to three, and let it slide when the wheel turns further than they can
	for side, first in pairs(this.hands) do
		local angle = math.clamp(now.hands * math.rad(115), -math.rad(68), math.rad(68))
		local grip = this.hub * CFrame.Angles(0, 0, angle + (side < 0 and math.rad(-8) or math.rad(8))) * CFrame.new(side * 0.182 * M, 0, 0)
		local flat = CFrame.new(grip.Position) * this.hub.Rotation * CFrame.Angles(0, 0, angle * 0.6)
		this.frames[first] = body * flat * CFrame.new(side * 0.012 * M, 0, 0.022 * M)
		for k = 1, 3 do
			this.frames[first + k] = body * flat * CFrame.new(-side * 0.012 * M, (k - 2) * 0.024 * M, -0.014 * M) * CFrame.Angles(0, side * math.rad(20), 0)
		end
		local wrist = (flat * CFrame.new(side * 0.02 * M, -0.03 * M, 0.05 * M)).Position
		local elbow = this.car.eye + Vector3.new(side * 0.3, -0.6, -0.08) * M
		local along = CFrame.lookAt(wrist, elbow) * CFrame.Angles(0, math.rad(90), 0)
		this.frames[first + 4] = body * along * CFrame.new(0.13 * M, 0, 0)
		this.frames[first + 5] = body * along * CFrame.new(0.3 * M, 0, 0)
	end
	workspace:BulkMoveTo(this.parts, this.frames, Enum.BulkMoveMode.FireCFrameChanged)
end
-- Nobody in a car is drawn: the windows are too dark to see them, and a hat would stick out of the roof
local seated = {} -- by player: their character while it is out of sight
local seatedAt = -10
local function show(character, hidden)
	for _, p in ipairs(character:GetDescendants()) do
		if p:IsA("BasePart") or p:IsA("Decal") then p.LocalTransparencyModifier = hidden and 1 or 0 end
	end
end
local function hidePeople()
	local again = os.clock() - seatedAt > 1 -- again and again, as clothes may load late
	if again then seatedAt = os.clock() end
	for _, who in ipairs(Players:GetPlayers()) do
		local character = who.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local on = humanoid and humanoid.SeatPart
		local within = on and on.Parent and on.Parent:FindFirstChild("Shell") and character or nil
		if seated[who] and seated[who] ~= within and seated[who].Parent then show(seated[who], false) end
		if within and (again or seated[who] ~= within) then show(within, true) end
		seated[who] = within
	end
end

-- The camera ---------------------------------------------------------------------------------------------------------
local function yawOf(look) return math.atan2(-look.X, -look.Z) end
local function near(a, b) return (a - b + math.pi) % (2 * math.pi) - math.pi end -- the shortest way from b to a
local gaugedAt, lit, litSince = -10, 0, 0

local function leave(root)
	active = nil
	strip()
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition then UserInputService.MouseBehavior = Enum.MouseBehavior.Default end
	local camera = workspace.CurrentCamera
	if wide then camera.FieldOfView = wide end
	wide = nil
	if root and root.Parent then
		local ahead = root.CFrame.LookVector
		camera.CFrame = CFrame.lookAt(root.Position - Vector3.new(ahead.X, -0.35, ahead.Z) * 18, root.Position + Vector3.new(0, 2, 0))
	end
	camera.CameraType = Enum.CameraType.Custom
end
local function enter(root)
	active = root
	heading, height, pulled = yawOf(root.CFrame.LookVector), nil, 1
	turned, tilted = 0, 0
	wide = wide or workspace.CurrentCamera.FieldOfView
end
local function lookAround(dx, dy, by)
	turned = (turned - dx * by + math.pi) % (2 * math.pi) - math.pi
	tilted = math.clamp(tilted - dy * by, math.rad(-50), math.rad(inside and 50 or 22))
	touchedAt = os.clock()
end

local walls = RaycastParams.new()
walls.FilterType, walls.RespectCanCollide = Enum.RaycastFilterType.Exclude, true
local wallsAt = -10
-- How much of the way from the car to the camera is free
local function free(model, from, to)
	if os.clock() - wallsAt > 2 then
		wallsAt = os.clock()
		local out = { model, workspace:FindFirstChild("Traffic") }
		for _, who in ipairs(Players:GetPlayers()) do
			table.insert(out, who.Character)
			table.insert(out, workspace:FindFirstChild(who.Name .. "_Motor"))
		end
		walls.FilterDescendantsInstances = out
	end
	local way = to - from
	local hit = workspace:Raycast(from, way * 1.08, walls)
	return hit and math.max((hit.Position - from).Magnitude / (way.Magnitude * 1.08) - 0.06, 0.25) or 1
end

local function chase(camera, root, dt)
	local id = player:GetAttribute("Bike")
	local car = Bikes.car(id)
	if not car then return end
	local body = root.CFrame * GROUND
	local kmh = math.abs(now.speed) / M * 3.6
	-- Swings round behind the car a little later than the car turns
	heading = heading + near(yawOf(root.CFrame.LookVector), heading) * (1 - math.exp(-FOLLOW * dt))
	height = height and height + (body.Position.Y - height) * (1 - math.exp(-RISE * dt)) or body.Position.Y
	if math.abs(height - body.Position.Y) > 4 then height = body.Position.Y end
	local fast = math.clamp(kmh / AT, 0, 1)
	local target = Vector3.new(body.Position.X, height + car.height + CHASE.over * M, body.Position.Z)
	local away = (car.length / 2 + (CHASE.away + CHASE.more * fast) * M) * zoom
	local slope = math.asin(math.clamp(root.CFrame.LookVector.Y, -0.3, 0.3)) * 0.6
	local turn = CFrame.Angles(0, heading + turned + (back and math.pi or 0), 0) * CFrame.Angles(math.rad(-CHASE.down) + tilted + (back and -slope or slope), 0, 0)
	local part = free(root.Parent, target, target - turn.LookVector * away)
	pulled = part < pulled and part or pulled + (part - pulled) * math.min(3 * dt, 1)
	local shake = now.knock > 0.01 and Vector3.new(math.sin(os.clock() * 61), math.sin(os.clock() * 47), 0) * now.knock * 0.5 or Vector3.new(0, 0, 0)
	-- Looks a little over the car at the road ahead
	camera.CFrame = CFrame.new(target) * turn * CFrame.new(shake) * CFrame.new(0, 0, away * pulled) * CFrame.Angles(math.rad(3.5), 0, 0)
	camera.Focus = CFrame.new(target)
	camera.FieldOfView = FIELD + FASTER * fast * fast
end
local function drive(camera, root)
	if not cabin or cabin.root ~= root or cabin.looks ~= root.Parent:FindFirstChild("Looks") then
		fit(root)
		if not cabin then return end
		cabin.turns = {}
		for _, i in ipairs(cabin.rim) do cabin.turns[i] = true end
	end
	local body = root.CFrame * GROUND
	local shake = now.knock * 0.12
	camera.CFrame = body * CFrame.new(cabin.car.eye) * CFrame.new(math.sin(os.clock() * 61) * shake, math.sin(os.clock() * 47) * shake, 0)
		* CFrame.Angles(0, turned + (back and math.pi or 0), 0) * CFrame.Angles(math.rad(-5) + tilted, 0, 0)
	camera.Focus = camera.CFrame * CFrame.new(0, 0, -10)
	camera.FieldOfView = INSIDE_FIELD
	moveCabin(body)
	if os.clock() - gaugedAt >= GAUGES then
		gaugedAt = os.clock()
		local side = player:GetAttribute("Signal") or 0
		if side ~= lit then lit, litSince = side, os.clock() end
		cabin.write(math.abs(now.speed) / M * 3.6, (os.clock() - litSince) % 0.7 < 0.4 and side or 0, now.gas)
	end
end

-- The wheels of all players' cars ---------------------------------------------------------------------------------------
local rolling = {} -- by model: { looks, wheels = { { hold, rest, middle, front } }, angle }
-- Every round part at the ends of an axle, whatever the model calls it
local function wheelsOf(model, looks)
	local found = {}
	for _, p in ipairs(looks:GetChildren()) do
		local hold = p:FindFirstChild("Hold")
		if hold and p:IsA("BasePart") and p.Transparency < 1 then
			local rest = hold:GetAttribute("Place")
			if not rest then
				rest = GROUND:Inverse() * hold.C0
				hold:SetAttribute("Place", rest)
			end
			local at, s = rest.Position, { p.Size.X, p.Size.Y, p.Size.Z }
			table.sort(s)
			if math.abs(at.X) > 1.8 and math.abs(at.Z) > 2.6 and at.Y < 1.7 and s[3] > 1.1 and s[3] < 3.2 and s[3] - s[2] < s[3] * 0.02 and s[1] < s[2] * 0.7 and math.abs(at.Y * 2 - s[3]) < 1.5 then
				table.insert(found, { hold = hold, rest = rest, middle = at, front = at.Z < 0, size = s[3] })
			end
		end
	end
	-- The parts of one wheel turn round the same point: that of its largest
	for _, w in ipairs(found) do
		for _, o in ipairs(found) do
			if o.size > w.size and (o.middle - w.middle).Magnitude < 1.2 then w.size, w.axle = o.size, o.middle end
		end
	end
	return found
end
local function roll(model, root, speed, wheel, dt)
	local looks = model:FindFirstChild("Looks")
	local r = rolling[model]
	if not r or r.looks ~= looks then
		if not looks then return end
		r = { looks = looks, wheels = wheelsOf(model, looks), angle = 0, drawn = 0, turned = 0 }
		rolling[model] = r
	end
	r.angle = (r.angle - speed * dt / (0.3 * M)) % (2 * math.pi)
	if math.abs(r.angle - r.drawn) < 0.01 and math.abs(wheel - r.turned) < 0.005 then return end
	r.drawn, r.turned = r.angle, wheel
	for _, w in ipairs(r.wheels) do
		local axle = w.axle or w.middle
		axle = Vector3.new(w.middle.X, axle.Y, axle.Z)
		w.hold.C0 = GROUND * CFrame.new(axle) * CFrame.Angles(0, w.front and wheel or 0, 0) * CFrame.Angles(r.angle, 0, 0) * CFrame.new(-axle) * w.rest
	end
end

-- driving(): the root of the car the player drives, or nil. covered(): whether a menu has the screen
function CarView.start(driving, covered)
	if UserInputService.TouchEnabled then
		viewButton = Hud.text("TextButton", Hud.gui("CarView"), UDim2.new(0, 56, 0, 40), 13)
		viewButton.AnchorPoint, viewButton.Text, viewButton.Visible, viewButton.BackgroundColor3 = Vector2.new(1, 1), "View", false, Color3.fromRGB(60, 66, 76)
		viewButton.Activated:Connect(CarView.toggle)
		Hud.onScreen(function() -- where the one of the motorbikes is
			local small = Hud.small()
			viewButton.Size = UDim2.new(0, small and 56 or 80, 0, 40)
			viewButton.Position = UDim2.new(1, small and -107 or -186, 1, small and -90 or -198)
		end)
	end
	local finger, last
	UserInputService.InputBegan:Connect(function(input, taken)
		if taken or not active then return end
		if input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.ButtonR3 then back = true end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition end
		if input.UserInputType == Enum.UserInputType.Touch and input.Position.X > Hud.size() * 0.45 then finger, last = input, input.Position end
	end)
	UserInputService.InputChanged:Connect(function(input, taken)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			stick = input.Position.Magnitude > 0.15 and input.Position or Vector3.new(0, 0, 0)
		elseif input == finger then
			if active then lookAround(input.Position.X - last.X, input.Position.Y - last.Y, LOOK.touch) end
			last = input.Position
		elseif active and not taken and not inside and input.UserInputType == Enum.UserInputType.MouseWheel then
			zoom = math.clamp(zoom * (1 - input.Position.Z * 0.1), CHASE.nearest, CHASE.farthest)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == finger then finger = nil end
		if input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.ButtonR3 then back = false end
		if input.UserInputType == Enum.UserInputType.MouseButton2 and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end)

	RunService.PreRender:Connect(function(dt)
		local root = driving()
		local camera = workspace.CurrentCamera
		now.knock = now.knock * math.max(1 - 5 * dt, 0)
		for _, who in ipairs(Players:GetPlayers()) do
			local model = workspace:FindFirstChild(who.Name .. "_Motor")
			local base = model and model:FindFirstChild("Shell") and model:FindFirstChild("Root")
			if base and (base.Position - camera.CFrame.Position).Magnitude < FAR then
				if base == root then
					roll(model, base, now.speed, now.wheel, dt)
				else
					-- Of somebody else: the front wheels from how fast it turns
					local speed = base.AssemblyLinearVelocity:Dot(base.CFrame.LookVector)
					local axles = model.Shell.Size.Z * 0.62
					roll(model, base, speed, math.abs(speed) > 3 and math.clamp(math.atan(base.AssemblyAngularVelocity.Y * axles / speed), -0.6, 0.6) or 0, dt)
				end
			end
		end
		hidePeople()
		for model in pairs(rolling) do if not model.Parent then rolling[model] = nil end end

		local open = covered()
		if viewButton then viewButton.Visible = root ~= nil and not open end
		if not root or open then
			if active then leave(root) end
			return
		end
		if active ~= root then enter(root) end
		if camera.CameraType ~= Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Scriptable end
		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition then
			local d = UserInputService:GetMouseDelta()
			if d.X ~= 0 or d.Y ~= 0 then lookAround(d.X, d.Y, LOOK.mouse) end
			touchedAt = os.clock()
		end
		if stick.Magnitude > 0 then lookAround(stick.X, -stick.Y, LOOK.stick * dt) end
		if not finger and os.clock() - touchedAt > LOOK.rest and math.abs(now.speed) > 1.5 * M then
			local part = math.max(1 - 4 * dt, 0)
			turned, tilted = turned * part, tilted * part
		end
		if inside then
			drive(camera, root)
		else
			strip()
			chase(camera, root, dt)
		end
	end)
end
function CarView.toggle()
	inside = not inside
	turned, tilted = 0, 0
end
function CarView.inside() return inside end
-- Every frame while driving. speed: studs per second; wheel: of the front wheels, radians to the left; hands: of the steering
-- wheel, -1 to 1; gas and brake: 0 to 1; knock: how hard it was hit just now, 0 to 1
function CarView.ride(speed, wheel, hands, gas, brake, knock)
	now.speed, now.wheel, now.hands, now.gas, now.brake = speed, wheel, hands, gas, brake
	if knock then now.knock = math.max(now.knock, knock) end
end

return CarView
