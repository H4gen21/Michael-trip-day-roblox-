-- The motorbikes and the cars a player can pick. Their looks come from VehicleModels; how they ride from VehicleSpecs, Riding and Driving.
-- On maps with bus lines a player can also drive a Transjakarta bus: its id is "Bus/" and the id of the line in BusData.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VehicleModels = require(ReplicatedStorage:WaitForChild("VehicleModels"))
local Meshes = require(ReplicatedStorage:WaitForChild("VehicleMeshes"))
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local Bikes = { Order = { "Scoopy2017", "Beat", "Vario125", "NMAX", "XSR155", "ZX25R", "Xpander", "Xenia", "Calya", "Brio", "Ayla", "Pajero" }, Default = "Scoopy2017" }

local M = 1 / 0.28
local function colour(name, r, g, b) return { Name = name, paint = { r, g, b }, accent = { 26, 26, 29 } } end
local WHITE, BLACK, SILVER, GREY = colour("White", 240, 240, 238), colour("Black", 24, 25, 28), colour("Silver", 176, 179, 184), colour("Grey", 84, 87, 93)
-- The cars. eye: of the driver, in metres from the ground between the wheels; the driver sits on the right. mass: in kg.
-- paints: the colours to pick from; the traffic has its own, with the common ones more often
local CARS = {
	Xpander = { eye = { 0.36, 1.38, -0.25 }, mass = 1240, paints = { WHITE, BLACK, SILVER, GREY, colour("Red", 150, 20, 26), colour("Bronze", 110, 92, 72) } },
	Xenia = { eye = { 0.34, 1.34, -0.25 }, mass = 1120, paints = { WHITE, BLACK, SILVER, GREY, colour("Red brown", 110, 40, 34), colour("Blue", 34, 62, 120) } },
	Calya = { eye = { 0.34, 1.24, -0.2 }, mass = 1000, paints = { colour("Orange", 240, 112, 30), WHITE, BLACK, SILVER, colour("Red", 180, 26, 30), colour("Bronze", 110, 92, 72) } },
	Brio = { eye = { 0.33, 1.17, 0 }, mass = 950, paints = { colour("Lime", 200, 214, 40), colour("Orange", 226, 84, 28), WHITE, BLACK, GREY, colour("Red", 190, 20, 28) } },
	Ayla = { eye = { 0.33, 1.2, -0.1 }, mass = 850, paints = { colour("Yellow", 226, 196, 30), colour("Red", 186, 22, 28), colour("Orange", 220, 96, 28), WHITE, BLACK, SILVER } },
	Pajero = { eye = { 0.38, 1.5, -0.2 }, mass = 2000, paints = { BLACK, WHITE, GREY, SILVER, colour("Grey brown", 88, 84, 80), colour("Red", 120, 20, 24) } },
}
local EYES = 0.72 -- metres from the top of the seat to the eyes of a rider, see RiderSize
-- What the other scripts need to know of a car, in studs, or nil for anything else: { eye, wheel (the middle of the
-- steering wheel), seats (of the passengers: in front, behind left and right), width, length, height, axles, mass }
local known = {}
function Bikes.car(id)
	local c = CARS[id]
	if not c then return nil end
	if not known[id] then
		local model = VehicleModels[id]
		local eye = Vector3.new(c.eye[1], c.eye[2], c.eye[3]) * M
		local seat = eye + Vector3.new(0, -EYES, 0.1) * M
		known[id] = {
			eye = eye, seat = seat, wheel = eye + Vector3.new(0, -0.3, -0.5) * M,
			seats = { Vector3.new(-seat.X, seat.Y, seat.Z), Vector3.new(-seat.X, seat.Y, seat.Z + 0.85 * M), Vector3.new(seat.X, seat.Y, seat.Z + 0.85 * M) },
			width = model.Width, length = model.Length, height = model.Height, axles = VehicleSpecs.of(id).axles * M, mass = c.mass,
		}
	end
	return known[id]
