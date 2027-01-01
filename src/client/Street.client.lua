-- Trees, lamp posts, cables, kerbs, shop fronts, windows and signs near the rider.
-- What stands where comes from RouteData (map/builder/street.py). The parts are used again as the rider moves on,
-- so the whole route costs no more memory than one neighbourhood.
-- studs: trees and buildings, then the small things, then the details of the buildings, then the finest details of
-- trees and buildings. None of the last two on Low
local REACH = { High = { 760, 380, 300, 200 }, Low = { 480, 220, 0, 0 } }
local FAR, NEAR, FRONTS, FINE = table.unpack(REACH.High)
local level = "High" -- the player's graphics, see Graphics
local PER_FRAME = 45 -- objects drawn each frame

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
if not Route.Street then return end
local cells, CELL = Route.Street, Route.StreetCell
local M = Route.StudsPerMetre
local player = Players.LocalPlayer

local folder = Instance.new("Folder")
folder.Name = "Street"
folder.Parent = workspace

local AWAY = CFrame.new(0, 9000, 0)
local spare = { Block = {}, Crown = {}, Cylinder = {}, Wedge = {} }
local spareSigns = {}
local owner -- the list that new parts are added to

local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local SMOOTH, CONCRETE, GRASS, WOOD = Enum.Material.SmoothPlastic, Enum.Material.Concrete, Enum.Material.Grass, Enum.Material.Wood

