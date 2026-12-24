-- The sidewalks: hard to ride on, so that they are no way round a queue. Up the kerb costs speed, and on top it is slow and
-- rough. Riding off again costs nothing. A few stretches in Joglo are easy: there riders really use the sidewalk to get past.
-- RouteData.Sidewalks holds one line for each piece, in studs: x z y at both ends (y once, in the middle), and e for an easy one.
local Route = require(game:GetService("ReplicatedStorage"):WaitForChild("RouteData"))
local M = Route.StudsPerMetre
local KMH = M / 3.6
local HARD = { -- change these to make it easier or harder
	pace = 10 * KMH, -- as fast as it goes on a hard sidewalk
	drag = 14 * M, -- how quickly it brings a faster bike down to that, on top of the gas
	kerb = 15 * KMH, -- faster than this up the kerb gives a thud
	keep = 0.5, -- and leaves this part of what was too much
	jolt = 0.12, -- radians the nose goes up at most
	shake = 0.02, -- radians
}
local HALF, CELL = 0.8 * M, 64

local Sidewalks = {}
local cells = {}
local function key(x, z) return math.floor(x / CELL) * 100000 + math.floor(z / CELL) end
for x, z, u, v, y, e in string.gmatch(Route.Sidewalks or "", "(%S+) (%S+) (%S+) (%S+) (%S+)( ?e?)\n") do
	local piece = { x = tonumber(x), z = tonumber(z), u = tonumber(u), v = tonumber(v), y = tonumber(y), easy = e == " e" }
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

-- For the player's motorbike, every frame: the speed that is left (studs per second, below 0 backwards)
local onAt, jolt, rough = -1, 0, 0
function Sidewalks.ride(pos, speed, dt)
	jolt, rough = jolt * math.max(1 - 6 * dt, 0), 0
	if Sidewalks.at(pos.X, pos.Z, pos.Y) ~= "hard" then return speed end
	local now, way, clock = math.abs(speed), speed < 0 and -1 or 1, os.clock()
	if clock - onAt > 0.4 and now > HARD.kerb then
		jolt = math.min((now - HARD.kerb) / (45 * KMH), 1) * HARD.jolt
		now = HARD.kerb + (now - HARD.kerb) * HARD.keep
	end
	onAt = clock
	if now > HARD.pace then now = math.max(now - HARD.drag * dt, HARD.pace) end
	rough = math.min(now / HARD.pace, 1)
	return now * way
end
-- How far the nose is thrown up or shaken right now, in radians
function Sidewalks.shake() return jolt + math.sin(os.clock() * 41) * HARD.shake * rough end

return Sidewalks
