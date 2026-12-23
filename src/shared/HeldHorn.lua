-- The horn a player holds down: one unbroken tone from press to release, and a short beep for a quick tap.
-- The traffic honks with Horns.lua instead.
local Horns = require(game:GetService("ReplicatedStorage"):WaitForChild("Horns"))
local HeldHorn = {}

-- One long steady horn sound. from and to: seconds in the clip, without its soft start and end; that part goes on for as
-- long as the horn is held, so it should be at least a second and even in tone. Without an id the horns of Horns.lua are used.
local LONG = { id = "", from = 0, to = 0 }
local PITCH = { Scoopy2017 = 1.06, Vario125 = 1 }
local OWN, OTHERS = 1.6, 1 -- loudness of your own horn, and of other players' horns close by. Traffic is at about 0.4.
local SHORTEST = 0.09 -- seconds: even the quickest tap gives a beep you can hear

HeldHorn.Ready = LONG.id ~= "" or Horns.Own == true

-- mine: your own horn is equally loud wherever the camera is; others are heard from their bike
function HeldHorn.new(id, parent, mine)
	local sound = Horns.make(id)
	if LONG.id ~= "" then
		sound.SoundId = LONG.id
		sound.PlaybackSpeed = PITCH[id] or 1
		-- Starts right in the steady part, so that every tap sounds at once
		sound.PlaybackRegion = NumberRange.new(LONG.from, LONG.to)
		sound.LoopRegion = NumberRange.new(LONG.from, LONG.to)
	elseif not HeldHorn.Ready then
		-- Only the short clip: a single honk, because repeating it stutters
		sound.PlaybackRegionsEnabled, sound.Looped = false, false
	end
	sound.Name = "Horn"
	sound.Volume = mine and OWN or OTHERS
	sound.Parent = mine and game:GetService("SoundService") or parent
	-- Loaded beforehand, or the first honk comes late
	task.spawn(function() pcall(function() game:GetService("ContentProvider"):PreloadAsync({ sound }) end) end)

	local horn, at = { id = id, sound = sound }, nil
	function horn.press()
		at = os.clock()
		sound:Play()
	end
	function horn.release()
		if not at or not HeldHorn.Ready then return end
		local mineAt = at
		local rest = SHORTEST - (os.clock() - at)
		if rest <= 0 then
			sound:Stop()
		else
			task.delay(rest, function() if at == mineAt then sound:Stop() end end) -- unless pressed again by then
		end
	end
	function horn.destroy() sound:Destroy() end
	return horn
end

return HeldHorn
