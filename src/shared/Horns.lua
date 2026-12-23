-- The horns of all vehicles, by the ids of VehicleModels, for the traffic and for the player's own bike.
-- All use one sound from Roblox's own documentation at another pitch. For a better horn, put its id in SOUND or give
-- one kind its own sound = "rbxassetid://...". loop: seconds of the clip, from and to, that repeat while the horn is held.
-- blasts: seconds on, off, on and so on, for one normal honk in traffic.
local SOUND = "rbxassetid://9120386436"
local REACH = 260 -- studs: how far a horn is heard
local Horns = {
	Motorbike = { pitch = 1.55, volume = 0.35, blasts = { 0.12, 0.08, 0.16 } },
	Car = { pitch = 1, volume = 0.5, blasts = { 0.45 } },
	Angkot = { pitch = 0.8, volume = 0.55, blasts = { 0.22, 0.1, 0.35 } },
	-- The bikes you can choose
	Scoopy2017 = { pitch = 1.68, volume = 0.35, loop = { 0.1, 0.3 }, blasts = { 0.1, 0.07, 0.14 } },
	Vario125 = { pitch = 1.5, volume = 0.4, loop = { 0.1, 0.3 }, blasts = { 0.12, 0.08, 0.18 } },
}
Horns.Reach = REACH

-- A new Sound for a vehicle, not playing and without a parent. It loops, so it lasts for as long as it plays.
function Horns.make(id)
	local horn = Horns[id] or Horns.Motorbike
	local sound = Instance.new("Sound")
	sound.Name = "Horn"
	sound.SoundId = horn.sound or SOUND
	sound.Volume = horn.volume
	sound.PlaybackSpeed = horn.pitch
	sound.Looped = true
	if horn.loop then -- the start is heard once, then only the steady part repeats: one long honk
		sound.PlaybackRegionsEnabled = true
		sound.LoopRegion = NumberRange.new(horn.loop[1], horn.loop[2])
	end
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = REACH
	return sound
end
return Horns
