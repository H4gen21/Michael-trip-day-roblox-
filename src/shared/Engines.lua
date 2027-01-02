-- The sound of the engines: your own motorbike and the traffic close to you.
-- Every engine is one or two looped clips whose pitch follows the revs. The revs come from the speed and the throttle, for the
-- motorbikes with the figures of the real ones: a scooter's belt holds the revs where it pulls best while it speeds up, and a
-- motorbike with gears turns as fast as its gear ratios and back wheel say. A car climbs through its gears.
local Engines = {}

-- Sounds from Roblox's Creator Store: for each kind the first one that loads is used, and without any it stays silent.
-- rpm: the revs you hear in the clip at normal speed. gain: makes all clips equally loud. from and to: the part that
-- repeats, in seconds (left out: the whole clip). fade: a clip whose ends do not fit fades over into itself this long.
-- tone: how many dB louder the low, middle and high part is; a phone cannot play the 30 to 60 Hz of a car, so cars lean on
-- what is above that. even: for a clip that swells: its volume follows its own loudness (PlaybackLoudness), so that it
-- sounds as if it were this loud all the time. All measured in Studio.
local PHONE = { -3, 6, 4 }
local CLIPS = {
	ScooterIdle = {
		-- Honda Elite scooter, idling; quiet but even. Its revs are not measured: it plays at its own pitch when idling.
		{ id = 9125609442, rpm = 1700, gain = 3, from = 2.2, to = 10.8, fade = 0.5 },
	},
	Scooter = {
		{ id = 92379146137061, rpm = 12300, gain = 0.32 }, -- moped_high: fires at 103 Hz
	},
	CarIdle = {
		{ id = 100103543982989, rpm = 930, gain = 0.24, tone = PHONE }, -- four cylinders, idle
	},
	Car = { { id = 88371564154279, rpm = 1860, gain = 0.2, tone = PHONE } }, -- four cylinders, steady
	DieselIdle = {
		-- A 2003 Dodge Ram, idling; the store does not say whether it is a diesel. Quiet; revs not measured, as above.
		{ id = 9125349929, rpm = 750, gain = 5.6, from = 7, to = 42, fade = 0.5, tone = PHONE },
	},
	Diesel = {
		{ id = 103505661643065, rpm = 2000, gain = 0.5, from = 0, to = 1.85, fade = 0.3, tone = PHONE }, -- at 2000
	},
}
-- How the kinds of engine work. idle: revs when standing.
-- Scooters, with a belt and a clutch that grips by itself. Revs: grip: where the clutch takes hold; stall: where it holds them
-- on full throttle until the speed has caught up; calm and pull: where the belt keeps them on a light and on full throttle;
-- limit: the rev limiter. high: km/h per 1000 revs with the belt at its tallest; its lowest is SPAN times as low.
-- Found: the limiters of the Vario 125 (9800) and the Scoopy (9300, which it reaches at its top speed of about 95 km/h), the
-- Beat's (about 10000, a comment on a blog), and for the NMAX its final drive (10.208) and tyre (130/70-13), from the manual.
-- Guesses: grip, stall, calm, SPAN and every other limit and high; pull is between the revs of the most torque and the most
-- power; 1700 is what Honda usually gives for idling. Sources: docs/updates/2027-01-02-real-revs.md
local SPAN = 3.1
local function scooter(k)
	k.idle, k.clip, k.idleClip, k.grip, k.calm = 1700, "Scooter", "ScooterIdle", k.grip or 2900, k.calm or 4200
	k.low, k.red = k.high / SPAN, k.limit / 1000
	k.rise, k.fall = 8, 4
	return k
