-- The horns of all vehicles, by the ids of VehicleModels, for the traffic, the bus and the ambulance. The horn you hold
-- down yourself is in HeldHorn.lua.
-- They are sounds from Roblox's Creator Store, tuned with the playback speed (pitch) to the tone of the real horn:
-- Toyota's own pair is 400 and 500 Hz, and small cars only have the low one (Denso). Motorbikes have one thin tone, cars a
-- full one or two. How the models differ within that is a guess, so that each can be told apart. tone: how many dB louder the low, middle and high part is.
-- blasts: seconds on, off, on and so on, for one normal honk in traffic.
-- from and to: seconds between which a clip is steady, as measured in Studio. gain: makes up for a quiet clip.
local THIN = { id = 98887155647851, from = 0.15, to = 4.8, gain = 3.3 } -- 3, 4 and 6 times 427 Hz
local SINGLE = { id = 9120382947, from = 0.6, to = 1.35, gain = 1.2 } -- 370 Hz
local PAIR = { id = 9120382656, from = 1.35, to = 1.8, gain = 1 } -- 355 and 440 Hz
local AIR = { id = 9112971706, gain = 1 } -- an air horn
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
local REACH = 260 -- studs: how far a horn is heard
local Horns = {
	Scoopy2017 = { store = THIN, pitch = 1.15, volume = 0.9, blasts = { 0.1, 0.07, 0.14 } },
	Vario125 = { store = THIN, pitch = 1, volume = 1, blasts = { 0.12, 0.08, 0.18 } },
	Vario150 = { store = THIN, pitch = 1.07, volume = 1, tone = { 0, 3, -4 }, blasts = { 0.12, 0.08, 0.16 } },
	NMAX = { store = THIN, pitch = 0.9, volume = 1.05, tone = { 0, 4, -6 }, blasts = { 0.14, 0.08, 0.2 } },
	Calya = { store = SINGLE, pitch = 1.08, volume = 1.1, blasts = { 0.35 } },
	Ayla = { store = SINGLE, pitch = 1.15, volume = 1.1, tone = { -5, 0, 3 }, blasts = { 0.18, 0.1, 0.25 } },
	Brio = { store = SINGLE, pitch = 1.23, volume = 1.1, tone = { -2, 2, 0 }, blasts = { 0.2, 0.1, 0.3 } },
	Xenia = { store = PAIR, pitch = 1.13, volume = 1.2, blasts = { 0.45 } },
	Xpander = { store = PAIR, pitch = 1.02, volume = 1.25, tone = { 2, 0, -2 }, blasts = { 0.45 } },
	Pajero = { store = PAIR, pitch = 0.92, volume = 1.4, tone = { 4, 0, -3 }, blasts = { 0.6 } },
	Carry = { store = SINGLE, pitch = 1.32, volume = 1.2, tone = { -7, 1, 4 }, blasts = { 0.25, 0.1, 0.35 } },
	Angkot = { store = SINGLE, pitch = 0.98, volume = 1.3, tone = { -7, 4, 3 }, blasts = { 0.15, 0.08, 0.15, 0.08, 0.35 } },
	Bus = { store = AIR, pitch = 1, volume = 1.75, blasts = { 0.9 } },
	Ambulance = { store = SIREN, pitch = 1, volume = 0.75, blasts = { 4 } },
}
Horns.CarrySacks, Horns.CarryTarpaulin = Horns.Carry, Horns.Carry
Horns.Motorbike, Horns.Car = Horns.Vario125, Horns.Xenia -- for a vehicle without its own
Horns.Reach = REACH
for name, id in pairs(IDS) do
	if id ~= "" then Horns[name].sound, Horns[name].loop = "rbxassetid://" .. id, LOOPS[name] or LOOP end
end
Horns.Own = true -- the ambulance has a real siren, not one made out of a horn

-- A new Sound for a vehicle, not playing and without a parent. It lasts for as long as it plays.
function Horns.make(id)
	local horn = Horns[id] or Horns.Motorbike
	local store = horn.store
	local sound = Instance.new("Sound")
	sound.Name = "Horn"
	sound.SoundId = horn.sound or "rbxassetid://" .. store.id
	sound.Volume = horn.volume * (horn.sound and 1 or store.gain)
	sound.PlaybackSpeed = horn.sound and 1 or horn.pitch
	sound.Looped = true
	if horn.sound then
		sound.PlaybackRegionsEnabled = true
		sound.LoopRegion = NumberRange.new(horn.loop[1], horn.loop[2])
	else
		if store.from then
			sound.PlaybackRegionsEnabled = true
			sound.PlaybackRegion = NumberRange.new(store.from, store.to)
			sound.LoopRegion = sound.PlaybackRegion
		end
		if horn.tone then
			local tone = Instance.new("EqualizerSoundEffect")
			tone.LowGain, tone.MidGain, tone.HighGain = horn.tone[1], horn.tone[2], horn.tone[3]
			tone.Parent = sound
		end
	end
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 30
	sound.RollOffMaxDistance = REACH
	return sound
end
return Horns
