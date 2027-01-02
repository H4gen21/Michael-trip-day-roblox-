-- The view from the rider's own eyes on the motorbike: camera, arms and hands on the handlebar, a dashboard that works,
-- free look, and mirrors that show what is behind. All of it is only made on the rider's own screen.
-- The handlebar and the front wheel turn with the steering in the outside view as well.
--
-- Roblox has no reflections. Each mirror is a small ViewportFrame with copies of the biggest things behind the bike: the road,
-- buildings and the closest vehicles. The copies stand mirrored left to right, so that a car that comes up on the right also
-- shows on the right side of the glass, as in a real mirror.
local M = 1 / 0.28 -- studs per metre
local GROUND = CFrame.new(0, -1.7, 0) -- the ground, from the middle of the bike's root
local EYE = Vector3.new(0, 1.37, 0.3) * M -- a little further back than real eyes, so that dashboard and road fit in one view
local DOWN = math.rad(-12) -- how far the rider looks down
local LEAN = 0.45 -- the part of the bike's lean that the head follows
local LOOK = { left = math.rad(150), up = math.rad(50), down = math.rad(-65), mouse = 0.0035, touch = 0.006 } -- free look, radians per pixel
-- What the mirrors show. Every new picture in a mirror costs time, so they get few, and less of everything on a phone.
-- often: pictures per second, each mirror (least: when the game runs slowly); scan: parts looked at per frame; dots: across the glass
local PC = { things = 64, ground = 20, vehicles = 5, often = 12, least = 5, scan = 120, dots = 180 }
local PHONE = { things = 32, ground = 12, vehicles = 3, often = 8, least = 4, scan = 80, dots = 120 }
local FAR, REST = 240, 0.4 -- metres: up to here things show; seconds between the starts of two rounds of looking for them
-- Seconds: what the bike passes in this time is put in the mirrors beforehand, else it is missing just behind the bike. As long as
-- two rounds take, within these limits.
local LEAST_LEAD, MOST_LEAD = 1.2, 3
local SLOW, FAST = 1 / 45, 1 / 54 -- seconds per frame: above the first the mirrors slow down, below the second they catch up again
local GAUGES = 1 / 15 -- seconds between two updates of the dashboard
local MIRROR = { field = 34, out = 9, down = -3 } -- degrees: height of the picture, and how far the glass is turned out and down
local JACKET, CUFF = Color3.fromRGB(50, 54, 64), Color3.fromRGB(34, 36, 42)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Gauges = require(ReplicatedStorage:WaitForChild("Gauges"))
local Engines = require(ReplicatedStorage:WaitForChild("Engines"))
local Gearbox = require(ReplicatedStorage:WaitForChild("Gearbox"))
local Crash = require(ReplicatedStorage:WaitForChild("Crash"))
local RideFeel = require(ReplicatedStorage:WaitForChild("RideFeel"))
local player = Players.LocalPlayer
local RiderView = {}

local touch = UserInputService.TouchEnabled
local SHOWN = touch and PHONE or PC
local wanted, active = false, false -- wanted: chosen by the player; active: seen right now
local free, turned, tilted = false, 0, 0 -- free look, and where the head points: radians to the left and up
local now = { speed = 0, turn = 0, lean = 0, gas = 0, brake = 0, id = nil, revs = 0, gear = 1, manual = false }
local bars = { turn = 0, gas = 0, brake = 0 } -- a little behind `now`
local drawn = { turn = 0, gas = 0, brake = 0, clutch = 0 } -- as they are drawn: these follow `bars` in small steps, which saves most of the work
local STEP = { turn = 0.006, gas = 0.04, brake = 0.04 }
local mirrorsOn = true

-- Shapes ------------------------------------------------------------------------------------------
local function part(name, shape, size, color, parent)
	local p = Instance.new(shape == "Wedge" and "WedgePart" or "Part")
	p.Name, p.Size, p.Color = name, size, color
	if shape == "Cylinder" or shape == "Ball" then p.Shape = Enum.PartType[shape] end
	if shape == "Egg" then -- a ball that may be longer than it is wide
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.CastShadow = false, false, false, true, false
	p.Parent = parent
	return p
end
-- A frame at `at` whose X axis points along `along`
local function pointing(at, along)
	local x = along.Unit
	local z = x:Cross(math.abs(x.Y) > 0.95 and Vector3.new(0, 0, 1) or Vector3.new(0, 1, 0)).Unit
	return CFrame.fromMatrix(at, x, z:Cross(x), z)
end

-- What of the bike turns with the handlebar ------------------------------------------------------------
local TURNS = { "Handlebar", "Grip", "Brake lever", "Mirror", "Dial", "Dash", "[Ss]creen", "Pod", "pod", "Neck", "Fork", "Front fender", "Switch" }
local FRONT = { Wheel = true, Rim = true, Spoke = true, Hub = true, ["Brake disc"] = true, Tyre = true } -- there is one at the back as well
local steers -- names that VehicleModels marks itself, with Steer = true
local function turns(name, place)
	if name:find("^Fixed ") then return false end
	if not steers then
		steers = {}
		for _, model in pairs(require(ReplicatedStorage:WaitForChild("VehicleModels"))) do
			for _, d in ipairs(type(model) == "table" and model.Kind == "Motorbike" and model.Parts or {}) do
				if d.Steer then steers[d.Name] = true end
			end
		end
	end
	if FRONT[name] then return place.Position.Z < 0 end
	if steers[name] then return true end
	for _, pattern in ipairs(TURNS) do if string.find(name, pattern) then return true end end
	return false
end

