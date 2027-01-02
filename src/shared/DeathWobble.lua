-- The death wobble after a speed bump taken too fast: the handlebar slaps from side to side, and the rider has to steer against it.
-- A few times the game shows a side, and that way has to be steered before the time is up: with the steering keys the player has
-- set, a gamepad, the touch stick, or the two large buttons. Too late, or the other way, and they fall. SpeedBumps starts it and asks
-- every frame; this is the game of it and what is on the screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Hud = require(ReplicatedStorage:WaitForChild("Hud"))
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local DeathWobble = {}

-- Change these to tune it: for the mildest one and for the worst
local TIMES = { 4, 6 } -- how often a side is asked
local WINDOW = { 1.05, 0.7 } -- seconds for each
local FIRST = 0.45 -- seconds more for the first one
local DEAF = 0.3 -- seconds at the start in which the wrong way does not count: most are still steering
local BREAK = 0.12 -- seconds between two

local DARK, LIGHT, AMBER, RED = Color3.fromRGB(8, 10, 16), Color3.fromRGB(244, 245, 248), Color3.fromRGB(255, 183, 27), Color3.fromRGB(232, 60, 50)
local now -- { hard, count, done, side, age, left, all, rest }
local stepped = 0
local held = 0 -- the way that is steered right now
local tapped -- the button that was touched since the last frame

local frame, title, bar
local caps = {}
local function build()
	local gui = Hud.gui("Death wobble")
	gui.DisplayOrder = 6
	frame = Instance.new("Frame")
	frame.Name, frame.BackgroundTransparency, frame.Visible = "Prompt", 1, false
	frame.AnchorPoint, frame.Position, frame.Size = Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.42, 0), UDim2.new(0, 420, 0, 150)
	frame.Parent = gui
	title = Hud.text("TextLabel", frame, UDim2.new(1, 0, 0, 30), 18)
	title.Name, title.BackgroundTransparency, title.Text = "Title", 1, "Death wobble! Steer against it"
	title.TextStrokeTransparency = 0.5
	for side = -1, 1, 2 do
		local cap = Hud.text("TextButton", frame, UDim2.new(0, 96, 0, 84), 22)
		cap.Name, cap.AutoButtonColor = side < 0 and "Left" or "Right", false
		cap.AnchorPoint, cap.Position = Vector2.new(0.5, 0), UDim2.new(side < 0 and 0.25 or 0.75, 0, 0, 38)
		Hud.round(cap, 8)
		cap.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then tapped = side end
		end)
		caps[side] = cap
	end
	-- The time that is left
	local track = Instance.new("Frame")
	track.Name, track.BackgroundColor3, track.BackgroundTransparency, track.BorderSizePixel = "Time", DARK, 0.35, 0
	track.Position, track.Size = UDim2.new(0.1, 0, 0, 134), UDim2.new(0.8, 0, 0, 6)
	track.Parent = frame
	bar = Instance.new("Frame")
	bar.Name, bar.BackgroundColor3, bar.BorderSizePixel, bar.Size = "Left", AMBER, 0, UDim2.new(1, 0, 1, 0)
	bar.Parent = track
	-- On a small screen the buttons go outwards, to the thumbs
	Hud.onScreen(function()
		local wide = UserInputService.TouchEnabled and math.min(Hud.size() * 0.72, 620) or 420
		frame.Size = UDim2.new(0, wide, 0, 150)
	end)
end
local function show()
	for side, cap in pairs(caps) do
		local this = now ~= nil and side == now.side and now.rest <= 0
		cap.BackgroundColor3, cap.BackgroundTransparency = this and AMBER or DARK, this and 0 or 0.45
		cap.TextColor3, cap.TextTransparency = this and DARK or LIGHT, this and 0 or 0.5
		local arrow = side < 0 and "◀" or "▶"
		cap.Text = UserInputService.TouchEnabled and arrow or arrow .. "\n" .. Keys.label(side < 0 and "SteerLeft" or "SteerRight")
	end
end

local function between(two, part) return two[1] + (two[2] - two[1]) * part end
local function ask()
	local side = math.random() < 0.5 and -1 or 1
	if now.before and now.side == now.before then side = -now.side end -- never three times the same
	now.before, now.side = now.side, side
	now.all = between(WINDOW, now.hard) + (now.done == 0 and FIRST or 0)
	now.left = now.all
	show()
end

-- hard: 0 to 1
function DeathWobble.start(hard)
	if not frame then build() end
	now = { hard = hard, count = math.floor(between(TIMES, hard) + 0.5), done = 0, age = 0, rest = 0 }
	tapped, stepped = nil, os.clock()
	ask()
	frame.Visible = true
	local mine = now
	task.spawn(function() -- gone when nobody asks any more: crashed into something, off the motorbike
		while now == mine do
			task.wait(0.1)
			if now == mine and os.clock() - stepped > 0.4 then DeathWobble.stop() end
		end
	end)
end
function DeathWobble.stop()
	now = nil
	if frame then frame.Visible = false end
end
function DeathWobble.on() return now ~= nil end
-- How badly it shakes, 0 to 1: worse while waiting, calmer with every time it was caught
function DeathWobble.strength()
	if not now then return 0 end
	return (0.55 + 0.45 * (1 - math.max(now.left, 0) / now.all)) * (1 - 0.65 * now.done / now.count)
end

-- Every frame. steer: -1 left to 1 right. Returns "saved", "fall", or nil while it goes on
function DeathWobble.step(dt, steer)
	local way = math.abs(steer) > 0.35 and (steer < 0 and -1 or 1) or 0
	local pressed = tapped or way ~= held and way ~= 0 and way or nil -- only a new press counts, not one that is held
	held, tapped = way, nil
	if not now then return nil end
	stepped = os.clock()
	now.age = now.age + dt
	if now.rest > 0 then
		now.rest = now.rest - dt
		if now.rest > 0 then return nil end
		ask()
	end
	now.left = now.left - dt
	bar.Size = UDim2.new(math.clamp(now.left / now.all, 0, 1), 0, 1, 0)
	bar.BackgroundColor3 = now.left < now.all * 0.35 and RED or AMBER
	if pressed == now.side then
		now.done = now.done + 1
		if now.done >= now.count then
			DeathWobble.stop()
			return "saved"
		end
		now.rest = BREAK
		show()
	elseif now.left <= 0 or pressed and now.age > DEAF then
		DeathWobble.stop()
		return "fall"
	end
	return nil
end

return DeathWobble
