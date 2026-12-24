-- Where "Skip ahead" goes, besides the starts of the sections in the map's own data. A place with the name of a section
-- moves the start of that section. Only rides that pass a place get it.
local Route = require(game:GetService("ReplicatedStorage"):WaitForChild("RouteData"))
local Places = {
	-- just past the junction with lights where Graha Raya ends: the first street after it
	{ name = "Ciledug", street = "Jalan KH. Hasyim Ashari", after = 50 },
	-- after the left turn off Jalan HOS Cokroaminoto, going down; the street begins with the 34 m of the turn
	{ name = "Jl. Dr. Sutomo", street = "Jalan Dokter Sutomo", after = 35 },
}

local Module = {}
-- The sections of a ride with these places among them, in riding order
function Module.sections(points, sections)
	local all = {}
	for _, s in ipairs(sections) do table.insert(all, { name = s.name, point = s.point }) end
	if #all < 2 then return all end -- a ride without places to skip to
	for _, place in ipairs(Places) do
		local at, gone = nil, 0 -- metres since the street began
		for i, p in ipairs(points) do
			if at or p.name == place.street then
				if at then gone = gone + math.sqrt((p.x - points[i - 1].x) ^ 2 + (p.z - points[i - 1].z) ^ 2) / Route.StudsPerMetre end
				at = i
				if gone >= place.after then break end
			end
		end
		if at then
			local known
			for _, s in ipairs(all) do if s.name == place.name then known = s end end
			if known then known.point = at else table.insert(all, { name = place.name, point = at }) end
		end
	end
	table.sort(all, function(a, b) return a.point < b.point end)
	return all
end
return Module
