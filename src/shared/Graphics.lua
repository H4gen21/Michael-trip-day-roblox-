-- The Low and High graphics of a player. The choice is the attribute "Graphics" on the player: Street and Scenery draw less
-- on Low, and here the shadows and light effects go off. The server keeps it for the next visit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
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
local unsaved = {} -- the players who changed it during this visit
local function key(player) return "User_" .. player.UserId end
-- In a place that is not published there is nothing to read from: then it lasts for the visit
function Graphics.load(player)
	local ok, saved = pcall(function()
		store = store or game:GetService("DataStoreService"):GetDataStore("PlayerSettings")
		return store:GetAsync(key(player))
	end)
	if ok and type(saved) == "table" and valid(saved.graphics) and not unsaved[player] then
		player:SetAttribute("Graphics", saved.graphics)
	end
end
function Graphics.choose(player, level)
	if not valid(level) then return end
	unsaved[player] = true
	player:SetAttribute("Graphics", level)
end
function Graphics.save(player)
	if not unsaved[player] then return end
	unsaved[player] = nil
	local level = player:GetAttribute("Graphics")
	if not store then return end
	local ok, problem = pcall(function()
		store:UpdateAsync(key(player), function(old)
			old = type(old) == "table" and old or {}
			old.graphics = level
			return old, { player.UserId }
		end)
	end)
	if not ok then warn("Graphics choice not saved: " .. tostring(problem)) end
end

return Graphics
