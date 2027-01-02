-- Models from the Roblox Creator Store that take the place of the part-built looks in VehicleModels. Only numbers are kept
-- in the game (VehicleMeshSets): the meshes load from Roblox when it starts. A vehicle whose meshes have not loaded yet, or
-- that Roblox has taken down, keeps its part-built look, so the game never depends on them.
-- Sets[id] = {
--   Parts = like those of VehicleModels, with Mesh, Texture and Tint (the texture takes one of the Tints)
--   Keep = { { name pattern, x, y, z } }: part-built parts that stay, and how far they move
--   Seat = where the rider sits, if not where VehicleModels says
--   Player = true if it is too heavy for the traffic and only goes on the player's own bike
-- }
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Sets = require(ReplicatedStorage:WaitForChild("VehicleMeshSets"))
local VehicleMeshes = { Sets = Sets }

local SHAPES = { block = "Block", cylinder = "Cylinder", wedge = "Wedge", egg = "Egg" }
for _, set in pairs(Sets) do
	set.Parts = {}
	for i, r in ipairs(set.Rows) do
		local d = {
			Name = r[1], Mesh = r[2] or nil, Texture = r[3] or nil, sx = r[4], sy = r[5], sz = r[6], x = r[7], y = r[8], z = r[9],
			rx = r[10], ry = r[11], rz = r[12], r = r[13], g = r[14], b = r[15],
		}
		for flag in r[16]:gmatch("%S+") do
			if SHAPES[flag] then d.Shape = SHAPES[flag] end
			if flag:sub(1, 5) == "clear" then d.Transparency = tonumber(flag:sub(6)) end
			if flag:sub(1, 5) == "shine" then d.Shine = tonumber(flag:sub(6)) end
			if flag == "core" then d.Core = true end
			if flag == "fine" then d.Fine = true end
			if flag == "tint" then d.Tint = true end
			if flag == "own" then d.Own = true end
			if flag == "paint" then d.Slot, d.Shine = "paint", 0.07 end
			if flag == "accent" then d.Slot = "accent" end
		end
		set.Parts[i] = d
	end
end
-- The pickup also drives round with a load, which is part-built
for _, id in ipairs({ "CarrySacks", "CarryTarpaulin" }) do Sets[id] = Sets.Carry and { Parts = Sets.Carry.Parts, Keep = { { "^Load$", 0, 0, 0 } } } end

local loaded = {} -- by the list of parts: the part to copy for each of them, once all are there
local waiting = {} -- by the list of parts: what to call then
local byMesh = {} -- the same wheel is used more than once but loads once

local function plain(d)
	local p = Instance.new(d.Shape == "Wedge" and "WedgePart" or "Part")
	if d.Shape == "Cylinder" then p.Shape = Enum.PartType.Cylinder end
	if d.Shape == "Egg" then
		local round = Instance.new("SpecialMesh")
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = p
	end
	return p
end
local function fetch(parts) -- all at the same time: one after another takes most of a minute
	local pending, problem = 0, nil
	for _, d in ipairs(parts) do
		if d.Mesh and not byMesh[d.Mesh] then
			byMesh[d.Mesh] = true -- on its way
			pending = pending + 1
			task.spawn(function()
				local ok, p = pcall(function()
					return AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. d.Mesh), { CollisionFidelity = Enum.CollisionFidelity.Box })
				end)
				if ok and p then byMesh[d.Mesh] = p else byMesh[d.Mesh], problem = nil, p or "no mesh" end
				pending = pending - 1
			end)
		end
	end
	for _ = 1, 600 do
		if pending == 0 then break end
		task.wait(0.1)
	end
	if problem or pending > 0 then error(tostring(problem or "it took too long"), 0) end
end
local function load(parts)
	fetch(parts)
	local made = {}
	for i, d in ipairs(parts) do
		local p
		if not d.Mesh then
			p = plain(d)
		else
			while byMesh[d.Mesh] == true do task.wait(0.1) end -- another vehicle asked for the same one
			if not byMesh[d.Mesh] then error("no mesh " .. d.Mesh, 0) end
			p = byMesh[d.Mesh]:Clone()
			if d.Tint then -- only this older kind of mesh can change the colours of its texture
				local native = p.MeshSize
				p = Instance.new("Part")
				local mesh = Instance.new("SpecialMesh")
				mesh.Name, mesh.MeshType, mesh.MeshId = "Tinted", Enum.MeshType.FileMesh, "rbxassetid://" .. d.Mesh
				mesh.TextureId = "rbxassetid://" .. d.Texture
				mesh.Scale = Vector3.new(d.sx / native.X, d.sy / native.Y, d.sz / native.Z)
				mesh.Parent = p
			elseif d.Texture then
				p.TextureID = "rbxassetid://" .. d.Texture
			end
		end
		p.Name, p.Size = d.Name, Vector3.new(d.sx, d.sy, d.sz)
		p.Color = Color3.fromRGB(d.r, d.g, d.b)
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency, p.Reflectance = d.Transparency or 0, d.Shine or 0
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		p.CastShadow = d.Core == true
		made[i] = p
	end
	loaded[parts] = made
	for _, call in ipairs(waiting[parts] or {}) do task.spawn(call) end
	waiting[parts] = nil
end
local started = {}
for id, set in pairs(Sets) do
	if not started[set.Parts] then
		started[set.Parts] = true
		task.spawn(function()
			local ok, problem = pcall(load, set.Parts)
			if not ok then warn("The store model of " .. id .. " did not load, so it keeps its part-built look: " .. tostring(problem)) end
		end)
	end
end

-- The set of a vehicle and the parts to copy for it, or nil if it has to be built from parts. player: for a player's own bike
function VehicleMeshes.get(id, player)
	local set = Sets[id]
	if not set or not loaded[set.Parts] or (set.Player and not player) then return nil end
	return set, loaded[set.Parts]
end
-- Calls back once the meshes of a vehicle are there, if they still have to come
function VehicleMeshes.later(id, call)
	local set = Sets[id]
	if not set or loaded[set.Parts] then return end
	waiting[set.Parts] = waiting[set.Parts] or {}
	table.insert(waiting[set.Parts], call)
end
-- Where a part-built part goes next to the meshes: how far it moves, or nil if the meshes take its place
function VehicleMeshes.keeps(set, name)
	for _, k in ipairs(set.Keep or {}) do
		if name:find(k[1]) then return k[2], k[3], k[4] end
	end
	return nil
end
-- Puts a paint on the copy p of the part d. paints: those of VehicleModels
function VehicleMeshes.paint(set, d, p, paints, number)
	if d.Tint then
		local mesh, t = p:FindFirstChild("Tinted"), set.Tints[(number - 1) % #set.Tints + 1]
		if mesh then mesh.VertexColor = Vector3.new(t[1], t[2], t[3]) end
	elseif d.Slot and not (d.Own and number == 1) then
		local c = paints[number][d.Slot]
		if c then
			p.Color = Color3.fromRGB(c[1], c[2], c[3])
			p.Reflectance = (d.Shine or 0) * math.max(c[1], c[2], c[3]) / 255 -- the sky in it would make black paint grey
		end
		if d.Own then p.TextureID = "" end
	end
end

return VehicleMeshes
