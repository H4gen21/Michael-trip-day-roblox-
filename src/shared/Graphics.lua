-- The Low and High graphics of a player. The choice is the attribute "Graphics" on the player: Street and Scenery draw less
-- on Low, and here the shadows and light effects go off. The server keeps it for the next visit,
-- together with the loudness of the game and the colours of the player's motorbikes: attributes that start with "Paint_",
-- and the keys they changed: "Key_" (Keys).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Keys = require(ReplicatedStorage:WaitForChild("Keys"))
local Graphics = { Levels = { "Low", "High" }, Default = "High" }

local function valid(level) return table.find(Graphics.Levels, level) ~= nil end

-- On the player's side ------------------------------------------------------------------------------
function Graphics.get() return Players.LocalPlayer:GetAttribute("Graphics") or Graphics.Default end
function Graphics.set(level)
	if level == Graphics.get() then return end
	Players.LocalPlayer:SetAttribute("Graphics", level) -- at once here
	ReplicatedStorage:WaitForChild("BikeEvent"):FireServer("graphics", level)
end
-- Runs now and after every change
function Graphics.onChange(action)
	Players.LocalPlayer:GetAttributeChangedSignal("Graphics"):Connect(function() action(Graphics.get()) end)
	action(Graphics.get())
end
function Graphics.start()
	local was = {} -- which effects the map has on
	Graphics.onChange(function(level)
		local high = level == "High"
		Lighting.GlobalShadows = high -- the place files do not set it
		-- The sky in the paint and the windows of the cars, and a little of its light in the shadows
		Lighting.EnvironmentSpecularScale, Lighting.EnvironmentDiffuseScale = high and 1 or 0, high and 0.3 or 0
		for _, effect in ipairs(Lighting:GetChildren()) do
			if effect:IsA("PostEffect") then
				if was[effect] == nil then was[effect] = effect.Enabled end
				effect.Enabled = high and was[effect]
			end
		end
	end)
end

-- On the server -------------------------------------------------------------------------------------
local store
local keyed = {} -- the players who changed a key during this visit
local unsaved = {} -- the players who changed it during this visit
local function key(player) return "User_" .. player.UserId end
-- In a place that is not published there is nothing to read from: then it lasts for the visit
function Graphics.load(player)
	local ok, saved = pcall(function()
		store = store or game:GetService("DataStoreService"):GetDataStore("PlayerSettings")
		return store:GetAsync(key(player))
	end)
	if not ok or type(saved) ~= "table" or unsaved[player] then return end
	if valid(saved.graphics) then player:SetAttribute("Graphics", saved.graphics) end
	for name, number in pairs(type(saved.paints) == "table" and saved.paints or {}) do
		if type(name) == "string" and name:find("^Paint_%w+$") and type(number) == "number" then player:SetAttribute(name, number) end
	end
	for id, name in pairs(type(saved.keys) == "table" and saved.keys or {}) do
		if Keys.valid(id, name) then player:SetAttribute(Keys.attribute(id), name) end
	end
	if type(saved.loudness) == "number" then player:SetAttribute("Loudness", math.clamp(saved.loudness, 0, 10)) end
	if type(saved.gauges) == "boolean" then player:SetAttribute("Gauges", saved.gauges) end
	if type(saved.kick) == "number" then player:SetAttribute("Kick", math.clamp(saved.kick, 0, 2)) end
	if type(saved.muted) == "boolean" then player:SetAttribute("Muted", saved.muted) end
end
function Graphics.choose(player, level)
	if not valid(level) then return end
	unsaved[player] = true
	player:SetAttribute("Graphics", level)
end
function Graphics.paint(player, name, number)
	unsaved[player] = true
	player:SetAttribute(name, number)
end
function Graphics.key(player, id, name)
	unsaved[player], keyed[player] = true, true
	player:SetAttribute(Keys.attribute(id), Keys.default(id) ~= name and name or nil)
end
-- The loudness of the game, 0 to 10, and whether it is off: MenuSounds uses them
function Graphics.sound(player, loudness, muted)
	if type(loudness) ~= "number" or loudness ~= loudness or type(muted) ~= "boolean" then return end
	unsaved[player] = true
	player:SetAttribute("Loudness", math.clamp(math.floor(loudness), 0, 10))
	player:SetAttribute("Muted", muted)
end
-- Whether the speed and the revs are on the screen: Gauges
function Graphics.gauges(player, on)
	if type(on) ~= "boolean" then return end
	unsaved[player] = true
	player:SetAttribute("Gauges", on)
end
-- How strong the kicks of gear changes and speed bumps are, 0 to 2: RideFeel
function Graphics.kick(player, n)
	if type(n) ~= "number" or n ~= n then return end
	unsaved[player] = true
	player:SetAttribute("Kick", math.clamp(math.floor(n), 0, 2))
end
function Graphics.save(player)
	if not unsaved[player] then return end
	local newKeys = keyed[player] and {} or nil
	unsaved[player], keyed[player] = nil, nil
	local level, paints = player:GetAttribute("Graphics"), {}
	local loudness, muted = player:GetAttribute("Loudness"), player:GetAttribute("Muted")
	local gauges, kick = player:GetAttribute("Gauges"), player:GetAttribute("Kick")
	if not store then return end
	for name, value in pairs(player:GetAttributes()) do
		if name:find("^Paint_") then paints[name] = value end
		if newKeys and name:find("^Key_") then newKeys[name:sub(5)] = value end
	end
	local ok, problem = pcall(function()
		store:UpdateAsync(key(player), function(old)
			old = type(old) == "table" and old or {}
			old.graphics = level or old.graphics
			if loudness ~= nil then old.loudness, old.muted = loudness, muted end
			if kick ~= nil then old.kick = kick end
			if gauges ~= nil then old.gauges = gauges end
			if newKeys then old.keys = newKeys end
			old.paints = old.paints or {}
			for name, number in pairs(paints) do old.paints[name] = number end
			return old, { player.UserId }
		end)
	end)
	if not ok then warn("Graphics and colours not saved: " .. tostring(problem)) end
end

return Graphics