end
local SCOOPY = scooter({ stall = 4800, pull = 6700, limit = 9300, high = 10.3, dial = 10 })
local BEAT = scooter({ stall = 4900, pull = 7000, limit = 10000, high = 10, dial = 11 })
local VARIO = scooter({ stall = 5000, pull = 7200, limit = 9800, high = 11.2, dial = 11 })
local VARIO150 = scooter({ stall = 5000, pull = 7200, limit = 9800, high = 11.6, dial = 11 })
local NMAX = scooter({ stall = 5200, pull = 7200, limit = 9800, high = 12.4, grip = 3100, dial = 11 })
-- redline: the most revs, for the ones a player can change gear in (Gearbox); a guess for most of them.
-- dial: where the rev counter ends, in thousands; red: where its red part starts, if that is not the redline (a guess)
-- gears: km/h per 1000 revs in each gear. up and down: where it changes gear on a gentle throttle; full throttle adds pull
local CAR = { idle = 800, clip = "Car", idleClip = "CarIdle", gears = { 7, 13, 20, 28, 37 }, up = 2300, down = 1300, pull = 1900, redline = 6200, dial = 8 }
local DIESEL = { idle = 750, clip = "Diesel", idleClip = "DieselIdle", gears = { 8, 15, 24, 34, 46 }, up = 1900, down = 1100, pull = 1200, redline = 4400, dial = 6 }
local BUS = { idle = 650, clip = "Diesel", idleClip = "DieselIdle", gears = { 7, 12, 19, 29, 42 }, up = 1700, down = 1000, pull = 700, dial = 4, red = 2.8 }
-- Motorbikes with a gearbox: the gear ratios, first and last drive and back tyre of the real ones give the km/h per 1000 revs.
-- redline: the rev limiter. launch: where the clutch holds the revs when setting off on full throttle (a guess)
-- rise and fall: how quickly it revs up and down when nothing holds it, per second (a guess: a small four is the quickest)
local GIVES = 0.98 -- a loaded tyre rolls a little less far than its size says
local function ratios(drive, wide, high, rim, list)
	local round = math.pi * (rim * 0.0254 + 2 * wide / 1000 * high) * GIVES -- metres for one turn
	local gears = {}
	for i, ratio in ipairs(list) do gears[i] = 1000 * round * 60 / 1000 / (drive * ratio) end
	return gears
end
-- XSR 155: the gearbox of the R15, which has the same engine; the limiter as in a test ride of the XSR
local SINGLE = { idle = 1400, clip = "Scooter", idleClip = "ScooterIdle", gears = ratios(73 / 24 * 48 / 14, 140, 0.7, 17, { 34 / 12, 30 / 16, 30 / 22, 24 / 21, 22 / 23, 21 / 25 }),
	up = 5000, down = 2800, pull = 5000, redline = 10500, launch = 5000, rise = 9, fall = 4, dial = 12 }
-- ZX-25R: red from 17000, cut at about 18200. That is 100 km/h in third at 15000 and 67 in first at 18000, as in a test of it.
-- Four cylinders fire four times as often, so there the clip runs much faster (pitch), up to `most` times its own speed
local FOUR = { idle = 2000, clip = "Scooter", idleClip = "ScooterIdle", gears = ratios(87 / 30 * 50 / 14, 150, 0.6, 17, { 41 / 14, 37 / 18, 34 / 21, 32 / 24, 30 / 26, 1.037 }),
	up = 7000, down = 4000, pull = 9500, most = 6, redline = 18200, red = 17, launch = 9000, rise = 13, fall = 6, dial = 19 }
