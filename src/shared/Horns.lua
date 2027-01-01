-- The horns of all vehicles, by the ids of VehicleModels, for the traffic, the bus and the ambulance. The horn you hold
-- down yourself is in HeldHorn.lua.
-- They are sounds from Roblox's Creator Store, tuned with the playback speed (pitch, and second for the other tone of a
-- horn with two) to tones measured from a video of 62 Indonesian cars, give or take 5 Hz: Calya 348, Ayla 346 and 498
-- (less sure), Brio 376, Xenia 353 and 420, Xpander 362 and 419, Pajero Sport 366 and 419, Carry 413 Hz
-- (two other clips; the first video had 399). An angkot is often a Carry, so it has that tone too, but a rougher sound. The bus:
-- a city bus by Hino, 398 and 475 Hz. Motorbikes have
-- one thin tone, its overtones much louder than the tone itself: NMAX 380 (another clip has 418), Scoopy 448 Hz, year not
-- known. The Varios are a guess near a Vario 160 (434). tone: how many dB louder the low, middle and high part is.
-- bright: how loud its overtones between 2000 and 4200 Hz are next to the rest. Real horns have them about as loud as the
-- tone, the clips hardly have any, so THIN plays along at twice the pitch: that puts it at 6, 8 and 12 times the tone.
-- blasts: seconds on, off, on and so on, for one normal honk in traffic.
-- from and to: seconds between which a clip is steady, as measured in Studio. gain: makes up for a quiet clip.
local THIN = { id = 98887155647851, hz = 427, from = 0.15, to = 4.8, gain = 3.3 } -- 3, 4 and 6 times 427 Hz
local SINGLE = { id = 9120382947, hz = 370, from = 0.6, to = 1.35, gain = 1.2 } -- 370 Hz
local SIREN = { id = 132801953673382, gain = 1 } -- an Indonesian ambulance
-- Horns made to measure, one file each in map/sounds/horns/, by map/sounds/horns.py. If they are ever uploaded to Roblox,
-- put the ids here and they are used instead.
local IDS = {
	Scoopy2017 = "", Vario125 = "", Vario150 = "", NMAX = "",
	Calya = "", Ayla = "", Brio = "", Xenia = "", Xpander = "", Pajero = "",
	Carry = "", Angkot = "", Bus = "", Ambulance = "",
}
-- The steady part of the new files, in seconds: it repeats for as long as the horn is held
local LOOP, LOOPS = { 1, 4 }, { Scoopy2017 = { 1, 15 }, Vario125 = { 1, 15 }, Ambulance = { 0, 4 } }
-- THIN hardly has its own tone, only the overtones. SINGLE plays it along, this loud next to the bright layer: that puts the
-- strongest overtone about 14 dB above the tone, as on a real NMAX (10 to 17 dB).
local BASE = 0.14
local REACH = 260 -- studs: how far a horn is heard
local Horns = {
	Scoopy2017 = { store = THIN, pitch = 1.05, volume = 0.9, bright = 1.4, tone = { -4, -2, 5 }, blasts = { 0.1, 0.07, 0.14 } },
	Vario125 = { store = THIN, pitch = 1.016, volume = 1, bright = 1.2, blasts = { 0.12, 0.08, 0.18 } },
	Vario150 = { store = THIN, pitch = 0.98, volume = 1, bright = 0.8, tone = { 0, 4, -6 }, blasts = { 0.12, 0.08, 0.16 } },
	NMAX = { store = THIN, pitch = 0.89, volume = 1.05, bright = 1.3, tone = { -6, 4, 3 }, blasts = { 0.14, 0.08, 0.2 } },
	-- A guess: no recording was measured for these three
	Beat = { store = THIN, pitch = 1.03, volume = 0.9, bright = 1.3, blasts = { 0.1, 0.07, 0.16 } },
	XSR155 = { store = THIN, pitch = 0.95, volume = 1, bright = 1.2, blasts = { 0.12, 0.08, 0.2 } },
	ZX25R = { store = THIN, pitch = 0.92, volume = 1.05, bright = 1.3, blasts = { 0.1, 0.07, 0.2 } },
	Calya = { store = SINGLE, pitch = 0.94, volume = 1.1, bright = 0.9, tone = { 0, 3, 3 }, blasts = { 0.35 } },
	Ayla = { store = SINGLE, pitch = 0.935, second = 1.346, volume = 1.1, bright = 1.1, tone = { -4, 2, 4 }, blasts = { 0.18, 0.1, 0.25 } },
	Brio = { store = SINGLE, pitch = 1.016, volume = 1.1, bright = 0.9, tone = { -2, 4, 1 }, blasts = { 0.2, 0.1, 0.3 } },
	Xenia = { store = SINGLE, pitch = 0.954, second = 1.135, volume = 1.2, bright = 1, tone = { 0, 2, 3 }, blasts = { 0.45 } },
	Xpander = { store = SINGLE, pitch = 0.978, second = 1.132, volume = 1.25, bright = 0.9, tone = { 2, 3, 1 }, blasts = { 0.45 } },
	Pajero = { store = SINGLE, pitch = 0.989, second = 1.132, volume = 1.4, bright = 0.8, tone = { 5, 1, 2 }, blasts = { 0.6 } },
	Carry = { store = SINGLE, pitch = 1.116, volume = 1.2, bright = 1.2, tone = { -6, 3, 5 }, blasts = { 0.25, 0.1, 0.35 } },
	Angkot = { store = SINGLE, pitch = 1.116, volume = 1.3, bright = 1.2, tone = { -7, 4, 3 }, blasts = { 0.15, 0.08, 0.15, 0.08, 0.35 } },
	Bus = { store = SINGLE, pitch = 1.076, second = 1.284, volume = 1.75, bright = 0.6, tone = { 4, 2, 0 }, blasts = { 0.9 } },
	Ambulance = { store = SIREN, pitch = 1, volume = 0.75, blasts = { 4 } },
}
Horns.CarrySacks, Horns.CarryTarpaulin = Horns.Carry, Horns.Carry
Horns.Motorbike, Horns.Car = Horns.Vario125, Horns.Xenia -- for a vehicle without its own
Horns.Reach = REACH
-- Honking away in a jam: short and long, each in their own rhythm
Horns.Spam = {
	{ 0.1, 0.07, 0.1, 0.07, 0.1, 0.07, 0.3 },
	{ 0.12, 0.1, 0.12, 0.5, 0.12, 0.1, 0.12 },
	{ 0.5, 0.15, 0.8 },
	{ 0.15, 0.1, 0.15, 0.1, 0.6 },
	{ 0.25, 0.3, 0.25, 0.3, 0.25, 0.3, 0.4 },
	{ 0.08, 0.06, 0.08, 0.06, 0.08, 0.06, 0.08, 0.4, 0.5 },
}
for name, id in pairs(IDS) do
	if id ~= "" then Horns[name].sound, Horns[name].loop = "rbxassetid://" .. id, LOOPS[name] or LOOP end