-- The bike being ridden: its turning parts, and where the things are that the hands and the screens need
local bike
local function readBike(model)
	local looks = model:FindFirstChild("Looks")
	if not looks then return nil end
	-- "Fixed Dash screen", "Fixed Mirror glass": these sit on the fairing and not on the handlebar, so they stay when it turns.
	-- fixed: a store model whose handlebar is one piece with the rest, so that nothing of it turns
	local b = { model = model, looks = looks, fixed = looks:FindFirstChild("Fixed bars") ~= nil, grips = {}, levers = {}, glass = {} }
	local wheel, bar
	local moving = {}
	for _, p in ipairs(looks:GetChildren()) do
		local hold = p:FindFirstChild("Hold")
		if hold then
			-- From the ground between the wheels, when nothing turns. Kept on the weld itself: the bike is read again when the
			-- player gets back on, and by then the weld hangs on "Steering". A table in here may have lost it: Lua throws away
			-- a weak key as soon as no script holds that weld, also while the weld is still there.
			local place = hold:GetAttribute("Place") or GROUND:Inverse() * hold.C0
			hold:SetAttribute("Place", place)
			local side = place.Position.X < 0 and -1 or 1
			local name, still = p.Name:gsub("^Fixed ", "")
			if turns(p.Name, place) then table.insert(moving, hold) end
			if p.Name == "Wheel" and place.Position.Z < 0 then wheel = place.Position end
			if p.Name == "Handlebar" then bar = place.Position end
			local this = { place = place, size = p.Size, round = p:IsA("Part") and p.Shape == Enum.PartType.Cylinder, part = p, still = still > 0, corner = p:GetAttribute("Round") or 0 }
			if p.Name == "Grip" then b.grips[side] = this end
			if p.Name == "Brake lever" then b.levers[side] = this end
			if name == "Mirror glass" then b.glass[side] = this end
			if p.Name == "Dial" then b.dial = this end
			if name == "Dash screen" then b.dash = this end
			if p.Name == "Screen" then b.screen = this end
			if p.Name == "Dial needle" then b.needle = p end
		end
	end
	if not wheel or not bar or not b.grips[1] or not b.grips[-1] then return nil end -- still loading
	-- It turns round the line from the front wheel to the handlebar
	b.pivot = CFrame.new(bar) * CFrame.Angles(math.atan2(bar.Z - wheel.Z, bar.Y - wheel.Y), 0, 0)
	-- Everything that turns hangs on one unseen part. Each change of a weld makes Roblox put the whole bike together again,
	-- so that turning takes one change instead of one for every part.
	local steering = looks:FindFirstChild("Steering")
	if not steering then
		steering = part("Steering", "Block", Vector3.new(0.2, 0.2, 0.2), Color3.new(0, 0, 0), nil)
		steering.Transparency = 1
		local weld = Instance.new("Weld")
		weld.Name, weld.Part0, weld.Part1, weld.C0 = "Turn", model:FindFirstChild("Root"), steering, GROUND
		weld.Parent = steering
		steering.Parent = looks
	end
	b.turn = steering:FindFirstChild("Turn")
	for _, hold in ipairs(moving) do
		if hold.Part0 ~= steering then hold.Part0, hold.C0 = steering, hold:GetAttribute("Place") end
	end
	return b
end
local function turnBars(angle)
	if bike.fixed then angle = 0 end
	return bike.pivot * CFrame.Angles(0, angle, 0) * bike.pivot:Inverse()
end
local function turnBike()
	if bike.turn.Parent then bike.turn.C0 = GROUND * turnBars(drawn.turn) end
end
-- How far the lever on a side is pulled: with gears the left one is the clutch
local function pulled(side) return side < 0 and now.id and Gearbox.has(now.id) and drawn.clutch or drawn.brake end
-- A lever is pulled towards the grip round its inner end. only: just the one on that side
local function pullLevers(only)
	for side, lever in pairs(bike.levers) do
		local hold = lever.part:FindFirstChild("Hold")
		if hold and (not only or only == side) then
			local inner = CFrame.new(lever.place.Position - Vector3.new(side * lever.size.X / 2, 0, 0))
			hold.C0 = inner * CFrame.Angles(0, -side * 0.16 * pulled(side), 0) * inner:Inverse() * lever.place
		end
	end
end

-- Hands and arms -----------------------------------------------------------------------------------------
-- In metres, for the right hand, from the middle of the grip: x along the bar to the outside, y up, z back to the rider. Each
-- finger is a line of joints that goes from the knuckle over the bar and closes below it. The second line is the finger
-- stretched out over the brake lever.
local FINGERS = {
	{ x = 0.034, long = 0.90, thick = 0.0150 }, -- little finger, at the outer end
	{ x = 0.012, long = 1.00, thick = 0.0168 },
	{ x = -0.011, long = 1.05, thick = 0.0176, reach = 1 },
	{ x = -0.034, long = 0.98, thick = 0.0172, reach = 1 },
}
local CLOSED = { { 0.036, 0.004 }, { 0.020, -0.034 }, { -0.018, -0.033 }, { -0.029, -0.006 } } -- up, back: knuckle, two joints, tip
local REACHING = { { 0.036, 0.002 }, { 0.026, -0.040 }, { 0.006, -0.066 }, { -0.014, -0.064 } }
local THUMB = { { -0.042, 0.014, 0.056 }, { -0.058, -0.004, 0.034 }, { -0.054, -0.026, 0.016 }, { -0.040, -0.031, -0.006 } }
local WRIST = Vector3.new(0.004, 0.034, 0.100)
local ELBOW = Vector3.new(0.37, 1.0, 0.13) -- from the ground between the wheels
local function v3(t) return Vector3.new(t[1], t[2], t[3]) end

