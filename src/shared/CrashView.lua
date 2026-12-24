-- Draws the people, the stretchers and the ambulance after a serious crash, on every player's side. The server decides who
-- does what (CrashScene) and says so ten times a second (CrashNews).
local FLASH_EVERY = { 1.5, 5 } -- seconds between two pictures of the same phone
local LOST = 0.6 -- seconds: whoever the server does not mention any more for this long is gone

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Route = require(ReplicatedStorage:WaitForChild("RouteData"))
local Horns = require(ReplicatedStorage:WaitForChild("Horns"))
local News = require(ReplicatedStorage:WaitForChild("CrashNews"))
local M = Route.StudsPerMetre

local View = {}
local scenes = {} -- by number
local now -- the one that is drawn right now
local AWAY = CFrame.new(0, 2100, 0)

local function between(a, b) return a + math.random() * (b - a) end
local function part(name, sx, sy, sz, color, shape)
	local p = Instance.new("Part")
	p.Name, p.Size, p.Color = name, Vector3.new(sx, sy, sz) * M, Color3.fromRGB(color[1], color[2], color[3])
	if shape then p.Shape = Enum.PartType[shape] end
	p.Material, p.Transparency = Enum.Material.SmoothPlastic, 0
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.CFrame = AWAY
	p.Parent = now.folder
	return p
end
local parts, frames, count = {}, {}, 0
local function move(p, cf)
	count = count + 1
	parts[count], frames[count] = p, cf
end
local function turned(from, to, share) return from + ((to - from + math.pi) % (2 * math.pi) - math.pi) * share end

-- People -----------------------------------------------------------------------
local SKIN = { 158, 112, 82 }
local UPPER, LOWER = 0.28, 0.29 -- the two halves of an arm
local function person(from)
	local shirt, trousers = from.shirt, from.trousers
	local who = { x = from.x, y = from.y, z = from.z, yaw = from.yaw, step = math.random() * 6, stride = 0, pose = "stand", age = 0 }
	who.torso = part("Torso", 0.42, 0.58, 0.24, shirt)
	who.head = part("Head", 0.24, 0.24, 0.24, SKIN, "Ball")
	who.hair = part("Hair", 0.25, 0.25, 0.25, { 26, 21, 19 }, "Ball")
	who.arms = {}
	for i = 1, 2 do who.arms[i] = { part("Arm", 0.12, UPPER + 0.05, 0.12, shirt), part("Forearm", 0.1, LOWER + 0.05, 0.1, SKIN) } end
	who.legs = { part("Leg", 0.16, 0.82, 0.16, trousers), part("Leg", 0.16, 0.82, 0.16, trousers) }
	who.all = { who.torso, who.head, who.hair, who.arms[1][1], who.arms[1][2], who.arms[2][1], who.arms[2][2], who.legs[1], who.legs[2] }
	for _, p in ipairs(who.all) do p.Transparency = 1 end
	return who
end
local function say(who, text, time)
	if not who.bubble then
		local gui = Instance.new("BillboardGui")
		gui.Size, gui.StudsOffset, gui.MaxDistance = UDim2.new(0, 170, 0, 26), Vector3.new(0, 3.2, 0), 150
		local label = Instance.new("TextLabel")
		label.Name, label.Size, label.BackgroundTransparency = "Words", UDim2.new(1, 0, 1, 0), 0.25
		label.BackgroundColor3, label.TextColor3 = Color3.fromRGB(255, 255, 255), Color3.fromRGB(25, 25, 28)
		label.Font, label.TextSize = Enum.Font.GothamBold, 13
		label.Parent = gui
		gui.Parent = who.head
		who.bubble, who.words = gui, label
	end
	who.words.Text, who.bubble.Enabled, who.quiet = text, true, time
end

