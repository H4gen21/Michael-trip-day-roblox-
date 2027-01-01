-- The views of a car a player drives: from behind and above, as in racing games, and from the driver's eyes with the dashboard.
-- V changes between them, C looks back, the right mouse button, a finger or the right thumbstick looks around and the mouse
-- wheel sets how far away the camera is. It turns the wheels of all players' cars as well.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Bikes = require(ReplicatedStorage:WaitForChild("Bikes"))
local Gearbox = require(ReplicatedStorage:WaitForChild("Gearbox"))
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
local GAUGES = 0.1 -- seconds between two looks at the numbers and lamps; the needles move every frame
local FAR = 120 * M -- the wheels of cars further away stand still

local now = { speed = 0, wheel = 0, hands = 0, gas = 0, brake = 0, knock = 0, revs = 0, gear = 1, manual = false, road = "" }
local inside, active = false, nil -- active: the root of the car whose view is on
local function yawOf(look) return math.atan2(-look.X, -look.Z) end
local zoom = 1
local heading, height, wide = 0, nil, nil -- of the camera from behind; wide: what the field of view was before
local pulled = 1 -- how much of the distance is free of walls
local turned, tilted, touchedAt = 0, 0, -10
local stick, back = Vector3.new(0, 0, 0), false
local viewButton