local skin = Color3.fromRGB(198, 142, 104)
local function darker(c, by) return Color3.new(c.R * by, c.G * by, c.B * by) end
-- One arm. add(part) is called for each of its parts. Returns a function that places them: put(part, frame), grip (its frame,
-- from the ground between the wheels), side, and how far the brake is pulled.
local function makeArm(folder, add)
	local shade, pink = darker(skin, 0.93), skin:Lerp(Color3.fromRGB(240, 205, 190), 0.5)
	local limbs, eggs = {}, {}
	-- The fingers of a very dark hand or glove are a little greyer, or nobody could see them move
	local finger = skin
	if skin.R * 0.3 + skin.G * 0.6 + skin.B * 0.1 < 0.2 then
		finger = skin:Lerp(Color3.fromRGB(128, 130, 136), 0.3)
		shade = darker(finger, 0.85)
	end
	-- A rounded piece from one joint to the next: a cylinder with a ball on its far end
	local function limb(name, thick, color, ball)
		local l = { thick = thick, rod = part(name, "Cylinder", Vector3.new(0.1, thick * M, thick * M), color, folder) }
		if ball then l.ball = part(name, "Ball", Vector3.new(1, 1, 1) * thick * M, color, folder) end
		add(l.rod)
		if l.ball then add(l.ball) end
		table.insert(limbs, l)
		return l
	end
	local function egg(name, x, y, z, color)
		local p = part(name, "Egg", Vector3.new(x, y, z) * M, color, folder)
		add(p)
		table.insert(eggs, p)
		return p
	end
	local fingers = {}
	for i, f in ipairs(FINGERS) do
		fingers[i] = { knuckle = egg("Knuckle", f.thick * 1.12, 0.017, 0.024, shade) }
		for k = 1, 3 do fingers[i][k] = limb("Finger", f.thick * (1.03 - 0.07 * k), finger, true) end
		fingers[i].bone = egg("Hand", f.thick * 1.1, 0.013, 0.074, skin)
		fingers[i].nail = egg("Nail", f.thick * 0.62, 0.005, 0.011, pink)
	end
	local thumb = { limb("Thumb", 0.0235, skin, true), limb("Thumb", 0.021, skin, true), limb("Thumb", 0.019, skin, true) }
	local palm = egg("Hand", 0.092, 0.036, 0.102, skin)
	local heel = egg("Hand", 0.070, 0.040, 0.066, skin)
	local base = egg("Hand", 0.040, 0.036, 0.066, skin) -- of the thumb
	local wrist = limb("Wrist", 0.050, skin, true)
	local wristWide = egg("Wrist", 0.060, 0.044, 0.060, skin)
	local cuff, cuffEdge = limb("Cuff", 0.079, CUFF), limb("Cuff", 0.083, CUFF)
	local sleeve = { limb("Sleeve", 0.084, JACKET, true), limb("Sleeve", 0.092, JACKET, true), limb("Sleeve", 0.102, JACKET, true) }
	local fold = { egg("Sleeve", 0.03, 0.094, 0.094, JACKET), egg("Sleeve", 0.03, 0.102, 0.102, JACKET) }

	return function(put, grip, side, brake, whole) -- whole: all four fingers pull, as on a clutch
		local function at(x, y, z) return grip * Vector3.new(x * side * M, y * M, z * M) end
		local function stretch(l, a, b)
			local way = b - a
			local long = math.max(way.Magnitude, 0.02)
			if math.abs(long - (l.long or 0)) > 0.01 * long then -- a new size costs far more than a new place
				l.long = long
				l.rod.Size = Vector3.new(long, l.thick * M, l.thick * M)
			end
			put(l.rod, pointing((a + b) / 2, way))
			if l.ball then put(l.ball, CFrame.new(b)) end
		end
		for i, f in ipairs(FINGERS) do
			local mine, joints = fingers[i], {}
			for k = 1, 4 do
				local c, r = CLOSED[k], REACHING[k]
				local t = f.reach and 0.35 + 0.65 * brake or whole and brake or 0 -- two fingers always rest near the lever
				local y, z = c[1] + (r[1] - c[1]) * t, c[2] + (r[2] - c[2]) * t
				if (f.reach or whole) and k > 2 then z = z + (whole and 0.022 or 0.012) * brake end -- the lever comes with them
				joints[k] = at(f.x, y, z * f.long)
			end
			for k = 1, 3 do stretch(mine[k], joints[k], joints[k + 1]) end
			put(mine.knuckle, grip * CFrame.new(f.x * side * M, 0.0385 * M, 0.006 * M))
			local from, to = at(f.x * 0.72, 0.036, 0.074), at(f.x, 0.0375, 0.010) -- the back of the hand, over the bone
			put(mine.bone, CFrame.lookAt((from + to) / 2, to))
			local tip = joints[4] - joints[3]
			put(mine.nail, CFrame.lookAt(joints[4] - tip * 0.1, joints[4] + tip) * CFrame.new(0, -f.thick * 0.42 * M, 0))
		end
		for k = 1, 3 do stretch(thumb[k], at(table.unpack(THUMB[k])), at(table.unpack(THUMB[k + 1]))) end
		put(palm, grip * CFrame.new(0, 0.0245 * M, 0.044 * M) * CFrame.Angles(math.rad(-4), 0, 0))
		put(heel, grip * CFrame.new(0.002 * side * M, 0.023 * M, 0.078 * M))
		put(base, grip * CFrame.new(-0.034 * side * M, 0.012 * M, 0.050 * M) * CFrame.Angles(0, side * 0.3, 0))
		-- From the wrist to the elbow, which stays with the body
		local hand = at(WRIST.X, WRIST.Y, WRIST.Z)
		local elbow = Vector3.new(ELBOW.X * side, ELBOW.Y, ELBOW.Z) * M
		local way = elbow - hand
		local function along(t) return hand + way * t end
		stretch(wrist, at(0.002, 0.026, 0.072), along(0.12))
		put(wristWide, pointing(along(0.0), way) * CFrame.Angles(0, math.rad(90), 0))
		stretch(cuffEdge, along(0.115), along(0.15))
		stretch(cuff, along(0.12), along(0.24))
		stretch(sleeve[1], along(0.23), along(0.5))
		stretch(sleeve[2], along(0.5), along(0.8))
		stretch(sleeve[3], along(0.8), along(1.25))
		put(fold[1], pointing(along(0.40), way) * CFrame.Angles(0, 0.2, 0))
		put(fold[2], pointing(along(0.68), way) * CFrame.Angles(0, -0.25, 0.1))
	end
end

-- Screens on the bike ------------------------------------------------------------------------------------
-- The side of a flat part that faces the rider: its frame (looking at the rider), width and height in studs
local function faceOf(this, tilt)
	local cf, size = this.place, this.size
	local axes = { { cf.RightVector, size.X }, { cf.UpVector, size.Y }, { cf.LookVector, size.Z } }
	local thin = 1
	if not this.round then
		for i = 2, 3 do if axes[i][2] < axes[thin][2] then thin = i end end
	end
	local out = table.remove(axes, thin)
	local normal = out[1]
	if normal:Dot(EYE - cf.Position) < 0 then normal = -normal end
	local up, high, wide
	if this.round then
		up = Vector3.new(0, 1, -0.2)
		up = (up - normal * up:Dot(normal)).Unit
		high, wide = size.Y, size.Y
	else
		local best = math.abs(axes[1][1].X) < math.abs(axes[2][1].X) and 1 or 2 -- the one that goes up, not across
		up, high, wide = axes[best][1], axes[best][2], axes[3 - best][2]
		if up:Dot(Vector3.new(0, 1, -0.2)) < 0 then up = -up end
	end
	local back = -normal
	return CFrame.fromMatrix(cf.Position + normal * (out[2] / 2 - 0.013), up:Cross(back), up, back), wide, high
end
-- A thin clear part in the surface, whose front, with the screen on it, stands 0.012 studs before it
local function screenOn(folder, name, this, pixels)
	local frame, wide, high = faceOf(this)
	local p = part(name, "Block", Vector3.new(wide, high, 0.05), Color3.new(0, 0, 0), folder)
	p.Transparency = 1
	-- Pictures in a ViewportFrame only show when the gui is kept with the player's other guis, not in the world
	local gui = Instance.new("SurfaceGui")
	gui.Name, gui.Adornee, gui.Face, gui.ResetOnSpawn = "Rider " .. name, p, Enum.NormalId.Front, false
	gui.SizingMode, gui.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(pixels, math.floor(pixels * high / wide + 0.5))
	gui.LightInfluence, gui.MaxDistance, gui.ZIndexBehavior = 0, 30, Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	return { part = p, gui = gui, place = frame, still = this.still, wide = pixels, high = gui.CanvasSize.Y,
		corner = this.round and pixels / 2 or this.corner * math.min(pixels, gui.CanvasSize.Y) } -- the radius of its corners
end
local function box(parent, x, y, w, h, color, round)
	local f = Instance.new("Frame")
	f.AnchorPoint, f.Position, f.Size = Vector2.new(0.5, 0.5), UDim2.new(0, x, 0, y), UDim2.new(0, w, 0, h)
	f.BackgroundColor3, f.BorderSizePixel = color, 0
	if round then Hud.round(f, round) end
	f.Parent = parent
	return f