-- Where the elbow and the hand of the right arm are, seen from the hips: right, up, forward, in metres. The left arm
-- mirrors it. Both arms forward is only for hands that hold something.
local SHOULDER = { 0.27, 0.55, 0 }
local ARMS = {
	shock = { { 0.47, 0.75, 0.02 }, { 0.16, 0.8, 0.02 } }, -- both hands on the head, elbows out
	phone = { { 0.4, 0.34, 0.1 }, { 0.17, 0.66, 0.06 } }, -- one hand at the ear
	film = { { 0.33, 0.4, 0.22 }, { 0.2, 0.62, 0.4 } }, -- one hand holds a phone up
	drag = { { 0.27, 0.34, 0.18 }, { 0.2, 0.22, 0.42 } }, -- both hands on the wreck
	tend = { { 0.27, 0.3, 0.12 }, { 0.16, 0.05, 0.22 } }, -- bent over the victim
	carry = { { 0.27, 0.28, 0.08 }, { 0.27, 0.04, 0.24 } }, -- behind the stretcher
	lead = { { 0.28, 0.28, -0.08 }, { 0.28, 0.02, -0.2 } }, -- before the stretcher, hands behind
}
local ONE_ARM = { phone = true, film = true }
-- Half an arm between two such points, for the side `way`
local function bone(p, base, a, b, way)
	local x, y, z = (b[1] - a[1]) * way, b[2] - a[2], a[3] - b[3]
	local long = math.sqrt(x * x + y * y + z * z)
	move(p, base * CFrame.new((a[1] + b[1]) / 2 * way * M, (a[2] + b[2]) / 2 * M, -(a[3] + b[3]) / 2 * M)
		* CFrame.Angles(0, 0, math.atan2(x, -y)) * CFrame.Angles(math.asin(math.clamp(-z / long, -1, 1)), 0, 0))
end

-- A phone in the hand of whoever takes pictures, with a flash now and then
local function stepPhone(who, dt)
	local films = who.pose == "film" and not who.walks and not who.gone
	if films and not who.phone then
		who.phone = part("Phone", 0.08, 0.165, 0.02, { 22, 23, 27 })
		who.flash = part("Flash", 0.07, 0.07, 0.03, { 255, 255, 255 })
		who.flash.Material = Enum.Material.Neon
		who.light = Instance.new("PointLight")
		who.light.Range, who.light.Brightness, who.light.Enabled = 14, 4, false
		who.light.Parent = who.flash
		who.nextFlash, who.flashes = between(FLASH_EVERY[1], FLASH_EVERY[2]), 0
		who.shown = nil
	end
	if not who.phone then return end
	who.phone.Transparency = films and 0 or 1
	who.nextFlash = who.nextFlash - dt
	local on = films and who.nextFlash < 0
	if who.nextFlash < -0.12 then
		who.nextFlash, who.flashes = between(FLASH_EVERY[1], FLASH_EVERY[2]), who.flashes + 1
		on = false
	end
	if on ~= who.lit then
		who.lit = on
		who.flash.Transparency, who.light.Enabled = on and 0 or 1, on
	end
end

