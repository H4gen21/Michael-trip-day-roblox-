-- The looks of the Transjakarta bus: for the buses that follow the timetable (Bus.client.lua) and for the one a player
-- drives (BikeServer). Only for maps with bus data.
local Bus = require(game:GetService("ReplicatedStorage"):WaitForChild("BusData"))
local M = Bus.StudsPerMetre
local rgb = Color3.fromRGB
-- The bus is a 12 m high-floor city bus in the blue and white of Transjakarta. The S61 and the 9E share one body:
-- the S61 is the diesel one, and the 9E is the electric one, with other colours inside and its own words outside.
local WHITE, BLUE, SKY, DEEP, BLACK = rgb(238, 241, 243), rgb(25, 95, 190), rgb(86, 170, 232), rgb(18, 50, 120), rgb(26, 29, 34)
local DARK, WINDOW, GRAY, INSIDE = rgb(44, 48, 54), rgb(36, 46, 54), rgb(186, 192, 196), rgb(214, 217, 218)
local RAIL, LIGHT, LED = rgb(240, 200, 20), rgb(255, 252, 240), rgb(255, 176, 60)
local RED, AMBER, PLATE, PRIORITY = rgb(196, 34, 36), rgb(240, 146, 40), rgb(236, 196, 40), rgb(165, 30, 40)
local NEON = Enum.Material.Neon
-- Sizes and positions in metres, measured from the road: x to the right, y up, z towards the back.
-- o: solid, clear (transparency), material, round (cylinder along x), wedge, turn (a CFrame that turns the part),
-- side and slide (a door leaf), electric (its colour on the electric bus),
-- sign (text that changes with the bus) or label (text that doesn't), with its face and ink
local shape = {}
local function add(w, h, l, x, y, z, color, o)
	local d = table.clone(o or {})
	d.size, d.offset, d.color = Vector3.new(w, h, l) * M, Vector3.new(x, y, z) * M, color
	shape[#shape + 1] = d
end
local SOLID, GLASS = { solid = true }, { solid = true, clear = 0.4 }
local FLOOR, FLOOR_COLOR = { solid = true, electric = rgb(112, 118, 124) }, rgb(84, 62, 50)
local function turned(x, y) return CFrame.Angles(x, y, 0) end
local ALONG, UPRIGHT, AROUND = turned(0, math.pi / 2), turned(math.pi / 2, math.pi / 2), turned(0, math.pi)
local F = Bus.Floor -- height of the floor above the road
local HALF, TOP = 1.25, F + 2.2
local NOSE, TAIL = -5.84, 5.96 -- where the sides end; the rounded corners of the front begin at the nose
local SILL, HEAD = F + 0.72, F + 1.9 -- bottom and top of the window band
-- floor, with a well for the steps of the left door
add(2.44, 0.12, 9.42, 0, F - 0.06, 1.21, FLOOR_COLOR, FLOOR)
add(2.4, 0.12, 0.94, 0, F - 0.06, -5.37, FLOOR_COLOR, FLOOR)
add(1.57, 0.12, 1.4, 0.435, F - 0.06, -4.2, FLOOR_COLOR, FLOOR)
add(0.45, 0.14, 1.4, -1.025, F * 0.38 - 0.07, -4.2, RAIL, SOLID)
add(0.45, 0.14, 1.4, -0.575, F * 0.69 - 0.07, -4.2, RAIL, SOLID)
add(2.2, 0.4, 11, 0, F - 0.42, 0, DARK)
-- roof with the air conditioner and the light
add(2.16, 0.14, 11.8, 0, TOP + 0.07, 0.06, WHITE, SOLID)
add(1.8, 0.2, 3.6, 0, TOP + 0.24, 0.4, WHITE)
add(0.34, 0.04, 9.5, 0, TOP - 0.02, 0.6, LIGHT, { material = NEON })
-- sides between the doors, and a coat of blue on them below the windows
local function wall(side, from, to, color)
	local z, l, x = (from + to) / 2, to - from, side * (HALF - 0.04)
	add(0.08, SILL - 0.35, l, x, (SILL + 0.35) / 2, z, color or WHITE, SOLID)
	add(0.06, HEAD - SILL, l, x, (SILL + HEAD) / 2, z, WINDOW, GLASS)
end
local function coat(side, from, to) add(0.03, SILL - 0.35, to - from, side * HALF, (SILL + 0.35) / 2, (from + to) / 2, BLUE) end
local function door(side, centre, width, bottom, color)
	for _, leaf in ipairs({ -1, 1 }) do
		add(0.06, HEAD - bottom, width / 2 - 0.02, side * (HALF - 0.02), (HEAD + bottom) / 2, centre + leaf * width / 4, rgb(62, 76, 86), { solid = true, clear = 0.4, side = side, slide = leaf * (width / 2 - 0.04) * M })
	end
	-- the body goes on under a door that is level with the platforms
	if color then add(0.1, bottom - 0.37, width, side * (HALF - 0.04), (bottom + 0.33) / 2, centre, color) end
end
wall(-1, NOSE, -4.9, BLUE)
wall(-1, -3.5, TAIL)
wall(1, NOSE, -0.6)
wall(1, 1.4, 3.95)
wall(1, 5.3, TAIL, BLUE)
door(-1, -4.2, 1.4, 0.3) -- at the kerb, with steps
door(1, 0.4, 2, F - 0.1, WHITE) -- at the platforms: in the middle and behind the rear wheels
door(1, 4.625, 1.35, F - 0.1, BLUE)
coat(-1, 3.1, TAIL)
coat(1, NOSE, -3.5)
coat(1, 3.1, 3.95)
for _, side in ipairs({ -1, 1 }) do
	local x, face = side * HALF, side < 0 and "Left" or "Right"
	add(0.08, TOP + 0.06 - HEAD, 11.8, x - side * 0.04, (TOP + 0.06 + HEAD) / 2, 0.06, WHITE, SOLID)
	for _, z in ipairs({ -4.6, 4.53 }) do add(0.02, TOP + 0.06 - HEAD, z < 0 and 2.5 or 2.86, x, (TOP + 0.06 + HEAD) / 2, z, BLUE) end
	add(11.8, 0.22, 0.22, x - side * 0.11, TOP + 0.06, 0.06, BLUE, { round = true, turn = ALONG })
	-- the blue of the front ends in a slope over the front wheel; three arrows lead to the blue of the back
	add(0.03, SILL - 0.35, 1.5, x, (SILL + 0.35) / 2, -2.75, BLUE, { wedge = true, turn = AROUND })
	for i, color in ipairs({ SKY, BLUE, DEEP }) do
		local tip = 1.5 + i * 0.3
		add(0.02, 1.36, 0.17, x + side * 0.005, (SILL + HEAD) / 2, tip + 0.34, color, { turn = turned(0.52, 0) })
		add(0.02, 1.5, 0.17, x + side * 0.005, (SILL + 0.42) / 2, tip + 0.36, color, { turn = turned(-0.52, 0) })
	end
	add(0.01, 0.3, 1.7, x + side * 0.004, F + 0.42, -1.55, WHITE, { label = "transjakarta", face = face, ink = DEEP })
	add(0.02, 0.2, 1.5, x + side * 0.004, SILL + 0.14, -1.55, WINDOW, { sign = side < 0 and "kindLeft" or "kindRight", face = face, ink = WHITE })
	-- window posts
	for _, z in ipairs(side < 0 and { -1.9, -0.2, 1.5 } or { -4.6 }) do add(0.07, HEAD - SILL, 0.08, x - side * 0.03, (SILL + HEAD) / 2, z, BLACK) end
	-- wheels
	for _, z in ipairs({ -2.6, 3.4 }) do
		add(0.3, 1, 1, x - side * 0.11, 0.5, z, DARK, { round = true })
		add(0.04, 0.54, 0.54, x + side * 0.03, 0.5, z, GRAY, { round = true })
	end
	-- corners of the front
	add(F + 0.05, 0.36, 0.36, side * 1.07, (F + 0.75) / 2, -5.82, BLUE, { round = true, turn = UPRIGHT })
	add(TOP - F - 0.45, 0.36, 0.36, side * 1.07, (TOP + F + 0.45) / 2, -5.82, BLACK, { round = true, turn = UPRIGHT })
	-- slanted lamps, and mirrors that hang like ears
	add(0.56, 0.2, 0.06, side * 0.86, 0.86, -6, BLACK, { turn = turned(0, -math.pi / 2) * turned(side * -0.35, 0) * turned(0, math.pi / 2) })
	add(0.05, 0.16, 0.16, side * 0.98, 0.905, -6.02, LIGHT, { round = true, turn = ALONG, material = NEON })
	add(0.05, 0.14, 0.14, side * 0.76, 0.825, -6.02, LIGHT, { round = true, turn = ALONG, material = NEON })
	add(0.14, 0.62, 0.22, side * 1.31, TOP - 0.36, -6.06, BLACK)
	-- lights at the back
	add(0.14, 0.62, 0.06, side * 1.12, 1, 6.01, RED, { material = NEON })
end
-- front
add(2.16, F + 0.05, 0.1, 0, (F + 0.75) / 2, -5.95, BLUE, SOLID)
add(1.7, 0.34, 0.06, 0, F + 0.16, -5.98, DARK, { sign = "badge", face = "Front", ink = WHITE })
add(2.16, 1.62, 0.06, 0, F + 1.21, -5.97, WINDOW, { solid = true, clear = 0.45 })
add(2.16, 0.36, 0.08, 0, TOP - 0.18, -5.95, BLACK, SOLID)
add(1.8, 0.28, 0.04, 0, TOP - 0.21, -5.99, BLACK, { sign = "front", face = "Front" })
add(2.3, 0.3, 0.3, 0, TOP - 0.01, -5.84, BLUE, { round = true })
add(0.5, 0.17, 0.02, 0, 0.5, -6.01, PLATE)
-- back
add(2.52, TOP - 0.2, 0.1, 0, TOP / 2 + 0.26, 5.96, BLUE, SOLID)
add(2.1, 1.05, 0.05, 0, F + 1.5, 6.01, DARK)
add(1.7, 0.28, 0.03, 0, F + 1.85, 6.04, BLACK, { sign = "back", face = "Back" })
add(1.7, 0.26, 0.03, 0, F + 1.3, 6.03, DARK, { label = "transjakarta", face = "Back", ink = WHITE })
add(1.7, 0.6, 0.05, 0, 1.25, 6.01, BLACK)
add(0.5, 0.17, 0.02, 0, 0.6, 6.02, PLATE)
add(2.3, 1, 0.03, 0, F + 1.6, 5.9, DARK)
-- signs inside and beside the left door
add(1.5, 0.26, 0.08, 0, TOP - 0.17, -4.95, BLACK, { sign = "inside", face = "Back" })
add(0.04, 0.26, 1.5, -HALF + 0.01, HEAD - 0.16, -2.7, BLACK, { sign = "side", face = "Left" })
-- driver's place
add(0.06, 1, 1.05, 0.2, F + 0.5, -5.4, GRAY, SOLID)
add(1, 1, 0.05, 0.7, F + 0.5, -4.86, GRAY, SOLID)
add(2.2, 0.62, 0.3, 0, F + 0.31, -5.76, DARK, SOLID)
add(0.5, 0.45, 0.42, 0.75, F + 0.22, -5.12, DARK, SOLID)
add(0.5, 0.85, 0.08, 0.75, F + 0.85, -4.94, BLUE)
add(0.03, 0.46, 0.46, 0.75, F + 0.78, -5.52, BLACK, { round = true, turn = turned(-0.6, math.pi / 2) })
-- seats: rows of two and two that face the front, red beside the doors, and open floor across from the doors
local FABRIC, ELECTRIC = rgb(215, 115, 45), rgb(30, 130, 170)
local function seats(x, w, z, priority)
	local color, other = priority and PRIORITY or FABRIC, not priority and ELECTRIC or nil
	add(w, 0.44, 0.44, x, F + 0.22, z, color, { solid = true, electric = other })
	add(w, 0.62, 0.08, x, F + 0.74, z + 0.24, color, { electric = other })
end
for _, z in ipairs({ -2.7, -1.9, -1.1, 1.8, 2.7, 3.6, 4.5 }) do seats(-0.83, 0.76, z, z == -2.7 or z == -1.1 or z == 1.8) end
for _, z in ipairs({ -3.5, -2.6, -1.7, 1.8, 2.6, 3.4 }) do seats(0.83, 0.76, z, z == -1.7 or z == 1.8 or z == 3.4) end
seats(0, 2.3, 5.6)
-- rails, straps, poles and the card reader at the left door
for _, side in ipairs({ -1, 1 }) do
	add(0.04, 0.04, 8.2, side * 0.5, F + 1.88, 0.9, RAIL)
	for _, z in ipairs({ -2.2, 0.4, 3 }) do add(0.03, 0.2, 0.12, side * 0.5, F + 1.76, z, GRAY, { electric = AMBER }) end
end
for _, p in ipairs({ { -0.7, -3.25 }, { 0.5, -1.35 }, { 0.5, 1.5 }, { -0.5, 1.5 }, { 0.5, 3.75 } }) do add(0.045, 2.18, 0.045, p[1], F + 1.09, p[2], RAIL) end
add(0.16, 0.3, 0.12, -0.7, F + 1.05, -3.35, DARK)

local function block(w, h, l, y, z, color) return { size = Vector3.new(w, h, l) * M, offset = Vector3.new(0, y, z) * M, color = color } end
local simple = {
	block(2.5, TOP - 0.2, 12, TOP / 2 + 0.2, 0, WHITE),
	block(2.52, TOP - 0.2, 2.6, TOP / 2 + 0.21, -4.72, BLUE),
	block(2.52, TOP - 0.2, 2.9, TOP / 2 + 0.21, 4.57, BLUE),
	block(2.54, HEAD - SILL, 12.06, (SILL + HEAD) / 2, 0, WINDOW),
	block(2.3, 0.4, 9, 0.3, 0, DARK),
	block(1.8, 0.3, 3.6, TOP + 0.24, 0.4, WHITE),
}
local function write(part, face, color)
	local g = Instance.new("SurfaceGui")
	g.Face, g.SizingMode, g.PixelsPerStud, g.MaxDistance = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 40, 300
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency, l.TextScaled = UDim2.new(1, 0, 1, 0), 1, true
	l.TextColor3, l.Font, l.Text = color, Enum.Font.GothamBold, ""
	l.Parent = g
	g.Parent = part
	return l
end

-- A new bus from one of the lists: { parts, list, signs }. The parts are anchored and have no parent yet.
local function new(list, name)
	local set = { parts = {}, list = list, signs = {} }
	for i, d in ipairs(list) do
		local p = Instance.new(d.wedge and "WedgePart" or "Part")
		p.Name = name
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, d.solid or false, false, d.solid or false, false
		p.Size, p.Color, p.Transparency = d.size, d.color, d.clear or 0
		p.Material = d.material or Enum.Material.SmoothPlastic
		if d.round then p.Shape = Enum.PartType.Cylinder end
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		local text = d.face and write(p, Enum.NormalId[d.face], d.ink or LED)
		if d.sign then set.signs[d.sign] = text elseif d.label then text.Text = d.label end
		set.parts[i] = p
	end
	return set
end
-- Where part number i goes, from the road under the middle of the bus. doors: 0 closed to 1 open, side: 1 right, -1 left
local function spot(d, doors, side)
	local at = d.offset
	if d.slide and d.side == side and doors > 0 then at = at + Vector3.new(d.side * 0.05 * M, 0, d.slide * doors) end
	return d.turn and CFrame.new(at) * d.turn or CFrame.new(at)
end
-- Puts the line on the signs, and gives the bus the colours of that line
local function paint(set, line)
	local title = line.route .. "  " .. line.to:upper()
	if set.title == title then return end
	set.title = title
	set.signs.front.Text, set.signs.side.Text, set.signs.back.Text = title, title, title
	local electric = line.route == "9E"
	if set.electric == electric then return end
	set.electric = electric
	set.signs.badge.Text = electric and "BUS LISTRIK" or ""
	set.signs.kindLeft.Text = electric and "ELECTRIC BUS" or ""
	set.signs.kindRight.Text = set.signs.kindLeft.Text
	for i, d in ipairs(set.list) do
		if d.electric then set.parts[i].Color = electric and d.electric or d.color end
	end
end

return { Shape = shape, Simple = simple, Half = HALF, Top = TOP, Floor = F, new = new, spot = spot, paint = paint }