end
local function words(parent, x, y, w, h, text, size, color)
	local l = Instance.new("TextLabel")
	l.AnchorPoint, l.Position, l.Size = Vector2.new(0.5, 0.5), UDim2.new(0, x, 0, y), UDim2.new(0, w, 0, h)
	l.BackgroundTransparency, l.Font, l.TextSize, l.TextColor3, l.Text = 1, Enum.Font.GothamBold, size, color, text
	l.Parent = parent
	return l
end
-- Changes the text only when it is a new one, because every change draws the whole screen again
local function write(label, text) if label.Text ~= text then label.Text = text end end
local GREEN, UNLIT = Color3.fromRGB(70, 235, 110), Color3.fromRGB(58, 62, 66)
-- Two arrows that blink with the turn signals. Returns a function to call with the side that is lit now.
local function arrows(parent, xl, xr, y, size)
	local l, r = words(parent, xl, y, size * 1.5, size * 1.5, "◀", size, UNLIT), words(parent, xr, y, size * 1.5, size * 1.5, "▶", size, UNLIT)
	local was
	return function(side)
		if side == was then return end
		was, l.TextColor3, r.TextColor3 = side, side < 0 and GREEN or UNLIT, side > 0 and GREEN or UNLIT
	end
end
local function fuel(parent, x, y, w, h, on, off)
	for i = 1, 6 do box(parent, x - w / 2 + (i - 0.5) * w / 6, y, w / 6 - 4, h, i <= 4 and on or off, 2) end
end

-- A round clock with a needle, as on the Scoopy: 0 to 140 km/h over 240 degrees
local MOST, FROM, SWEEP = 140, -120, 240
local function makeDial(screen)
	local gui, c, r = screen.gui, screen.wide / 2, screen.wide / 2
	local ink, red = Color3.fromRGB(30, 28, 28), Color3.fromRGB(205, 30, 32)
	box(gui, c, c, 2 * r, 2 * r, Color3.fromRGB(26, 26, 28), r)
	box(gui, c, c, 1.9 * r, 1.9 * r, Color3.fromRGB(238, 233, 222), r)
	for kmh = 0, MOST, 10 do
		local a = math.rad(FROM + SWEEP * kmh / MOST)
		local long = kmh % 20 == 0
		local tick = box(gui, c + math.sin(a) * r * 0.86, c - math.cos(a) * r * 0.86, long and 7 or 4, long and r * 0.15 or r * 0.09, kmh >= 100 and red or ink)
		tick.Rotation = math.deg(a)
		if long then words(gui, c + math.sin(a) * r * 0.635, c - math.cos(a) * r * 0.635, r * 0.5, r * 0.3, tostring(kmh), r * 0.2, kmh >= 100 and red or ink) end
	end
	words(gui, c, c + r * 0.36, r, r * 0.2, "km/h", r * 0.15, ink)
	local lit = arrows(gui, c - r * 0.26, c + r * 0.26, c + r * 0.66, r * 0.24)
	local hand = Instance.new("Frame") -- as large as the clock, so that it turns round the middle
	hand.Size, hand.BackgroundTransparency = UDim2.new(1, 0, 1, 0), 1
	box(hand, c, c - r * 0.33, 9, r * 0.92, red, 4)
	hand.Parent = gui
	box(gui, c, c, r * 0.2, r * 0.2, ink, r * 0.1)
	local at
	return function(kmh, side)
		local angle = math.floor((FROM + SWEEP * math.clamp(kmh, 0, MOST) / MOST) * 4 + 0.5) / 4
		if angle ~= at then at, hand.Rotation = angle, angle end
		lit(side)
	end
end
-- The small screen below it, with distance and fuel
local function makeOdometer(screen)
	local gui, w, h = screen.gui, screen.wide, screen.high
	local ink, faint = Color3.fromRGB(28, 34, 26), Color3.fromRGB(140, 152, 132)
	box(gui, w / 2, h / 2, w, h, Color3.fromRGB(170, 184, 158), 8)
	local far = words(gui, w * 0.31, h / 2, w * 0.6, h, "", h * 0.42, ink)
	fuel(gui, w * 0.79, h / 2, w * 0.32, h * 0.45, ink, faint)
	return function(_, _, metres) write(far, string.format("%.1f km", metres / 1000)) end
end
-- A screen with everything in digits, as on the Vario. All of it stays clear of the corners, which may be round
local function makeDigital(screen)
	local gui, w, h = screen.gui, screen.wide, screen.high
	local tall = math.min(h, w * 0.5) -- what the letters go by: on a squarer screen they would not fit next to each other
	local light, faint = Color3.fromRGB(226, 240, 255), Color3.fromRGB(52, 66, 84)
	box(gui, w / 2, h / 2, w, h, Color3.fromRGB(14, 20, 30), math.max(screen.corner, 10))
	local fast = words(gui, w * 0.36, h * 0.54, w * 0.56, h * 0.7, "0", tall * 0.54, light)
	local lit = arrows(gui, w * 0.25, w * 0.75, h * 0.15, h * 0.2)
	local clock = words(gui, w * 0.5, h * 0.15, w * 0.3, h * 0.24, "", tall * 0.17, light)
	words(gui, w * 0.76, h * 0.4, w * 0.24, h * 0.22, "km/h", tall * 0.17, light)
	local far = words(gui, w * 0.76, h * 0.6, w * 0.34, h * 0.22, "", tall * 0.16, light) -- the gear, or the trip without gears
	fuel(gui, w * 0.74, h * 0.79, w * 0.26, h * 0.11, light, faint)
	return function(kmh, side, metres)
		write(fast, tostring(math.floor(kmh + 0.5)))
		lit(side)
		write(clock, os.date("%H:%M"))
		if now.id and Gearbox.has(now.id) then
			write(far, "GEAR " .. Gearbox.letter(now.id, now.speed / M * 3.6, now.gear, now.manual))
		else
			write(far, string.format("%.1f km", metres / 1000))
		end
	end
end
-- The round meter of the XSR 155: the revs along the edge, the speed in the middle, and the gear below it
local function makeMeter(screen)
	local gui, c, r = screen.gui, screen.wide / 2, screen.wide / 2
	local light, faint = Color3.fromRGB(236, 242, 250), Color3.fromRGB(150, 160, 174)
	box(gui, c, c, 2 * r, 2 * r, Color3.fromRGB(8, 10, 14), r)
	local set, red = Gauges.ring(gui, c, r * 0.87, 41, r * 0.17, r * 0.045)
	local fast = words(gui, c, c - r * 0.14, r * 1.5, r * 0.7, "0", r * 0.72, light)
	words(gui, c, c + r * 0.27, r, r * 0.2, "km/h", r * 0.17, faint)
	local gear = words(gui, c, c + r * 0.57, r * 0.5, r * 0.4, "N", r * 0.38, light)
	local mode = words(gui, c, c + r * 0.84, r, r * 0.16, "AUTO", r * 0.14, faint)
	local lit = arrows(gui, c - r * 0.45, c + r * 0.45, c + r * 0.5, r * 0.24)
	local of, most
	return function(kmh, side)
		if now.id and now.id ~= of then
			local hot
			of = now.id
			most, hot = Engines.dial(of)
			red(hot and hot / most)
		end
		set(now.revs / 1000 / (most or 12))
		write(fast, tostring(math.floor(kmh + 0.5)))
		write(gear, Gearbox.letter(of, now.speed / M * 3.6, now.gear, now.manual))
		write(mode, now.manual and "MANUAL" or "AUTO")
		lit(side)
	end
