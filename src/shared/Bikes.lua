-- The motorbikes a player can pick. Their looks come from VehicleModels; how they ride from VehicleSpecs and Riding.
-- On maps with bus lines a player can also drive a Transjakarta bus: its id is "Bus/" and the id of the line in BusData.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VehicleModels = require(ReplicatedStorage:WaitForChild("VehicleModels"))
local Meshes = require(ReplicatedStorage:WaitForChild("VehicleMeshes"))
local Bikes = { Order = { "Scoopy2017", "Vario125", "NMAX", "XSR155", "ZX25R" }, Default = "Scoopy2017" }

function Bikes.valid(id)
	for _, known in ipairs(Bikes.Order) do
		if id == known then return true end
	end
	return Bikes.bus(id) ~= nil
end
-- The bus line of an id, or nil for a motorbike
function Bikes.bus(id)
	local wanted = type(id) == "string" and id:match("^Bus/(.+)$")
	local data = wanted and ReplicatedStorage:FindFirstChild("BusData")
	for _, line in ipairs(data and require(data).Lines or {}) do
		if line.id == wanted then return line end
	end
	return nil
end
function Bikes.name(id)
	local line = Bikes.bus(id)
	return line and line.route .. " bus" or VehicleModels[id].Name
end
-- The names of its horn and its engine
function Bikes.horn(id) return Bikes.bus(id) and "Bus" or id end
function Bikes.engine(id)
	local line = Bikes.bus(id)
	return line and (line.route == "9E" and "BusElectric" or "Bus") or id
end
-- Top of the rider's seat, from the ground between the wheels
function Bikes.seat(id)
	if Bikes.bus(id) then
		local data = require(ReplicatedStorage:FindFirstChild("BusData"))
		return CFrame.new(Vector3.new(0.75, data.Floor + 0.46, -5.12) * data.StudsPerMetre) -- the driver's
	end
	local set = Meshes.get(id, true)
	local s = set and set.Seat or VehicleModels[id].Seat
	return CFrame.new(s.x, s.y, s.z)
end
-- Top of the seat behind the rider, for another player: further back and a little higher
local BEHIND = { Scoopy2017 = { 0.1, 1.3 }, Vario125 = { 0.35, 1.35 }, NMAX = { 0.33, 1.4 }, XSR155 = { 0.26, 1.3 }, ZX25R = { 0.8, 1.3 } }
function Bikes.pillion(id)
	local by = BEHIND[id] or BEHIND[Bikes.Default]
	return Bikes.seat(id) * CFrame.new(0, by[1], by[2])
end
-- Calls back when the store model of a bike arrives after its parts were made: then they have to be made again
function Bikes.later(id, call) Meshes.later(id, call) end
-- The paints a player can pick for a motorbike: { Name, paint = { r, g, b } }. None for a bus: it has those of its line.
function Bikes.paints(id)
	if Bikes.bus(id) or not VehicleModels[id] then return {} end
	local set = Meshes.Sets[id]
	return set and set.Tints or VehicleModels[id].Paints
end
-- The number of the paint a player picked is in this attribute of the player
function Bikes.paintKey(id) return "Paint_" .. id end
function Bikes.paint(player, id)
	local n = player:GetAttribute(Bikes.paintKey(id))
	return type(n) == "number" and Bikes.paints(id)[n] and VehicleModels[id].Paints[n] and n or 1
end
-- New parts for a bike, each with its place from the ground between the wheels: { part, place }
function Bikes.parts(id, number)
	local made = {}
	local paints = VehicleModels[id].Paints
	number = number or 1
	local set, parts = Meshes.get(id, true)
	for i, d in ipairs(set and set.Parts or {}) do
		local p = parts[i]:Clone()
		Meshes.paint(set, d, p, paints, number)
		table.insert(made, { p, CFrame.new(d.x, d.y, d.z) * CFrame.Angles(math.rad(d.rx), math.rad(d.ry), math.rad(d.rz)) })
	end
	for _, d in ipairs(VehicleModels[id].Parts) do
		local mx, my, mz = 0, 0, 0
		if set then mx, my, mz = Meshes.keeps(set, d.Name) end
		if mx then
			local p
			if d.Shape == "Wedge" then
				p = Instance.new("WedgePart")
			else
				p = Instance.new("Part")
				p.Shape = Enum.PartType[d.Shape == "Egg" and "Block" or d.Shape]
				if d.Shape == "Egg" then VehicleModels.round(p) end
			end
			p.Name = d.Name
			p.Size = Vector3.new(d.sx, d.sy, d.sz)
			local c = d.Slot and paints[number][d.Slot] or { d.r, d.g, d.b }
			p.Color = Color3.fromRGB(c[1], c[2], c[3])
			p.Transparency = d.Transparency or 0
			p.Material = Enum.Material[d.Material or "SmoothPlastic"]
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
			p.CastShadow = d.sx * d.sy * d.sz > 0.3
			table.insert(made, { p, CFrame.new(d.x + mx, d.y + my, d.z + mz) * CFrame.Angles(math.rad(d.rx or 0), math.rad(d.ry or 0), math.rad(d.rz or 0)) })
		end
	end
	return made
end

return Bikes
