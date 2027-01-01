-- The horn a player holds down: one unbroken tone from press to release, and a short beep for a quick tap.
-- The traffic honks with Horns.lua instead.
local Horns = require(game:GetService("ReplicatedStorage"):WaitForChild("Horns"))
local RunService = game:GetService("RunService")
local HeldHorn = {}

-- A long horn from Roblox's Creator Store, for bikes without their own sound in Horns.lua. from and to: seconds in the clip
-- between which the tone is steady; it starts right there, so that taps sound at once. A hold longer than the clip goes on
-- in the steady part. It is a recording, so its ends do not fit each other: near the end a second copy fades in while the
-- first fades out. GAIN: the thin clip is quiet, about a third of a loud horn.
-- Its tones, 1280, 1710 and 2565 Hz, are 3, 4 and 6 times 427 Hz: about the pitch of a scooter's horn.
local THIN = { id = "rbxassetid://98887155647851", from = 0.15, to = 4.75, fade = 0.3 }
local BASE = { id = "rbxassetid://9120382947", from = 0.6, to = 1.35, fade = 0.12 } -- a loud car horn, for the base tone
local GAIN = 3.3
-- What each horn is made of, clips played together: { clip, speed, loudness }. The first is the tone, 448 Hz measured on a
-- Scoopy and 434 Hz guessed from a Vario 160. The second, at twice the pitch, gives the sharp edge of a real horn. The
-- third, very soft, adds the base tone that the thin clip hardly has. The same as in traffic.
local LAYERS = {
	Scoopy2017 = { { THIN, 1.05, 0.58 }, { THIN, 2.1, 0.58 * 1.4 }, { BASE, 1.212, 0.041 } },
	Beat = { { THIN, 1.03, 0.6 }, { THIN, 2.06, 0.6 * 1.3 }, { BASE, 1.189, 0.04 } },
	Vario125 = { { THIN, 1.016, 0.64 }, { THIN, 2.032, 0.64 * 1.2 }, { BASE, 1.173, 0.039 } },
	NMAX = { { THIN, 0.89, 0.64 }, { THIN, 1.78, 0.64 * 1.3 }, { BASE, 1.027, 0.041 } }, -- 380 Hz, measured
	XSR155 = { { THIN, 0.95, 0.64 }, { THIN, 1.9, 0.64 * 1.2 }, { BASE, 1.097, 0.039 } },
	ZX25R = { { THIN, 0.92, 0.64 }, { THIN, 1.84, 0.64 * 1.3 }, { BASE, 1.062, 0.039 } },
	-- The cars: one or two tones, as in Horns, with a little edge
	Calya = { { BASE, 0.94, 0.42 }, { THIN, 1.629, 0.13 } },
	Brio = { { BASE, 1.016, 0.42 }, { THIN, 1.761, 0.13 } },
	Ayla = { { BASE, 0.935, 0.3 }, { BASE, 1.346, 0.3 }, { THIN, 1.62, 0.14 } },
	Xenia = { { BASE, 0.954, 0.32 }, { BASE, 1.135, 0.32 }, { THIN, 1.653, 0.12 } },
	Xpander = { { BASE, 0.978, 0.32 }, { BASE, 1.132, 0.32 }, { THIN, 1.695, 0.12 } },
	Pajero = { { BASE, 0.989, 0.34 }, { BASE, 1.132, 0.34 }, { THIN, 1.714, 0.1 } },
	-- The bus: two deep tones, 398 and 475 Hz as measured on a city bus by Hino, and a little edge
	Bus = { { BASE, 1.076, 0.3 }, { BASE, 1.284, 0.3 }, { THIN, 1.865, 0.12 } },
}
local OWN, OTHERS = 1.6, 1 -- loudness of your own horn, and of other players' horns close by. Traffic is at about 0.4.
local SHORTEST = 0.09 -- seconds: even the quickest tap gives a beep you can hear

-- One sound that goes on until it is stopped. clip and speed are nil for a bike's own file, which repeats without a gap by itself.
local function layer(id, parent, loudness, clip, speed)
	local copies = {}
	for i = 1, clip and 2 or 1 do
		local sound = Horns.make(id)
		if clip then
			sound.SoundId, sound.PlaybackSpeed = clip.id, speed
			sound.PlaybackRegionsEnabled, sound.Looped = false, false
		end
		sound.Name, sound.Volume, sound.Parent = "Horn", loudness, parent
		copies[i] = sound
	end
	local this, first, second = { copies = copies }, copies[1], copies[2]
	local fade = clip and clip.fade * speed or 0 -- seconds of the clip, so that every layer fades equally long
	function this.start()
		first.TimePosition, first.Volume = clip and clip.from or 0, loudness
		first:Play()
	end
	function this.goOn()
		local over = second and (first.TimePosition or 0) - (clip.to - fade) or -1
		if over < 0 then return end
		if not second.IsPlaying then
			second.TimePosition, second.Volume = clip.from, 0
			second:Play()
		end
		local part = math.clamp(over / fade, 0, 1) * math.pi / 2
		first.Volume, second.Volume = loudness * math.cos(part), loudness * math.sin(part)
		if over >= fade then
			first:Stop()
			first, second = second, first
		end
	end
	return this
end

-- mine: your own horn is equally loud wherever the camera is; others are heard from their bike
function HeldHorn.new(id, parent, mine)
	local loudness = mine and OWN or OTHERS
	parent = mine and game:GetService("SoundService") or parent
	local layers, copies = {}, {}
	if Horns[id] and Horns[id].sound then
		layers[1] = layer(id, parent, loudness * 0.7) -- own files are at full level already
	else
		for i, l in ipairs(LAYERS[id] or LAYERS.Vario125) do
			layers[i] = layer(id, parent, loudness * GAIN * l[3], l[1], l[2])
			if i > 1 then
				-- The equalizer of the horn is for its tone only
				for _, sound in ipairs(layers[i].copies) do
					local equalizer = sound:FindFirstChildOfClass("EqualizerSoundEffect")
					if equalizer then equalizer:Destroy() end
				end
			end
		end
	end
	for _, l in ipairs(layers) do
		for _, sound in ipairs(l.copies) do copies[#copies + 1] = sound end
	end
	-- Loaded beforehand, or the first honk comes late
	task.spawn(function() pcall(function() game:GetService("ContentProvider"):PreloadAsync(copies) end) end)

	local horn, at, running = { id = id, sound = copies[1] }, nil, nil
	local function stop()
		if running then running:Disconnect() end
		running = nil
		for _, sound in ipairs(copies) do sound:Stop() end
	end
	function horn.press()
		at = os.clock()
		stop()
		for _, l in ipairs(layers) do l.start() end
		running = RunService.Heartbeat:Connect(function()
			for _, l in ipairs(layers) do l.goOn() end
		end)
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