end

-- Mirrors ---------------------------------------------------------------------------------------------------
-- Mirrored left to right. Blocks, wedges, balls and cylinders keep their shape that way.
local function flip(cf)
	local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	return CFrame.new(-x, y, z, a, -b, -c, -d, e, f, -g, h, i)
end
local function copyOf(p, parent)
	local c = p:IsA("WedgePart") and Instance.new("WedgePart") or Instance.new("Part")
	if p:IsA("Part") then c.Shape = p.Shape end
	c.Anchored, c.CastShadow = true, false
	c.Size, c.Color, c.Material, c.Transparency = p.Size, p.Color, Enum.Material.SmoothPlastic, p.Transparency
	c.CFrame = flip(p.CFrame)
	c.Parent = parent
	return c
end
local function makeMirror(folder, this, side)
	local screen = screenOn(folder, side < 0 and "left mirror" or "right mirror", this, SHOWN.dots)
	local view = Instance.new("ViewportFrame")
	view.Size, view.BorderSizePixel = UDim2.new(1, 0, 1, 0), 0
	view.BackgroundColor3, view.Ambient, view.LightColor = Color3.fromRGB(176, 204, 230), Color3.fromRGB(150, 152, 158), Color3.fromRGB(255, 250, 240)
	view.LightDirection = Vector3.new(0.4, -1, 0.3)
	if screen.corner > 0 then Hud.round(view, screen.corner) end -- the picture fills the glass to its edges
	local camera = Instance.new("Camera")
	camera.FieldOfView = MIRROR.field
	camera.Parent = view
	view.CurrentCamera = camera
	view.Visible = mirrorsOn
	view.Parent = screen.gui
	local half = math.tan(math.rad(MIRROR.field / 2)) * screen.wide / screen.high -- of its width, per metre away
	-- Looks back from the glass: a frame from the ground between the wheels
	-- A glass that stands askew does not turn the road with it: the camera rolls back by as much
	local up = screen.place.UpVector
	local eye = CFrame.new(screen.place.Position) * CFrame.Angles(0, math.pi - side * math.rad(-MIRROR.out), 0) * CFrame.Angles(math.rad(MIRROR.down), 0, 0) * CFrame.Angles(0, 0, math.atan2(-up.X, up.Y))
	return { screen = screen, view = view, camera = camera, half = half, eye = eye, things = {}, vehicles = {}, since = 1 }
end

-- Goes through what is drawn round the player, some parts per frame, and picks what shows largest in each mirror
local STILL = { "Roads", "Side streets", "Rail roads", "Sidewalks", "Buildings", "Rail buildings", "Landmarks", "Overhead", "Markings",
	"Bus stops", "Busway stations", "Flavor Bliss", "Toll gates", "Track", "Rail water", "Far land" }
local MOVING = { "Buses", "Trains" }
local scan, scannedAt = nil, -10
local lead = LEAST_LEAD
-- Most of the map's own parts are far away. Those round `from` are kept, so that a round only has to go through them. The next
-- list is made in the meantime, some parts per frame.
local kept, gather -- { from, parts }, { from, parts, lists, list, at }
local KEEP = 160 * M -- kept from this much further than the mirrors show; looked up again after half of it
local function gatherSome(from)
	if kept and (kept.from - from).Magnitude > KEEP then kept, gather = nil, nil end -- put somewhere else
	if not gather then
		if kept and (kept.from - from).Magnitude < KEEP / 2 then return end
		gather = { from = from, parts = {}, lists = {}, list = 1, at = 1 }
		for _, name in ipairs(STILL) do
			local folder = workspace:FindFirstChild(name)
			if folder then table.insert(gather.lists, folder:GetChildren()) end
		end
		for _, folder in ipairs(workspace:GetChildren()) do
			if string.find(folder.Name, "^Station ") then table.insert(gather.lists, folder:GetChildren()) end
		end
	end
	local left = kept and SHOWN.scan / 2 or SHOWN.scan * 6 -- the first list is wanted soon
	while left > 0 do
		local list = gather.lists[gather.list]
		if not list then
			kept, gather = gather, nil
			return
		end
		local p = list[gather.at]
		if p then
			if p:IsA("BasePart") and (p.Position - gather.from).Magnitude - p.Size.Magnitude / 2 < FAR * M + KEEP then table.insert(gather.parts, p) end
			gather.at, left = gather.at + 1, left - 1
		else
			gather.list, gather.at = gather.list + 1, 1
		end
	end
end
local function newScan(own, from)
	local s = { from = from, lists = { { parts = kept.parts } }, list = 1, at = 1, found = { {}, {} }, ground = { {}, {} } }
	local function add(folder, list)
		list.parts = folder:GetChildren()
		table.insert(s.lists, list)
	end
	local scenery = workspace:FindFirstChild("Scenery")
	if scenery then add(scenery, {}) end -- these change all the time
	for _, name in ipairs(MOVING) do
		local folder = workspace:FindFirstChild(name)
		if folder then add(folder, { moving = true }) end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		local model = workspace:FindFirstChild(other.Name .. "_Motor")
		local looks = model and model ~= own and model:FindFirstChild("Looks")
		if looks then add(looks, { moving = true, small = true }) end
	end
	return s
end
-- Whether something can show in a mirror that is at `now`
local function shows(now, half, position, radius)
	local at = now:PointToObjectSpace(position)
	local deep = -at.Z
	return deep + radius >= 2 and deep - radius <= FAR * M and math.abs(at.X) - radius <= math.max(deep + radius, 0) * half + 1
