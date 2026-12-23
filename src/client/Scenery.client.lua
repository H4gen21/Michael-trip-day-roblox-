-- Builds the small things of the map with everything in it (rails, wires, trees, pavements, side streets, buildings, station
-- fittings) near the player, from the lists in ReplicatedStorage.Scenery. The parts are used again as the player
-- moves on, so a long map costs no more memory than one neighbourhood.
local FAR, NEAR = 900, 430 -- studs: large things, then small ones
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
	}
end

local AWAY = CFrame.new(0, 9000, 0)
local spare = { B = {}, W = {}, S = {}, C = {} }
local SHAPES = { B = Enum.PartType.Block, S = Enum.PartType.Ball, C = Enum.PartType.Cylinder }
local function place(line, own)
	local v = {}
	for word in line:gmatch("%S+") do v[#v + 1] = tonumber(word) end
	local look = looks[v[1]]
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
	p.Size = Vector3.new(v[5], v[6], v[7])
	p.Color = look.color
	p.Material = look.material
	p.Transparency = look.clear
	p.CanCollide = look.solid
	p.CanQuery = look.solid
	p.CastShadow = look.shadow
	p.CFrame = CFrame.new(v[2], v[3], v[4]) * CFrame.fromOrientation(v[9] or 0, v[8], v[10] or 0)
	own[#own + 1] = p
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
local function look(x, z)
	for key, list in pairs(shown) do
		local dx, dz = (list.i + 0.5) * CELL - x, (list.j + 0.5) * CELL - z
		if math.sqrt(dx * dx + dz * dz) > (list.level == 1 and FAR or NEAR) + 200 then hide(key) end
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
	if not lastX or math.abs(x - lastX) + math.abs(z - lastZ) > 40 then
		lastX, lastZ = x, z
		look(x, z)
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