local function drawPerson(who, dt)
	local to = who.to
	who.age, who.pose, who.walks = who.age + dt, to.pose, to.walks
	stepPhone(who, dt)
	local clear = who.gone and math.min(who.gone / 0.6, 1) or math.max(1 - who.age / 0.6, 0)
	if who.gone then who.gone = who.gone + dt end
	if clear ~= who.clear then
		who.clear = clear
		for _, p in ipairs(who.all) do p.Transparency = clear end
	end
	if who.quiet then
		who.quiet = who.quiet - dt
		if who.quiet < 0 then who.quiet, who.bubble.Enabled = nil, false end
	end
	-- Follows what the server last said, a little behind, so that they walk and do not jump
	local far = (to.x - who.x) ^ 2 + (to.z - who.z) ^ 2
	local share = (far > (8 * M) ^ 2 or to.lies ~= who.lies) and 1 or math.min(dt * 9, 1)
	local still = far < 0.0004 and math.abs((to.yaw - who.yaw + math.pi) % (2 * math.pi) - math.pi) < 0.01
	who.x, who.y, who.z = who.x + (to.x - who.x) * share, who.y + (to.y - who.y) * share, who.z + (to.z - who.z) * share
	who.yaw = turned(who.yaw, to.yaw, share)
	who.stride = who.stride + ((to.strides and 1 or 0) - who.stride) * math.min(dt * 8, 1)
	who.step = who.step + dt * math.max(to.speed, 1) * 4.2
	who.lies = to.lies
	-- Someone who just stands there does not have to be moved
	if still and who.stride <= 0.02 and who.shown == who.pose then return end
	who.shown = still and who.stride <= 0.02 and who.pose or nil
	local cf = CFrame.new(who.x, who.y, who.z) * CFrame.Angles(0, who.yaw, 0)
	if who.lies then cf = cf * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(0, -0.85 * M, 0) end
	local swing = math.sin(who.step) * 0.6 * who.stride
	local sit = who.pose == "sit"
	if sit then cf = cf * CFrame.new(0, -0.62 * M, 0) end
	local bend = who.pose == "tend" and -0.8 or who.pose == "drag" and -0.35 or 0
	local upper = cf * CFrame.new(0, 0.82 * M, 0) * CFrame.Angles(bend, 0, 0)
	move(who.torso, upper * CFrame.new(0, 0.3 * M, 0))
	move(who.head, upper * CFrame.new(0, 0.71 * M, 0))
	move(who.hair, upper * CFrame.new(0, 0.745 * M, 0.02 * M))
	for i, way in ipairs({ -1, 1 }) do
		local hold = ARMS[sit and "shock" or who.pose]
		if ONE_ARM[who.pose] and way == -1 then hold = nil end
		local elbow, hand
		if hold then
			elbow, hand = hold[1], hold[2]
		else -- hangs, or swings while walking
			local arm = -swing * way
			elbow = { 0.29, SHOULDER[2] - math.cos(arm) * UPPER, math.sin(arm) * UPPER }
			hand = { 0.28, elbow[2] - math.cos(arm + 0.15) * LOWER, elbow[3] + math.sin(arm + 0.15) * LOWER }
		end
		bone(who.arms[i][1], upper, SHOULDER, elbow, way)
		bone(who.arms[i][2], upper, elbow, hand, way)
		if way == 1 and who.phone and who.pose == "film" then
			local held = upper * CFrame.new(hand[1] * M, (hand[2] + 0.07) * M, -(hand[3] + 0.03) * M)
			move(who.phone, held)
			move(who.flash, held * CFrame.new(0, 0.05 * M, -0.02 * M))
		end
		local leg = sit and 1.4 or swing * way
		move(who.legs[i], cf * CFrame.new(way * 0.1 * M, 0.82 * M, 0) * CFrame.Angles(leg, 0, 0) * CFrame.new(0, -0.41 * M, 0))
	end
end

-- The ambulance --------------------------------------------------------------------
local WHITE, RED, GLASS, DARK, TYRE = { 240, 241, 240 }, { 205, 30, 35 }, { 38, 45, 54 }, { 44, 45, 49 }, { 24, 24, 25 }
local LONG, WIDE = 4.7, 1.75
local function lettering(p, face)
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.CanvasSize = face, Vector2.new(400, 80)
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency = UDim2.new(1, 0, 1, 0), 1
	label.Text, label.TextScaled, label.Font, label.TextColor3 = "AMBULANS", true, Enum.Font.GothamBlack, Color3.fromRGB(RED[1], RED[2], RED[3])
	label.Parent = gui
	gui.Parent = p
