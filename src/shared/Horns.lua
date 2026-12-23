-- The horns of all vehicles, by the ids of VehicleModels, for the traffic, the player's own bike, the bus and the ambulance.
-- map/sounds/horns.py makes one file for each, in map/sounds/horns/. After uploading them to Roblox, put the ids here.
-- A vehicle without an id uses a horn from the Creator Store at the given pitch (store, all by ProSoundEffects).
-- blasts: seconds on, off, on and so on, for one normal honk in traffic. pitch: only for those.
local IDS = {
	Scoopy2017 = "", Vario125 = "", Vario150 = "", NMAX = "",
	Calya = "", Ayla = "", Brio = "", Xenia = "", Xpander = "", Pajero = "",
	Carry = "", Angkot = "", Bus = "", Ambulance = "",
}
local BIKE, CAR, CAR2 = 9120382641, 9120382656, 9120382947
local BUS, SIREN = 9112971706, 9119165140
-- The steady part of the new files, in seconds: it repeats for as long as the horn is held
local LOOP, LOOPS = { 1, 4 }, { Scoopy2017 = { 1, 15 }, Vario125 = { 1, 15 }, Ambulance = { 0, 4 } }
local REACH = 260 -- studs: how far a horn is heard
local Horns = {
	Scoopy2017 = { store = BIKE, pitch = 1.08, volume = 0.88, blasts = { 0.1, 0.07, 0.14 } },
	Vario125 = { store = BIKE, pitch = 1.03, volume = 1, blasts = { 0.12, 0.08, 0.18 } },
	Vario150 = { store = BIKE, pitch = 1, volume = 1, blasts = { 0.12, 0.08, 0.16 } },
	NMAX = { store = BIKE, pitch = 0.95, volume = 1.05, blasts = { 0.14, 0.08, 0.2 } },
	Calya = { store = CAR, pitch = 1, volume = 1.2, blasts = { 0.35 } },
	Ayla = { store = CAR2, pitch = 1.04, volume = 1.12, blasts = { 0.18, 0.1, 0.25 } },
	Brio = { store = CAR2, pitch = 1.07, volume = 1.2, blasts = { 0.2, 0.1, 0.3 } },
	Xenia = { store = CAR, pitch = 0.97, volume = 1.25, blasts = { 0.45 } },
	Xpander = { store = CAR, pitch = 0.94, volume = 1.25, blasts = { 0.45 } },
	Pajero = { store = CAR, pitch = 0.88, volume = 1.5, blasts = { 0.6 } },
	Carry = { store = CAR2, pitch = 1.03, volume = 1.25, blasts = { 0.25, 0.1, 0.35 } },
	Angkot = { store = CAR2, pitch = 0.98, volume = 1.38, blasts = { 0.15, 0.08, 0.15, 0.08, 0.35 } },
	Bus = { store = BUS, pitch = 1, volume = 1.75, blasts = { 0.9 } },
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
	local sound = Instance.new("Sound")
	sound.Name = "Horn"
	sound.SoundId = horn.sound or "rbxassetid://" .. horn.store
	sound.Volume = horn.volume
	sound.PlaybackSpeed = horn.sound and 1 or horn.pitch
	sound.Looped = true
	if horn.sound then
		sound.PlaybackRegionsEnabled = true
		sound.LoopRegion = NumberRange.new(horn.loop[1], horn.loop[2])
	end
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 30
	sound.RollOffMaxDistance = REACH
	return sound
end
return Horns