-- what a colour is made of, if the part does not say so, and how much of the sky it mirrors
local MADE, SHINE = {}, {}
-- sizes in metres, cf in studs
local function part(shape, cf, x, y, z, colour, material)
	local list = spare[shape]
	local p = list[#list]
	if p then
		list[#list] = nil
	else
		p = Instance.new(shape == "Wedge" and "WedgePart" or "Part")
		if shape == "Crown" then -- a ball that may be flat and wide
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		elseif shape ~= "Wedge" then
			p.Shape = Enum.PartType[shape]
		end
		p.Name = shape
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = folder
	end
	p.Size = Vector3.new(x * M, y * M, z * M)
	p.Color = colour
	p.Material = material or MADE[colour] or SMOOTH
	p.Reflectance = SHINE[colour] or 0
	p.CastShadow = false
	p.CFrame = cf
	owner[#owner + 1] = p
	return p
end

local function sign(cf, w, h, back, front, text)
	local s = spareSigns[#spareSigns]
	if s then
		spareSigns[#spareSigns] = nil
	else
		local p = Instance.new("Part")
		p.Name = "Sign"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = SMOOTH
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.LightInfluence = 0.6
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.94, 0, 0.8, 0)
		label.Position = UDim2.new(0.03, 0, 0.1, 0)
		label.BackgroundTransparency = 1
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.Parent = gui
		gui.Parent = p
		p.Parent = folder
		s = { part = p, label = label, gui = gui }
	end
	s.part.Size = Vector3.new(w * M, h * M, 0.12 * M)
	s.part.Transparency = back and 0 or 1
	s.part.Color = back or rgb(255, 255, 255)
	s.gui.PixelsPerStud = math.clamp(math.floor(800 / (w * M)), 6, 24)
	s.label.TextColor3 = front
	s.label.Text = text
	s.part.CFrame = cf
	owner[#owner + 1] = s
end

local function hex(t)
	if t == "none" then return nil end
	local n = tonumber(t, 16)
	return rgb(math.floor(n / 65536), math.floor(n / 256) % 256, n % 256)
end
local function off(cf, x, y, z) return cf * CFrame.new(x * M, y * M, z * M) end
local UP = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder lies along X: this stands it up
local function pick(list, seed) return list[seed % #list + 1] end

local GREENS = { rgb(58, 92, 42), rgb(70, 104, 48), rgb(50, 82, 44), rgb(82, 112, 52) }
local BARK, PALM_BARK = rgb(92, 76, 62), rgb(150, 142, 130)
local STEEL, POLE, CABLE = rgb(120, 124, 128), rgb(150, 146, 140), rgb(26, 26, 28)
local GLASS, FRAME, SHUTTER = rgb(66, 84, 100), rgb(236, 234, 228), rgb(150, 154, 158)
local OFFICE = { rgb(52, 78, 104), rgb(44, 92, 140), rgb(72, 92, 104), rgb(60, 70, 82) }
local ROOFS = { rgb(158, 78, 52), rgb(172, 92, 62), rgb(136, 66, 48), rgb(120, 84, 70) }
local BOARDS = { rgb(196, 44, 40), rgb(30, 92, 160), rgb(238, 186, 44), rgb(40, 128, 86), rgb(226, 226, 220), rgb(222, 112, 36) }
local TARPS = { rgb(40, 96, 170), rgb(214, 88, 40), rgb(38, 130, 96), rgb(222, 180, 60) }

local TRIMS = { rgb(240, 238, 232), rgb(206, 202, 194), rgb(150, 148, 146), rgb(232, 220, 196), rgb(92, 92, 96) }
local LEDGE, RAIL, METER = rgb(214, 210, 202), rgb(58, 58, 62), rgb(232, 232, 230)
local TANKS = { rgb(232, 122, 36), rgb(40, 96, 168), rgb(214, 214, 208) }
local PANELS = { rgb(178, 44, 42), rgb(36, 84, 140), rgb(46, 46, 50), rgb(226, 170, 48), rgb(206, 206, 200), rgb(120, 84, 58), rgb(44, 112, 84) }

for _, c in ipairs(ROOFS) do MADE[c] = Enum.Material.ClayRoofTiles end
MADE[SHUTTER] = Enum.Material.Metal
SHINE[GLASS] = 0.18
for _, c in ipairs(OFFICE) do SHINE[c] = 0.25 end

local draw = {}

-- wide rain tree
function draw.T(cf, a)
	local s, seed = tonumber(a[1]), tonumber(a[2])
	local up = math.max(0, 3.3 - 4.1 * s) -- a small tree gets a longer trunk, so that nobody rides through its crown
	local turned = off(cf, 0, up, 0) * CFrame.Angles(0, seed, 0)
	local green, other = pick(GREENS, seed), pick(GREENS, seed + 1)
	part("Cylinder", off(cf, 0, 2.3 * s + up / 2, 0) * UP, 4.8 * s + up, 0.42 * s, 0.42 * s, BARK, WOOD)
	part("Crown", off(turned, 0, 5.6 * s, 0), 8.6 * s, 2.9 * s, 7.6 * s, green, GRASS)
	part("Crown", off(turned, 1.3 * s, 6.7 * s, 0.6 * s), 5.4 * s, 2.4 * s, 5 * s, other, GRASS)
	part("Crown", off(turned, -2 * s, 6.2 * s, -0.7 * s), 4.6 * s, 2.2 * s, 4.8 * s, green, GRASS)
end

-- narrow column-shaped tree (glodokan)
function draw.C(cf, a)
	local s, seed = tonumber(a[1]), tonumber(a[2])
	part("Cylinder", off(cf, 0, 0.6, 0) * UP, 1.2, 0.2, 0.2, BARK, WOOD)
	part("Crown", off(cf, 0, 4.4 * s, 0), 1.7 * s, 7.4 * s, 1.7 * s, pick(GREENS, seed), GRASS)
end

-- tall palm
function draw.P(cf, a)
	local s, seed = tonumber(a[1]), tonumber(a[2])
	local h = 9 * s
	part("Cylinder", off(cf, 0, h / 2, 0) * UP, h, 0.36, 0.36, PALM_BARK, CONCRETE)
	for k = 1, 7 do
		local leaf = off(cf, 0, h, 0) * CFrame.Angles(0, seed + k * math.pi * 2 / 7, 0) * CFrame.Angles(k % 2 == 0 and -0.8 or -0.4, 0, 0)
		part("Block", off(leaf, 0, 0.1, -1.4), 0.55, 0.07, 2.9, pick(GREENS, seed + k), GRASS)
	end
end

function draw.L(cf, a)
	local arms = tonumber(a[1])
	part("Cylinder", off(cf, 0, 4.5, 0) * UP, 9, 0.16, 0.16, STEEL)
	for k = 1, arms do
		local side = cf * CFrame.Angles(0, math.pi * (k - 1), 0)
		part("Block", off(side, 0, 9, -1), 0.1, 0.1, 2.2, STEEL)
		part("Block", off(side, 0, 8.95, -2.3), 0.35, 0.12, 0.9, rgb(236, 236, 226))
	end
end

-- power pole, with cables to the one before it
function draw.U(cf, a)
	part("Cylinder", off(cf, 0, 4.4, 0) * UP, 8.8, 0.24, 0.24, POLE, CONCRETE)
	part("Block", off(cf, 0, 8.3, 0), 0.1, 0.1, 1.5, STEEL)
	part("Block", off(cf, 0, 6.6, -0.15), 0.4, 0.5, 0.3, rgb(60, 62, 66))
	local x, y, z = tonumber(a[1]), tonumber(a[2]), tonumber(a[3])
	if x == 0 and z == 0 then return end
	for k, h in ipairs({ 8.35, 7.2, 6.7, 6.3 }) do
		local from, to = off(cf, 0, h, k == 1 and -0.6 or 0).Position, Vector3.new(x, y + h * M, z)
		local mid = (from + to) / 2 - Vector3.new(0, (0.35 + k * 0.12) * M, 0) -- the cable hangs a little
		for _, ends in ipairs({ { from, mid }, { mid, to } }) do
			local long = (ends[2] - ends[1]).Magnitude / M
			part("Block", CFrame.lookAt((ends[1] + ends[2]) / 2, ends[2]), k == 2 and 0.12 or 0.06, k == 2 and 0.12 or 0.06, long, CABLE)
		end
	end
end

local function along(cf, a) -- a piece that follows the slope: its length and the rise
	local long, rise = tonumber(a[1]), tonumber(a[2])
	return cf * CFrame.Angles(math.atan2(rise, long), 0, 0), long
end
function draw.H(cf, a)
	local c, long = along(cf, a)
	part("Block", off(c, 0, 0.86, 0), 0.9, 0.78, long, GREENS[2], GRASS)
end
function draw.K(cf, a)
	local c, long = along(cf, a)
	part("Block", off(c, 0, 0.12, 0), 0.22, 0.26, long, rgb(232, 232, 228), CONCRETE)
	for k = 0, 1 do part("Block", off(c, 0, 0.122, -long / 4 + k * long / 2), 0.24, 0.28, long / 4, rgb(34, 34, 36), CONCRETE) end
end
function draw.D(cf, a) -- black bands on a white divider
	local c, long = along(cf, a)
	for k = 0, 1 do part("Block", off(c, 0, 0.47, -long / 4 + k * long / 2), 0.7, 0.96, long / 4, rgb(34, 34, 36), CONCRETE) end
end

-- upright banner on a pole
local FLAGS = { rgb(232, 112, 160), rgb(240, 240, 236), rgb(58, 120, 190) }
function draw.F(cf, a)
	local seed = tonumber(a[1])
	part("Cylinder", off(cf, 0, 2.9, 0) * UP, 5.8, 0.1, 0.1, STEEL)
	part("Block", off(cf, 0.55, 3.7, 0), 1, 3.8, 0.05, pick(FLAGS, seed), SMOOTH)
	part("Block", off(cf, 0.55, 4.6, 0), 0.7, 0.7, 0.09, pick(FLAGS, seed + 1), SMOOTH)
end

-- food cart with a tarpaulin
function draw.G(cf, a)
	local seed = tonumber(a[1])
	part("Block", off(cf, 0, 0.75, 0), 1.7, 0.9, 0.8, pick(BOARDS, seed), WOOD)
	part("Block", off(cf, 0, 1.55, 0.1), 1.5, 0.7, 0.5, GLASS)
	part("Block", off(cf, 0, 2.25, -0.2) * CFrame.Angles(-0.12, 0, 0), 2.6, 0.06, 2.2, pick(TARPS, seed), SMOOTH)
	part("Cylinder", off(cf, 0, 0.35, 0), 1.9, 0.6, 0.6, rgb(40, 40, 42))
end

-- a row of houses behind the first one along the road: one block, one roof
local WALLS = { rgb(214, 206, 190), rgb(196, 190, 180), rgb(206, 186, 160), rgb(178, 172, 166), rgb(188, 200, 196), rgb(222, 218, 208) }
local TINS = { rgb(158, 78, 52), rgb(172, 92, 62), rgb(136, 66, 48), rgb(120, 84, 70), rgb(150, 146, 140), rgb(164, 84, 56) }
for i, c in ipairs(TINS) do MADE[c] = i == 5 and Enum.Material.Metal or Enum.Material.ClayRoofTiles end
function draw.V(cf, a)
	local w, d, h, seed = tonumber(a[1]), tonumber(a[2]), tonumber(a[3]), tonumber(a[4])
	part("Block", off(cf, 0, h / 2 - 0.5, 0), w, h + 1, d, pick(WALLS, seed), CONCRETE)
	local c = off(cf, 0, h, 0)
	if h < 9 and d < 16 then
		local roof, high = pick(TINS, seed), math.min(d * 0.26, 2.4)
		part("Wedge", off(c, 0, high / 2, -d / 4 - 0.1), w + 0.5, high, d / 2 + 0.2, roof)
		part("Wedge", off(c, 0, high / 2, d / 4 + 0.1) * CFrame.Angles(0, math.pi, 0), w + 0.5, high, d / 2 + 0.2, roof)
	else
		part("Block", c, w + 0.4, 0.5, d + 0.4, h < 9 and pick(TINS, seed) or FRAME)
	end
end
-- a big tree away from the road: only its crown shows
function draw.W(cf, a)
	local r, seed = tonumber(a[1]), tonumber(a[2])
	part("Cylinder", off(cf, 0, r * 0.35, 0) * UP, r * 0.8, r * 0.09, r * 0.09, BARK, WOOD)
	part("Crown", off(cf, 0, r * 0.95, 0), r * 1.9, r * 1.15, r * 1.7, pick(GREENS, seed), GRASS)
end

-- buildings are looked at from the street: -Z is the front
function draw.B(cf, a)
	local w, d, h, kind, seed, near = tonumber(a[1]), tonumber(a[2]), tonumber(a[3]), a[4], tonumber(a[5]), a[6] ~= "0"
	local room = a[6] ~= "2" -- 2: the front stands right at an alley, so nothing sticks out over it
	local floors = math.max(1, math.floor(h / 3.4 + 0.3))
	local tall = h / floors
	if kind == "o" and a[7] == "-" then return end -- a landmark that has its own windows
	if kind == "o" then -- rows of windows on every side
		local step = floors > 24 and 2 or 1
		local glass = a[7] and hex(a[7]) or pick(OFFICE, seed)
		for k = 1, floors - 1, step do
			part("Block", off(cf, 0, (k + 0.55) * tall, 0), w + 0.12, tall * step * 0.55, d + 0.12, glass)
		end
		part("Block", off(cf, 0, 1.6, 0), w + 0.16, 2.8, d + 0.16, GLASS)
		if not a[7] then -- the lift house and a low wall round the roof
			part("Block", off(cf, 0, h + 0.35, 0), w + 0.3, 0.9, d + 0.3, FRAME)
			part("Block", off(cf, (seed % 3 - 1) * w * 0.2, h + 2, 0), w * 0.34, 2.8, d * 0.42, pick(TRIMS, seed), CONCRETE)
		end
		return
	end
	if kind == "m" then -- mall, hall or warehouse
		part("Block", off(cf, 0, h - 0.4, 0), w + 0.5, 0.9, d + 0.5, FRAME)
		if near and not a[7] then part("Block", off(cf, 0, 1.7, -d / 2), w * 0.7, 3, 0.2, GLASS) end
		return
	end
	if kind == "h" or seed % 5 < 2 and h < 9 then -- tiled roof, the ridge along the longer side
		local roof, long, short, c = pick(ROOFS, seed), w, d, cf * CFrame.new(0, h * M, 0)
		if d > w then long, short, c = d, w, c * CFrame.Angles(0, math.pi / 2, 0) end
		local high = math.min(short * 0.28, 2.6)
		part("Wedge", off(c, 0, high / 2, -short / 4 - 0.15), long + 0.7, high, short / 2 + 0.3, roof)
		part("Wedge", off(c, 0, high / 2, short / 4 + 0.15) * CFrame.Angles(0, math.pi, 0), long + 0.7, high, short / 2 + 0.3, roof)
	else
		part("Block", off(cf, 0, h, 0), w + 0.3, 0.3, d + 0.3, FRAME)
	end
	if not near then return end
	if d > 4.5 then -- windows along both side walls
		for k = kind == "s" and 1 or 0, floors - 1 do part("Block", off(cf, 0, k * tall + 1.8, 0.4), w + 0.1, 1.1, d * 0.62, GLASS) end
	end
	if kind == "s" then
		part("Block", off(cf, 0, 1.35, -d / 2), w * 0.9, 2.5, 0.12, seed % 3 == 0 and SHUTTER or rgb(48, 44, 42)) -- shutter, or open shop
		if room and seed % 3 > 0 then part("Block", off(cf, 0, 2.8, -d / 2 - 0.7) * CFrame.Angles(-0.25, 0, 0), w * 0.95, 0.07, 1.5, pick(TARPS, seed)) end
		part("Block", off(cf, 0, 3.85, -d / 2 - 0.06), w * 0.96, 1.1, 0.16, pick(BOARDS, seed + floors))
		for k = 1, floors - 1 do
			if (k + 1) * tall > 5.4 then part("Block", off(cf, 0, math.max((k + 0.55) * tall, 5.3), -d / 2), w * 0.8, tall * 0.42, 0.14, GLASS) end
		end
	else
		part("Block", off(cf, w * 0.22, 1.1, -d / 2), 0.95, 2.1, 0.12, rgb(104, 68, 44), WOOD)
		for k = 0, floors - 1 do part("Block", off(cf, -w * 0.18, k * tall + 1.6, -d / 2), math.min(w * 0.4, 2.4), 1.1, 0.12, GLASS) end
	end
end

-- what is only seen from close by: pillars between the shops, ledges, balconies, window posts, air conditioners, water tanks
local function aircon(cf, x, y, z, side) -- side: on the wall to the right (1) or left (-1) instead of the front
	local c = side and off(cf, x, y, z) * CFrame.Angles(0, -side * math.pi / 2, 0) or off(cf, x, y, z)
	part("Block", off(c, 0, 0, -0.2), 0.85, 0.6, 0.4, METER)
	part("Cylinder", off(c, 0.12, 0, -0.41) * CFrame.Angles(0, math.pi / 2, 0), 0.04, 0.46, 0.46, RAIL)
end
local function tank(cf, x, y, z, seed)
	part("Block", off(cf, x, y + 0.4, z), 1.1, 0.8, 1.1, TRIMS[3], CONCRETE)
	part("Cylinder", off(cf, x, y + 1.6, z) * UP, 1.6, 1.15, 1.15, pick(TANKS, seed))
end
local function near(cf, a)
	local w, d, h, kind, seed = tonumber(a[1]), tonumber(a[2]), tonumber(a[3]), a[4], tonumber(a[5])
	local room = a[6] ~= "2"
	if a[6] == "0" or a[7] then return end -- far from the rides, or a landmark with its own front
	local floors = math.max(1, math.floor(h / 3.4 + 0.3))
	local tall = h / floors
	local trim, style = pick(TRIMS, seed), math.floor(seed / 7) % 5
	if kind == "o" then
		local across, deep = math.clamp(math.floor(w / 6), 2, 7), math.clamp(math.floor(d / 6), 2, 5)
		if style < 3 then -- posts from top to bottom, on all four sides
			for k = 0, across do part("Block", off(cf, (k / across - 0.5) * (w - 0.38), h / 2, 0), 0.6, h, d + 0.4, trim, CONCRETE) end
			for k = 1, deep - 1 do part("Block", off(cf, 0, h / 2, (k / deep - 0.5) * d), w + 0.4, h, 0.6, trim, CONCRETE) end
		else -- balconies one above the other
			for k = 1, math.min(floors - 1, 14) do
				part("Block", off(cf, 0, k * tall + 0.35, 0), w * 0.36, 0.9, d + 1.8, trim, CONCRETE)
			end
			for k = -1, 1, 2 do part("Block", off(cf, k * (w / 2 - 0.39), h / 2, 0), 1, h, d + 0.4, trim, CONCRETE) end
		end
		if room then part("Block", off(cf, 0, 3.4, -d / 2 - 1.2), math.min(w * 0.4, 12), 0.35, 2.6, trim, CONCRETE) end -- roof over the entrance
		return
	end
	if kind == "m" then
		local bays = math.clamp(math.floor(w / 9), 2, 10)
		for k = 1, bays - 1 do part("Block", off(cf, (k / bays - 0.5) * w, h / 2, 0), 0.45, h, d + 0.3, trim, CONCRETE) end
		part("Block", off(cf, 0, h - 1.5, 0), w + 0.34, 0.7, d + 0.4, pick(PANELS, seed))
		if room then part("Block", off(cf, 0, 3.5, -d / 2 - 1), w * 0.72, 0.3, 2.2, LEDGE, CONCRETE) end
		for k = 0, 4 do part("Block", off(cf, (k / 4 - 0.5) * w * 0.68, 1.7, -d / 2 - 0.05), 0.25, 3, 0.3, FRAME) end
		return
	end
	local tiled = kind == "h" or seed % 5 < 2 and h < 9
	for k = 1, floors - 1 do -- a ledge at every floor
		local y = k * tall
		if kind == "h" or y > 4.5 then part("Block", off(cf, 0, y, 0), w + 0.36, 0.2, d + 0.36, LEDGE, CONCRETE) end
	end
	if d > 4.5 then -- posts that cut the long windows of the side walls into single ones
		for k = kind == "s" and 1 or 0, floors - 1 do
			for j = -1, 1 do part("Block", off(cf, 0, k * tall + 1.8, 0.4 + j * d * 0.155), w + 0.16, 1.14, d * 0.05, FRAME) end
		end
		if floors > 1 then aircon(cf, w / 2, tall + 0.95, -d * 0.12, 1) end
	end
	for k = 1, floors - 1 do part("Block", off(cf, 0, k * tall + 1.7, d / 2), w * 0.55, 1.1, 0.1, GLASS) end -- at the back
	if kind == "s" then
		local bays = math.clamp(math.floor(w / 4.2 + 0.5), 1, 6)
		local wide = w / bays
		for k = 0, bays do -- pillars, one between every two shops
			part("Block", off(cf, (k / bays - 0.5) * (w - 0.3), h / 2, -d / 2), 0.34, h, 0.42, trim, CONCRETE)
		end
		for k = 0, bays - 1 do
			local x = (k + 0.5) * wide - w / 2
			if (seed + k) % 3 == 0 then
				part("Block", off(cf, x, 1.4, -d / 2 - 0.02), wide * 0.84, 2.7, 0.16, SHUTTER)
				part("Block", off(cf, x, 1.4, -d / 2 - 0.05), wide * 0.84, 0.08, 0.16, TRIMS[3])
			elseif (seed + k) % 3 == 1 then -- a glass front with a door
				part("Block", off(cf, x, 1.35, -d / 2 - 0.02), wide * 0.84, 2.54, 0.16, GLASS)
				part("Block", off(cf, x + wide * 0.1, 1.25, -d / 2 - 0.05), 0.09, 2.4, 0.18, FRAME)
			elseif room then -- goods in front of an open shop
				part("Block", off(cf, x, 0.5, -d / 2 - 0.25), wide * 0.6, 0.9, 0.6, pick(BOARDS, seed + k), WOOD)
			end
		end
		local top = h - 5.4
		if floors > 1 and top > 1 then
			if style == 0 then -- upright fins over the windows
				for k = 1, bays * 3 - 1 do
					if k % 3 > 0 then part("Block", off(cf, (k / bays / 3 - 0.5) * w, 4.9 + top / 2, -d / 2 - 0.05), 0.14, top + 0.6, 0.3, FRAME) end
				end
			elseif style == 1 and room then -- balconies, above the signs of the shops
				for k = 1, floors - 1 do
					local y = math.max(k * tall, 4.6)
					part("Block", off(cf, 0, y, -d / 2 - 0.5), w * 0.94, 0.16, 1, LEDGE, CONCRETE)
					part("Block", off(cf, 0, y + 0.9, -d / 2 - 0.96), w * 0.94, 0.07, 0.07, RAIL)
					part("Block", off(cf, 0, y + 0.5, -d / 2 - 0.96), w * 0.94, 0.07, 0.07, RAIL)
				end
			elseif style < 3 then -- sun slats
				for k = 0, math.min(5, math.floor(top / 0.8)) do part("Block", off(cf, 0, 5.3 + k * 0.8, -d / 2 - 0.16), w * 0.84, 0.12, 0.3, pick(PANELS, seed)) end
			elseif style == 3 then -- a panel over part of the front, as shops put before the upper floors
				part("Block", off(cf, w * 0.16, 5 + top / 2, -d / 2 - 0.06), w * 0.6, top * 0.92, 0.34, pick(PANELS, seed), SMOOTH)
				part("Block", off(cf, w * 0.16, 5 + top * 0.2, -d / 2 - 0.08), w * 0.6, 0.3, 0.38, pick(TRIMS, seed + 1), SMOOTH)
			else -- old style: a frame round the windows of every shop
				for k = 1, floors - 1 do
					if (k + 1) * tall > 5.4 then
						local y = math.max((k + 0.55) * tall, 5.3)
						for e = -1, 1, 2 do part("Block", off(cf, 0, y + e * tall * 0.24, -d / 2 - 0.04), w * 0.88, 0.2, 0.38, FRAME, CONCRETE) end
					end
				end
			end
			for k = 1, math.min(bays, 3) do aircon(cf, (k - 0.5) * wide - w / 2 + wide * 0.24, 4.85, -d / 2 - (style == 1 and room and 0 or 0.12)) end
		end
		if not tiled then
			part("Block", off(cf, 0, h + 0.6, -d / 2 + 0.05), w + 0.3, 1.1, 0.3, trim, CONCRETE) -- the front runs on above the roof
			if style == 4 and w < 14 then -- with a low gable
				for e = -1, 1, 2 do part("Wedge", off(cf, e * w * 0.16, h + 1.75, -d / 2 + 0.05) * CFrame.Angles(0, -e * math.pi / 2, 0), 0.3, 1.2, w * 0.32, trim, CONCRETE) end
			end
			if seed % 2 == 0 then tank(cf, w * 0.22, h + 0.1, d * 0.2, seed) end
		end
		return
	end
	-- a house: window frames, a porch on two posts, a balcony on the upper floor
	local win = math.min(w * 0.4, 2.4)
	for k = 0, floors - 1 do
		part("Block", off(cf, -w * 0.18, k * tall + 1.6, -d / 2 - 0.02), 0.09, 1.2, 0.14, FRAME)
		part("Block", off(cf, -w * 0.18, k * tall + 2.25, -d / 2 - 0.2), win + 0.5, 0.1, 0.5, LEDGE, CONCRETE)
		part("Block", off(cf, -w * 0.18, k * tall + 1, -d / 2 - 0.04), win + 0.2, 0.12, 0.2, FRAME)
	end
	local porch = math.min(w * 0.46, 3)
	if room then part("Block", off(cf, w * 0.22, 2.65, -d / 2 - 0.75) * CFrame.Angles(-0.12, 0, 0), porch, 0.12, 1.6, style < 2 and trim or pick(ROOFS, seed), SMOOTH) end
	for e = room and -1 or 3, 1, 2 do part("Block", off(cf, w * 0.22 + e * (porch / 2 - 0.15), 1.25, -d / 2 - 1.35), 0.18, 2.5, 0.18, trim, CONCRETE) end
	if floors > 1 then
		if style % 2 == 0 then
			part("Block", off(cf, w * 0.22, tall + 1.1, -d / 2 - 0.03), 1.3, 2, 0.12, GLASS)
			part("Block", off(cf, w * 0.22, tall + 0.5, -d / 2 - (room and 0.8 or 0.1)), porch, 0.8, 0.08, style == 0 and trim or RAIL)
		end
		aircon(cf, -w * 0.4, tall + 0.6, -d / 2)
	end
	if seed % 4 == 0 and w > 6 then tank(cf, w * 0.36, h - 0.6, d * 0.34, seed) end
end

function draw.S(cf, a, text) sign(cf, tonumber(a[1]), tonumber(a[2]), hex(a[3]), hex(a[4]), text) end
function draw.N(cf, a, text)
	part("Cylinder", off(cf, 0, 1.6, 0) * UP, 3.2, 0.1, 0.1, STEEL)
	sign(off(cf, 0, 3.7, 0), 2.6, 1.1, hex(a[1]), hex(a[2]), text)
end

local YAW = { T = false, P = false, C = false, U = 4 } -- where the direction is, if it is not the first number
-- the plain rows behind the first one, where nothing stands before them: windows all round, a door, a line at every floor
local function nearRow(cf, a)
	local w, d, h, seed = tonumber(a[1]), tonumber(a[2]), tonumber(a[3]), tonumber(a[4])
	local floors = math.clamp(math.floor(h / 3.4 + 0.3), 1, 3)
	local tall = h / floors
	for k = 0, floors - 1 do
		for e = -1, 1, 2 do
			part("Block", off(cf, e * w * 0.24, k * tall + 1.7, 0), math.min(w * 0.26, 3), 1.1, d + 0.12, GLASS)
			part("Block", off(cf, 0, k * tall + 1.7, e * d * 0.24), w + 0.12, 1.1, math.min(d * 0.24, 2.4), GLASS)
		end
		if k > 0 then part("Block", off(cf, 0, k * tall, 0), w + 0.3, 0.2, d + 0.3, LEDGE, CONCRETE) end
	end
	part("Block", off(cf, 0, 1.05, 0), 0.95, 2.1, d + 0.14, seed % 2 == 0 and rgb(104, 68, 44) or SHUTTER)
end

-- The finest details, only on High and close by: leaves in clumps on branches, roof ridges, gutters, pipes, window bars
local LIGHT = { rgb(96, 128, 60), rgb(84, 118, 54), rgb(74, 108, 56) }
local RIDGE, PLINTH, PIPE, UNIT = rgb(122, 64, 46), rgb(112, 108, 102), rgb(196, 194, 188), rgb(176, 178, 180)
local function clump(cf, x, y, z, wide, high, colour)
	part("Crown", off(cf, x, y, z), wide, high, wide * 0.92, colour, GRASS).CastShadow = true
end
local function branch(cf, x, y, z, x2, y2, z2, thick)
	local from, to = off(cf, x, y, z).Position, off(cf, x2, y2, z2).Position
	part("Cylinder", CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.pi / 2, 0), (to - from).Magnitude / M, thick, thick, BARK, WOOD)
end
-- the ridge, and a gutter along both low edges, of a tiled roof; c is the middle of the top of the walls
local function ridge(c, long, short, high)
	part("Block", off(c, 0, high + 0.02, 0), long, 0.16, 0.36, RIDGE, CONCRETE)
	for e = -1, 1, 2 do part("Block", off(c, 0, 0.02, e * (short / 2 + 0.24)), long, 0.14, 0.16, PIPE) end
end
local fine = {}
function fine.T(cf, a)
	local s, seed = tonumber(a[1]), tonumber(a[2])
	local c = off(cf, 0, math.max(0, 3.3 - 4.1 * s), 0) * CFrame.Angles(0, seed, 0)
	part("Cylinder", off(cf, 0, 0.05, 0) * UP, 0.3, 0.58 * s, 0.58 * s, BARK, WOOD) -- the foot of the trunk
	for k = 1, 3 do
		local turn = k * 2.1
		branch(c, 0, 3.3 * s, 0, math.cos(turn) * 2.3 * s, 5.1 * s, math.sin(turn) * 2 * s, 0.19 * s)
	end
	for k = 1, 8 do -- round the edge of the crown
		local turn, more = k * math.pi / 4, (seed + k * 5) % 4 * 0.14
		clump(c, math.cos(turn) * (3.5 - more) * s, (5.3 + more * 2) * s, math.sin(turn) * (3.1 - more) * s, (2.5 + more) * s, 1.7 * s, pick(k % 3 == 0 and LIGHT or GREENS, seed + k))
	end
	for k = 1, 4 do -- on top
		local turn = k * math.pi / 2 + 0.5
		clump(c, math.cos(turn) * 1.7 * s, 7.1 * s, math.sin(turn) * 1.5 * s, 2.7 * s, 1.5 * s, pick(LIGHT, seed + k))
	end
end
function fine.C(cf, a)
	local s, seed = tonumber(a[1]), tonumber(a[2])
	for k = 0, 6 do -- wound round the column
		local turn = k * 2.4 + seed
		clump(cf, math.cos(turn) * 0.42 * s, (1.7 + k * 0.88) * s, math.sin(turn) * 0.42 * s, (1.35 - k * 0.09) * s, 1.3 * s, pick(k % 2 == 0 and LIGHT or GREENS, seed + k))
	end
end
function fine.P(cf, a)
	local s, seed = tonumber(a[1]), tonumber(a[2])
	local h = 9 * s
	for k = 1, 5 do part("Cylinder", off(cf, 0, h * k / 6, 0) * UP, 0.07, 0.42, 0.42, BARK, CONCRETE) end -- rings round the trunk
	for k = 1, 7 do -- the tips of the leaves hang down
		local leaf = off(cf, 0, h, 0) * CFrame.Angles(0, seed + (k + 0.5) * math.pi * 2 / 7, 0) * CFrame.Angles(-0.1, 0, 0)
		part("Block", off(leaf, 0, 0.15, -1.1), 0.5, 0.06, 2.2, pick(LIGHT, seed + k), GRASS)
		part("Block", off(leaf, 0, -0.1, -2.6) * CFrame.Angles(-0.7, 0, 0), 0.38, 0.05, 1.5, pick(GREENS, seed + k), GRASS)
	end
	for k = 1, 3 do part("Crown", off(cf, math.cos(k * 2.1) * 0.3, h - 0.25, math.sin(k * 2.1) * 0.3), 0.32, 0.36, 0.32, rgb(112, 120, 52)) end
end
function fine.W(cf, a)
	local r, seed = tonumber(a[1]), tonumber(a[2])
	for k = 1, 6 do
		local turn = k * math.pi / 3 + seed
		clump(cf, math.cos(turn) * r * 0.66, r * (0.88 + k % 2 * 0.22), math.sin(turn) * r * 0.6, r * 0.72, r * 0.56, pick(k % 2 == 0 and LIGHT or GREENS, seed + k))
	end
	clump(cf, 0, r * 1.42, 0, r * 0.95, r * 0.5, pick(LIGHT, seed))
end
function fine.V(cf, a)
	local w, d, h, seed = tonumber(a[1]), tonumber(a[2]), tonumber(a[3]), tonumber(a[4])
	if h < 9 and d < 16 then ridge(off(cf, 0, h, 0), w + 0.5, d, math.min(d * 0.26, 2.4)) end
	local floors = math.clamp(math.floor(h / 3.4 + 0.3), 1, 3)
	for k = 0, floors - 1 do -- a bar down the middle of the windows, and a sill under them
		for e = -1, 1, 2 do
			part("Block", off(cf, e * w * 0.24, k * h / floors + 1.7, 0), 0.08, 1.14, d + 0.18, FRAME)
			part("Block", off(cf, e * w * 0.24, k * h / floors + 1.1, 0), math.min(w * 0.26, 3) + 0.2, 0.1, d + 0.34, LEDGE, CONCRETE)
		end
	end
end
function fine.B(cf, a)
	local w, d, h, kind, seed = tonumber(a[1]), tonumber(a[2]), tonumber(a[3]), a[4], tonumber(a[5])
	if a[6] == "0" or a[7] then return end
	local floors = math.max(1, math.floor(h / 3.4 + 0.3))
	local tall = h / floors
	local front = -d / 2
	if kind == "o" or kind == "m" then
		if kind == "o" then -- thin bars between the windows, front and back; a frame round the glass of the entrance
			local bars = math.clamp(math.floor(w / 2.4), 3, 16)
			for k = 1, bars - 1 do part("Block", off(cf, (k / bars - 0.5) * w, h / 2, 0), 0.09, h - 0.4, d + 0.22, FRAME) end
			for k = -1, 1 do part("Block", off(cf, k * 1.5, 1.45, front - 0.12), 0.12, 2.7, 0.14, STEEL) end
			part("Block", off(cf, 0, 2.85, front - 0.12), 3.12, 0.14, 0.14, STEEL)
		else
			for k = 0, 3 do part("Cylinder", off(cf, (k / 4 - 0.375) * w * 0.68 + 0.3, 1.2, front - 0.2) * UP, 0.8, 0.06, 0.06, STEEL) end -- door handles
		end
		for k = 1, 3 do -- cooling units on the roof
			local c = off(cf, (k / 4 - 0.5) * w * 0.8, h + 0.75, d * 0.28)
			part("Block", c, 1.9, 1.3, 1.5, UNIT, Enum.Material.Metal)
			part("Cylinder", off(c, 0, 0.67, 0) * UP, 0.06, 1.1, 1.1, RAIL)
		end
		return
	end
	local tiled = kind == "h" or seed % 5 < 2 and h < 9
	part("Block", off(cf, 0, 0.25, 0), w + 0.08, 0.5, d + 0.08, PLINTH, CONCRETE)
	for e = -1, 1, 2 do part("Cylinder", off(cf, e * (w / 2 + 0.06), h / 2, front + 0.35) * UP, h, 0.11, 0.11, PIPE) end -- rain pipes
	if tiled then
		local long, short, c = w, d, off(cf, 0, h, 0)
		if d > w then long, short, c = d, w, c * CFrame.Angles(0, math.pi / 2, 0) end
		ridge(c, long + 0.7, short, math.min(short * 0.28, 2.6))
	else
		local x = (seed % 2 == 0 and -0.25 or 0.25) * w
		part("Cylinder", off(cf, x, h + 1.3, d * 0.3) * UP, 2.4, 0.05, 0.05, STEEL) -- an aerial
		for k = 0, 2 do part("Block", off(cf, x, h + 1.8 + k * 0.3, d * 0.3), 0.9 - k * 0.2, 0.04, 0.04, STEEL) end
	end
	if kind == "s" then
		local bays = math.clamp(math.floor(w / 4.2 + 0.5), 1, 6)
		for k = 1, floors - 1 do -- window bars and a sill on the upper floors
			if (k + 1) * tall > 5.4 then
				local y, high = math.max((k + 0.55) * tall, 5.3), tall * 0.42
				for j = 1, bays * 2 - 1 do part("Block", off(cf, (j / bays / 2 - 0.5) * w * 0.8, y, front - 0.03), 0.08, high, 0.14, FRAME) end
				part("Block", off(cf, 0, y + high * 0.16, front - 0.03), w * 0.8, 0.07, 0.13, FRAME)
				part("Block", off(cf, 0, y - high / 2 - 0.05, front - 0.1), w * 0.82, 0.1, 0.26, LEDGE, CONCRETE)
			end
		end
		for k = 0, bays - 1 do -- slats of the shutters
			if (seed + k) % 3 == 0 then
				local x = ((k + 0.5) / bays - 0.5) * w
				for j = 1, 5 do part("Block", off(cf, x, j * 0.45, front - 0.08), w / bays * 0.82, 0.04, 0.08, TRIMS[3]) end
			end
		end
		part("Block", off(cf, 0, 4.43, front - 0.1), w * 0.97, 0.07, 0.2, FRAME) -- the edge of the sign board
		part("Block", off(cf, 0, 3.27, front - 0.1), w * 0.97, 0.07, 0.2, FRAME)
		return
	end
	-- a house: the door in a frame, bars in the windows
	local x = w * 0.22
	for e = -1, 1, 2 do part("Block", off(cf, x + e * 0.53, 1.1, front - 0.03), 0.12, 2.24, 0.16, FRAME, WOOD) end
	part("Block", off(cf, x, 2.24, front - 0.03), 1.18, 0.12, 0.16, FRAME, WOOD)
	part("Block", off(cf, x + 0.34, 1.05, front - 0.1), 0.06, 0.22, 0.08, STEEL)
	local win = math.min(w * 0.4, 2.4)
	for k = 0, floors - 1 do
		for e = -1, 1 do if e ~= 0 then part("Block", off(cf, -w * 0.18 + e * win * 0.25, k * tall + 1.6, front - 0.03), 0.05, 1.1, 0.1, FRAME) end end
		part("Block", off(cf, -w * 0.18, k * tall + 1.85, front - 0.03), win, 0.05, 0.1, FRAME)
	end
end
local function show(line, close, finest)
	local text = line:match("|(.*)$")
	local words = {}
	for word in line:gsub(" |.*$", ""):gmatch("%S+") do words[#words + 1] = word end
	local code = words[1]
	local cf = CFrame.new(tonumber(words[2]), tonumber(words[3]), tonumber(words[4]))
	local a = {}
	for i = 5, #words do a[#a + 1] = words[i] end
	local yaw = YAW[code]
	if yaw == nil then yaw = 1 end
	if yaw then cf = cf * CFrame.Angles(0, tonumber(table.remove(a, yaw)), 0) end
	if finest then fine[code](cf, a) elseif close then (code == "V" and nearRow or near)(cf, a) elseif draw[code] then draw[code](cf, a, text) end
end

local shown, waiting = {}, {} -- "cell/level" to its parts; what still has to be drawn
local function hide(key)
	for _, p in ipairs(shown[key]) do
		if type(p) == "table" and p.label then
			p.part.CFrame = AWAY
			spareSigns[#spareSigns + 1] = p
		else
			p.CFrame = AWAY
			local list = spare[p.Name]
			list[#list + 1] = p
		end
	end
	shown[key] = nil
end

local checked, lastX, lastZ = 0, nil, nil
local slack = 1 -- what is drawn stays a little longer than it takes to appear; 0 for a moment after a change to Low
local function look(x, z)
	for key in pairs(shown) do
		local i, j, level = key:match("(-?%d+),(-?%d+)/(%d)")
		local dx, dz = (tonumber(i) + 0.5) * CELL - x, (tonumber(j) + 0.5) * CELL - z
		if math.sqrt(dx * dx + dz * dz) > (level == "1" and FAR + 180 * slack or level == "2" and NEAR + 180 * slack or level == "3" and FRONTS + 120 * slack or FINE + 80 * slack) then hide(key) end
	end
	local r = math.ceil(FAR / CELL)
	local ci, cj = math.floor(x / CELL), math.floor(z / CELL)
	waiting = {}
	for i = ci - r, ci + r do
		for j = cj - r, cj + r do
			local name = i .. "," .. j
			if cells[name] then
				local dx, dz = (i + 0.5) * CELL - x, (j + 0.5) * CELL - z
				local d = math.sqrt(dx * dx + dz * dz)
				for level, reach in ipairs({ FAR, NEAR, FRONTS, FINE }) do -- the last two: what is in the first one again, from close by
					local key = name .. "/" .. level
					if d < reach and not (shown[key] and shown[key].done) then
						waiting[#waiting + 1] = { key = key, d = d + level, text = cells[name][level > 2 and 1 or level], close = level == 3, finest = level == 4 }
					end
				end
			end
		end
	end
	table.sort(waiting, function(a, b) return a.d > b.d end) -- the nearest comes last and is drawn first
end

RunService.Heartbeat:Connect(function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local x, z = root.Position.X, root.Position.Z
	local wanted = player:GetAttribute("Graphics") or "High"
	if wanted ~= level then
		level, checked, lastX = wanted, 0, nil -- look again now
		FAR, NEAR, FRONTS, FINE = table.unpack(REACH[level])
		slack = 0
	end
	if os.clock() - checked > 0.5 and (not lastX or math.abs(x - lastX) + math.abs(z - lastZ) > 30) then
		checked, lastX, lastZ = os.clock(), x, z
		look(x, z)
		slack = 1
	end
	local left = PER_FRAME
	while left > 0 and #waiting > 0 do
		local cell = waiting[#waiting]
		local list = shown[cell.key]
		if not list then
			list = { at = 1 }
			shown[cell.key] = list
		end
		owner = list
		while left > 0 do
			local stop = cell.text:find("\n", list.at, true)
			if not stop then
				list.done = true
				break
			end
			if cell.finest then
				if cell.text:find("^[BVTCPW] ", list.at) then
					show(cell.text:sub(list.at, stop - 1), false, true)
					left = left - 4
				end
			elseif not cell.close then
				if stop > list.at then show(cell.text:sub(list.at, stop - 1)) end
				left = left - 1
			elseif cell.text:find("^[BV] ", list.at) then
				show(cell.text:sub(list.at, stop - 1), true)
				left = left - 3
			end
			list.at = stop + 1
		end
		if list.done then waiting[#waiting] = nil end
	end
end)
