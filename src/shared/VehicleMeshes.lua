-- Models from the Roblox Creator Store that take the place of the part-built looks in VehicleModels. Only numbers are kept
-- in the game (VehicleMeshSets): the meshes load from Roblox when it starts. A vehicle whose meshes have not loaded yet, or
-- that Roblox has taken down, keeps its part-built look, so the game never depends on them.
-- Sets[id] = {
--   Parts = like those of VehicleModels, with Mesh, Texture and Tint (the texture takes one of the Tints)
--   Keep = { { name pattern, x, y, z } }: part-built parts that stay, and how far they move
--   Light = { rows }: for the traffic, what takes the place of the rows with "near" further away
--   Seat = where the rider sits, if not where VehicleModels says
--   Other = { [number] = id }: for that paint of a player's own bike another set
--   Player = true if it is too heavy for the traffic and only goes on the player's own bike
-- }
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Sets = require(ReplicatedStorage:WaitForChild("VehicleMeshSets"))
local VehicleMeshes = { Sets = Sets }

local SHAPES = { block = "Block", cylinder = "Cylinder", wedge = "Wedge", egg = "Egg" }
local function read(r)
	local d = {
		Name = r[1], Mesh = r[2] or nil, Texture = r[3] or nil, sx = r[4], sy = r[5], sz = r[6], x = r[7], y = r[8], z = r[9],
		rx = r[10], ry = r[11], rz = r[12], r = r[13], g = r[14], b = r[15],
	}
	for flag in r[16]:gmatch("%S+") do
		if SHAPES[flag] then d.Shape = SHAPES[flag] end
		if flag:sub(1, 5) == "clear" then d.Transparency = tonumber(flag:sub(6)) end
		if flag:sub(1, 5) == "shine" then d.Shine, d.Given = tonumber(flag:sub(6)), true end
		if flag:sub(1, 5) == "round" then d.Round = tonumber(flag:sub(6)) end
		if flag == "core" then d.Core = true end
		if flag == "fine" then d.Fine = true end
		if flag == "near" then d.Near = true end
		if flag == "dark" then d.Dark = true end
		if flag == "tint" then d.Tint = true end
		if flag == "own" then d.Own = true end
		if flag == "paint" then d.Slot, d.Shine = "paint", 0.07 end
		if flag == "accent" then d.Slot = "accent" end
	end
	return d
end
for _, set in pairs(Sets) do
	set.Parts = {}
	for i, r in ipairs(set.Rows) do
		local d = read(r)
		-- Motorbikes (they have a Seat) have more gloss: smaller and rounder, they show less of the sky
		if set.Seat and not d.Given and not d.Texture and (d.Slot == "paint" or not d.Shine and not d.Slot and math.max(d.r, d.g, d.b) > 150) then d.Shine = 0.14 end
		set.Parts[i] = d
	end
	if set.Light then
		for i, r in ipairs(set.Light) do set.Light[i] = read(r) end
	end
end
-- The pickup also drives round with a load: its rows come on top of those of the pickup
for _, id in ipairs({ "CarrySacks", "CarryTarpaulin" }) do
	local set = Sets[id]
	local under = set and Sets[set.On]
	if under then
		local all = {}
		for _, d in ipairs(under.Parts) do table.insert(all, d) end
		for _, d in ipairs(set.Parts) do table.insert(all, d) end
		set.Parts, set.Light = all, under.Light
	end
end

Sets.Vario150 = Sets.Vario125 -- in traffic: the same scooter in other colours

local loaded = {} -- by the list of parts: the part to copy for each of them, once all are there
local waiting = {} -- by the list of parts: what to call then
local byMesh = {} -- by mesh number: the part Roblox made of it. The same wheel is used more than once but loads once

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
local function copy(d)
	if not d.Mesh then return plain(d) end
	local p = byMesh[d.Mesh]
	if not p then -- a small part that Roblox does not give: a speck that nobody sees
		p = Instance.new("Part")
		p.Transparency = 1
		return p
	end
	p = p:Clone()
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
	return p
end
-- The gloss of paint, chrome and alloy wheels: SurfaceAppearances in the folder Finishes, made from Finishes.model.json because a
-- script may not make them in a published game. Without the folder a part keeps its plain mirroring.
local function gloss(p, kind, colour)
	local all = ReplicatedStorage:FindFirstChild("Finishes")
	local s = all and all:FindFirstChild(kind)
	if not s then return end
	s = s:Clone()
	s.Name, s.Color, s.Parent = "Finish", colour, p
	p.Reflectance = 0
end
-- Takes the gloss off again, for the traffic on Low
function VehicleMeshes.dull(p)
	local s = p:FindFirstChild("Finish")
	if s then s:Destroy() end
	p.Reflectance = 0
