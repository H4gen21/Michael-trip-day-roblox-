-- Builds the small things of the map with everything in it (rails, wires, trees, pavements, side streets, buildings, station
-- fittings) near the player, from the lists in ReplicatedStorage.Scenery. The parts are used again as the player
-- moves on, so a long map costs no more memory than one neighbourhood.
-- Roads, by colour. Where two pieces lie in one plane their grain would flicker, so they lie a hair apart; paint is higher.
local TAR = { [5395287] = true, [5790045] = true, [6053217] = true } -- as in map/builder/finish.py
local PATCH_EVERY = 70 -- studs of tar for each repaired spot or manhole
local PATCH_COLOR, LID_COLOR = Color3.fromRGB(62, 63, 67), Color3.fromRGB(92, 88, 82)
local REACH = { High = { 900, 430 }, Low = { 640, 260 } } -- studs: large things, then small ones
local FAR, NEAR = table.unpack(REACH.High)
local level = "High" -- the player's graphics, see Graphics
local PER_FRAME, SECONDS = 160, 0.003 -- most parts placed in one frame, and most time spent on it

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local data = ReplicatedStorage:WaitForChild("Scenery", 10)
if not data then return end -- a map without such lists
local Scenery = require(data)
local cells, CELL = Scenery.Cells, Scenery.Cell
local player = Players.LocalPlayer

local folder = Instance.new("Folder")
folder.Name = "Scenery"
folder.Parent = workspace

local looks = {}
local MATERIALS = {}
for _, m in ipairs(Enum.Material:GetEnumItems()) do MATERIALS[m.Value] = m end
for i, l in ipairs(Scenery.Looks) do
	looks[i] = {
		shape = l[1],
		color = Color3.fromRGB(math.floor(l[2] / 65536), math.floor(l[2] / 256) % 256, l[2] % 256),
		material = MATERIALS[l[3]] or Enum.Material.SmoothPlastic,
		clear = l[4],
		solid = l[5],
		shadow = l[6],
		tar = TAR[l[2]] and not l[5],
	}
end

local AWAY = CFrame.new(0, 9000, 0)
local spare = { B = {}, W = {}, S = {}, C = {} }
local SHAPES = { B = Enum.PartType.Block, S = Enum.PartType.Ball, C = Enum.PartType.Cylinder }
local PATCH = { shape = "B", color = PATCH_COLOR, material = Enum.Material.Asphalt, clear = 0, solid = false, shadow = false }
local LID = { shape = "C", color = LID_COLOR, material = Enum.Material.DiamondPlate, clear = 0, solid = false, shadow = false }
local function put(look, size, cf, own)
	local list = spare[look.shape]
	local p = list[#list]
	if p then
		list[#list] = nil
	else
		p = Instance.new(look.shape == "W" and "WedgePart" or "Part")
		if look.shape ~= "W" then p.Shape = SHAPES[look.shape] end
		p.Name = look.shape
		p.Anchored = true
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = folder
	end
	p.Size = size
	p.Color = look.color
	p.Material = look.material
	p.Transparency = look.clear
	p.CanCollide = look.solid
	p.CanQuery = look.solid
	p.CastShadow = look.shadow
	p.CFrame = cf
	own[#own + 1] = p
end
-- Repaired spots and manhole lids on a long piece of road. Where they are follows from where the piece lies, so they stay put.
local function wear(x, z, size, cf, own)
	local seed = math.floor(math.abs(x * 7 + z * 13))
	for k = 1, math.min(4, math.floor((size.X + seed % PATCH_EVERY) / PATCH_EVERY)) do
		local r = seed * 31 + k * 977
		local along, across = (r % 101 / 100 - 0.5) * (size.X - 16), (r % 89 / 88 - 0.5) * (size.Z - 9)
		if r % 4 == 0 then
			put(LID, Vector3.new(0.04, 2.3, 2.3), cf * CFrame.new(along, size.Y / 2 + 0.025, across) * CFrame.Angles(0, 0, math.pi / 2), own)
		else
			put(PATCH, Vector3.new(5 + r % 9, 0.04, 3 + r % 5), cf * CFrame.new(along, size.Y / 2 + 0.025, across), own)
		end
	end
end
local function place(line, own)
	local v = {}
	for word in line:gmatch("%S+") do v[#v + 1] = tonumber(word) end
	local look = looks[v[1]]
	local size = Vector3.new(v[5], v[6], v[7])
	local lift = look.tar and math.floor(math.abs(v[2] + v[4])) % 3 * 0.01 or 0
	local cf = CFrame.new(v[2], v[3] + lift, v[4]) * CFrame.fromOrientation(v[9] or 0, v[8], v[10] or 0)
	put(look, size, cf, own)
	if look.tar and look.shape == "B" and v[5] >= 24 and v[7] >= 14 then wear(v[2], v[4], size, cf, own) end
end

local shown, waiting = {}, {} -- the parts of each list that is drawn; the lists still to draw, nearest last
local function hide(key)
	for _, p in ipairs(shown[key].parts) do
		p.CFrame = AWAY
		local list = spare[p.Name]
		list[#list + 1] = p
	end
	shown[key] = nil
end
local slack = 1 -- what is drawn stays a little longer than it takes to appear; 0 for a moment after a change to Low
local function look(x, z)
	for key, list in pairs(shown) do
		local dx, dz = (list.i + 0.5) * CELL - x, (list.j + 0.5) * CELL - z
		if math.sqrt(dx * dx + dz * dz) > (list.level == 1 and FAR or NEAR) + 200 * slack then hide(key) end
	end
	waiting = {}
	local r = math.ceil(FAR / CELL)
	local ci, cj = math.floor(x / CELL), math.floor(z / CELL)
	for i = ci - r, ci + r do
		for j = cj - r, cj + r do
			local dx, dz = (i + 0.5) * CELL - x, (j + 0.5) * CELL - z
			local d = math.sqrt(dx * dx + dz * dz)
			for level, reach in ipairs({ FAR, NEAR }) do
				local key = i .. "," .. j .. "/" .. level
				while d < reach and cells[key] do -- a crowded cell goes on in a list with a + behind its name
					if not (shown[key] and shown[key].done) then waiting[#waiting + 1] = { key = key, d = d + level, i = i, j = j, level = level } end
					key = key .. "+"
				end
			end
		end
	end
	table.sort(waiting, function(a, b) return a.d > b.d end)
end

local lastX, lastZ
RunService.Heartbeat:Connect(function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local x, z = root.Position.X, root.Position.Z
	local wanted = player:GetAttribute("Graphics") or "High"
	if wanted ~= level then
		level, lastX = wanted, nil -- look again now
		FAR, NEAR = table.unpack(REACH[level])
		slack = 0
	end
	if not lastX or math.abs(x - lastX) + math.abs(z - lastZ) > 40 then
		lastX, lastZ = x, z
		look(x, z)
		slack = 1
	end
	local left, started = PER_FRAME, os.clock()
	while left > 0 and #waiting > 0 and os.clock() - started < SECONDS do
		local cell = waiting[#waiting]
		local list = shown[cell.key]
		if not list then
			list = { at = 1, parts = {}, i = cell.i, j = cell.j, level = cell.level }
			shown[cell.key] = list
		end
		local text = cells[cell.key]
		local stop = text:find("\n", list.at, true)
		if stop then
			if stop > list.at then place(text:sub(list.at, stop - 1), list.parts) end
			list.at = stop + 1
			left = left - 1
		else
			list.done = true
			waiting[#waiting] = nil
		end
	end
end)
