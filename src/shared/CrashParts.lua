-- What a crash does to a vehicle: how two of them meet, how hard the push is, dents, and turning heads. Used on both sides,
-- by CrashServer for the traffic and by Crash for the player and for what they see, so both come to the same answer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local M = Route.StudsPerMetre
local KMH = M / 3.6

local Parts = {}
-- Change these numbers to tune the crashes. Hits are in km/h of closing speed.
Parts.TOUCH = 5 -- softer than this nothing happens
Parts.FALL = 28 -- from here a motorbike falls over and a car is shoved aside; softer is a bump or a dent
Parts.THROWN = 42 -- from here the player flies off the bike
Parts.WRECK = 60 -- from here parts fly off and a car spins out
Parts.STANDING = 12 -- slower than this you cannot cause a crash, only get bumped
Parts.DOWN = 3.5 -- seconds the player lies on the road
Parts.BOUNCE = 0.15
local SCRAPE = 0.15 -- how much sliding along something adds to a hit
local SLIDE = 0.25
local PLAYER_MASS, BIKE_MASS, CAR_MASS = 180, 180, 1100 -- kg, riders included
local MASS = { Pajero = 2000, Xpander = 1300, Ayla = 850, Brio = 950 }
Parts.PLAYER_MASS = PLAYER_MASS
-- The bus a player can drive: half its length and width in studs, its weight in kg. Nobody flies out of it.
Parts.BUS = { long = 6 * M, wide = 1.25 * M, mass = 12000 }
-- A player's car: as big as its hidden box. It bumps into traffic like any other car, and nobody flies out of it either.
function Parts.carOf(box) return { long = box.Size.Z / 2, wide = box.Size.X / 2, mass = box:GetAttribute("Mass") or CAR_MASS, car = true } end
-- What the player drives, by its hidden box: nil on a motorbike
function Parts.bigOf(box) return box and (box.Name == "Shell" and Parts.carOf(box) or Parts.BUS) or nil end
Parts.BUS_PLOWS = 8 -- km/h: faster than this the driven bus wrecks what it hits and throws it away
Parts.CAR_PLOWS = 4 -- km/h: faster than this a player's car knocks over the motorbikes it hits, and keeps its speed
Parts.CAR_THROW = 0.45 -- how hard it throws them, of what the bus does
-- Whether what the player drives ploughs on through v: the bus through everything, a car through motorbikes. speed: studs/s
function Parts.plows(big, v, speed)
	if not big then return false end
	if big.car then return v.kind == "Motorbike" and speed > Parts.CAR_PLOWS * KMH end
	return speed > math.max(Parts.BUS_PLOWS, Parts.STANDING) * KMH
end

-- Where a vehicle hit by the driven bus flies: (vx, vz) in studs/s. going: the bus's velocity, (lx, lz) the way it faces,
-- (nx, nz) the direction of the hit from the bus to the vehicle, side: 1 if the vehicle is on the right of the bus, -1 left.
-- It goes the way the bus goes and out to that side, faster than the bus, so the bus does not catch it again. Faster with
-- the bus, and capped so that nothing is shot off.
-- part: of that extra speed, for a car.
function Parts.busThrow(going, lx, lz, nx, nz, side, part)
	part = part or 1
	local bus = math.max(going.X * lx + going.Z * lz, 0)
	local kmh = bus / KMH
	local push = math.clamp(8 + kmh * 0.25, 9, 26) * M * part -- on top of the bus's speed
	local away = math.clamp(5 + kmh * 0.18, 6, 16) * M * part
	local len = math.sqrt(nx * nx + nz * nz)
	local dx, dz = len > 0.1 and nx / len or lx, len > 0.1 and nz / len or lz
	local rx, rz = -lz, lx
	local vx = dx * (bus * 0.55 + push) + lx * bus * 0.45 + rx * side * away
	local vz = dz * (bus * 0.55 + push) + lz * bus * 0.45 + rz * side * away
	local speed, cap = math.sqrt(vx * vx + vz * vz), math.max(36 * M, bus * 1.08)
	if speed > cap then vx, vz = vx * cap / speed, vz * cap / speed end
	return vx, vz
