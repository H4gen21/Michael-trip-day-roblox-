-- The sidewalks: hard to get onto, so that they are no way round a queue. The kerb nearly stops the bike, and it takes a
-- moment of pushing to get up. On top it goes easier, but slower than on the road, and so does the bare ground behind. Riding
-- off again costs nothing. A few stretches in Joglo are easy: there riders really use the sidewalk to get past.
-- RouteData.Sidewalks holds one line for each piece, in studs: x z of both ends, the height in the middle, how far the bare
-- ground behind it goes (above 0 to the left, seen from the first end), and e for an easy one.
local Route = require(game:GetService("ReplicatedStorage"):WaitForChild("RouteData"))
local M = Route.StudsPerMetre
local KMH = M / 3.6
local HARD = { -- change these to make it easier or harder
	climb = 5 * KMH, -- as fast as it goes up the kerb
	push = 1, -- seconds it takes to get up
	brake = 30 * M, -- how quickly the kerb stops a faster bike
	pace = 22 * KMH, -- as fast as it goes on top
	ground = 18 * KMH, -- and on the bare ground behind
	drag = 14 * M, -- how quickly a faster bike slows down to that, on top of the gas
	kerb = 15 * KMH, -- faster than this against the kerb gives a thud
	jolt = 0.12, -- radians the nose goes up at most from that
	lift = 0.14, -- radians the nose goes up while climbing
	shake = 0.009, -- radians on top
	bumpy = 0.016, -- radians on the ground
}
local HALF, CELL = 0.8 * M, 64

local Sidewalks = {}
local cells = {}
local function key(x, z) return math.floor(x / CELL) * 100000 + math.floor(z / CELL) end
for line in string.gmatch(Route.Sidewalks or "", "[^\n]+") do
	local x, z, u, v, y, behind = string.match(line, "^(%S+) (%S+) (%S+) (%S+) (%S+) ?(%-?%d*)")
	local piece = { x = tonumber(x), z = tonumber(z), u = tonumber(u), v = tonumber(v), y = tonumber(y), behind = tonumber(behind) or 0, easy = string.sub(line, -1) == "e" }
	local n = math.ceil(math.sqrt((piece.u - piece.x) ^ 2 + (piece.v - piece.z) ^ 2) / (CELL / 2))
	local last
	for i = 0, n do
		local k = key(piece.x + (piece.u - piece.x) * i / math.max(n, 1), piece.z + (piece.v - piece.z) * i / math.max(n, 1))
		if k ~= last then
			cells[k] = cells[k] or {}
			table.insert(cells[k], piece)
			last = k
		end
	end
end

-- The kind of sidewalk within reach studs of this spot, "hard" or "easy", or nil where there is none. y may be left out.
function Sidewalks.at(x, z, y, reach)
	reach = reach or HALF
	local found
	for i = -1, 1 do
		for j = -1, 1 do
			for _, p in ipairs(cells[key(x + i * CELL, z + j * CELL)] or {}) do
				local dx, dz = p.u - p.x, p.v - p.z
				local t = math.clamp(((x - p.x) * dx + (z - p.z) * dz) / math.max(dx * dx + dz * dz, 0.01), 0, 1)
				if (x - p.x - dx * t) ^ 2 + (z - p.z - dz * t) ^ 2 < reach * reach and (not y or math.abs(y - p.y) < 14) then
					if p.easy then return "easy" end
					found = "hard"
				end
			end
		end
	end
	return found
end

-- Whether this spot is on the bare ground behind a sidewalk
local function behind(x, z, y)
	for i = -1, 1 do
		for j = -1, 1 do
			for _, p in ipairs(cells[key(x + i * CELL, z + j * CELL)] or {}) do
				local dx, dz = p.u - p.x, p.v - p.z
				local long = math.sqrt(dx * dx + dz * dz)
				if p.behind ~= 0 and long > 0 and math.abs(y - p.y) < 14 then
					local t = ((x - p.x) * dx + (z - p.z) * dz) / long
					local out = ((x - p.x) * dz - (z - p.z) * dx) / long * (p.behind < 0 and -1 or 1)
					if t >= 0 and t <= long and out > 0 and out < math.abs(p.behind) then return true end
				end
			end
		end
	end
	return false
end

-- For the player's motorbike, every frame: the speed that is left (studs per second, below 0 backwards)
local onAt, up, touched, jolt, rough = -1, 0, false, 0, 0
function Sidewalks.ride(pos, speed, dt)
	jolt, rough = jolt * math.max(1 - 6 * dt, 0), 0
	local clock = os.clock()
	if clock - onAt > 0.6 then up, touched = 0, false end
	local kind = Sidewalks.at(pos.X, pos.Z, pos.Y)
	if kind == "easy" then return speed end
	if not kind and not behind(pos.X, pos.Z, pos.Y) then return speed end
	local now, way = math.abs(speed), speed < 0 and -1 or 1
	onAt = clock
	if not kind then
		up = 1
		if now > HARD.ground then now = math.max(now - HARD.drag * dt, HARD.ground) end
		rough = HARD.bumpy * math.min(now / HARD.ground, 1)
	elseif up < 1 then
		if not touched and now > HARD.kerb then jolt = math.min((now - HARD.kerb) / (45 * KMH), 1) * HARD.jolt end
		touched = true
		if now > HARD.climb then now = math.max(now - HARD.brake * dt, HARD.climb) end
		if now <= HARD.climb * 1.2 and now > HARD.climb * 0.2 then up = math.min(up + dt / HARD.push, 1) end
	else
		if now > HARD.pace then now = math.max(now - HARD.drag * dt, HARD.pace) end
		rough = HARD.shake * math.min(now / HARD.pace, 1)
	end
	return now * way
end
-- How far the nose is up or shaken right now, in radians
function Sidewalks.shake() return jolt + math.sin(up * math.pi) * HARD.lift * (os.clock() - onAt < 0.1 and 1 or 0) + math.sin(os.clock() * 41) * rough end

return Sidewalks