end
Horns.Own = true -- the ambulance has a real siren, not one made out of a horn

-- A new Sound that lasts for as long as it plays, not playing and without a parent
local function newSound(id, volume, speed, region)
	local sound = Instance.new("Sound")
	sound.Name, sound.SoundId = "Horn", id
	sound.Volume, sound.PlaybackSpeed = volume, speed
	sound.Looped = true
	if region then
		sound.PlaybackRegionsEnabled = true
		sound.LoopRegion = NumberRange.new(region[1], region[2])
	end
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 30
	sound.RollOffMaxDistance = REACH
	return sound
end
local function newClip(store, volume, speed)
	local sound = newSound("rbxassetid://" .. store.id, volume * store.gain, speed, store.from and { store.from, store.to })
	if store.from then sound.PlaybackRegion = sound.LoopRegion end
	return sound
end
local function tuned(horn, pitch, volume)
	local sound = newClip(horn.store, volume, pitch)
	if horn.tone then
		local tone = Instance.new("EqualizerSoundEffect")
		tone.LowGain, tone.MidGain, tone.HighGain = horn.tone[1], horn.tone[2], horn.tone[3]
		tone.Parent = sound
	end
	return sound
end

-- The horn of a vehicle as one Sound
function Horns.make(id)
	local horn = Horns[id] or Horns.Motorbike
	if horn.sound then return newSound(horn.sound, horn.volume, 1, horn.loop) end
	return tuned(horn, horn.pitch, horn.volume)
end
-- The whole horn as a list of Sounds to play together: its tone, the second one if it has two, the bright overtones, and for
-- motorbikes the deep tone.
-- Together they are about as loud as the one of Horns.make.
function Horns.voices(id)
	local horn = Horns[id] or Horns.Motorbike
	if horn.sound then return { Horns.make(id) } end
	local bright = horn.bright or 0
	local volume = horn.volume / math.sqrt((horn.second and 2 or 1) + bright ^ 2)
	local voices = { tuned(horn, horn.pitch, volume) }
	if horn.second then table.insert(voices, tuned(horn, horn.second, volume)) end
	if bright > 0 then
		table.insert(voices, newClip(THIN, volume * bright, 2 * horn.pitch * horn.store.hz / THIN.hz))
	end
	if horn.store == THIN then
		table.insert(voices, newClip(SINGLE, volume * bright * BASE, horn.pitch * THIN.hz / SINGLE.hz))
	end
	return voices
end
return Horns
