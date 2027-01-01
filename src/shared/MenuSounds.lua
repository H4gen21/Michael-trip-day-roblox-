-- The ticks and swishes of the menus, and how loud the whole game is. The loudness is the attribute "Loudness" on the
-- player, 0 to 10, and "Muted": the server keeps both for the next visit, see Graphics.
-- Only sounds inside the game are touched, through one SoundGroup that every sound is put in.
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local MenuSounds = { Most = 10, Default = 8 }

-- From the Roblox Creator Store, by ProSoundEffects: { clip, loudness, speed }. Short and quiet on purpose.
local CLIPS = {
	hover = { { 9119716036, 0.22, 1.5 } }, -- a button of a cassette deck
	pick = { { 9119717523, 0.5, 1.05 }, { 9126047581, 0.16, 1.15 } }, -- a toggle switch, with a little air
	back = { { 9119717523, 0.35, 0.8 } },
	sweep = { { 9126283906, 0.2, 1 } }, -- from one screen to the next
}
local AGAIN = 0.035 -- seconds between two hover ticks, for a cursor that runs over the whole list

local group
local function applies()
	if not group then return end
	group.Volume = player:GetAttribute("Muted") and 0 or MenuSounds.loudness() / MenuSounds.Default
end
function MenuSounds.loudness()
	local n = player:GetAttribute("Loudness")
	return type(n) == "number" and math.clamp(n, 0, MenuSounds.Most) or MenuSounds.Default
end
function MenuSounds.muted() return player:GetAttribute("Muted") == true end
function MenuSounds.set(loudness, muted)
	player:SetAttribute("Loudness", loudness)
	player:SetAttribute("Muted", muted)
	ReplicatedStorage:WaitForChild("BikeEvent"):FireServer("sound", loudness, muted)
end
-- Runs now and after every change
function MenuSounds.onChange(action)
	player:GetAttributeChangedSignal("Loudness"):Connect(action)
	player:GetAttributeChangedSignal("Muted"):Connect(action)
	action()
end

local clips, last = {}, 0
function MenuSounds.play(name)
	if name == "hover" then
		if os.clock() - last < AGAIN then return end
		last = os.clock()
	end
	for _, sound in ipairs(clips[name] or {}) do
		sound.TimePosition = 0
		sound:Play()
	end
end

-- Makes the group, puts every sound of the game in it, now and later, and loads the clips
local started = false
function MenuSounds.start()
	if started then return end
	started = true
	group = Instance.new("SoundGroup")
	group.Name, group.Parent = "Game", SoundService
	local function add(object)
		if object:IsA("Sound") and not object.SoundGroup then object.SoundGroup = group end
	end
	for _, place in ipairs({ workspace, SoundService }) do
		place.DescendantAdded:Connect(add)
		for _, object in ipairs(place:GetDescendants()) do add(object) end
	end
	for name, parts in pairs(CLIPS) do
		clips[name] = {}
		for i, clip in ipairs(parts) do
			local sound = Instance.new("Sound")
			sound.Name, sound.SoundId = "Menu " .. name, "rbxassetid://" .. clip[1]
			sound.Volume, sound.PlaybackSpeed, sound.Parent = clip[2], clip[3], SoundService
			clips[name][i] = sound
		end
	end
	MenuSounds.onChange(applies)
end

return MenuSounds