end
-- Changes the colour of a part, also if it has such a gloss
function VehicleMeshes.tone(p, colour)
	p.Color = colour
	local s = p.ClassName == "MeshPart" and p:FindFirstChild("Finish")
	if s then s.Color = colour end
end
local function kindOf(d)
	if not d.Mesh or d.Tint or d.Transparency or d.Name == "Window" then return nil end
	if d.Slot == "paint" then return "Paint" end
	if d.Texture or d.Slot or not d.Shine then return nil end
	if not d.Given then return math.max(d.r, d.g, d.b) < 215 and math.max(d.r, d.g, d.b) - math.min(d.r, d.g, d.b) < 12 and "Alloy" or "Paint" end -- grey on a motorbike is bare metal
	return d.Shine >= 0.3 and "Chrome" or d.Shine >= 0.1 and "Alloy" or nil
end
local function make(d)
	local p = copy(d)
	local missing = d.Mesh and not byMesh[d.Mesh]
	p.Name, p.Size = d.Name, Vector3.new(d.sx, d.sy, d.sz)
	p.Color = Color3.fromRGB(d.r, d.g, d.b)
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency, p.Reflectance = missing and 1 or d.Transparency or 0, d.Shine or 0
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
	p.CastShadow = d.Core == true and not missing
	if d.Round then p:SetAttribute("Round", d.Round) end
	local kind = not missing and not d.Texture and kindOf(d)
	if kind then gloss(p, kind, p.Color) end
	return p
end
local function finish(parts)
	local made = {}
	for i, d in ipairs(parts) do made[i] = make(d) end
	loaded[parts] = made
	local calls = waiting[parts] or {}
	waiting[parts] = nil
	for _, call in ipairs(calls) do task.spawn(call) end
end

-- Loading. Hundreds of meshes at the same moment are more than Roblox gives in time, so a few go at once, those of the
-- vehicle somebody looks at first. One that fails is asked for again and again: a vehicle never stays part-built for good
-- because of a slow start.
local ATONCE, PATIENCE, TRIES = 96, 30, 5 -- meshes at once; seconds for one; after so many tries a small part may be left out
local possible = pcall(function() assert(AssetService.CreateMeshPartAsync) end)
local order = {} -- the lists of parts still to load, the next one first
local names = {} -- by the list of parts: a vehicle that uses it
local busy, tries, rest, flying = {}, {}, {}, 0
local pump
local function settle(parts) -- true once it is done
	local missing, needed = 0, 0
	for _, d in ipairs(parts) do
		if d.Mesh then
			needed = needed + 1
			if not byMesh[d.Mesh] then
				if d.Core or (tries[d.Mesh] or 0) < TRIES then return false end
				missing = missing + 1
			end
		end
	end
	if missing > needed * 0.1 then return false end
	finish(parts)
	return true
end
local function check()
	for i = #order, 1, -1 do
		local parts = order[i]
		if parts and settle(parts) then
			local at = table.find(order, parts) -- a call that waited may have changed the order
			if at then table.remove(order, at) end
		end
	end
end
local function ask(mesh, id)
	busy[mesh], flying = true, flying + 1
	local over = false
	local function done(p, problem)
		if p then byMesh[mesh] = byMesh[mesh] or p end -- also when it comes too late
		if not over then
			over = true
			busy[mesh], flying = nil, flying - 1
			if not byMesh[mesh] then
				local n = (tries[mesh] or 0) + 1
				local pause = math.min(2 ^ n, 30)
				tries[mesh], rest[mesh] = n, os.clock() + pause
				if n == 3 then warn("Mesh " .. mesh .. " of " .. id .. " does not load yet; trying again: " .. tostring(problem)) end
				task.delay(pause + 0.1, function() pump() end)
			end
		end
		check()
		pump()
	end
	task.delay(PATIENCE, function() if not over then done(nil, "no answer in " .. PATIENCE .. " s") end end)
	task.spawn(function()
		-- Performance: from 250 studs on it has half the triangles and from 500 a quarter. Closer by it is the same
		local ok, p = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. mesh), { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Performance })
		end)
		done(ok and p or nil, p)
	end)
end
local function nextMesh()
	local now = os.clock()
	for _, parts in ipairs(order) do
		for _, d in ipairs(parts) do
			local m = d.Mesh
			if m and not byMesh[m] and not busy[m] and (rest[m] or 0) <= now then return m, names[parts] end
		end
	end
	return nil
end
function pump()
	while flying < ATONCE do
		local mesh, id = nextMesh()
		if not mesh then return end
		ask(mesh, id)
	end