end
local function look(mirrors, list, part_, ground)
	if not part_:IsA("BasePart") then return end
	local position, size = part_.Position, part_.Size
	local radius = size.Magnitude / 2
	-- Most parts end here: too small, or too far away
	local away = (position - scan.from).Magnitude - radius
	if radius < (list.small and 0.9 or 2.5) or away > FAR * M or part_.Transparency > 0.6 then return end
	if radius < away * 0.03 then return end -- would only be a dot
	local wide -- how large it is, seen from its largest side, for how near its closest point is
	for i, mirror in ipairs(mirrors) do
		local seen = false
		for _, now in ipairs(mirror.soon) do seen = seen or shows(now, mirror.half, position, radius) end
		if seen then
			if not wide then
				local at = part_.CFrame:PointToObjectSpace(scan.from)
				local near = Vector3.new(math.max(math.abs(at.X) - size.X / 2, 0), math.max(math.abs(at.Y) - size.Y / 2, 0), math.max(math.abs(at.Z) - size.Z / 2, 0)).Magnitude
				local face = size.X * size.Y * size.Z / math.max(math.min(size.X, size.Y, size.Z), 0.01)
				wide = math.sqrt(face) / math.max(near, 6)
				local cf = part_.CFrame
				local tall = math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z
				if tall < 2.5 then wide = wide * math.sqrt(math.min(8 / math.max(near, 8), 1)) end -- flat on the ground: only a line further off
			end
			table.insert(ground and scan.ground[i] or scan.found[i], { part = part_, large = list.moving and wide * 8 or wide, moving = list.moving })
		end
	end
