-- The courses of the race mode: every ride of the map from start to finish, and the sections of the commute one by one.
-- Both the server (RaceServer) and the player's side (RaceClient) use these, so both know the same checkpoints.
local APART = 1000 -- metres between two checkpoints, about
local FROM_SHORTCUT = 40 -- metres: no checkpoint closer than this to where a shortcut leaves or joins, or in between
-- ran's own commute: 50 minutes on average, 39 at best. Other courses get the same pace for their length.
local LATE, RECORD = 50 * 60, 39 * 60

local Route = require(game:GetService("ReplicatedStorage"):WaitForChild("RouteData"))
local Places = require(game:GetService("ReplicatedStorage"):WaitForChild("Places"))
local M = Route.StudsPerMetre
local Courses = {}

local function lengths(points)
	local along = { 0 }
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		along[i] = along[i - 1] + math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
	end
	return along
end
-- A spot on a course, this many studs after its start, with the direction there
function Courses.at(course, s)
	local along, points = course.along, course.points
	s = math.clamp(s + along[course.first], along[course.first], along[course.last])
	local low, high = course.first, course.last - 1
	while low < high do
		local middle = (low + high + 1) // 2
		if along[middle] <= s then low = middle else high = middle - 1 end
	end
	while low > course.first and along[low + 1] == along[low] do low = low - 1 end -- two points on one spot have no direction
	local a, b = points[low], points[low + 1]
	local long = math.max(along[low + 1] - along[low], 0.001)
	local t = math.clamp((s - along[low]) / long, 0, 1)
	return { x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t, z = a.z + (b.z - a.z) * t, dx = (b.x - a.x) / long, dz = (b.z - a.z) / long }
end

-- How far along a course its closest spot is, and how far away that is, in studs
local function closest(course, p)
	local best, at = math.huge, 0
	for i = course.first, course.last - 1 do
		local a, b = course.points[i], course.points[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local long2 = dx * dx + dz * dz
		local t = long2 > 0 and math.clamp(((p.x - a.x) * dx + (p.z - a.z) * dz) / long2, 0, 1) or 0
		local away = math.sqrt((a.x + dx * t - p.x) ^ 2 + (a.z + dz * t - p.z) ^ 2)
		if away < best then best, at = away, course.along[i] + math.sqrt(long2) * t - course.along[course.first] end
	end
	return at, best
end

-- Short, and the same in every version of the map, as the saved times are kept under it
local function idOf(name)
	local sum = 7
	for i = 1, #name do sum = (sum * 31 + name:byte(i)) % 99991 end
	return (name:gsub("%W+", ""):sub(1, 22)) .. sum
end

-- The checkpoints and the last one, the finish. They are worked out when a course is first raced.
function Courses.checks(course)
	if course.checks then return course.checks end
	local skip = {} -- a shortcut is allowed, so nothing may stand on the road it leaves out
	for _, line in ipairs(Route.Shortcuts or {}) do
		local from, off = closest(course, line[1])
		local to, off2 = closest(course, line[#line])
		if off < 30 * M and off2 < 30 * M then table.insert(skip, { math.min(from, to) - FROM_SHORTCUT * M, math.max(from, to) + FROM_SHORTCUT * M }) end
	end
	local checks, long = {}, course.length * M
	local legs = math.max(math.floor(course.length / APART + 0.5), 2)
	for n = 1, legs do
		local s, free = long * n / legs, true
		for _, part in ipairs(skip) do if s > part[1] and s < part[2] then free = false end end
		if free or n == legs then
			local check = Courses.at(course, s)
			check.s, check.finish = s, n == legs
			table.insert(checks, check)
		end
	end
	course.checks = checks
	return checks
end

local list, byId, byName = nil, {}, {}
-- Every course: { id, name, from, to, ride, length, late, record }. ride: its number in the list of BikeClient, 1 is the
-- commute. length in metres; late and record in seconds.
function Courses.list()
	if list then return list end
	list = {}
	local rides = { { name = Route.Name, finish = Route.Finish, points = Route.Points, sections = Route.Sections or {} } }
	for _, ride in ipairs(Route.Rides or {}) do table.insert(rides, ride) end
	local commute
	local function add(number, name, from, to, points, along, first, last)
		if last <= first then return end
		local length = (along[last] - along[first]) / M
		commute = commute or length
		local course = { id = idOf(name), name = name, from = from, to = to, ride = number, points = points, along = along, first = first, last = last,
			length = length, late = math.floor(LATE * length / commute + 0.5), record = math.floor(RECORD * length / commute + 0.5) }
		table.insert(list, course)
		byId[course.id], byName[name] = course, course
	end
	local along = {}
	for n, ride in ipairs(rides) do
		along[n] = lengths(ride.points)
		add(n, ride.name, ride.name:match("^(.-) to ") or ride.name, ride.finish, ride.points, along[n], 1, #ride.points)
	end
	local parts = Places.sections(rides[1].points, rides[1].sections)
	for i, part in ipairs(parts) do
		local after = parts[i + 1]
		local to = after and after.name or rides[1].finish
		if #parts > 1 then add(1, part.name .. " to " .. to, part.name, to, rides[1].points, along[1], part.point, after and after.point or #rides[1].points) end
	end
	return list
end
-- By its id, or by the name of a ride
function Courses.get(key)
	Courses.list()
	return byId[key] or byName[key]
end

function Courses.clock(seconds)
	seconds = math.max(seconds, 0)
	return string.format("%d:%02d", seconds // 60, math.floor(seconds % 60))
end

return Courses