end
local function makeAmbulance()
	local a = { parts = {}, at = {} }
	local function add(name, sx, sy, sz, color, x, y, z, rx, shape)
		local p = part(name, sx, sy, sz, color, shape)
		table.insert(a.parts, p)
		table.insert(a.at, CFrame.new(x * M, y * M, z * M) * CFrame.Angles(math.rad(rx or 0), 0, 0))
		return p
	end
	a.body = add("Body", WIDE, 0.75, LONG - 0.1, WHITE, 0, 0.68, 0)
	a.body.CastShadow = true
	local box = add("Box", WIDE - 0.06, 1.0, 3.3, WHITE, 0, 1.52, 0.6)
	lettering(box, Enum.NormalId.Left)
	lettering(box, Enum.NormalId.Right)
	add("Windscreen", WIDE - 0.12, 1.0, 0.08, GLASS, 0, 1.42, -1.42, 32)
	add("Cab roof", WIDE - 0.1, 0.08, 0.6, WHITE, 0, 1.98, -0.85)
	add("Side windows", WIDE - 0.02, 0.5, 0.8, GLASS, 0, 1.4, -0.75)
	add("Back window", WIDE - 0.5, 0.45, 0.05, GLASS, 0, 1.6, 2.26)
	add("Stripe", WIDE + 0.02, 0.18, LONG - 0.08, RED, 0, 0.9, 0)
	add("Bumpers", WIDE - 0.02, 0.2, LONG, DARK, 0, 0.36, 0)
	for _, z in ipairs({ -1.45, 1.4 }) do add("Wheels", WIDE + 0.02, 0.62, 0.62, TYRE, 0, 0.31, z, 0, "Cylinder") end
	for i, x in ipairs({ -0.4, 0.4 }) do
		a[i] = add("Flashing light", 0.7, 0.14, 0.25, i == 1 and { 220, 30, 30 } or { 40, 80, 230 }, x, 2.1, -0.8)
		add("Headlight", 0.3, 0.18, 0.06, { 244, 246, 240 }, x * 1.5, 0.8, -LONG / 2 + 0.04).Material = Enum.Material.Neon
	end
	-- One plain box to bump into, as with the other vehicles
	a.solid = part("Solid", WIDE, 1.9, LONG, DARK)
	a.solid.Transparency, a.solid.CanCollide = 1, true
	a.siren = Horns.make("Ambulance")
	a.siren.RollOffMaxDistance = 500
	a.siren.Parent = a.body
	return a
end
local function drawAmbulance(a, to, dt)
	-- It drove on since the server said so
	local ahead = to.speed * math.min(now.silent, 0.4)
	local x, z = to.x - math.sin(to.yaw) * ahead, to.z - math.cos(to.yaw) * ahead
	local share = a.x and (x - a.x) ^ 2 + (z - a.z) ^ 2 < (12 * M) ^ 2 and math.min(dt * 10, 1) or 1
	a.x, a.y, a.z = (a.x or x) + (x - (a.x or x)) * share, (a.y or to.y) + (to.y - (a.y or to.y)) * share, (a.z or z) + (z - (a.z or z)) * share
	a.yaw = turned(a.yaw or to.yaw, to.yaw, share)
	local cf = CFrame.new(a.x, a.y, a.z) * CFrame.Angles(0, a.yaw, 0)
	for i, p in ipairs(a.parts) do move(p, cf * a.at[i]) end
	move(a.solid, cf * CFrame.new(0, 1.05 * M, 0))
	if to.ghost then a.solid.CanCollide = false end
	-- Lights and siren
	local beat = math.floor((now.age + now.silent) * 5) % 2 + 1
	if beat ~= a.beat then
		a.beat = beat
		a[beat].Material, a[3 - beat].Material = Enum.Material.Neon, Enum.Material.SmoothPlastic
	end
	if a.siren.Playing ~= to.loud then a.siren.Playing = to.loud end
end