-- The dashboard -------------------------------------------------------------------------------------------------
-- The dials of each car: what they go up to, and their colours. The layout is the same for all: revs on the left, speed on
-- the right, a small screen between them. Like the real ones in kind, not copies of them.
local WHITE, RED = Color3.fromRGB(232, 236, 240), Color3.fromRGB(226, 48, 40)
local DIALS = {
	Xpander = { top = 220, revs = 8, needle = RED, ring = Color3.fromRGB(150, 158, 168), glow = Color3.fromRGB(120, 190, 255) },
	Xenia = { top = 200, revs = 8, needle = RED, ring = Color3.fromRGB(70, 120, 190), glow = Color3.fromRGB(110, 180, 255) },
	Calya = { top = 180, revs = 8, needle = Color3.fromRGB(255, 120, 40), ring = Color3.fromRGB(120, 124, 130), glow = Color3.fromRGB(255, 176, 90) },
	Brio = { top = 200, revs = 8, needle = Color3.fromRGB(255, 96, 30), ring = Color3.fromRGB(140, 146, 154), glow = Color3.fromRGB(255, 150, 70) },
	Ayla = { top = 180, revs = 8, needle = RED, ring = Color3.fromRGB(150, 40, 40), glow = Color3.fromRGB(255, 120, 110) },
	Pajero = { top = 220, revs = 6, needle = WHITE, ring = Color3.fromRGB(176, 180, 186), glow = Color3.fromRGB(150, 205, 255) },
}
local SWEEP = 125 -- degrees a needle turns to each side of straight up
local cabin -- { folder, root, parts, at, frames, rim: numbers of the parts that turn with the steering wheel, write, point }
local function strip()
	if not cabin then return end
	cabin.folder:Destroy()
	for _, g in ipairs(cabin.guis) do g:Destroy() end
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
	local this = { folder = folder, root = root, looks = looks, parts = {}, at = {}, frames = {}, rim = {}, hidden = {}, guis = {}, car = car }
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
	local BLACK, CHROME, SEAT = Color3.fromRGB(17, 18, 20), Color3.fromRGB(176, 180, 186), Color3.fromRGB(58, 57, 58)
	local LEATHER, CLOTH, METAL = Enum.Material.Leather, Enum.Material.Fabric, Enum.Material.Metal
	local function of(material, p) p.Material = material end
	-- The top of the dashboard: grained, rising to the windscreen, with a soft edge towards the driver
	-- It is lower in front of the driver, or it would hide the dials
	local near = 0.2 -- half as wide as the dials
	for _, part in ipairs({ { left, -near, 0 }, { -near, near, -0.062 }, { near, right, 0 } }) do
		local x, wider, y = (part[1] + part[2]) / 2, part[2] - part[1], part[3]
		of(LEATHER, add("Block", Vector3.new(wider, 0.05, 0.46), DARK, at(x, -0.3 + y, -0.85, -5)))
		of(LEATHER, add("Cylinder", Vector3.new(wider, 0.07, 0.07), DARK, at(x, -0.315 + y * 0.7, -0.625)))
	end
	-- Its front: a dark panel, a silver line and a lighter pad with the glove box in front of the passenger
	add("Block", Vector3.new(wide_, 0.1, 0.06), BLACK, at(mid, -0.365, -0.62, -12))
	of(METAL, add("Block", Vector3.new(wide_, 0.009, 0.07), CHROME, at(mid, -0.415, -0.607, -12)))
	of(LEATHER, add("Block", Vector3.new(wide_, 0.12, 0.07), SOFT, at(mid, -0.478, -0.612, -12)))
	of(LEATHER, add("Block", Vector3.new(wide_, 0.28, 0.1), DARK, at(mid, -0.67, -0.66)))
	local seatAway = 2 * mid -- the passenger's side
	add("Block", Vector3.new(0.44, 0.006, 0.012), BLACK, at(seatAway, -0.545, -0.607))
	add("Block", Vector3.new(0.44, 0.17, 0.012), SOFT, at(seatAway, -0.64, -0.608))
	add("Block", Vector3.new(0.09, 0.022, 0.016), BLACK, at(seatAway, -0.575, -0.604))
	-- Air vents: a frame with slats, and a little wheel
	local function vent(x, wider)
		of(METAL, add("Block", Vector3.new(wider + 0.014, 0.076, 0.02), CHROME, at(x, -0.362, -0.588, -12)))
		add("Block", Vector3.new(wider, 0.062, 0.022), Color3.fromRGB(7, 7, 8), at(x, -0.362, -0.5875, -12))
		for k = -1, 1 do add("Block", Vector3.new(wider - 0.006, 0.006, 0.026), Color3.fromRGB(46, 48, 52), at(x, -0.362 + k * 0.0165, -0.5865 - k * 0.0035, -34)) end
		add("Block", Vector3.new(0.012, 0.022, 0.03), Color3.fromRGB(70, 73, 78), at(x, -0.362, -0.585, -12))
	end
	-- The middle: a screen that stands on the dashboard, two vents under it, the climate control with its three knobs
	add("Block", Vector3.new(0.27, 0.155, 0.02), BLACK, at(mid, -0.262, -0.6, -8))
	local screen = add("Block", Vector3.new(0.245, 0.13, 0.004), Color3.fromRGB(10, 13, 18), at(mid, -0.261, -0.588, -8))
	vent(mid - 0.068, 0.118)
	vent(mid + 0.068, 0.118)
	vent(left + 0.085, 0.12)
	vent(right - 0.08, 0.1)
	add("Block", Vector3.new(0.3, 0.1, 0.07), BLACK, at(mid, -0.476, -0.598, -12))
	for k = -1, 1 do
		local x = mid + k * 0.088
		of(METAL, add("Cylinder", Vector3.new(0.014, 0.056, 0.056), CHROME, at(x, -0.476, -0.562, -12, 90)))
		add("Cylinder", Vector3.new(0.03, 0.046, 0.046), DARK, at(x, -0.474, -0.552, -12, 90))
		add("Block", Vector3.new(0.005, 0.02, 0.004), WHITE, at(x, -0.474, -0.552, -12, 0, k * -50) * CFrame.new(0, 0.011 * M, 0.0155 * M))
	end
	add("Block", Vector3.new(0.03, 0.012, 0.01), BLACK, at(mid, -0.4185, -0.57, -12))
	add("Block", Vector3.new(0.01, 0.005, 0.012), RED, at(mid, -0.4185, -0.5695, -12)) -- the hazard lights
	-- The console between the seats: gear lever, cup holders, hand brake
	of(LEATHER, add("Block", Vector3.new(0.2, 0.26, 0.3), DARK, at(mid, -0.7, -0.5)))
	of(LEATHER, add("Block", Vector3.new(0.19, 0.18, 0.8), DARK, at(mid, -0.76, 0.02)))
	of(METAL, add("Block", Vector3.new(0.115, 0.008, 0.17), CHROME, at(mid, -0.567, -0.45)))
	add("Block", Vector3.new(0.1, 0.01, 0.155), BLACK, at(mid, -0.566, -0.45))
	of(LEATHER, add("Ball", Vector3.new(0.085, 0.085, 0.085), BLACK, at(mid, -0.57, -0.45)))
	of(METAL, add("Cylinder", Vector3.new(0.13, 0.016, 0.016), CHROME, at(mid, -0.5, -0.445, 0, 90, 84)))
	of(LEATHER, add("Block", Vector3.new(0.044, 0.062, 0.05), DARK, at(mid, -0.43, -0.438, 8)))
	of(METAL, add("Block", Vector3.new(0.036, 0.008, 0.042), CHROME, at(mid, -0.398, -0.434, 8)))
	for k = 0, 1 do
		of(METAL, add("Cylinder", Vector3.new(0.008, 0.078, 0.078), TRIM, at(mid, -0.667, -0.26 + k * 0.09, 0, 0, 90)))
		add("Cylinder", Vector3.new(0.01, 0.066, 0.066), Color3.fromRGB(8, 8, 9), at(mid, -0.667, -0.26 + k * 0.09, 0, 0, 90))
	end
	of(LEATHER, add("Cylinder", Vector3.new(0.19, 0.032, 0.032), DARK, at(mid + 0.06, -0.62, 0.02, 0, 90, -14)))
	-- Pillars, the edge of the roof and the doors
	local roof = car.height / M - car.eye.Y / M - 0.07
	for side = -1, 1, 2 do
		local x = side < 0 and left or right
		beam(Vector3.new(x, -0.29, -1.0), Vector3.new(x - side * 0.12, roof, -0.28), 0.055, 0.05, LINING)
		beam(Vector3.new(x - side * 0.12, roof, -0.3), Vector3.new(x - side * 0.12, roof, 0.8), 0.06, 0.05, LINING)
		beam(Vector3.new(x + side * 0.02, -0.3, 0.28), Vector3.new(x - side * 0.1, roof, 0.36), 0.05, 0.11, LINING) -- between the doors
		beam(Vector3.new(x + side * 0.01, -0.3, -0.7), Vector3.new(x + side * 0.01, -0.3, 0.8), 0.07, 0.06, DARK)
		beam(Vector3.new(x + side * 0.02, -0.5, -0.7), Vector3.new(x + side * 0.02, -0.5, 0.8), 0.06, 0.36, SOFT)
		-- The arm rest with the window switches, the handle, the speaker and the grip above the door
		of(LEATHER, add("Block", Vector3.new(0.07, 0.045, 0.42), DARK, at(x - side * 0.035, -0.5, -0.18)))
		for k = 0, 1 do add("Block", Vector3.new(0.02, 0.01, 0.026), TRIM, at(x - side * 0.035, -0.475, -0.33 + k * 0.045)) end
		of(METAL, add("Block", Vector3.new(0.014, 0.02, 0.09), CHROME, at(x - side * 0.014, -0.4, -0.36, 8)))
		add("Cylinder", Vector3.new(0.012, 0.13, 0.13), BLACK, at(x - side * 0.012, -0.66, -0.45))
		of(CLOTH, add("Block", Vector3.new(0.02, 0.022, 0.17), LINING, at(x - side * 0.15, roof - 0.045, 0.06)))
	end
	of(CLOTH, add("Block", Vector3.new(wide_ - 0.2, 0.04, 1.1), LINING, at(mid, roof + 0.02, 0.24)))
	for _, x in ipairs({ -0.02, 2 * mid + 0.02 }) do of(CLOTH, add("Block", Vector3.new(0.34, 0.02, 0.13), LINING, at(x, roof - 0.02, -0.25, 24))) end
	add("Block", Vector3.new(0.12, 0.018, 0.07), Color3.fromRGB(206, 204, 196), at(mid, roof - 0.006, -0.16)) -- the reading lamp
	add("Cylinder", Vector3.new(0.07, 0.015, 0.015), DARK, at(mid, roof - 0.03, -0.44, 0, 0, 90))
	add("Block", Vector3.new(0.22, 0.064, 0.02), BLACK, at(mid, roof - 0.08, -0.44, 0, -22))
	of(Enum.Material.Glass, add("Block", Vector3.new(0.208, 0.052, 0.024), Color3.fromRGB(128, 142, 154), at(mid, roof - 0.08, -0.439, 0, -22)))
	-- The floor, or the road would show through it, and the panel behind the back seat
	of(CLOTH, add("Block", Vector3.new(wide_ + 0.1, 0.04, 2.4), BLACK, at(mid, 0.3 - car.eye.Y / M, 0.45)))
	of(CLOTH, add("Block", Vector3.new(wide_ + 0.1, 0.6, 0.05), SOFT, at(mid, -0.6, 1.4)))
	-- The passenger's seat and the back seat, for who looks aside or behind
	of(CLOTH, add("Block", Vector3.new(0.48, 0.14, 0.5), SEAT, at(seatAway, -0.76, -0.05, 6)))
	of(CLOTH, add("Block", Vector3.new(0.46, 0.6, 0.13), SEAT, at(seatAway, -0.42, 0.28, 14)))
	of(CLOTH, add("Block", Vector3.new(0.26, 0.17, 0.09), SEAT, at(seatAway, -0.03, 0.385, 10)))
	of(CLOTH, add("Block", Vector3.new(wide_ - 0.16, 0.16, 0.45), SEAT, at(mid, -0.74, 0.95, 4)))
	of(CLOTH, add("Block", Vector3.new(wide_ - 0.16, 0.6, 0.13), SEAT, at(mid, -0.44, 1.22, 14)))
	for side = -1, 1, 2 do of(CLOTH, add("Block", Vector3.new(0.25, 0.14, 0.08), SEAT, at(mid + side * 0.36, -0.07, 1.31, 10))) end
	-- The dials, under a hood behind the steering wheel
	of(LEATHER, add("Block", Vector3.new(0.39, 0.016, 0.17), DARK, at(0, -0.172, -0.69, -6)))
	for side = -1, 1, 2 do of(LEATHER, add("Block", Vector3.new(0.018, 0.16, 0.15), DARK, at(side * 0.187, -0.25, -0.69, -6))) end
	local face = add("Block", Vector3.new(0.356, 0.1335, 0.02), Color3.fromRGB(6, 7, 9), at(0, -0.257, -0.69, -14))
	local kind = DIALS[id] or DIALS.Xpander
	local function surface(name, on, wider, higher, bright)
		local g = Instance.new("SurfaceGui")
		g.Name, g.Face, g.Adornee, g.CanvasSize, g.LightInfluence, g.Brightness = name, Enum.NormalId.Back, on, Vector2.new(wider, higher), 0, bright
		g.ResetOnSpawn = false
		g.Parent = player:WaitForChild("PlayerGui")
		table.insert(this.guis, g)
		return g
	end
	local gui = surface("Car speedometer", face, 1120, 420, 1.3)
	local function box(parent, x, y, w, h, color, round)
		local b = Instance.new("Frame")
		b.Position, b.Size, b.BorderSizePixel, b.BackgroundColor3 = UDim2.new(0, x, 0, y), UDim2.new(0, w, 0, h), 0, color
		if round then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(round, 0)
			corner.Parent = b
		end
		b.Parent = parent
		return b
	end
	local function words(parent, x, y, w, h, size, color, text, font)
		local l = Instance.new("TextLabel")
		l.Position, l.Size, l.BackgroundTransparency = UDim2.new(0, x, 0, y), UDim2.new(0, w, 0, h), 1
		l.Font, l.TextSize, l.TextColor3, l.Text = font or Enum.Font.GothamMedium, size, color, text
		l.Parent = parent
		return l
	end
	local GREEN, DIM, MIST = Color3.fromRGB(70, 222, 110), Color3.fromRGB(30, 33, 38), Color3.fromRGB(150, 158, 168)
	-- One dial: its middle, its marks from 0 to `to`, a large one at every `each` and a number at every `named`, smaller marks `between` them, red from `red` on
	local R_ = 186
	local function dial(cx, cy, to, each, between, red, size, named)
		box(gui, cx - R_, cy - R_, 2 * R_, 2 * R_, kind.ring, 0.5)
		box(gui, cx - R_ + 5, cy - R_ + 5, 2 * R_ - 10, 2 * R_ - 10, Color3.fromRGB(13, 14, 17), 0.5)
		-- A bar that points from the middle at a value: an unseen square that is turned
		local function spoke(value, from, long, thick, color)
			local turn = box(gui, cx - R_, cy - R_, 2 * R_, 2 * R_, color)
			turn.BackgroundTransparency = 1
			turn.Rotation = -SWEEP + 2 * SWEEP * value / to
			box(turn, R_ - thick / 2, R_ - from, thick, long, color)
			return turn
		end
		local steps = math.floor(to / each * between + 0.5)
		for i = 0, steps do
			local value, whole = i * each / between, i % between == 0
			local hot = red and value >= red - 0.01
			spoke(value, R_ - 12, whole and 24 or 13, whole and 6 or 3, hot and RED or whole and WHITE or MIST)
			if whole and value % named == 0 then
				local a = math.rad(-SWEEP + 2 * SWEEP * value / to)
				local n = words(gui, cx + math.sin(a) * (R_ - 58) - 40, cy - math.cos(a) * (R_ - 58) - 20, 80, 40, size, hot and RED or WHITE, tostring(math.floor(value + 0.5)))
				n.Name = "Number"
			end
		end
		return function()
			local needle = spoke(0, R_ - 22, R_ + 8, 7, kind.needle)
			needle.Name = "Needle"
			box(gui, cx - 27, cy - 27, 54, 54, Color3.fromRGB(40, 43, 48), 0.5)
			box(gui, cx - 21, cy - 21, 42, 42, Color3.fromRGB(20, 22, 25), 0.5)
			return needle
		end
	end
	local redline = Gearbox.has(id) and Gearbox.redline(id) or 6200
	local revsAt, speedAt = 202, 918
	local revsNeedle = dial(revsAt, 212, kind.revs, 1, 4, redline / 1000, 44, 1)
	words(gui, revsAt - 90, 272, 180, 24, 20, MIST, "x1000 r/min")
	local speedNeedle = dial(speedAt, 212, kind.top, 20, 4, nil, 44, 40)
	words(gui, speedAt - 90, 272, 180, 24, 20, MIST, "km/h")
	revsNeedle, speedNeedle = revsNeedle(), speedNeedle()
	-- The screen between them: the gear, the speed in digits, the trip and the time, the fuel
	box(gui, 408, 62, 304, 300, kind.ring, 0.06)
	box(gui, 411, 65, 298, 294, Color3.fromRGB(9, 11, 15), 0.06)
	local mode = words(gui, 426, 74, 268, 26, 22, kind.glow, "AUTOMATIC")
	local gear = words(gui, 426, 98, 268, 104, 104, WHITE, "N", Enum.Font.GothamBold)
	local digits = words(gui, 426, 200, 268, 46, 44, WHITE, "0 km/h", Enum.Font.GothamBold)
	box(gui, 430, 252, 260, 2, Color3.fromRGB(44, 50, 58))
	local trip = words(gui, 426, 258, 268, 28, 23, MIST, "")
	words(gui, 424, 300, 30, 40, 24, MIST, "E")
	words(gui, 666, 300, 30, 40, 24, MIST, "F")
	for i = 1, 8 do box(gui, 456 + (i - 1) * 26, 308, 22, 24, i <= 6 and kind.glow or DIM, 0.15) end
	local arrows = { [-1] = words(gui, 410, 4, 70, 56, 54, DIM, "◀"), [1] = words(gui, 640, 4, 70, 56, 54, DIM, "▶") }
	local function lamp(x, text, color)
		local l = words(gui, x, 372, 110, 34, 22, DIM, text, Enum.Font.GothamBold)
		return function(on) l.TextColor3 = on and color or DIM end
	end
	local brakeLamp, shiftLamp = lamp(426, "BRAKE", RED), lamp(586, "SHIFT", Color3.fromRGB(255, 176, 40))
	local gone, last, lastRevs, lastSpeed = 0, os.clock(), 0, 0
	-- The needles, every frame: they swing to where they belong like real ones
	function this.point(kmh, dt)
		local part = 1 - math.exp(-14 * dt)
		lastRevs = lastRevs + (math.clamp(now.revs / 1000, 0, kind.revs) - lastRevs) * part
		lastSpeed = lastSpeed + (math.clamp(kmh, 0, kind.top) - lastSpeed) * part
		for needle, angle in pairs({ [revsNeedle] = lastRevs / kind.revs, [speedNeedle] = lastSpeed / kind.top }) do
			angle = -SWEEP + 2 * SWEEP * angle
			if math.abs(needle.Rotation - angle) > 0.2 then needle.Rotation = angle end
		end
	end
	-- The screen on top of the dashboard: the street, the time and the way it heads
	local display = surface("Car screen", screen, 640, 340, 1.1)
	box(display, 0, 0, 640, 340, Color3.fromRGB(13, 19, 28))
	box(display, 0, 0, 640, 62, Color3.fromRGB(22, 32, 46))
	local time = words(display, 20, 8, 200, 46, 38, WHITE, "", Enum.Font.GothamBold)
	local heading_ = words(display, 420, 8, 200, 46, 34, kind.glow, "")
	words(display, 24, 92, 592, 34, 28, MIST, "You are on")
	local street = words(display, 24, 126, 592, 130, 50, WHITE, "", Enum.Font.GothamBold)
	street.TextWrapped = true
	box(display, 24, 272, 592, 3, Color3.fromRGB(40, 54, 72))
	local pace = words(display, 24, 284, 592, 44, 34, MIST, "")
	local WAYS = { "N", "NW", "W", "SW", "S", "SE", "E", "NE" }
	local function put(label, text) if label.Text ~= text then label.Text = text end end
	function this.write(kmh, blink)
		gone, last = gone + kmh / 3600 * (os.clock() - last), os.clock()
		local id_ = player:GetAttribute("Bike")
		put(digits, math.floor(kmh + 0.5) .. " km/h")
		put(gear, now.speed < -0.3 and "R" or now.manual and tostring(now.gear) or now.speed > 0.3 and "D" .. now.gear or "N")
		put(mode, now.manual and "MANUAL" or "AUTOMATIC")
		put(trip, string.format("TRIP  %.1f km", gone))
		for side, l in pairs(arrows) do l.TextColor3 = blink == side and GREEN or DIM end
		brakeLamp(now.brake > 0.05)
		shiftLamp(now.manual and now.revs > redline * 0.93 and now.gear < (Gearbox.has(id_) and Gearbox.count(id_) or 1))
		put(time, os.date("%H:%M"))
		put(street, now.road)
		put(heading_, WAYS[math.floor((yawOf(root.CFrame.LookVector) % (2 * math.pi)) / (math.pi / 4) + 0.5) % 8 + 1])
		put(pace, string.format("%d km/h average", gone > 0.02 and math.floor(gone / math.max(os.clock() - this.born, 1) * 3600 + 0.5) or 0))
	end
	this.born = os.clock()
	-- The steering wheel and the hands on it, seen from its own middle: it stands in the plane of x and y, the driver at +z
	this.hub = CFrame.new(car.wheel) * CFrame.Angles(math.rad(-24), 0, 0)
	local R, SEGMENTS = 0.188, 30
	local long = 2 * math.pi * R / SEGMENTS * 1.1
	for i = 1, SEGMENTS do
		local a = i / SEGMENTS * 2 * math.pi
		of(LEATHER, add("Cylinder", Vector3.new(long, 0.03, 0.03), DARK, CFrame.Angles(0, 0, a) * CFrame.new(0, R * M, 0), true))
	end
	-- The middle with the air bag, set back from the rim, the spokes with their buttons
	of(LEATHER, add("Cylinder", Vector3.new(0.04, 0.125, 0.125), SOFT, CFrame.new(0, 0, -0.016 * M) * CFrame.Angles(0, math.rad(90), 0), true))
	of(LEATHER, add("Block", Vector3.new(0.13, 0.07, 0.036), SOFT, CFrame.new(0, 0.005 * M, -0.016 * M), true))
	of(METAL, add("Cylinder", Vector3.new(0.006, 0.034, 0.034), CHROME, CFrame.new(0, 0.005 * M, 0.006 * M) * CFrame.Angles(0, math.rad(90), 0), true))
	for side = -1, 1, 2 do
		of(LEATHER, add("Block", Vector3.new(0.13, 0.042, 0.018), DARK, CFrame.new(side * 0.12 * M, 0.002 * M, -0.01 * M), true))
		of(METAL, add("Block", Vector3.new(0.074, 0.046, 0.014), TRIM, CFrame.new(side * 0.1 * M, 0.002 * M, -0.01 * M), true))
		add("Block", Vector3.new(0.05, 0.03, 0.02), BLACK, CFrame.new(side * 0.098 * M, 0.002 * M, -0.008 * M), true)
		for k = -1, 1, 2 do add("Block", Vector3.new(0.016, 0.006, 0.022), MIST, CFrame.new((side * 0.098 + k * 0.012) * M, 0.002 * M, -0.008 * M), true) end
		of(LEATHER, add("Block", Vector3.new(0.03, 0.12, 0.016), DARK, CFrame.new(side * 0.03 * M, -0.118 * M, -0.01 * M) * CFrame.Angles(0, 0, math.rad(side * 8)), true))
	end
	of(METAL, add("Block", Vector3.new(0.036, 0.085, 0.012), TRIM, CFrame.new(0, -0.112 * M, -0.009 * M), true))
	-- The column with its two stalks: turn signals and wipers
	add("Cylinder", Vector3.new(0.16, 0.09, 0.09), BLACK, this.hub * CFrame.new(0, 0, -0.11 * M) * CFrame.Angles(0, math.rad(90), 0))
	for side = -1, 1, 2 do
		add("Cylinder", Vector3.new(0.13, 0.015, 0.015), BLACK, this.hub * CFrame.new(side * 0.1 * M, 0.018 * M, -0.055 * M) * CFrame.Angles(0, 0, math.rad(side * 12)))
		add("Cylinder", Vector3.new(0.035, 0.021, 0.021), DARK, this.hub * CFrame.new(side * 0.152 * M, 0.029 * M, -0.055 * M) * CFrame.Angles(0, 0, math.rad(side * 12)))
	end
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
		local grip = this.hub * CFrame.Angles(0, 0, angle + (side < 0 and math.rad(-8) or math.rad(8))) * CFrame.new(side * 0.192 * M, 0, 0)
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
local function drive(camera, root, dt)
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
		cabin.write(math.abs(now.speed) / M * 3.6, (os.clock() - litSince) % 0.7 < 0.4 and side or 0)
	end
	cabin.point(math.abs(now.speed) / M * 3.6, dt)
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
		if Keys.is(input, "Look") or input.KeyCode == Enum.KeyCode.ButtonR3 then back = true end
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
		if Keys.is(input, "Look") or input.KeyCode == Enum.KeyCode.ButtonR3 then back = false end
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
			drive(camera, root, dt)
		else
			strip()
			chase(camera, root, dt)
		end
	end)
end
-- For the dials, every frame: the revs of the engine, the gear it is in, and whether the player changes gear
function CarView.engine(revs, gear, manual) now.revs, now.gear, now.manual = revs, gear, manual end
-- The name of the street, for the screen
function CarView.road(name) now.road = name or "" end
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