-- No recording of an electric bus: a soft hum that rises with the speed, made of a car's clip
local ELECTRIC = { idle = 400, clip = "Car", gears = { 26 }, up = math.huge, down = 0, pull = 0, dial = 5 }
-- pitch: a small car engine sounds higher than a big one at the same revs; a guess. The motorbikes sound exactly at their revs:
-- 1 for one cylinder, 4 for four.
local MODELS = {
	Scoopy2017 = { kind = SCOOPY, pitch = 1, volume = 0.9 },
	Beat = { kind = BEAT, pitch = 1, volume = 0.95 },
	Vario125 = { kind = VARIO, pitch = 1, volume = 1 },
	Vario150 = { kind = VARIO150, pitch = 1, volume = 1.05 },
	NMAX = { kind = NMAX, pitch = 1, volume = 1.1 },
	XSR155 = { kind = SINGLE, pitch = 1, volume = 1.2 },
	ZX25R = { kind = FOUR, pitch = 4, volume = 1 },
	Calya = { kind = CAR, pitch = 1.06, volume = 0.9 },
	Ayla = { kind = CAR, pitch = 0.9, volume = 0.95 }, -- three cylinders
	Brio = { kind = CAR, pitch = 1.1, volume = 0.9 },
	Xenia = { kind = CAR, pitch = 1, volume = 1 },
	Xpander = { kind = CAR, pitch = 0.96, volume = 1 },
	Carry = { kind = CAR, pitch = 1.02, volume = 1.2 },
	Angkot = { kind = CAR, pitch = 0.98, volume = 1.4 },
	Pajero = { kind = DIESEL, pitch = 1, volume = 1.2 },
	Bus = { kind = BUS, pitch = 0.72, volume = 1.5 }, -- 7.7 litres: deeper than any car
	BusElectric = { kind = ELECTRIC, pitch = 1.3, volume = 0.35 },
}
MODELS.CarrySacks, MODELS.CarryTarpaulin = MODELS.Carry, MODELS.Carry
MODELS.Motorbike, MODELS.Car = MODELS.Vario125, MODELS.Xenia

local OWN = 0.5 -- loudness of your own engine. Your horn is at about 1.6, a crash louder still.
-- Your own motorbike gets clearly louder from about 50 km/h: { km/h, how many times as loud }, evenly in between. Twice is 6 dB
local ROAR = { { 40, 1 }, { 50, 1.25 }, { 60, 1.6 }, { 80, 2 }, { 100, 2.2 } }
local TRAFFIC = 0.35 -- and of one in traffic, right next to you
local WITH_HORN = 0.4 -- your own engine is turned down to this share while you honk
local MOST = 6 -- engines in traffic that sound at once: the closest ones
local HEARD = 45 -- metres
local LOUD_PIPE = { pitch = 1.08, volume = 1.7 } -- reckless riders have a louder exhaust
local CHOOSE = 0.3 -- seconds between looking for the closest ones

local function roar(kmh)
	local a = ROAR[1]
	if kmh <= a[1] then return a[2] end
	for _, b in ipairs(ROAR) do
		if kmh < b[1] then return a[2] + (b[2] - a[2]) * (kmh - a[1]) / (b[1] - a[1]) end
		a = b
	end
	return a[2]
end

-- The clip in use for each name, once it has loaded
local ready = {}
task.spawn(function()
	local content = game:GetService("ContentProvider")
	for name, choices in pairs(CLIPS) do
		task.spawn(function()
			for _, clip in ipairs(choices) do
				local sound, loaded = Instance.new("Sound"), false
				sound.SoundId = "rbxassetid://" .. clip.id
				pcall(function()
					content:PreloadAsync({ sound }, function(_, status) loaded = status == Enum.AssetFetchStatus.Success end)
				end)
				sound:Destroy()
				if loaded then
					ready[name] = clip
					return
				end
			end
			warn("No engine sound loaded for " .. name)
		end)
	end
end)

-- The gears of a vehicle a player can change them in, or nil: { gears, redline }
function Engines.gears(id)
	local model = MODELS[id]
	return model and model.kind.redline and model.kind or nil
end

-- For a rev counter: where it ends and where the red part starts, in thousands. No second one for an electric motor
function Engines.dial(id)
	local kind = (MODELS[id] or MODELS.Motorbike).kind
	return kind.dial, kind.red or kind.redline and kind.redline / 1000
end

-- An automatic changes one gear up at a time, and down to the one that fits, with at least this many seconds in between
local UP_AFTER, DOWN_AFTER = 0.9, 0.5
-- What the belt and the clutch of a scooter make of it
local function beltRevs(kind, kmh, throttle)
	-- The belt would like these revs, as far as its tallest and lowest place allow
	local want = kind.calm * 0.85 + (kind.pull - kind.calm * 0.85) * throttle
	local revs = math.min(math.max(math.min(want, kmh / kind.low * 1000), kmh / kind.high * 1000), kind.limit)
	if throttle > 0.02 then
		-- Setting off: the clutch slips, and the revs wait for the speed
		revs = math.max(revs, kind.grip + (kind.stall - kind.grip) * throttle)
	elseif revs < kind.grip then
		revs = kind.idle -- it has let go
	end
	return revs
