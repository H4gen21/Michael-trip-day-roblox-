-- The speed and the revs on the screen, at the lower right: two round dials with the transmission in the second one. For every
-- vehicle the player drives, in every view. The player can hide them in the menu: the attribute "Gauges" on the player, which
-- Graphics keeps for the next visit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Engines = require(ReplicatedStorage:WaitForChild("Engines"))
local Gearbox = require(ReplicatedStorage:WaitForChild("Gearbox"))
local VehicleSpecs = require(ReplicatedStorage:WaitForChild("VehicleSpecs"))
local player = Players.LocalPlayer
local Gauges = {}

local rgb = Color3.fromRGB
local INK, PAPER, MIST, AMBER, RED = rgb(8, 10, 16), rgb(244, 245, 248), rgb(160, 166, 184), rgb(255, 183, 27), rgb(255, 72, 58)
local SWEEP = 130 -- degrees a dial goes to each side of straight up
local SIZE = 200 -- of a dial, in its own units
local WIDE = SIZE * 2 + 12 -- both, with the gap
local OFTEN = 1 / 20 -- seconds between two updates

-- A ring of short lines that light up as the value rises. c: its middle, r: how far out, both in pixels of the parent.
-- Returns set(part), part from 0 to 1, and red(part): from there on the lines are red. Only what changes is touched.
function Gauges.ring(parent, c, r, count, long, thick)
	local lines, lit, from = {}, 0, count + 1
	local function paint(i)
		local on, hot = i <= lit, i >= from
		lines[i].BackgroundColor3 = hot and RED or on and AMBER or PAPER
		lines[i].BackgroundTransparency = on and 0 or hot and 0.55 or 0.78
	end
	for i = 1, count do
		local a = -SWEEP + 2 * SWEEP * (i - 1) / (count - 1)
		local f = Instance.new("Frame")
		f.Name, f.AnchorPoint, f.BorderSizePixel, f.Rotation = "Tick", Vector2.new(0.5, 0.5), 0, a
		f.Position = UDim2.new(0, c + math.sin(math.rad(a)) * r, 0, c - math.cos(math.rad(a)) * r)
		f.Size = UDim2.new(0, thick, 0, long)
		f.Parent = parent
		lines[i] = f
		paint(i)
	end
	return function(part)
		local now = part <= 0 and 0 or math.clamp(math.floor(part * (count - 1) + 1.5), 1, count)
		if now == lit then return end
		local a, b = math.min(now, lit) + 1, math.max(now, lit)
		lit = now
		for i = a, b do paint(i) end
	end, function(part)
		from = part and math.ceil(part * (count - 1) + 1) or count + 1
		for i = 1, count do paint(i) end
	end
end

-- The attribute, on unless the player hid them
function Gauges.shown() return player:GetAttribute("Gauges") ~= false end
function Gauges.set(on)
	if on == Gauges.shown() then return end
	player:SetAttribute("Gauges", on)
	ReplicatedStorage:WaitForChild("BikeEvent"):FireServer("gauges", on)
end
-- Runs now and after every change
function Gauges.onChange(action)
	player:GetAttributeChangedSignal("Gauges"):Connect(action)
	action()
end

local gui = Hud.gui("Gauges")
local holder = Instance.new("Frame")
holder.Name, holder.BackgroundTransparency, holder.Visible = "Dials", 1, false
holder.Size = UDim2.new(0, WIDE, 0, SIZE)
local scale = Instance.new("UIScale")
scale.Parent = holder
holder.Parent = gui

local function write(label, text) if label.Text ~= text then label.Text = text end end
local function dial(name, x, count)
	local d = Instance.new("Frame")
	d.Name, d.Position, d.Size = name, UDim2.new(0, x, 0, 0), UDim2.new(0, SIZE, 0, SIZE)
	d.BackgroundColor3, d.BackgroundTransparency, d.BorderSizePixel = INK, 0.35, 0
	Hud.round(d, SIZE / 2)
	d.Parent = holder
	local this = { frame = d, marks = {} }
	this.set, this.red = Gauges.ring(d, SIZE / 2, 88, count, 13, 3)
	local function words(y, h, size, color)
		local l = Hud.text("TextLabel", d, UDim2.new(1, 0, 0, h), size)
		l.AnchorPoint, l.Position = Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0, y)
		l.BackgroundTransparency, l.TextColor3, l.TextWrapped, l.Text = 1, color, false, ""
		return l
	end
	this.big, this.small, this.low = words(94, 70, 56, PAPER), words(134, 22, 14, MIST), words(172, 24, 15, PAPER)
	-- Numbers along the ring, from 0 to most
	function this.scale(most, step)
		for _, l in ipairs(this.marks) do l:Destroy() end
		this.marks = {}
		for n = 0, most, step do
			local a = math.rad(-SWEEP + 2 * SWEEP * n / most)
			local l = words(0, 16, 11, MIST)
			l.Name, l.Size, l.Text = "Mark", UDim2.new(0, 30, 0, 16), tostring(n)
			l.Position = UDim2.new(0, SIZE / 2 + math.sin(a) * 70, 0, SIZE / 2 - math.cos(a) * 70)
			table.insert(this.marks, l)
		end
	end
	return this
end
local speed, revs = dial("Speed", 0, 53), dial("Revs", SIZE + 12, 53)
write(speed.small, "km/h")
write(revs.small, "x1000 rpm")

Hud.onScreen(function()
	local w, h = Hud.size()
	local touch = UserInputService.TouchEnabled
	local side = math.clamp(h * 0.2, 84, 230)
	if touch then
		-- Between Roblox's stick and its jump button, or above the turn signals on an upright screen
		local upright = w < h
		side = math.clamp(upright and w * 0.24 or (w - 2 * (Hud.small() and 290 or 430)) * 0.48, 64, 150)
		holder.AnchorPoint, holder.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, upright and -70 or -8)
	else
		holder.AnchorPoint, holder.Position = Vector2.new(1, 1), UDim2.new(1, -16, 1, -14)
	end
	scale.Scale = math.min(side / SIZE, w * 0.9 / WIDE)
end)

local current, most, top, since = nil, 1, 1, 0
-- Every frame. id: the engine, or nil when the player drives nothing; kmh: negative backwards; best: its top speed if it is not
-- that of VehicleSpecs; rest as from Engines and Gearbox
function Gauges.run(id, kmh, rpm, gear, manual, hint, best)
	local show = id ~= nil and Gauges.shown() and not Hud.open()
	if holder.Visible ~= show then holder.Visible = show end
	if not show or os.clock() - since < OFTEN then return end
	since = os.clock()
	if id ~= current then
		current = id
		local red
		most, red = Engines.dial(id)
		top = math.ceil((best or VehicleSpecs.of(id).top) * 1.08 / 20) * 20
		speed.scale(top, top > 160 and 40 or 20)
		revs.scale(most, most > 10 and 3 or most > 6 and 2 or 1)
		revs.red(red and red / most)
	end
	speed.set(math.abs(kmh) / top)
	write(speed.big, tostring(math.floor(math.abs(kmh) + 0.5)))
	revs.set(rpm / 1000 / most)
	write(revs.big, Gearbox.letter(id, kmh, gear, manual))
	write(revs.low, (manual and "MANUAL" or "AUTO") .. (hint > 0 and " ▲" or hint < 0 and " ▼" or ""))
	revs.low.TextColor3 = hint ~= 0 and AMBER or PAPER
end

return Gauges