local function makeStretcher()
	return {
		{ part("Stretcher", 0.56, 0.06, 1.9, { 230, 120, 30 }), CFrame.new(0, 0, 0) },
		{ part("Pole", 0.05, 0.05, 2.7, { 205, 208, 212 }), CFrame.new(0.3 * M, 0, 0) },
		{ part("Pole", 0.05, 0.05, 2.7, { 205, 208, 212 }), CFrame.new(-0.3 * M, 0, 0) },
		{ part("Pillow", 0.4, 0.08, 0.28, { 240, 241, 240 }), CFrame.new(0, 0.07 * M, 0.78 * M) },
	}
end

-- The scenes -------------------------------------------------------------------------
function View.current() return scenes end
-- A message from the server
function View.hear(data)
	local news = News.unpack(data)
	local scene = scenes[news.id]
	if not scene then
		scene = { people = {}, beds = {}, age = -1, silent = 0, folder = Instance.new("Folder") }
		scene.folder.Name = "Crash scene"
		scene.folder.Parent = workspace
		scenes[news.id] = scene
	end
	if news.age <= scene.age then return end -- overtaken by a newer one
	scene.age, scene.silent, scene.news = news.age, 0, news
	scene.x, scene.y, scene.z = news.x, news.y, news.z
	now = scene
	for _, from in ipairs(news.people) do
		local who = scene.people[from.id]
		if not who then
			who = person(from)
			scene.people[from.id] = who
		end
		who.to, who.heard = from, news.age
	end
end
function View.say(id, number, text, time)
	local who = scenes[id] and scenes[id].people[number]
	if who then say(who, text, time) end
end

function View.step(dt)
	count = 0
	for id, scene in pairs(scenes) do
		now = scene
		scene.silent = scene.silent + dt
		if scene.silent > 1.5 then
			scene.folder:Destroy()
			scenes[id] = nil
		else
			for number, who in pairs(scene.people) do
				if not who.gone and scene.age - who.heard > LOST then who.gone = 0 end
				if who.gone and who.gone > 0.7 then
					for _, p in ipairs(who.all) do p:Destroy() end
					if who.phone then who.phone:Destroy() who.flash:Destroy() end
					scene.people[number] = nil
				else
					drawPerson(who, dt)
				end
			end
			if scene.news.ambulance then
				scene.ambulance = scene.ambulance or makeAmbulance()
				drawAmbulance(scene.ambulance, scene.news.ambulance, dt)
			end
			for i, bed in ipairs(scene.news.beds) do
				local drawn = scene.beds[i] or makeStretcher()
				scene.beds[i] = drawn
				-- when the first one is in the ambulance the next one takes its number, somewhere else
				local jumps = drawn.x and (bed.x - drawn.x) ^ 2 + (bed.z - drawn.z) ^ 2 > (1.5 * M) ^ 2
				local share = jumps and 1 or math.min(dt * 9, 1)
				drawn.x, drawn.z = (drawn.x or bed.x) + (bed.x - (drawn.x or bed.x)) * share, (drawn.z or bed.z) + (bed.z - (drawn.z or bed.z)) * share
				local flat = CFrame.new(drawn.x, bed.y, drawn.z) * CFrame.Angles(0, bed.yaw, 0)
				for _, q in ipairs(drawn) do move(q[1], flat * q[2]) end
			end
			for i = #scene.beds, #scene.news.beds + 1, -1 do
				for _, q in ipairs(scene.beds[i]) do q[1]:Destroy() end
				scene.beds[i] = nil
			end
		end
	end
	for i = #parts, count + 1, -1 do parts[i], frames[i] = nil, nil end
	if count > 0 then workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged) end
end

-- Where a crash is that somebody at this spot turns their head for, or nothing
local LOOK_FROM = 35 -- metres
function View.attraction(x, y, z)
	for _, scene in pairs(scenes) do
		if scene.news and not scene.news.loaded and (scene.x - x) ^ 2 + (scene.z - z) ^ 2 < (LOOK_FROM * M) ^ 2 and math.abs(scene.y - y) < 4 * M then return scene.x - x, scene.z - z end
	end
end

return View