end
local groundParams
local function groundBehind(mirrors)
	local ground = workspace:FindFirstChild("Ground")
	if not ground then return end
	if not groundParams then
		groundParams = OverlapParams.new()
		groundParams.FilterType = Enum.RaycastFilterType.Include
		groundParams.FilterDescendantsInstances = { ground }
		groundParams.MaxParts = 120
	end
	-- a box from where the mirrors will be, back
	local soon, reach = mirrors[1].soon[#mirrors[1].soon], 70 * M
	for _, p in ipairs(workspace:GetPartBoundsInBox(soon * CFrame.new(0, 0, -reach / 2), Vector3.new(50 * M, 40, reach), groundParams)) do
		look(mirrors, { small = true }, p, true)
	end
end
-- Puts what the last round found in the mirror. Only together with a new picture, as every change makes Roblox draw it again.
local function showThings(mirror)
	if not mirror.found then return end
	local keep = {}
	local function choose(found, most)
		table.sort(found, function(a, b) return a.large > b.large end)
		for i = 1, math.min(#found, most) do keep[found[i].part] = found[i] end
	end
	choose(mirror.found, SHOWN.things)
	choose(mirror.ground, SHOWN.ground)
	if mirror.ground[1] then mirror.land = mirror.ground[1].part.Color end
	mirror.found, mirror.ground = nil, nil
	for p, t in pairs(mirror.things) do
		if not keep[p] then
			t.copy:Destroy()
			mirror.things[p] = nil
		end
	end
	for p, f in pairs(keep) do
		local t = mirror.things[p]
		if t and not f.moving and (t.color ~= p.Color or t.size ~= p.Size) then -- the scenery uses its parts again for something else
			t.copy:Destroy()
			t = nil
		end
		if not t then
			mirror.things[p] = { copy = copyOf(p, mirror.view), moving = f.moving, color = p.Color, size = p.Size, at = p.CFrame }
		elseif not f.moving and t.at ~= p.CFrame then
			t.at, t.copy.CFrame = p.CFrame, flip(p.CFrame)
		end
	end
end
-- pace: the way the bike goes in one second
local function scanSome(mirrors, own, pace)
	gatherSome(mirrors[1].now.Position)
	if not kept then return end
	if not scan then
		if os.clock() - scannedAt < REST then return end
		scannedAt = os.clock()
		local ahead = pace * lead
		for _, mirror in ipairs(mirrors) do mirror.soon = { mirror.now, mirror.now + ahead / 2, mirror.now + ahead } end
		scan = newScan(own, mirrors[1].now.Position + ahead / 2)
		groundBehind(mirrors)
	end
	local left = SHOWN.scan
	while left > 0 do
		local list = scan.lists[scan.list]
		if not list then
			local done = scan
			scan = nil
			lead = math.clamp((os.clock() - scannedAt) * 2 + 0.5, LEAST_LEAD, MOST_LEAD)
			for i, mirror in ipairs(mirrors) do mirror.found, mirror.ground = done.found[i], done.ground[i] end
			return
		end
		local p = list.parts[scan.at]
		if p then
			if p.Parent then look(mirrors, list, p) end
			scan.at, left = scan.at + 1, left - 1
		else
			scan.list, scan.at = scan.list + 1, 1
		end
	end
end

local function showVehicles(mirror)
	local close = {}
	for _, v in ipairs(Crash.vehicles()) do
		if v.shown and v.big then
			local at = Vector3.new(v.x, v.y or mirror.now.Position.Y, v.z)
			if shows(mirror.now, mirror.half, at, 2 * M) then table.insert(close, { v = v, away = (at - mirror.now.Position).Magnitude }) end
		end
	end
	table.sort(close, function(a, b) return a.away < b.away end)
	local keep, built = {}, 0
	for i = 1, math.min(#close, SHOWN.vehicles) do
		local v = close[i].v
		local c = mirror.vehicles[v]
		if c and c.of ~= v.big and built < 1 then -- its parts were made again
			c.folder:Destroy()
			c = nil
		end
		if not c and built < 1 then
			built = built + 1
			c = { of = v.big, folder = Instance.new("Folder"), pairs = {} }
			for _, p in ipairs(v.big) do table.insert(c.pairs, { p, copyOf(p, c.folder) }) end
			c.folder.Parent = mirror.view
		end
		mirror.vehicles[v] = c
		if c then
			keep[v] = true
			for _, pair in ipairs(c.pairs) do pair[2].CFrame = flip(pair[1].CFrame) end
		end
	end
	for v, c in pairs(mirror.vehicles) do
		if not keep[v] then
			c.folder:Destroy()
			mirror.vehicles[v] = nil
		end
	end
end
-- Below everything lies one large plate in the colour of the land, so that no gap shows the sky. It stays under the lowest
-- point of the road just ridden, or it would hide that road on a slope.
local trail = {} -- places of the ground under the bike, the newest last
local function follow(at)
	local last = trail[#trail]
	if last and (at - last).Magnitude < 25 then return end
	if last and (at - last).Magnitude > 200 then trail = {} end -- put somewhere else
	table.insert(trail, at)
	if #trail > 14 then table.remove(trail, 1) end
end
local function layFloor(mirror)
	if not mirror.floor then
		mirror.floor = part("Floor", "Block", Vector3.new(1600, 1, 1600), Color3.fromRGB(150, 145, 130), nil)
		mirror.floor.Anchored = true
		mirror.floor.Parent = mirror.view
	end
	local low = math.huge
	for _, at in ipairs(trail) do low = math.min(low, at.Y) end
	local at = mirror.now.Position
	mirror.floor.CFrame = flip(CFrame.new(at.X, low - 1.8, at.Z))
	if mirror.land then mirror.floor.Color = mirror.land end
end
local function moveMirror(mirror)
	showThings(mirror)
	layFloor(mirror)
	mirror.camera.CFrame = flip(mirror.now)
	for p, t in pairs(mirror.things) do
		if t.moving then t.copy.CFrame = flip(p.CFrame) end
	end
	showVehicles(mirror)
end

-- Everything that is only there in the rider's view -------------------------------------------------------------
-- parts, at, frames: every part, where it is from the ground between the wheels, and where that is in the world
local own -- { folder, root, arms, screens, gauges, mirrors, guis, parts, at, frames, index }
local function strip()
	if not own then return end
	own.folder:Destroy()
	for _, gui in ipairs(own.guis) do gui:Destroy() end
	if bike and bike.needle then bike.needle.LocalTransparencyModifier = 0 end
	own, scan = nil, nil
end
local function skinOf()
	local character = player.Character
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	return hand and hand.Color or skin
end
local function dress(root)
	strip()
	skin = skinOf()
	local folder = Instance.new("Folder")
	folder.Name = "Rider view"
	own = { folder = folder, guis = {}, gauges = {}, mirrors = {}, screens = {}, root = root, parts = {}, at = {}, frames = {}, index = {} }
	local function add(p) -- not welded to the bike: moving them all in one go is cheaper than changing a hundred welds
		p.Anchored = true
		table.insert(own.parts, p)
		own.index[p] = #own.parts
	end
	own.arms = { [1] = makeArm(folder, add), [-1] = makeArm(folder, add) }
	local function screen(s)
		add(s.part)
		table.insert(own.guis, s.gui)
		table.insert(own.screens, s)
		return s
	end
	if bike.dial then
		table.insert(own.gauges, makeDial(screen(screenOn(folder, "speedometer", bike.dial, 400))))
		if bike.needle then bike.needle.LocalTransparencyModifier = 1 end
		if bike.screen then table.insert(own.gauges, makeOdometer(screen(screenOn(folder, "odometer", bike.screen, 300)))) end
	elseif bike.dash then
		local round = bike.dash.round
		table.insert(own.gauges, (round and makeMeter or makeDigital)(screen(screenOn(folder, "speedometer", bike.dash, round and 400 or 460))))
	end
	for _, side in ipairs({ -1, 1 }) do
		if bike.glass[side] then
			local mirror = makeMirror(folder, bike.glass[side], side)
			screen(mirror.screen)
			table.insert(own.mirrors, mirror)
		end
	end
	folder.Parent = bike.model
end
-- Where they are on the bike. Only needed when the hands or the handlebar move; only: just the hand on that side did
local function placeOwn(only)
	local function put(p, frame) own.at[own.index[p]] = frame end
	local turn = turnBars(drawn.turn)
	if not only then
		for _, s in ipairs(own.screens) do put(s.part, s.still and s.place or turn * s.place) end
	end
	for side, arm in pairs(own.arms) do
		if not only or only == side then
			local at = bike.grips[side].place
			local along = at.RightVector.X < 0 and -at.RightVector or at.RightVector -- some bars sweep back
			local grip = turn * CFrame.new(at.Position) * CFrame.Angles(0, math.atan2(-along.Z, along.X), 0)
			-- The right hand rolls back with the gas
			if side > 0 then grip = grip * CFrame.Angles(math.rad(26) * drawn.gas, 0, 0) end
			arm(put, grip, side, pulled(side), side < 0 and now.id and Gearbox.has(now.id))
		end
	end
end
-- Every frame: along with the bike. body: the ground between the wheels
local function moveOwn(body)
	local frames = own.frames
	for i, at in ipairs(own.at) do frames[i] = body * at end
	workspace:BulkMoveTo(own.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- The own body is out of the way in this view: the arms above take its place
local function hideBody(hidden)
	for _, p in ipairs(player.Character and player.Character:GetDescendants() or {}) do
		if p:IsA("BasePart") or p:IsA("Decal") then p.LocalTransparencyModifier = hidden and 1 or 0 end
	end
end

-- Camera and free look ---------------------------------------------------------------------------------------------
local lookItem, mirrorItem, lookButton, viewButton, hint
local hintUntil, hiddenAt = 0, 0
local function freeLook(on)
	free = on
	if not on then UserInputService.MouseBehavior = Enum.MouseBehavior.Default end
	if lookItem then lookItem.set((on and "Look ahead" or "Look around") .. Hud.key("Look"), active) end
	if lookButton then lookButton.BackgroundColor3 = on and Color3.fromRGB(40, 110, 190) or Color3.fromRGB(60, 66, 76) end
end
-- The line in the menu, there while the view is on
local function listMirrors() mirrorItem.set("Mirrors: " .. (mirrorsOn and "on" or "off"), active) end
local function enter()
	active = true
	listMirrors()
	turned, tilted = 0, 0
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	freeLook(false)
	hintUntil, hiddenAt = os.clock() + 7, -10
	hint.show(touch and "View: outside again\nLook: drag to look around" or "V: outside again\nC: look around with the mouse", { below = true })
end
local function leave(root)
	active = false
	listMirrors()
	freeLook(false)
	strip()
	hideBody(false)
	hint.show(nil)
	local camera = workspace.CurrentCamera
	-- Roblox's own camera goes on from the direction it finds: behind the bike
	if root and root.Parent then
		local ahead = root.CFrame.LookVector
		camera.CFrame = CFrame.lookAt(root.Position - Vector3.new(ahead.X, -0.35, ahead.Z) * 14, root.Position + Vector3.new(0, 2, 0))
	end
	camera.CameraType = Enum.CameraType.Custom
end
local function turnHead(dx, dy, by)
	turned = math.clamp(turned - dx * by, -LOOK.left, LOOK.left)
	tilted = math.clamp(tilted - dy * by, LOOK.down - DOWN, LOOK.up - DOWN)
end

local metres, lit, litSince = 0, 0, 0
local gaugedAt = -10
local often, usual = SHOWN.often, 1 / 60 -- pictures per second for each mirror now, and seconds per frame lately
-- riding(): the root of the motorbike the player rides, or nil. covered(): whether a card or a menu needs the mouse.
function RiderView.start(riding, covered)
	hint = Hud.status("Rider's view", 10, 210)
	lookItem = Hud.item(6, "Look around", function() if active then freeLook(not free) end end)
	lookItem.set("Look around", false)
	mirrorItem = Hud.item(6, "Mirrors: on", function()
		mirrorsOn, scan = not mirrorsOn, nil
		listMirrors()
		for _, mirror in ipairs(own and own.mirrors or {}) do mirror.view.Visible = mirrorsOn end
	end)
	listMirrors()
	if touch then
		local gui = Hud.gui("RiderView")
		local function button(text, action)
			local b = Hud.text("TextButton", gui, UDim2.new(0, 56, 0, 40), 13)
			b.AnchorPoint, b.Text, b.Visible, b.BackgroundColor3 = Vector2.new(1, 1), text, false, Color3.fromRGB(60, 66, 76)
			b.Activated:Connect(action)
			return b
		end
		viewButton = button("View", RiderView.toggle)
		lookButton = button("Look", function() if active then freeLook(not free) end end)
		-- Above the horn and the turn signals
		Hud.onScreen(function()
			local small = Hud.small()
			local wide = small and 56 or 80
			viewButton.Size, lookButton.Size = UDim2.new(0, wide, 0, 40), UDim2.new(0, wide, 0, 40)
			viewButton.Position = UDim2.new(1, small and -107 or -186, 1, small and -90 or -198)
			lookButton.Position = UDim2.new(1, small and -171 or -274, 1, small and -90 or -198)
		end)
	end
	UserInputService.InputBegan:Connect(function(input, typing)
		if not typing and Keys.is(input, "Look") and active then freeLook(not free) end
	end)
	-- On a touch screen a finger on the right half turns the head. The left half has Roblox's stick.
	local finger, last
	UserInputService.InputBegan:Connect(function(input, taken)
		if not taken and active and free and input.UserInputType == Enum.UserInputType.Touch and input.Position.X > Hud.size() * 0.45 then finger, last = input, input.Position end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input ~= finger then return end
		if active and free then turnHead(input.Position.X - last.X, input.Position.Y - last.Y, LOOK.touch) end
		last = input.Position
	end)
	UserInputService.InputEnded:Connect(function(input) if input == finger then finger = nil end end)

	local triedAt = -10
	RunService.PreRender:Connect(function(dt)
		local root = riding()
		if viewButton then viewButton.Visible, lookButton.Visible = root ~= nil, active end
		if not root then
			if active then leave(nil) end
			if bike then bike = nil end
			return
		end
		-- The bike, also when it was painted or changed meanwhile
		local looks = root.Parent:FindFirstChild("Looks")
		if bike and bike.looks ~= looks then
			strip()
			bike = nil
		end
		if not bike and looks and os.clock() - triedAt > 0.3 then
			triedAt = os.clock()
			bike = readBike(root.Parent)
			if bike then
				turnBike()
				pullLevers()
			end
		end
		local ease = math.min(dt * 12, 1)
		local changed = {}
		for name, step in pairs(STEP) do
			bars[name] = bars[name] + (now[name] - bars[name]) * ease
			if math.abs(bars[name] - now[name]) < step / 8 then bars[name] = now[name] end
			-- in steps, and to the exact place when it comes to rest
			local off = math.abs(bars[name] - drawn[name])
			if off >= step or off > 0 and bars[name] == now[name] then drawn[name], changed[name] = bars[name], true end
		end
		local steered = changed.turn or changed.brake
		-- The clutch is quick: drawn as it is, without easing
		local clutch = math.abs(RideFeel.clutch - drawn.clutch) > 0.08 or RideFeel.clutch == 0 and drawn.clutch ~= 0
		if clutch then
			drawn.clutch = RideFeel.clutch
			if bike and not changed.brake then pullLevers(-1) end
		end
		if bike and changed.turn then turnBike() end
		if bike and changed.brake then pullLevers() end
		metres = metres + math.abs(now.speed) / M * dt

		if wanted ~= active then
			if wanted then enter() else leave(root) end
		end
		if not active then return end
		if bike and (not own or own.root ~= root) then
			dress(root)
			steered = true
		end
		if own and steered then
			placeOwn()
		elseif own then
			if changed.gas then placeOwn(1) end
			if clutch then placeOwn(-1) end
		end
		if os.clock() - hiddenAt > 1 then -- again and again, as clothes may load late
			hiddenAt = os.clock()
			hideBody(true)
		end

		-- The head
		local open = covered()
		if free then
			if not touch then
				UserInputService.MouseBehavior = open and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
				if not open then
					local d = UserInputService:GetMouseDelta()
					turnHead(d.X, d.Y, LOOK.mouse)
				end
			end
		else
			local back = math.max(1 - 9 * dt, 0)
			turned, tilted = turned * back, tilted * back
		end
		local camera = workspace.CurrentCamera
		if camera.CameraType ~= Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Scriptable end
		local body = root.CFrame * GROUND
		local ahead = CFrame.new(body * (EYE + RideFeel.head())) * root.CFrame.Rotation * CFrame.Angles(0, 0, -now.lean * (1 - LEAN))
		camera.CFrame = ahead * CFrame.Angles(0, turned, 0) * CFrame.Angles(DOWN + tilted, 0, 0)
		camera.Focus = camera.CFrame * CFrame.new(0, 0, -10)
		if own then moveOwn(body) end
		if hintUntil and os.clock() > hintUntil then
			hintUntil = nil
			hint.show(nil)
		end
		if not own then return end

		-- Dashboard
		if os.clock() - gaugedAt >= GAUGES then
			gaugedAt = os.clock()
			local side = player:GetAttribute("Signal") or 0
			if side ~= lit then lit, litSince = side, os.clock() end
			local blink = (os.clock() - litSince) % 0.7 < 0.4 and side or 0
			for _, gauge in ipairs(own.gauges) do gauge(math.abs(now.speed) / M * 3.6, blink, metres) end
		end

		-- Mirrors: at most one new picture per frame, for the one that waited longest, and only while it can be seen.
		-- They take a step back when the game runs slowly.
		usual = usual + (math.min(dt, 0.1) - usual) * 0.02
		if usual > SLOW then
			often = math.max(often - dt * 2, SHOWN.least)
		elseif usual < FAST then
			often = math.min(often + dt * 2, SHOWN.often)
		end
		if not mirrorsOn or #own.mirrors == 0 then return end
		local turn = body * turnBars(drawn.turn)
		follow(body.Position)
		local next
		for _, mirror in ipairs(own.mirrors) do
			mirror.now = turn * mirror.eye
			mirror.since = mirror.since + dt
			local way = (turn * mirror.screen.place.Position - camera.CFrame.Position).Unit
			if mirror.since >= 1 / often and (not next or mirror.since > next.since) and way:Dot(camera.CFrame.LookVector) > 0.3 then next = mirror end
		end
		if next then
			next.since = 0
			moveMirror(next)
		else
			scanSome(own.mirrors, root.Parent, root.CFrame.LookVector * now.speed) -- not in the same frame as a picture
		end
	end)
end
function RiderView.toggle() wanted = not wanted end
function RiderView.on() return active end
-- Every frame while riding. speed: studs per second; turn: of the front wheel, radians to the left; lean: as the bike has it;
-- gas and brake: 0 to 1
function RiderView.ride(speed, turn, lean, gas, brake)
	now.speed, now.turn, now.lean, now.gas, now.brake = speed, turn, lean, gas, brake
end
-- For the meter, every frame: the engine (an id of Engines), its revs, the gear it is in, and whether the player changes gear
function RiderView.engine(id, revs, gear, manual) now.id, now.revs, now.gear, now.manual = id, revs, gear, manual end

return RiderView
