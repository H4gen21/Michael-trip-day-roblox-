-- The item boxes of a race on the player's side: the parcels on the road, the one item they hold, what the others do to them and
-- how that changes their speed. RaceItemServer decides everything else. RaceClient passes its messages on to hear().
local SEEN = 260 -- metres from which a parcel is drawn
local MOST = 14 -- parcels drawn at once
local SIZE = 1.1 -- metres

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Items = require(ReplicatedStorage:WaitForChild("RaceItems"))
local Sounds = require(ReplicatedStorage:WaitForChild("MenuSounds"))
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local player = Players.LocalPlayer
local View = {}

local rgb = Color3.fromRGB
local COLOURS = { Fuel = rgb(255, 176, 32), Helmet = rgb(112, 208, 255), Bump = rgb(255, 214, 64), Horn = rgb(255, 104, 44), Rain = rgb(110, 140, 255) }
local ask -- tells the server that the item is used
local boxes, traps = {}, {} -- boxes: { spot, back }; traps: the speed bumps by number, as models
local held, until_, faster, slows, rainy = nil, 0, 0, {}, 0
local function now() return workspace:GetServerTimeNow() end

-- On the screen: the item at the right edge, also the button to use it, and one line about what just happened
local gui = Hud.gui("RaceItems")
local slot = Hud.text("TextButton", gui, UDim2.new(0, 132, 0, 52), 14)
slot.Name, slot.AnchorPoint, slot.Position, slot.Visible = "Item", Vector2.new(1, 0.5), UDim2.new(1, -12, 0.42, 0), false
slot.BackgroundTransparency = 0.2
local edge = Instance.new("UIStroke")
edge.ApplyStrokeMode, edge.Thickness, edge.Parent = Enum.ApplyStrokeMode.Border, 2, slot
local line = Hud.text("TextLabel", gui, UDim2.new(0, 320, 0, 30), 15)
line.Name, line.AnchorPoint, line.Position, line.Visible = "News", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0.3, 0), false
-- Rain: the view goes grey blue, with drops that run down
local rain = Instance.new("Frame")
rain.Name, rain.Size, rain.BackgroundColor3, rain.BackgroundTransparency, rain.BorderSizePixel, rain.Visible = "Rain", UDim2.new(1, 0, 1, 0), rgb(70, 86, 120), 0.6, 0, false
rain.Parent = gui
local drops = {}
for i = 1, 24 do
	local d = Instance.new("Frame")
	d.Size, d.BackgroundColor3, d.BackgroundTransparency, d.BorderSizePixel = UDim2.new(0, 2, 0.09, 0), rgb(210, 224, 255), 0.45, 0
	d.Parent = rain
	drops[i] = { frame = d, x = (i * 0.618) % 1, y = (i * 0.37) % 1, fast = 1.6 + (i * 0.29) % 0.8 }
end
local function say(words, colour)
	line.Text, line.TextColor3, line.Visible, until_ = words, colour or rgb(255, 255, 255), true, now() + 2.5
end
local function hold(id)
	held = id
	slot.Visible = id ~= nil
	if not id then return end
	local how = UserInputService.TouchEnabled and "Tap" or Keys.label("Item")
	slot.Text = Items.Kinds[id].name .. "\n" .. how .. " to use"
	edge.Color = COLOURS[id]
end
function View.use()
	if held then ask() end
end
slot.Activated:Connect(View.use)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and (Keys.is(input, "Item") or input.KeyCode == Enum.KeyCode.ButtonX) then View.use() end
end)

-- The parcels: cardboard with amber tape, like those a courier drops all over the city
local pool = {}
local function part(size, colour, material)
	local p = Instance.new("Part")
	p.Size, p.Color, p.Material = size * M, colour, material
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	return p
end
local function parcel(i)
	if not pool[i] then
		local box = part(Vector3.new(SIZE, SIZE, SIZE), rgb(186, 140, 88), Enum.Material.SmoothPlastic)
		local tape = part(Vector3.new(SIZE * 0.24, SIZE * 1.02, SIZE * 1.02), COLOURS.Fuel, Enum.Material.Neon)
		box.Name, tape.Name = "Parcel", "Tape"
		pool[i] = { box, tape }
	end
	return pool[i]