end

-- Which side of the bus at (x, z) facing (lx, lz) the vehicle v is on: 1 right, -1 left
function Parts.busSide(v, x, z, lx, lz)
	return ((v.x - x) * -lz + (v.z - z) * lx) < -0.2 * M and -1 or 1
end

local function massOf(v) return v.kind == "Motorbike" and BIKE_MASS or MASS[v.type] or CAR_MASS end
Parts.massOf = massOf

-- Dents ----------------------------------------------------------------------
-- Which parts are vehicle and which are people: the people were added after the first v.people.big and v.people.small
local function eachPart(v, seen)
	for _, list in ipairs({ { v.big, v.bigAt, v.people and v.people.big }, { v.small, v.smallAt, v.people and v.people.small } }) do
		for i, p in ipairs(list[1]) do
			seen(p, list[2][i], list[3] ~= nil and i > list[3], list[2], i)
		end
	end
end
local function volume(p) return p.Size.X * p.Size.Y * p.Size.Z end

-- The glossy parts of the store models take their colour from a Finish, see VehicleMeshes
local function tone(p, colour)
	p.Color = colour
	local s = p:FindFirstChild("Finish")
	if s then s.Color = colour end
end

-- Pushes the panels around a spot inwards. (x, z) is the spot and (nx, nz) the push, both seen from the vehicle.
-- seed: a number, the same for everyone, so that the dents are too.
local function dent(v, x, z, nx, nz, force, seed)
	local luck = Random.new(seed)
	local function between(a, b) return luck:NextNumber(a, b) end
	local deep = math.clamp(force / 70, 0.12, 1.1)
	local reach = 2.5 + deep * 3
	local hurt = v.hurt or { parts = {} }
	v.hurt = hurt
	local spotAt = Vector3.new(x, 0.55 * M, z)
	eachPart(v, function(p, at, person, places, i)
		if person then return end
		local big = math.max(p.Size.X, p.Size.Y, p.Size.Z)
		local away = math.max((at.Position - spotAt).Magnitude - big * 0.35, 0)
		if away > reach then return end
		local much = deep * (1 - away / reach)
		local whole = volume(p) > 60 -- the body itself gives way less than a bumper or a lamp
		if not hurt.parts[p] then hurt.parts[p] = { places = places, i = i, at = at, color = p.Color } end
		local push = much * (whole and 0.35 or 1)
		local turn = whole and 0.02 or 0.35 * much
		places[i] = CFrame.new(nx * push, 0, nz * push) * at * CFrame.Angles(between(-turn, turn), between(-turn, turn), between(-turn, turn))
		if not whole and p.Transparency < 0.5 then
			local c, dark = p.Color, 1 - 0.45 * much
			tone(p, Color3.new(c.R * dark, c.G * dark, c.B * dark))
		end
	end)
	if v.kind ~= "Car" or hurt.scar then return end
	-- A dark crumpled patch where it was hit, on vehicles built from flat parts. The store models are rounded: nothing says where
	-- their paint is, and a patch on the outline hangs in the air in front of it. There the bent and darkened panels show the hit.
	for _, p in ipairs(v.big) do
		if p.ClassName == "MeshPart" then return end
	end
	local along = math.abs(nx) > math.abs(nz)
	local wide = math.clamp(0.4 + deep * 0.7, 0.4, 1.1) * M
	local scar = Instance.new("Part")
	scar.Name, scar.Size, scar.Color = "Dent", Vector3.new(along and 0.2 or wide, 0.32 * M, along and wide or 0.2), Color3.fromRGB(38, 38, 41)
	scar.Material, scar.Transparency = Enum.Material.Metal, 0
	scar.Anchored, scar.CanCollide, scar.CanQuery, scar.CanTouch, scar.CastShadow = true, false, false, false, false
	scar.Parent = v.big[1].Parent
	hurt.scar = scar
	table.insert(v.small, scar)
	table.insert(v.smallAt, CFrame.new(x, 0.62 * M, z) * CFrame.Angles(0, 0, between(-0.12, 0.12)))
