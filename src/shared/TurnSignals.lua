-- The turn signals of the players' vehicles: Z left, X right (Keys), the same key again turns them off. The side is in the
-- attribute "Signal" of the player (-1 left, 1 right, 0 off), so that everyone's game can blink the lamps by itself.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local TurnSignals = {}

local PERIOD, LIT = 0.7, 0.4 -- seconds from one blink to the next, and how long it is lit
local GLOW, UNLIT = Color3.fromRGB(255, 170, 30), Color3.fromRGB(60, 66, 76)
local LOW = 1.2 * 3.5714 -- studs: on a bus, amber parts higher than this are not lamps

-- The lamps of a vehicle on one side: every part of its looks that is one
local function lampsOf(model, side)
	local root, looks = model:FindFirstChild("Root"), model:FindFirstChild("Looks")
	local lamps = {}
	if not root or not looks then return lamps end
	local bus = model:FindFirstChild("Body") ~= nil
	for _, p in ipairs(looks:GetChildren()) do
		local lamp
		if bus then
			local c = p.Color
			lamp = p.Material == Enum.Material.Neon and math.abs(c.R * 255 - 240) < 3 and math.abs(c.G * 255 - 146) < 3 and math.abs(c.B * 255 - 40) < 3
		else
			lamp = string.find(p.Name, "ignal") ~= nil
		end
		if lamp then
			local at = root.CFrame:PointToObjectSpace(p.Position)
			if at.X * side > 0 and (not bus or at.Y < LOW) then table.insert(lamps, p) end
		end
	end
	return lamps
end

local shining = {} -- by player: { side, looks, glows }
local function dark(who)
	for _, g in ipairs(shining[who] and shining[who].glows or {}) do g:Destroy() end
	shining[who] = nil
end
local function blink(who, on)
	local side = who:GetAttribute("Signal") or 0
	local model = side ~= 0 and workspace:FindFirstChild(who.Name .. "_Motor")
	local looks = model and model:FindFirstChild("Looks")
	local s = shining[who]
	if s and (s.side ~= side or s.looks ~= looks) then
		dark(who)
		s = nil
	end
	if not looks then return end
	if not s then
		s = { side = side, looks = looks, glows = {} }
		-- A light on the lamp, larger than the lamp itself, so that it can be seen from behind in traffic
		local wide = model:FindFirstChild("Body") and 1.6 or 0.8
		for _, lamp in ipairs(lampsOf(model, side)) do
			local g = Instance.new("BillboardGui")
			g.Name, g.Size, g.LightInfluence, g.MaxDistance = "Turn signal", UDim2.new(wide, 0, wide, 0), 0, 600
			g.StudsOffset = Vector3.new(0, 0, 0.3)
			local disc = Instance.new("Frame")
			disc.Size, disc.BorderSizePixel, disc.BackgroundColor3 = UDim2.new(1, 0, 1, 0), 0, GLOW
			disc.BackgroundTransparency = 0.15
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = disc
			disc.Parent = g
			g.Enabled = false
			g.Parent = lamp
			table.insert(s.glows, g)
		end
		if #s.glows == 0 then return end -- the looks are still loading: tries again
		shining[who] = s
	end
	for _, g in ipairs(s.glows) do g.Enabled = on end
end

-- riding(): whether the player is driving. send(side): tells the server.
function TurnSignals.start(riding, send)
	local player = Players.LocalPlayer
	local side, since = 0, 0
	local function set(new)
		if new == side then return end
		side, since = new, os.clock()
		player:SetAttribute("Signal", side)
		send(side)
	end
	local function press(which)
		if riding() then set(side == which and 0 or which) end
	end
	UserInputService.InputBegan:Connect(function(input, typing)
		if typing then return end
		if Keys.is(input, "SignalLeft") then press(-1) elseif Keys.is(input, "SignalRight") then press(1) end
	end)
	-- On a touch screen two buttons left of the horn; otherwise an arrow at the bottom, only while it blinks
	local touch = UserInputService.TouchEnabled
	local gui = Hud.gui("TurnSignals")
	local arrows = {}
	for _, which in ipairs({ -1, 1 }) do
		local b = Hud.text("TextButton", gui, UDim2.new(0, 48, 0, 48), 22)
		b.Name, b.Text, b.Visible = which < 0 and "Left" or "Right", which < 0 and "◀" or "▶", false
		b.Activated:Connect(function() press(which) end)
		arrows[which] = b
	end
	Hud.onScreen(function()
		local small = Hud.small()
		local size = touch and not small and 64 or 48
		for which, b in pairs(arrows) do
			b.Size = UDim2.new(0, size, 0, size)
			if touch then
				b.AnchorPoint = Vector2.new(1, 1)
				b.Position = UDim2.new(1, (small and -171 or -274) - (which < 0 and size + 6 or 0), 1, small and -26 or -110)
			else
				b.AnchorPoint = Vector2.new(0.5, 1)
				b.Position = UDim2.new(0.5, which * 34, 1, -12)
			end
		end
	end)
	Players.PlayerRemoving:Connect(dark)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited = waited + dt
		if waited < 0.05 then return end
		waited = 0
		local on = riding()
		if not on then set(0) end
		local lit = (os.clock() - since) % PERIOD < LIT
		for which, b in pairs(arrows) do
			b.Visible = on and (touch or side == which)
			b.BackgroundColor3 = side == which and lit and GLOW or UNLIT
		end
		for _, who in ipairs(Players:GetPlayers()) do blink(who, lit) end
	end)
end
return TurnSignals