end
local close, looked = {}, -1 -- the boxes around the player, and when that was last worked out
local function drawBoxes(t, spot)
	if t - looked > 0.3 then
		looked, close = t, {}
		for _, b in ipairs(boxes) do
			local away = (b.spot - spot).Magnitude
			if away < SEEN * M then table.insert(close, { b = b, away = away }) end
		end
		table.sort(close, function(a, b) return a.away < b.away end)
	end
	for i = 1, MOST do
		local c = close[i]
		if c and t >= c.b.back then
			local cf = CFrame.new(c.b.spot.X, c.b.spot.Y + (1.05 + math.sin(t * 2 + i) * 0.1) * M, c.b.spot.Z) * CFrame.Angles(0, t * 1.4, 0)
			for _, p in ipairs(parcel(i)) do
				p.CFrame = cf
				if p.Parent ~= workspace then p.Parent = workspace end
			end
		elseif pool[i] then
			for _, p in ipairs(pool[i]) do if p.Parent then p.Parent = nil end end
		end
	end
end
-- A speed bump across the lane, in the yellow and black of the real ones
local function trap(id, at, look)
	local model, base = Instance.new("Model"), CFrame.lookAt(at, at + look)
	model.Name = "Polisi tidur"
	for i = -2, 2 do
		local p = part(Vector3.new(0.72, 0.12, 0.5), i % 2 == 0 and COLOURS.Bump or rgb(24, 24, 24), Enum.Material.SmoothPlastic)
		p.CFrame, p.Parent = base * CFrame.new(i * 0.72 * M, -0.5 * M, 0), model
	end
	model.Parent = workspace
	traps[id] = model
end
local function clear()
	boxes, close, slows, faster, rainy = {}, {}, {}, 0, 0
	for _, model in pairs(traps) do model:Destroy() end
	traps = {}
	for i = 1, MOST do for _, p in ipairs(pool[i] or {}) do p.Parent = nil end end
	hold(nil)
	rain.Visible, line.Visible = false, false
end
View.clear = clear

-- Two blasts of a truck's horn where the rider is
local function telolet(who)
	local root = who.Character and who.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	for i, speed in ipairs({ 0.9, 1.2, 0.9 }) do
		task.delay((i - 1) * 0.28, function()
			local s = Instance.new("Sound")
			s.SoundId, s.PlaybackSpeed, s.Volume, s.RollOffMaxDistance = "rbxassetid://9120382947", speed, 0.5, 300 * M
			s.TimePosition, s.Parent = 0.6, root
			s:Play()
			task.delay(0.3, function() s:Destroy() end)
		end)
	end
end
function View.hear(what, a, b, c)
	if what == "boxes" then
		clear()
		for i, spot in ipairs(a) do boxes[i] = { spot = spot, back = 0 } end
		looked = -1
	elseif what == "box" then
		if boxes[a] then boxes[a].back = b end
	elseif what == "item" then
		if a then
			Sounds.play("pick")
			say(Items.Kinds[a].name .. ": " .. Items.Kinds[a].what, COLOURS[a])
		end
		hold(a)
	elseif what == "used" then
		if a == player and b == "Fuel" then faster = now() + Items.Kinds.Fuel.seconds end
		if b == "Horn" then telolet(a) end
	elseif what == "slowed" then
		local slow = Items.Slows[a]
		slows[a] = now() + slow.seconds
		if a == "Rain" then rainy = slows[a] end
		say((b == player and "Your own " or (b.DisplayName or b.Name) .. ": ") .. Items.Kinds[a].name, COLOURS[a])
	elseif what == "blocked" then
		say("Your helmet blocked " .. Items.Kinds[a].name, COLOURS.Helmet)
	elseif what == "trap" then
		trap(a, b, c)
	elseif what == "untrap" then
		if traps[a] then traps[a]:Destroy() end
		traps[a] = nil
	end
end

-- The new speed of the vehicle in studs per second, for what is going on. top: its own top speed
function View.ride(speed, top, throttle, dt)
	local t = now()
	if t < faster and throttle >= 0 and speed > 0 then speed = math.max(speed, math.min(speed + 9 * M * dt, top * Items.Faster)) end
	for id, ends in pairs(slows) do
		local slow = Items.Slows[id]
		if t < ends then speed = math.min(speed, math.max(top * slow.part, speed - slow.brakes * M * dt)) end
	end
	return speed
end

-- Every frame of a race. spot: where the player is, or nil
function View.step(dt, spot)
	local t = now()
	if spot and #boxes > 0 then drawBoxes(t, spot) end
	if line.Visible and t > until_ then line.Visible = false end
	rain.Visible = t < rainy
	if rain.Visible then
		for _, d in ipairs(drops) do
			d.y = (d.y + d.fast * dt) % 1.1
			d.frame.Position = UDim2.new(d.x, 0, d.y - 0.1, 0)
		end
	end
end
function View.start(use) ask = use end

return View