end

-- Turns the head of a rider towards a crash they pass. angle is to the left, 0 is straight on.
local HEAD = { Helmet = true, Visor = true, ["Helmet stripe"] = true, Head = true, Hair = true }
local function turnHead(v, angle)
	if not v.people or math.abs(angle - (v.headTurn or 0)) < 0.03 and angle ~= 0 then return end
	if angle == 0 and (v.headTurn or 0) == 0 then return end
	if not v.head then
		v.head = {}
		eachPart(v, function(p, at, person, places, i)
			if person and HEAD[p.Name] then table.insert(v.head, { places = places, i = i, at = at, skull = p.Name == "Helmet" or p.Name == "Head" }) end
		end)
	end
	v.headTurn = angle
	local neck
	for _, h in ipairs(v.head) do if h.skull then neck = h.at.Position end end
	if not neck then return end
	for _, h in ipairs(v.head) do
		h.places[h.i] = angle == 0 and h.at or CFrame.new(neck.X, 0, neck.Z) * CFrame.Angles(0, angle, 0) * CFrame.new(-neck.X, 0, -neck.Z) * h.at
	end
end

-- Takes all dents off a vehicle, for its next life
function Parts.mend(v)
	if not v.big then return end
	turnHead(v, 0)
	local hurt = v.hurt
	if not hurt then return end
	for p, was in pairs(hurt.parts) do
		was.places[was.i] = was.at
		tone(p, was.color)
	end
	if hurt.scar then
		for i, p in ipairs(v.small) do
			if p == hurt.scar then
				table.remove(v.small, i)
				table.remove(v.smallAt, i)
				break
			end
		end
		hurt.scar:Destroy()
	end
	v.hurt = nil
end

Parts.eachPart, Parts.volume, Parts.dent, Parts.turnHead = eachPart, volume, dent, turnHead

-- Hits -----------------------------------------------------------------------------
-- When and how two flat boxes meet within `soon` seconds. The box of the bike is at (x, z), facing (lx, lz); the other at
-- (ox, oz), facing (ex, ez). (vx, vz) is the speed of the bike as seen from the other one. ownLong, ownWide: for another box than the bike.
-- Returns the direction of the hit from the bike to the other, and the closing speed.
local HALF_LONG, HALF_WIDE = 3.1, 1.1
local function meet(x, z, lx, lz, ox, oz, ex, ez, halfLong, halfWide, vx, vz, soon, ownLong, ownWide)
	ownLong, ownWide = ownLong or HALF_LONG, ownWide or HALF_WIDE
	local rx, rz = ox - x, oz - z
	local enter, shallow = -1, -math.huge
	local nx, nz, closing
	for i = 1, 4 do
		local ax, az
		if i == 1 then ax, az = lx, lz elseif i == 2 then ax, az = -lz, lx elseif i == 3 then ax, az = ex, ez else ax, az = -ez, ex end
		local apart = rx * ax + rz * az
		if apart < 0 then ax, az, apart = -ax, -az, -apart end
		local reach = ownLong * math.abs(lx * ax + lz * az) + ownWide * math.abs(-lz * ax + lx * az)
			+ halfLong * math.abs(ex * ax + ez * az) + halfWide * math.abs(-ez * ax + ex * az)
		local gap, speed = apart - reach, vx * ax + vz * az
		if gap > 0 then
			if speed <= 0 or gap / speed > soon then return nil end
			if gap / speed > enter then enter, nx, nz, closing = gap / speed, ax, az, speed end
		elseif enter < 0 and gap > shallow then
			shallow, nx, nz, closing = gap, ax, az, speed
		end
	end
	return nx, nz, closing
