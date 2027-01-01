-- The item boxes of one race, on the server: where they stand, who rides through one, what is in it and whom it hits.
-- A player's side only says that it wants to use what it holds. RaceServer makes one of these for each race with items.
local FIRST, LAST = 200, 120 -- metres of a course without boxes, after the start and before the finish
local GAP = { 220, 420 } -- metres between two rows of boxes
local LANES = { -1.8, 0, 1.8 } -- metres beside the line of the course
local REACH, HIGH = 1.9, 6 -- metres around a box that count, and above or below it
local BACK = 6 -- seconds until a box is there again
local NEAR = 60 -- metres around you for the horn
local BEHIND = 5 -- metres behind you for the speed bump
local MOST = 30 -- speed bumps in one race; the oldest goes first

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Courses = require(ReplicatedStorage:WaitForChild("RaceCourses"))
local Items = require(ReplicatedStorage:WaitForChild("RaceItems"))
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local Boxes = {}
Boxes.__index = Boxes

-- heat: from RaceServer. event: its RemoteEvent. touch(a, b, spot, reach): whether the way from a to b goes through a circle
function Boxes.new(heat, event, touch)
	local this = setmetatable({ heat = heat, event = event, touch = touch, boxes = {}, traps = {}, count = 0 }, Boxes)
	local s, list = FIRST, {}
	while s < heat.course.length - LAST do
		local at, free = Courses.at(heat.course, s * M), math.random(#LANES) -- one lane stays free, and sometimes two
		local second = math.random() < 0.3 and free % #LANES + 1
		for i, side in ipairs(LANES) do
			if i ~= free and i ~= second then
				table.insert(this.boxes, { x = at.x - at.dz * side * M, y = at.y, z = at.z + at.dx * side * M, back = 0 })
				table.insert(list, Vector3.new(at.x - at.dz * side * M, at.y, at.z + at.dx * side * M))
			end
		end
		s = s + GAP[1] + math.random() * (GAP[2] - GAP[1])
	end
	this:tell("boxes", list)
	return this
end
function Boxes:tell(...)
	for _, r in ipairs(self.heat.riders) do self.event:FireClient(r.player, ...) end
end

-- What is in a box for this rider
function Boxes:pick(r)
	local size = #self.heat.riders
	local part = size > 1 and math.clamp(((r.rank or 1) - 1 - #self.heat.results) / (size - 1), 0, 1) or 0
	local sum, chances = 0, {}
	for i, id in ipairs(Items.Order) do
		local kind = Items.Kinds[id]
		chances[i] = (size > 1 or kind.alone) and kind.first + (kind.last - kind.first) * part or 0
		sum = sum + chances[i]
	end
	local at = math.random() * sum
	for i, id in ipairs(Items.Order) do
		at = at - chances[i]
		if at < 0 and chances[i] > 0 then return id end
	end
	return "Fuel"
end

-- Something hits a rider, unless a helmet takes it
function Boxes:hit(r, id, from, t)
	if r.helmet and t < r.helmet then
		r.helmet = nil
		self.event:FireClient(r.player, "blocked", id, from)
	else
		self.event:FireClient(r.player, "slowed", id, from)
	end
end

-- A rider went from a to b
function Boxes:moved(r, a, b, t)
	local function through(spot) return math.abs(b.Y - spot.y) < HIGH * M and self.touch(a, b, spot, REACH * M) end
	if not r.item then
		for i, box in ipairs(self.boxes) do
			if math.abs(box.x - b.X) < 100 and math.abs(box.z - b.Z) < 100 and t >= box.back and through(box) then
				box.back = t + BACK
				r.item = self:pick(r)
				self:tell("box", i, box.back)
				self.event:FireClient(r.player, "item", r.item)
				break
			end
		end
	end
	for i, trap in ipairs(self.traps) do
		if t > trap.gone then
			table.remove(self.traps, i)
			self:tell("untrap", trap.id)
			break
		elseif (trap.r ~= r or t > trap.mine) and through(trap) then
			table.remove(self.traps, i)
			self:tell("untrap", trap.id)
			self:hit(r, "Bump", trap.r.player, t)
			break
		end
	end
end

-- at: where the rider is, look: the direction
function Boxes:use(r, root, t)
	local id = r.item
	if not id then return end
	r.item = nil
	local kind, at, look = Items.Kinds[id], root.Position, root.CFrame.LookVector
	if id == "Helmet" then
		r.helmet = t + kind.seconds
	elseif id == "Bump" then
		self.count = self.count + 1
		local trap = { id = self.count, r = r, x = at.X - look.X * BEHIND * M, y = at.Y, z = at.Z - look.Z * BEHIND * M, mine = t + 3, gone = t + kind.seconds }
		table.insert(self.traps, trap)
		if #self.traps > MOST then self:tell("untrap", table.remove(self.traps, 1).id) end
		self:tell("trap", trap.id, Vector3.new(trap.x, trap.y, trap.z), look)
	elseif id == "Horn" or id == "Rain" then
		for _, other in ipairs(self.heat.riders) do
			local away = other.pos - at
			if other ~= r and (id == "Horn" and away.Magnitude < NEAR * M or id == "Rain" and (other.rank or 1) < (r.rank or 1)) then self:hit(other, id, r.player, t) end
		end
	end
	self.event:FireClient(r.player, "item", nil)
	self:tell("used", r.player, id)
end

return Boxes
