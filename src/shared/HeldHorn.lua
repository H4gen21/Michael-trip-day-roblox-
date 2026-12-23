-- The horn a player holds down: one unbroken tone from press to release, and a short beep for a quick tap.
-- The traffic honks with Horns.lua instead.
local Horns = require(game:GetService("ReplicatedStorage"):WaitForChild("Horns"))
local RunService = game:GetService("RunService")
local HeldHorn = {}

-- A long horn from Roblox's Creator Store, for bikes without their own sound in Horns.lua. from and to: seconds in the clip
-- between which the tone is steady. The start is heard once, then the steady part goes on for as long as the horn is held.
-- It is a recording, so its ends do not fit each other: near the end a second copy fades in while the first fades out.
local LONG = { id = "rbxassetid://9120382641", from = 0.6, to = 2.2, fade = 0.15 } -- "Vehicle Horn 1", 3 s; from and to are guesses
local PITCH = { Scoopy2017 = 1.2, Vario125 = 1.12 } -- a car horn, so higher for a motorbike
local OWN, OTHERS = 1.6, 1 -- loudness of your own horn, and of other players' horns close by. Traffic is at about 0.4.
local SHORTEST = 0.09 -- seconds: even the quickest tap gives a beep you can hear

-- mine: your own horn is equally loud wherever the camera is; others are heard from their bike
function HeldHorn.new(id, parent, mine)
	local own = (Horns[id] and Horns[id].sound) ~= nil
	local loudness = (mine and OWN or OTHERS) * (own and 0.7 or 1) -- the own files are already at full level
	local copies = {}
	for i = 1, own and 1 or 2 do
		local sound = Horns.make(id) -- an own file repeats without a gap by itself
		if not own then
			sound.SoundId, sound.PlaybackSpeed = LONG.id, PITCH[id] or 1
			sound.PlaybackRegionsEnabled, sound.Looped = false, false
		end
		sound.Name, sound.Volume = "Horn", loudness
		sound.Parent = mine and game:GetService("SoundService") or parent
		copies[i] = sound
	end
	-- Loaded beforehand, or the first honk comes late
	task.spawn(function() pcall(function() game:GetService("ContentProvider"):PreloadAsync(copies) end) end)

	local horn, at, running = { id = id, sound = copies[1] }, nil, nil
	local first, second = copies[1], copies[2]
	local function stop()
		if running then running:Disconnect() end
		running = nil
		for _, sound in ipairs(copies) do sound:Stop() end
	end
	local function goOn()
		local over = (first.TimePosition or 0) - (LONG.to - LONG.fade)
		if over < 0 then return end
		if not second.IsPlaying then
			second.TimePosition, second.Volume = LONG.from, 0
			second:Play()
		end
		local part = math.clamp(over / LONG.fade, 0, 1) * math.pi / 2
		first.Volume, second.Volume = loudness * math.cos(part), loudness * math.sin(part)
		if over >= LONG.fade then
			first:Stop()
			first, second = second, first
		end
	end
	function horn.press()
		at = os.clock()
		stop()
		first.TimePosition, first.Volume = 0, loudness
		first:Play()
		if second then running = RunService.Heartbeat:Connect(goOn) end
	end
	function horn.release()
		if not at then return end
		local pressed = at
		local rest = SHORTEST - (os.clock() - at)
		if rest <= 0 then
			stop()
		else
			task.delay(rest, function() if at == pressed then stop() end end) -- unless pressed again by then
		end
	end
	function horn.destroy()
		stop()
		for _, sound in ipairs(copies) do sound:Destroy() end
	end
	return horn
end

return HeldHorn