end
Parts.meet = meet
-- How deep two flat boxes are inside each other in studs, and the shortest way out: the direction from the first to the
-- second. Nothing when they are clear of each other. Same boxes as in meet.
function Parts.inside(x, z, lx, lz, halfLong, halfWide, ox, oz, ex, ez, otherLong, otherWide)
	local rx, rz = ox - x, oz - z
	local deep, nx, nz = math.huge, nil, nil
	for i = 1, 4 do
		local ax, az
		if i == 1 then ax, az = lx, lz elseif i == 2 then ax, az = -lz, lx elseif i == 3 then ax, az = ex, ez else ax, az = -ez, ex end
		local apart = rx * ax + rz * az
		if apart < 0 then ax, az, apart = -ax, -az, -apart end
		local over = halfLong * math.abs(lx * ax + lz * az) + halfWide * math.abs(-lz * ax + lx * az)
			+ otherLong * math.abs(ex * ax + ez * az) + otherWide * math.abs(-ez * ax + ex * az) - apart
		if over <= 0 then return nil end
		if over < deep then deep, nx, nz = over, ax, az end
	end
	return deep, nx, nz
end

-- The spot on the outline of v closest to (x, z): first as v sees it (to the right, to the back), then from its middle in
-- the directions of the map
local function spotOn(v, x, z)
	local fx, fz = -math.sin(v.yaw), -math.cos(v.yaw)
	local bx, bz = x - v.x, z - v.z
	local halfWide, halfLong = v.size.X / 2, v.size.Z / 2
	local cx = math.clamp(bx * -fz + bz * fx, -halfWide, halfWide)
	local cz = math.clamp(-(bx * fx + bz * fz), -halfLong, halfLong)
	return cx, cz, cx * -fz - cz * fx, cx * fx - cz * fz, fx, fz
end
Parts.spotOn = spotOn

-- Action and reaction between a player and v: the same push on both, shared out by weight. going: the velocity of the
-- player, (ox, oz) that of v, (nx, nz) the direction from the player to v, closing the speed between them in that direction.
-- Returns how hard it is, the push (as momentum), and how fast they slide along each other. Nothing when it is too soft.
function Parts.blow(v, going, ox, oz, nx, nz, closing, big)
	local mass = big and big.mass or PLAYER_MASS
	local kmh = closing / KMH
	local rx, rz = going.X - ox, going.Z - oz
	local tx, tz = rx - nx * closing, rz - nz * closing
	local sliding = math.sqrt(tx * tx + tz * tz)
	local force = kmh + SCRAPE * sliding / KMH
	if kmh < 2 or force < Parts.TOUCH then return nil end
	-- Someone who drives into you while you stand still slams on the brakes: that is never more than a bump
	local plows = Parts.plows(big, v, going.Magnitude)
	local standing = not plows and going.Magnitude < Parts.STANDING * KMH
	if standing then force = math.min(force, Parts.FALL - 1) end
	-- Hit by the bus: from a slow roll on, a motorbike goes over and a car is wrecked, however small the closing speed
	-- (catching up with one that drives the same way). Only a bus that barely moves just bumps.
	if big and not big.car and not standing then
		local busKmh = going.Magnitude / KMH
		if busKmh > Parts.BUS_PLOWS then force = math.max(force, Parts.WRECK + 5, busKmh)
		elseif busKmh > 4 then force = math.max(force, Parts.FALL + 2) end
	end
	-- A motorbike hit by a car goes over, and is a wreck from 60 km/h on
	if plows and big.car then force = math.max(force, Parts.FALL + 2, going.Magnitude / KMH) end
	local other = massOf(v)
	local push = (1 + Parts.BOUNCE) * closing * mass * other / (mass + other)
	local grip = sliding > 0.1 and math.min(SLIDE * push, sliding * math.min(mass, other) * 0.5) / sliding or 0
	return force, nx * push + tx * grip, nz * push + tz * grip, sliding, standing
end

return Parts
