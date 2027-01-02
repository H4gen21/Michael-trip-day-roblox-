-- The vehicles of the traffic, for both sides. The server only knows what each one is and where it goes. How it looks is
-- written down in a few numbers (its look), so that every player's side builds exactly the same vehicle from it.
-- Also packs where the vehicles are into small messages, sent to each player ten times a second.
local BIKE_TYPES = { Vario125 = 30, Vario150 = 20, Scoopy2017 = 28, NMAX = 22 } -- how common each one is
local CAR_TYPES = { Xpander = 16, Xenia = 17, Pajero = 9, Calya = 15, Ayla = 12, Brio = 12, Carry = 4, CarrySacks = 3, CarryTarpaulin = 3, Angkot = 9 }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Models = require(ReplicatedStorage:WaitForChild("VehicleModels"))
local Meshes = require(ReplicatedStorage:WaitForChild("VehicleMeshes"))
local Horns = require(ReplicatedStorage:WaitForChild("Horns"))
local M = Route.StudsPerMetre

local Vehicles = {}

local function draw(weights) -- a random key, by weight; sorted so that a seed always gives the same
	local keys, total = {}, 0
	for k, w in pairs(weights) do
		table.insert(keys, k)
		total = total + w
	end
	table.sort(keys)
	local r = math.random() * total
	for _, k in ipairs(keys) do
		r = r - weights[k]
		if r <= 0 then return k end
	end
	return keys[#keys]
end

-- A look: { type, rider or "", then pairs of a model on top of it and the number of its paint }
local function paint(model) return math.random(#model.Paints) end
function Vehicles.newLook(kind, rider)
	local bike = kind == "Motorbike"
	local type_ = draw(bike and BIKE_TYPES or CAR_TYPES)
	local look = { type_, bike and rider or "", paint(Models[type_]) }
	local function wear(name)
		table.insert(look, name)
		table.insert(look, paint(Models.Riders[name]))
	end
	if bike then
		wear(rider == "Ojol" and math.random() < 0.45 and "OjolBand" or rider)
		if rider == "Ojol" then
			local r = math.random()
			if r < 0.35 then wear("Passenger") elseif r < 0.6 then wear("Box") end
		end
	end
	return look
end

-- What everyone has to know about a vehicle, without its parts. Width and length in metres; size: the plain box the player
-- can bump into, in studs. Its flat sides start low, so a wheel cannot climb it.
function Vehicles.describe(look)
	local model = Models[look[1]]
	local bike = look[2] ~= ""
	local v = { look = look, type = look[1], kind = bike and "Motorbike" or "Car", rider = bike and look[2] or nil, active = false }
	v.width, v.long = model.Width / M, model.Length / M
	local tall = (bike and 1.6 or model.Height / M) - 0.1
	v.size = Vector3.new(bike and 0.6 or v.width, tall, v.long * (bike and 0.85 or 1)) * M
	v.solidAt = CFrame.new(0, (tall / 2 + 0.1) * M, 0)
	v.horn = Horns[v.type] and v.type or v.kind
	return v
end

local function place(d) return CFrame.new(d.x, d.y, d.z) * CFrame.Angles(math.rad(d.rx), math.rad(d.ry), math.rad(d.rz)) end
-- How far off a part is still drawn on a vehicle of the traffic: v.seenTo[part]. Traffic.client has the distances.
--   1 only right beside you: specks, and parts with very many triangles    2 close by    3 small ones of the big parts    4 always
-- v.light has the parts that stand in for those with many triangles, where these are not drawn.
-- In studs: below SPECK a small part has rank 1, and a big one below WHEEL has rank 3. Only parts from SHADE on cast a shadow.
-- On Low, small parts below LITTLE have rank 1 too, and specks are left out.
local SPECK, LITTLE, WHEEL, SHADE = 1, 1.5, 2, 2.3
local function rankOf(d, light, traffic)
	local long = math.max(d.sx, d.sy, d.sz)
	if d.Near and light then return 1 end
	if d.Core then return long < WHEEL and 3 or 4 end
	if traffic == "Low" and long < SPECK then return nil end
	return long < (traffic == "Low" and LITTLE or SPECK) and 1 or 2
end
local DARK_GLASS = Color3.fromRGB(28, 32, 38)
-- Adds the store model of a vehicle, in the paint it was given. traffic: "High" or "Low" for one that only drives by, which is
-- lighter; on Low without gloss and specks, and with dark windows. A wreck and the player's own vehicle have everything.
local function dressMeshes(v, set, parts, model, number, folder, at, traffic)
	local rows, stand
	if traffic then rows, stand = Meshes.light(v.type) end
	local function put(d, p, rank)
		Meshes.paint(set, d, p, model.Paints, number)
		p.Anchored, p.CFrame = true, at
		if rank then
			v.seenTo[p] = rank
			if math.max(d.sx, d.sy, d.sz) < SHADE then p.CastShadow = false end
		end
		if traffic == "Low" then
			Meshes.dull(p)
			if d.Name == "Window" and d.Transparency then p.Transparency, p.Color = 0, DARK_GLASS end
		end
		p.Parent = folder
		table.insert(d.Core and v.big or v.small, p)
		table.insert(d.Core and v.bigAt or v.smallAt, place(d))
	end
	for i, d in ipairs(set.Parts) do
		if not d.Fine then
			local rank = traffic and rankOf(d, rows, traffic)
			if rank or not traffic then put(d, parts[i]:Clone(), rank) end
		end
	end
	for i, d in ipairs(rows or {}) do
		local p = stand[i]:Clone()
		v.light[p] = true
		put(d, p, d.Core and 4 or 2)
	end
end
-- Adds the parts of a model to a vehicle; with a set of meshes, only the ones that stay next to them. Small parts are left out and only big ones cast a shadow, to stay light.
local function dress(v, model, number, folder, at, set)
	local colours = model.Paints[number]
	for _, d in ipairs(model.Parts) do
		local mx, my, mz = 0, 0, 0
		if set then mx, my, mz = Meshes.keeps(set, d.Name) end
		if not d.Fine and mx then
			local c = d.Slot and colours[d.Slot] or { d.r, d.g, d.b }
			local p = Instance.new(d.Shape == "Wedge" and "WedgePart" or "Part")
			p.Name, p.Size, p.Color = d.Name, Vector3.new(d.sx, d.sy, d.sz), Color3.fromRGB(c[1], c[2], c[3])
			if d.Shape == "Ball" or d.Shape == "Cylinder" then p.Shape = Enum.PartType[d.Shape] end
			if d.Shape == "Egg" then Models.round(p) end
			p.Reflectance = d.Shine or 0
			p.Material = d.Material and Enum.Material[d.Material] or Enum.Material.SmoothPlastic
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			p.Transparency = d.Transparency or 0
			p.CastShadow = d.Core == true
			p.CFrame = at
			p.Parent = folder
			table.insert(d.Core and v.big or v.small, p)
			table.insert(d.Core and v.bigAt or v.smallAt, CFrame.new(mx, my, mz) * place(d))
		end
	end
end
-- Makes the parts: big ones that are always there and small ones for close by, and where each belongs on the vehicle
function Vehicles.build(v, folder, at, traffic)
	local look = v.look
	v.big, v.bigAt, v.small, v.smallAt, v.seenTo, v.light = {}, {}, {}, {}, {}, {}
	local model = Models[look[1]]
	local set, parts = Meshes.get(look[1])
	if set then dressMeshes(v, set, parts, model, look[3], folder, at, traffic) end -- first: a crash marks v.big[1]
	dress(v, model, look[3], folder, at, set)
	if v.kind == "Motorbike" then v.people = { big = #v.big, small = #v.small } end -- the parts after these are people, who fall off in a crash
	for i = 4, #look, 2 do dress(v, Models.Riders[look[i]], look[i + 1], folder, at) end
end

-- Messages -----------------------------------------------------------------------------------
-- Roblox drops a message of more than 1000 bytes, so a crowd goes in more than one.
local MOST, ONE, WRECK, HEAD = 58, 14, 21, 10
Vehicles.MOST = MOST
local HALVES = 32767
-- time: on the clock of the lights. list: vehicles from first on, at most MOST. wrecks: the wrecks, or nothing
function Vehicles.pack(time, list, first, wrecks)
	local count = math.min(#list - first + 1, MOST)
	local out = buffer.create(HEAD + count * ONE + #wrecks * WRECK)
	buffer.writef64(out, 0, time)
	buffer.writeu8(out, 8, count)
	buffer.writeu8(out, 9, #wrecks)
	local at = HEAD
	for i = first, first + count - 1 do
		local v = list[i]
		local signal = v.signal ~= 0 and v.signal or v.turning or 0
		buffer.writeu16(out, at, v.id)
		buffer.writeu8(out, at + 2, v.life % 256)
		buffer.writeu8(out, at + 3, (v.dir < 0 and 1 or 0) + (signal + 1) * 2)
		buffer.writeu16(out, at + 4, v.index)
		buffer.writef32(out, at + 6, v.s)
		buffer.writei16(out, at + 10, math.clamp(math.floor(v.side * 1000 + 0.5), -HALVES, HALVES))
		buffer.writeu16(out, at + 12, math.clamp(math.floor(v.speed * 100 + 0.5), 0, 65535))
		at = at + ONE
	end
	for _, v in ipairs(wrecks) do
		local going = v.crash.body.AssemblyLinearVelocity
		buffer.writeu16(out, at, v.id)
		buffer.writeu8(out, at + 2, v.life % 256)
		buffer.writef32(out, at + 3, v.x)
		buffer.writef32(out, at + 7, v.y)
		buffer.writef32(out, at + 11, v.z)
		buffer.writei16(out, at + 15, math.floor(((v.yaw + math.pi) % (2 * math.pi) - math.pi) * 10000))
		buffer.writei16(out, at + 17, math.clamp(math.floor(going.X * 50), -HALVES, HALVES))
		buffer.writei16(out, at + 19, math.clamp(math.floor(going.Z * 50), -HALVES, HALVES))
		at = at + WRECK
	end
	return out
end
-- vehicle(id, life, dir, signal, path, s, side, speed) and wreck(id, life, x, y, z, yaw, vx, vz) are called for each one.
-- Returns the time of the message.
function Vehicles.unpack(data, vehicle, wreck)
	local time = buffer.readf64(data, 0)
	local at = HEAD
	for _ = 1, buffer.readu8(data, 8) do
		local flags = buffer.readu8(data, at + 3)
		vehicle(time, buffer.readu16(data, at), buffer.readu8(data, at + 2), flags % 2 == 1 and -1 or 1, math.floor(flags / 2) % 4 - 1,
			buffer.readu16(data, at + 4), buffer.readf32(data, at + 6), buffer.readi16(data, at + 10) / 1000, buffer.readu16(data, at + 12) / 100)
		at = at + ONE
	end
	for _ = 1, buffer.readu8(data, 9) do
		wreck(time, buffer.readu16(data, at), buffer.readu8(data, at + 2), buffer.readf32(data, at + 3), buffer.readf32(data, at + 7), buffer.readf32(data, at + 11),
			buffer.readi16(data, at + 15) / 10000, buffer.readi16(data, at + 17) / 50, buffer.readi16(data, at + 19) / 50)
		at = at + WRECK
	end
	return time
end

return Vehicles
