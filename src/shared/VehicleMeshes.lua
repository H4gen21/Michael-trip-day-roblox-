-- Models from the Roblox Creator Store that take the place of the part-built looks in VehicleModels. Only numbers are kept
-- here: the meshes load from Roblox when the game starts. A vehicle whose meshes are not here (yet), or that Roblox has
-- taken down, keeps its part-built look, so the game never depends on them.
-- Sets[id] = {
--   Keep = name patterns of the part-built parts that stay, such as the turn signals
--   Player = true if it is too heavy for the traffic and only goes on the player's own bike
--   Parts = { { Name, Mesh, sx, sy, sz, r, g, b, x, y, z, rx, ry, rz, Texture, Slot, Core, Material, Transparency, Shine } }
-- } -- studs and degrees, from the ground between the wheels, just like VehicleModels
local AssetService = game:GetService("AssetService")
local VehicleMeshes = { Sets = {} }

local loaded = {} -- id: { part to copy, for each of its Parts }, once all of them are there

local function load(id, set)
	local byMesh, made = {}, {} -- a wheel is used four times but loads once
	for i, d in ipairs(set.Parts) do
		if not byMesh[d.Mesh] then
			byMesh[d.Mesh] = AssetService:CreateMeshPartAsync(Content.fromUri("rbxassetid://" .. d.Mesh), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
				RenderFidelity = Enum.RenderFidelity.Automatic, -- simpler shapes further away
			})
		end
		local p = byMesh[d.Mesh]:Clone()
		p.Name, p.Size = d.Name, Vector3.new(d.sx, d.sy, d.sz)
		p.Color = Color3.fromRGB(d.r, d.g, d.b)
		p.TextureID = d.Texture and "rbxassetid://" .. d.Texture or ""
		p.Material = Enum.Material[d.Material or "SmoothPlastic"]
		p.Transparency, p.Reflectance = d.Transparency or 0, d.Shine or 0
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		made[i] = p
	end
	loaded[id] = made
end
for id, set in pairs(VehicleMeshes.Sets) do
	task.spawn(function()
		local ok, problem = pcall(load, id, set)
		if not ok then warn("The store model of " .. id .. " did not load, so it keeps its own look: " .. tostring(problem)) end
	end)
end

-- The set of a vehicle and the parts to copy for it, or nil if it has to be built from parts
function VehicleMeshes.get(id, player)
	local set = VehicleMeshes.Sets[id]
	if not set or not loaded[id] or (set.Player and not player) then return nil end
	return set, loaded[id]
end
-- Whether a part-built part stays next to the meshes
function VehicleMeshes.keeps(set, name)
	for _, pattern in ipairs(set.Keep or {}) do
		if name:find(pattern) then return true end
	end
	return false
end

return VehicleMeshes