end
local function want(id, parts, first)
	if not possible or loaded[parts] then return end
	local at = table.find(order, parts)
	if at == 1 or (at and not first) then return end
	if at then table.remove(order, at) end
	names[parts] = names[parts] or id
	table.insert(order, first and 1 or #order + 1, parts)
	check() -- its meshes may all be there from others
	pump()
end
-- A player needs all of them soon. The server needs those that somebody drives at once, and a bit later those of the traffic:
-- it makes the wrecks, and a vehicle that had to load when it crashed would turn into the part-built one.
local LATER = 15 -- seconds
if possible then
	task.spawn(function()
		local client = RunService:IsClient()
		if not client then task.wait(LATER) end
		for id, set in pairs(Sets) do
			if client or not set.Player then want(id, set.Parts, false) end
		end
	end)
end

-- The set of a vehicle and the parts to copy for it, or nil if it has to be built from parts. player: for a player's own bike
function VehicleMeshes.get(id, player)
	local set = Sets[id]
	if not set or (set.Player and not player) then return nil end
	if not loaded[set.Parts] then
		want(id, set.Parts, player == true)
		if not loaded[set.Parts] then return nil end
	end
	return set, loaded[set.Parts]
end
-- What a vehicle of the traffic shows further away instead of its parts with Near: the rows of Light and the part to copy for
-- each. Their meshes come from other vehicles; nil until those are there, and empty if this vehicle needs none.
local lights, NONE = {}, {}
function VehicleMeshes.light(id)
	local rows = Sets[id] and Sets[id].Light
	if not rows then return NONE, NONE end
	if not lights[rows] then
		for _, d in ipairs(rows) do if d.Mesh and not byMesh[d.Mesh] then return nil end end
		lights[rows] = {}
		for i, d in ipairs(rows) do lights[rows][i] = make(d) end
	end
	return rows, lights[rows]
end
-- Whether the detailed model of a vehicle can still be expected: a menu then waits for it instead of showing the part-built one
local begun = os.clock()
VehicleMeshes.WAIT = 120 -- seconds from the start
function VehicleMeshes.coming(id)
	local set = Sets[id]
	return possible and set ~= nil and not loaded[set.Parts] and os.clock() - begun < VehicleMeshes.WAIT
end
-- For a loading screen: how many meshes have arrived and how many there are, of one vehicle or of all of them. ready is true once
-- nothing more is expected: everything is there, or Roblox gives no meshes here
function VehicleMeshes.progress(id)
	local seen, here, all, ready = {}, 0, 0, true
	for name, set in pairs(Sets) do
		if id == nil or name == id then
			ready = ready and (loaded[set.Parts] ~= nil or not possible)
			for _, d in ipairs(set.Parts) do
				if d.Mesh and not seen[d.Mesh] then
					seen[d.Mesh], all = true, all + 1
					if byMesh[d.Mesh] or loaded[set.Parts] then here = here + 1 end
				end
			end
		end
	end
	return here, all, ready
end
-- Whether Roblox keeps refusing meshes this vehicle cannot do without, as it does to a Studio that is no longer signed in
local REFUSED = 3 -- times
function VehicleMeshes.refused(id)
	local set = Sets[id]
	if not possible or not set or loaded[set.Parts] then return false end
	local failing, needed = 0, 0
	for _, d in ipairs(set.Parts) do
		if d.Mesh then
			needed = needed + 1
			if not byMesh[d.Mesh] and (tries[d.Mesh] or 0) >= REFUSED then failing = failing + 1 end
		end
	end
	return failing > needed * 0.1
end
-- Calls back once the meshes of a vehicle are there, if they still have to come
function VehicleMeshes.later(id, call)
	local set = Sets[id]
	if not set or loaded[set.Parts] then return end
	waiting[set.Parts] = waiting[set.Parts] or {}
	table.insert(waiting[set.Parts], call)
	want(id, set.Parts, false)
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
	local dark = d.Dark and paints[number] and paints[number].dark
	if dark then
		if d.Texture then p.TextureID = "" end
		VehicleMeshes.tone(p, Color3.fromRGB(dark[1], dark[2], dark[3]))
		if p.Reflectance > 0 then p.Reflectance = 0.02 end
	elseif d.Tint then
		local mesh, t = p:FindFirstChild("Tinted"), set.Tints[(number - 1) % #set.Tints + 1]
		if mesh then mesh.VertexColor = Vector3.new(t[1], t[2], t[3]) end
	elseif d.Slot and not (d.Own and number == 1) then
		local c = paints[number][d.Slot]
		if c then
			VehicleMeshes.tone(p, Color3.fromRGB(c[1], c[2], c[3]))
			if d.Own and kindOf(d) then gloss(p, kindOf(d), p.Color) end -- in its first colour it has a picture instead
			if p.Reflectance > 0 then p.Reflectance = (d.Shine or 0) * math.max(c[1], c[2], c[3]) / 255 end -- the sky in it would make black paint grey
		end
		if d.Own then p.TextureID = "" end
	end
end

return VehicleMeshes
