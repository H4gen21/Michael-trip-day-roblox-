-- The motorbikes a player can pick. Their looks come from VehicleModels; how they ride is the same for all.
local VehicleModels = require(game:GetService("ReplicatedStorage"):WaitForChild("VehicleModels"))
local Bikes = { Order = { "Scoopy2017", "Vario125" }, Default = "Scoopy2017" }

function Bikes.valid(id)
	for _, known in ipairs(Bikes.Order) do
		if id == known then return true end
	end
	return false
end
function Bikes.name(id) return VehicleModels[id].Name end
-- Top of the rider's seat, from the ground between the wheels
function Bikes.seat(id)
	local s = VehicleModels[id].Seat
	return CFrame.new(s.x, s.y, s.z)
end
-- New parts for a bike, each with its place from the ground between the wheels: { part, place }
function Bikes.parts(id)
	local made = {}
	for i, d in ipairs(VehicleModels[id].Parts) do
		local p
		if d.Shape == "Wedge" then
			p = Instance.new("WedgePart")
		else
			p = Instance.new("Part")
			p.Shape = Enum.PartType[d.Shape]
		end
		p.Name = d.Name
		p.Size = Vector3.new(d.sx, d.sy, d.sz)
		p.Color = Color3.fromRGB(d.r, d.g, d.b)
		p.Transparency = d.Transparency or 0
		p.Material = Enum.Material[d.Material or "SmoothPlastic"]
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		p.CastShadow = d.sx * d.sy * d.sz > 0.3
		made[i] = { p, CFrame.new(d.x, d.y, d.z) * CFrame.Angles(math.rad(d.rx or 0), math.rad(d.ry or 0), math.rad(d.rz or 0)) }
	end
	return made
end

return Bikes