end
-- The revs an engine should have. throttle: 0 to 1. gear: the one it is in. held: the player picked that one. since: seconds
-- since it last changed gear
local function wantedRevs(kind, kmh, throttle, gear, held, since)
	kmh = math.abs(kmh)
	if kind.low then return beltRevs(kind, kmh, throttle), 1 end
	if held and kind.gears then
		local least = kind.launch and gear == 1 and kind.launch - kind.idle or gear == 1 and 1600 or 900
		return math.clamp(kmh / kind.gears[gear] * 1000, kind.idle + throttle * least, kind.redline or math.huge), gear
	end
	local revs = kmh / kind.gears[gear] * 1000
	-- Who lets go of the gas stays in the gear for a while, and only changes up when the engine screams
	local up, down = kind.up + kind.pull * math.max(throttle, 0.5 - throttle * 4), kind.down + kind.pull * 0.4 * throttle
	if gear < #kind.gears and revs > up and (since > UP_AFTER or revs > (kind.redline or math.huge)) then
		gear = gear + 1
	elseif gear > 1 and revs < down and since > DOWN_AFTER then
		repeat gear = gear - 1 until gear == 1 or kmh / kind.gears[gear] * 1000 >= down
	end
	revs = kmh / kind.gears[gear] * 1000
	return math.min(math.max(revs, kind.idle + throttle * (kind.launch and gear == 1 and kind.launch - kind.idle or 900)), kind.redline or math.huge), gear
end

local function newSound(clip, parent)
	local sound = Instance.new("Sound")
	sound.Name = "Engine"
	sound.SoundId = "rbxassetid://" .. clip.id
	sound.Looped, sound.Volume = not clip.fade, 0
	if clip.from and not clip.fade then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(clip.from, clip.to)
		sound.LoopRegion = sound.PlaybackRegion
	end
	if clip.tone then
		local tone = Instance.new("EqualizerSoundEffect")
		tone.LowGain, tone.MidGain, tone.HighGain = clip.tone[1], clip.tone[2], clip.tone[3]
		tone.Parent = sound
	end
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = HEARD * 3.6
	sound.Parent = parent
	return sound
end
-- One clip that goes on for as long as it is loud enough to hear
local function newVoice(clip, parent)
	local voice, first = {}, newSound(clip, parent)
	local second = clip.fade and newSound(clip, parent)
	local heard = {} -- how loud each of the two is by itself, smoothed over the beats of the engine
	local function evened(sound, dt)
		if not clip.even then return 1 end
		local now = heard[sound] or clip.even
		-- just started: nothing to hear yet
		if sound.PlaybackLoudness > 5 then now = now + (sound.PlaybackLoudness - now) * math.min(dt * 7, 1) end
		heard[sound] = now
		return math.clamp(clip.even / now, 0.35, 1.5)
	end
	function voice.stop()
		if first.IsPlaying then first:Stop() end
		if second and second.IsPlaying then second:Stop() end
	end
	function voice.set(dt, volume, revs, pitch, most)
		volume = volume * clip.gain
		if volume < 0.002 then return voice.stop() end
		local speed = math.clamp(revs / clip.rpm * pitch, 0.2, most or 2.5)
		first.PlaybackSpeed = speed
		if not first.IsPlaying then
			first.TimePosition = clip.from or 0
			first:Play()
			heard[first] = nil
		end
		first.Volume = volume * evened(first, dt)
		local over = second and first.TimePosition - (clip.to - clip.fade) or -1
		if over < 0 then return end
		if not second.IsPlaying then
			second.TimePosition = clip.from
			second:Play()
			heard[second] = nil
		end
		local part = math.clamp(over / clip.fade, 0, 1) * math.pi / 2
		first.Volume = first.Volume * math.cos(part)
		second.Volume, second.PlaybackSpeed = volume * evened(second, dt) * math.sin(part), speed
		if part >= math.pi / 2 - 0.05 then
			first:Stop()
			first, second = second, first
		end
	end
	return voice
