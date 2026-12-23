-- The horns of all vehicles, by the ids of VehicleModels, for the traffic, the player's own bike, the bus and the ambulance.
-- All of them are in one sound file, map/sounds/horns.wav, made by map/sounds/horns.py. After it is uploaded to Roblox,
-- put its id in HORNS. Until then every horn is one sound from Roblox's documentation at another pitch.
-- at: where a horn starts and ends in the file, and the steady part in it that repeats for as long as it is held (seconds;
-- horns.py prints them). pitch: only for the sound used until then. blasts: seconds on, off, on and so on, for one normal
-- honk in traffic.
local HORNS = "" -- "rbxassetid://..."
local OLD = "rbxassetid://9120386436"
local OLD_LOOP = { 0.1, 0.3 } -- the steady part of the old sound
local REACH = 260 -- studs: how far a horn is heard
local Horns = {
	Scoopy2017 = { pitch = 1.68, volume = 0.35, blasts = { 0.1, 0.07, 0.14 }, at = { 0.000, 1.210, 0.120, 1.120 } },
	Vario125 = { pitch = 1.5, volume = 0.4, blasts = { 0.12, 0.08, 0.18 }, at = { 1.330, 2.540, 1.450, 2.450 } },
	Vario150 = { pitch = 1.46, volume = 0.4, blasts = { 0.12, 0.08, 0.16 }, at = { 2.660, 3.870, 2.780, 3.780 } },
	NMAX = { pitch = 1.35, volume = 0.42, blasts = { 0.14, 0.08, 0.2 }, at = { 3.990, 5.200, 4.110, 5.110 } },
	Calya = { pitch = 1.08, volume = 0.48, blasts = { 0.35 }, at = { 5.320, 6.530, 5.440, 6.440 } },
	Ayla = { pitch = 1.12, volume = 0.45, blasts = { 0.18, 0.1, 0.25 }, at = { 6.650, 7.860, 6.770, 7.770 } },
	Brio = { pitch = 1.15, volume = 0.48, blasts = { 0.2, 0.1, 0.3 }, at = { 7.980, 9.190, 8.100, 9.100 } },
	Xenia = { pitch = 1.02, volume = 0.5, blasts = { 0.45 }, at = { 9.310, 10.520, 9.430, 10.430 } },
	Xpander = { pitch = 0.98, volume = 0.5, blasts = { 0.45 }, at = { 10.640, 11.850, 10.760, 11.760 } },
	Pajero = { pitch = 0.88, volume = 0.6, blasts = { 0.6 }, at = { 11.970, 13.180, 12.090, 13.090 } },
	Carry = { pitch = 1.05, volume = 0.5, blasts = { 0.25, 0.1, 0.35 }, at = { 13.300, 14.510, 13.420, 14.420 } },
	Angkot = { pitch = 0.95, volume = 0.55, blasts = { 0.15, 0.08, 0.15, 0.08, 0.35 }, at = { 14.630, 15.840, 14.750, 15.750 } },
	Bus = { pitch = 0.6, volume = 0.7, blasts = { 0.9 }, at = { 15.960, 17.170, 16.080, 17.080 } },
	Ambulance = { pitch = 1.45, volume = 0.3, blasts = { 4 }, at = { 17.290, 21.290, 17.290, 21.290 } },
}
Horns.CarrySacks, Horns.CarryTarpaulin = Horns.Carry, Horns.Carry
Horns.Motorbike, Horns.Car = Horns.Vario125, Horns.Xenia -- for a vehicle without its own
Horns.Reach = REACH
Horns.Own = HORNS ~= "" -- whether the real file is in use

-- A new Sound for a vehicle, not playing and without a parent. It lasts for as long as it plays.
function Horns.make(id)
	local horn = Horns[id] or Horns.Motorbike
	local at = horn.at
	local sound = Instance.new("Sound")
	sound.Name = "Horn"
	sound.SoundId = Horns.Own and HORNS or OLD
	sound.Volume = horn.volume
	sound.PlaybackSpeed = Horns.Own and 1 or horn.pitch
	sound.Looped = true
	sound.PlaybackRegionsEnabled = true
	if Horns.Own then
		sound.PlaybackRegion = NumberRange.new(at[1], at[2])
		sound.LoopRegion = NumberRange.new(at[3], at[4])
	else
		sound.LoopRegion = NumberRange.new(OLD_LOOP[1], OLD_LOOP[2])
	end
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = REACH
	return sound
end
return Horns
