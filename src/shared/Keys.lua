-- Which key does what. The player can change them in the menu ("Keys", the page is made at the bottom of Hud). Every script
-- asks here instead of naming a key itself. A changed key is the attribute "Key_<id>" on the player; the server keeps it for
-- the next visit, see Graphics.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Keys = {}

-- id, what it says in the menu, the key it starts with. Two with the same key cannot happen: see Keys.set
Keys.List = {
	{ id = "Gas", name = "Gas", key = "W" },
	{ id = "Brake", name = "Brake and reverse", key = "S" },
	{ id = "SteerLeft", name = "Steer left", key = "A" },
	{ id = "SteerRight", name = "Steer right", key = "D" },
	{ id = "SignalLeft", name = "Turn signal left", key = "Z" },
	{ id = "SignalRight", name = "Turn signal right", key = "X" },
	{ id = "GearUp", name = "Gear up", key = "E" },
	{ id = "GearDown", name = "Gear down", key = "Q" },
	{ id = "Manual", name = "Automatic or manual", key = "M" },
	{ id = "Horn", name = "Horn", key = "H" },
	{ id = "View", name = "Change the view", key = "V" },
	{ id = "Look", name = "Look around or back", key = "C" },
	{ id = "Road", name = "Back to road", key = "R" },
	{ id = "Vehicle", name = "Change vehicle", key = "B" },
	{ id = "Doors", name = "Doors of the bus", key = "F" },
	{ id = "Map", name = "Map", key = "N" },
	{ id = "Item", name = "Use the race item", key = "T" },
	{ id = "Menu", name = "Menu", key = "P" },
}
local DRIVE = { "Gas", "Brake", "SteerLeft", "SteerRight" }
-- Taken by Roblox itself, by getting off (Space), by the large menus (Return, Backspace) or by the fly mode for testing (G)
local TAKEN = { Unknown = true, Escape = true, Space = true, Return = true, KeypadEnter = true, Backspace = true, Tab = true, Slash = true,
	F9 = true, F11 = true, F12 = true, Print = true, LeftSuper = true, RightSuper = true, LeftMeta = true, RightMeta = true, G = true }
local SHORT = { LeftShift = "Left Shift", RightShift = "Right Shift", LeftControl = "Left Ctrl", RightControl = "Right Ctrl", LeftAlt = "Left Alt", RightAlt = "Right Alt",
	One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Zero = "0",
	Comma = ",", Period = ".", Semicolon = ";", Quote = "'", LeftBracket = "[", RightBracket = "]", Minus = "-", Equals = "=", BackSlash = "\\", Backquote = "`" }
local byId = {}
for _, k in ipairs(Keys.List) do byId[k.id] = k end

function Keys.default(id) return byId[id].key end
function Keys.attribute(id) return "Key_" .. id end
function Keys.valid(id, name) return byId[id] ~= nil and type(name) == "string" and #name <= 20 and name:match("^%w+$") ~= nil and not TAKEN[name] end
-- The name of the key for something, as Roblox calls it, and as the player reads it
function Keys.of(id) return Players.LocalPlayer:GetAttribute(Keys.attribute(id)) or byId[id].key end
function Keys.label(id)
	local name = Keys.of(id)
	return SHORT[name] or name
end

local code = {} -- by id, so that not every key press has to look them up
local waiting -- what gets the next key that is pressed: { id, done }
local changed = {}
local function read()
	for _, k in ipairs(Keys.List) do
		local ok, found = pcall(function() return Enum.KeyCode[Keys.of(k.id)] end)
		code[k.id] = ok and found or Enum.KeyCode[k.key]
	end
end
function Keys.is(input, id) return waiting == nil and input.KeyCode == code[id] end
-- Runs after every change, not now
function Keys.onChange(action) table.insert(changed, action) end

local function put(id, name)
	if name == byId[id].key then name = nil end
	Players.LocalPlayer:SetAttribute(Keys.attribute(id), name)
	ReplicatedStorage:WaitForChild("BikeEvent"):FireServer("key", id, name or byId[id].key)
end
-- Another thing that had this key gets the old one of this. Returns false for a key that cannot be used.
function Keys.set(id, name)
	if not Keys.valid(id, name) then return false end
	local before = Keys.of(id)
	for _, k in ipairs(Keys.List) do
		if k.id ~= id and Keys.of(k.id) == name then put(k.id, before) end
	end
	put(id, name)
	return true
end
function Keys.reset()
	for _, k in ipairs(Keys.List) do put(k.id, k.key) end
end
-- The next key that is pressed is for id. done() runs afterwards, also when it is called off.
function Keys.ask(id, done)
	Keys.cancel()
	waiting = { id = id, done = done }
end
function Keys.cancel()
	local was = waiting
	waiting = nil
	if was then was.done() end
end
function Keys.asking() return waiting and waiting.id end

-- Gas and steering. Roblox's own controls give them, also from a touch screen and a gamepad. Only for a player who changed
-- one of these four keys they are read here, or the old keys would still work.
local ownDrive = false
function Keys.drive(throttle, steer)
	if not ownDrive or UserInputService:GetFocusedTextBox() then return throttle, steer end
	local last = UserInputService:GetLastInputType().Name
	if last:find("^Gamepad") or last == "Touch" then return throttle, steer end
	local function held(id) return UserInputService:IsKeyDown(code[id]) and 1 or 0 end
	if waiting then return 0, 0 end
	return held("Gas") - held("Brake"), held("SteerRight") - held("SteerLeft")
end

if Players.LocalPlayer then
	local function again()
		read()
		ownDrive = false
		for _, id in ipairs(DRIVE) do if Keys.of(id) ~= byId[id].key then ownDrive = true end end
		for _, action in ipairs(changed) do action() end
	end
	again()
	for _, k in ipairs(Keys.List) do Players.LocalPlayer:GetAttributeChangedSignal(Keys.attribute(k.id)):Connect(again) end
	UserInputService.InputBegan:Connect(function(input)
		if not waiting or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
		local id, name = waiting.id, input.KeyCode.Name
		if not Keys.valid(id, name) then return end -- keeps waiting for one that can be used
		-- After this frame: the other scripts must not take the same press for the new key
		task.defer(function()
			if not waiting or waiting.id ~= id then return end
			Keys.set(id, name)
			Keys.cancel()
		end)
	end)
end

return Keys