end

-- Your own engine while the gear is changed: up, the throttle closes for a moment and the revs fall at once; down, it blips.
-- by: 1 up, -1 down. hard: 0 to 1
local LOCKED, SETTLE = 30, 0.45 -- with the clutch shut the wheel and the engine turn together: how quickly the revs follow, and from how many seconds after a change
local FLUTTER, CUTS = 350, 14 -- at the limiter: how many revs it drops, and how often a second
local CHANGING, BLIP = 0.3, 0.13 -- seconds, and how far over the new revs it goes
local change
function Engines.change(by, hard) change = { by = by, hard = hard, left = CHANGING } end

-- An engine that sounds at parent, silent until it is run
function Engines.new(parent)
	local engine, sounds = {}, {}
	local revs, load, gear, level = 0, 0, 1, 0
	local since, last, cut = math.huge, 1, 0 -- seconds since it changed gear, that gear, and the beat of the limiter
	local function play(dt, name, volume, pitch, most)
		local clip = ready[name]
		if not clip then return end
		if not sounds[name] then
			if volume <= 0 then return end
			sounds[name] = newVoice(clip, parent)
		end
		sounds[name].set(dt, volume, revs, pitch, most)
	end
	-- on: false lets it die away. held: the gear, if the player picks it. Returns the revs and the gear.
	function engine.run(dt, id, kmh, throttle, on, volume, pitch, held)
		local model = MODELS[id] or MODELS.Motorbike
		local kind = model.kind
		local want
		local was = math.min(held or gear, kind.gears and #kind.gears or 1)
		since = since + dt
		want, gear = wantedRevs(kind, kmh, throttle, was, held ~= nil, since)
		if gear ~= last then since, last = 0, gear end
		if revs == 0 then revs = want end
		local rises, falls, quick = kind.rise or 7, kind.fall or 3.5, 8
		if kind.launch then
			local turned = math.abs(kmh) / kind.gears[gear] * 1000
			if since > SETTLE and turned >= want - 1 and turned > kind.idle then rises, falls = LOCKED, LOCKED end
			cut = held and throttle > 0.3 and turned > kind.redline * 0.995 and (cut + dt * CUTS) % 1 or 0
			if cut > 0.5 then want = want - FLUTTER end
		end
		if change and engine.own then
			change.left = change.left - dt
			quick = 30
			if change.by > 0 then
				falls, throttle = (kind.fall or 3.5) + 12 * change.hard, throttle * (1 - change.hard)
			else
				rises, throttle = (kind.rise or 7) + 11 * change.hard, math.max(throttle, 0.8 * change.hard)
				want = math.min(want * (1 + BLIP * change.hard), kind.redline or want)
			end
			if change.left <= 0 then change = nil end
		end
		revs = revs + (want - revs) * math.min(dt * (want > revs and rises or falls), 1)
		load = load + (throttle - load) * math.min(dt * quick, 1)
		level = level + ((on and 1 or 0) - level) * math.min(dt * 6, 1)
		local loud = model.volume * (volume or 1) * level
		pitch = model.pitch * (pitch or 1)
		-- The idle clip makes way for the other one as the revs rise
		local rest = math.clamp(2 - revs / kind.idle, 0, 1)
		if not ready[kind.idleClip] then rest = 0 elseif not ready[kind.clip] then rest = 1 end
		play(dt, kind.idleClip, loud * 0.6 * math.sqrt(rest), pitch, kind.most)
		-- Louder with the throttle open and at high revs
		local strength = 0.4 + 0.35 * load + 0.25 * math.clamp(math.abs(kmh) / 80, 0, 1)
		if engine.own and kind.clip == "Scooter" then strength = strength * roar(math.abs(kmh)) end
		play(dt, kind.clip, loud * strength * math.sqrt(1 - rest), pitch, kind.most)
		engine.revs = revs
		return revs, gear
	end
	-- For another vehicle: starts afresh
	function engine.reset() revs, load, gear, level, since, last = 0, 0, 1, 0, math.huge, 1 end
	function engine.stop()
		engine.reset()
		for _, voice in pairs(sounds) do voice.stop() end
	end
	return engine
end

-- Your own motorbike, equally loud wherever the camera is
function Engines.own()
	local engine = Engines.new(game:GetService("SoundService"))
	local quiet = 1
	engine.own = true
	return function(dt, id, kmh, throttle, on, honking, held)
		quiet = quiet + ((honking and WITH_HORN or 1) - quiet) * math.min(dt * 12, 1)
		return engine.run(dt, id, kmh, throttle, on, OWN * quiet, nil, held)
	end
end

-- The traffic. Returns a function to call every frame with all vehicles, the place of the player and studs per metre.
function Engines.traffic()
	local slots, waited = {}, math.huge
	return function(dt, vehicles, x, z, M)
		waited = waited + dt
		if waited > CHOOSE then
			waited = 0
			local near = {}
			for _, v in ipairs(vehicles) do
				if v.active and not v.crash and v.x then
					local away = math.sqrt((v.x - x) ^ 2 + (v.z - z) ^ 2) / M
					-- The one that sounds already stays unless another is clearly closer; loud pipes and moving ones go first
					if away < HEARD then
						table.insert(near, { v = v, away = away - (v.engine and 5 or 0) - (v.rider == "Reckless" and 8 or 0) - (v.speed > 5 * M and 5 or 0) })
					end
				end
			end
			table.sort(near, function(a, b) return a.away < b.away end)
			local chosen = {}
			for i = 1, math.min(MOST, #near) do chosen[near[i].v] = true end
			for _, slot in ipairs(slots) do
				if slot.v and not chosen[slot.v] then slot.v.engine, slot.leaving = nil, true end
				if slot.v then
					if chosen[slot.v] then slot.leaving, slot.v.engine = false, slot end
					chosen[slot.v] = nil
				end
			end
			for i = 1, math.min(MOST, #near) do
				local v = near[i].v
				if chosen[v] then
					local free
					for _, slot in ipairs(slots) do
						if not slot.v then free = slot break end
					end
					if not free and #slots < MOST then
						local at = Instance.new("Attachment")
						at.Name, at.Parent = "Engine", workspace.Terrain
						free = { at = at, engine = Engines.new(at) }
						table.insert(slots, free)
					end
					if free then free.v, free.last, free.fade, free.leaving, v.engine = v, v.speed, 0, false, free end
				end
			end
		end
		for _, slot in ipairs(slots) do
			local v = slot.v
			if v then
				if v.active and not v.crash and v.x then
					slot.at.WorldPosition = Vector3.new(v.x, (v.y or 0) + 2, v.z)
				else
					slot.leaving = true
				end
				-- The throttle follows from how fast it speeds up, plus a little to keep going
				local pull = math.clamp((v.speed - slot.last) / math.max(dt, 0.001) / (2.2 * M), -1, 1)
				slot.last = v.speed
				slot.pull = (slot.pull or 0) + (pull - (slot.pull or 0)) * math.min(dt * 5, 1)
				local kmh = v.speed / M * 3.6
				local throttle = math.clamp(slot.pull + (kmh > 5 and slot.pull > -0.15 and 0.2 or 0), 0, 1)
				local wild = v.rider == "Reckless"
				slot.engine.run(dt, v.horn, kmh, throttle, not slot.leaving, TRAFFIC * (wild and LOUD_PIPE.volume or 1), wild and LOUD_PIPE.pitch or 1)
				slot.fade = slot.leaving and slot.fade + dt or 0
				if slot.fade > 0.6 then
					if v.engine == slot then v.engine = nil end
					slot.engine.stop()
					slot.v, slot.pull = nil, nil
				end
			end
		end
	end
end

return Engines