end
-- "bike", "car" or "bus": what a player needs a new vehicle for
function Bikes.kind(id) return Bikes.bus(id) and "bus" or CARS[id] and "car" or "bike" end
-- The name of that for the player
local WORDS = { bike = "motorbike", car = "car", bus = "bus" }
function Bikes.word(id) return WORDS[Bikes.kind(id)] end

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
	if CARS[id] then return CFrame.new(Bikes.car(id).seat) end
	local set = Meshes.get(id, true)
	local s = set and set.Seat or VehicleModels[id].Seat
	return CFrame.new(s.x, s.y, s.z)
end
-- Top of the seat behind the rider, for another player: further back and a little higher
local BEHIND = { Scoopy2017 = { 0.1, 1.3 }, Beat = { 0.28, 1.1 }, Vario125 = { 0.35, 1.35 }, NMAX = { 0.33, 1.4 }, XSR155 = { 0.26, 1.3 }, ZX25R = { 0.88, 1.3 } }
function Bikes.pillion(id)
	local by = BEHIND[id] or BEHIND[Bikes.Default]
	return Bikes.seat(id) * CFrame.new(0, by[1], by[2])
end
-- Calls back when the store model of a bike arrives after its parts were made: then they have to be made again
function Bikes.later(id, call) Meshes.later(id, call) end
function Bikes.coming(id) return Meshes.coming(id) end -- whether that can still happen
-- How much of it is there: 1 once it can be made, or if nothing has to come. And whether Roblox refuses to give it
function Bikes.progress(id)
	local here, all, ready = Meshes.progress(id)
	return ready and 1 or math.min(here / math.max(all, 1), 0.99), Meshes.refused(id)
end
-- The paints a player can pick for a motorbike or a car: { Name, paint = { r, g, b } }. None for a bus: it has those of its line.
function Bikes.paints(id)
	if Bikes.bus(id) or not VehicleModels[id] then return {} end
	if CARS[id] then return CARS[id].paints end
	local set = Meshes.Sets[id]
	return set and set.Tints or VehicleModels[id].Paints
end
-- The number of the paint a player picked is in this attribute of the player
function Bikes.paintKey(id) return "Paint_" .. id end
function Bikes.paint(player, id)
	local n = player:GetAttribute(Bikes.paintKey(id))
	return type(n) == "number" and Bikes.paints(id)[n] and (CARS[id] or VehicleModels[id].Paints[n]) and n or 1
end
-- New parts for a bike, each with its place from the ground between the wheels: { part, place }
function Bikes.parts(id, number)
	local made = {}
	local paints = CARS[id] and CARS[id].paints or VehicleModels[id].Paints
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
			p.Transparency, p.Reflectance = d.Transparency or 0, d.Shine or 0
			p.Material = Enum.Material[d.Material or "SmoothPlastic"]
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
			p.CastShadow = d.sx * d.sy * d.sz > 0.3
			table.insert(made, { p, CFrame.new(d.x + mx, d.y + my, d.z + mz) * CFrame.Angles(math.rad(d.rx or 0), math.rad(d.ry or 0), math.rad(d.rz or 0)) })
		end
	end
	if CARS[id] then
		-- Not to be seen: what the driver holds and stands on (RiderPose), and the lamps of the turn signals (TurnSignals)
		local car = Bikes.car(id)
		local function add(name, x, y, z, sx, sy, sz)
			local p = Instance.new("Part")
			p.Name, p.Size, p.Transparency = name, Vector3.new(sx, sy, sz), 1
			p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.CastShadow = false, false, false, true, false
			table.insert(made, { p, CFrame.new(x, y, z) })
		end
		add("Floor", car.seat.X, car.seat.Y - 0.3 * M, car.seat.Z - 0.62 * M, 1.4, 0.1, 1)
		for side = -1, 1, 2 do
			add("Grip", car.wheel.X + side * 0.17 * M, car.wheel.Y, car.wheel.Z, 0.3, 0.1, 0.1)
			add("Signal", side * car.width * 0.42, 0.72 * M, -car.length / 2 + 0.1 * M, 0.2, 0.2, 0.2)
			add("Rear signal", side * car.width * 0.44, 0.9 * M, car.length / 2 - 0.05 * M, 0.2, 0.2, 0.2)
		end
	end
	return made
end

return Bikes
