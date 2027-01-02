-- Every player has the same body: the standard one of Roblox, as tall and wide as a real rider, so that it fits every seat and does
-- not hide the motorbike. The head, face, hair, clothes, accessories and colours stay the player's own.
-- Used on the server; the body reaches all players from there.
local RiderSize = {}

local STUDS = 1 / 0.28
RiderSize.Height = 1.6 * STUDS -- standing, to the top of the head
local NECK = 1.314 * STUDS -- to where the neck begins: by this they are all as tall, whatever head they have
local HEAD = 0.85 -- the scale of the head and the hair
local WIDTH = 0.66 * STUDS -- over both arms
local DEPTH = 0.25 * STUDS -- of the chest: arms and legs get as deep as the chest, and more than this makes slabs of them

local function part(character, name)
	local p = character:FindFirstChild(name)
	return p and p:IsA("BasePart") and p or nil
end
-- How much higher the second part is than the first when the character stands straight: both have a point where they meet
local function rise(character, lower, upper, joint)
	local a, b = part(character, lower), part(character, upper)
	a, b = a and a:FindFirstChild(joint .. "RigAttachment"), b and b:FindFirstChild(joint .. "RigAttachment")
	return a and b and a.Position.Y - b.Position.Y or 0
end
local function neckOf(character)
	local chest = part(character, "UpperTorso")
	local neck = chest and chest:FindFirstChild("NeckRigAttachment")
	return neck and neck.Position.Y or 0
end
-- How high the neck is when it stands, whatever it is doing now
function RiderSize.neck(character)
	local humanoid, root = character:FindFirstChildOfClass("Humanoid"), part(character, "HumanoidRootPart")
	if not humanoid or not root then return nil end
	return humanoid.HipHeight + root.Size.Y / 2 + rise(character, "HumanoidRootPart", "LowerTorso", "Root") + rise(character, "LowerTorso", "UpperTorso", "Waist")
		+ neckOf(character)
end

-- One step towards the right size; true when nothing had to change
local function step(character, humanoid)
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		local root = part(character, "HumanoidRootPart")
		local k = root and math.clamp(RiderSize.Height / (5 / 2 * root.Size.Y), 0.3, 3) or 1
		if math.abs(k - 1) < 0.01 then return true end
		character:ScaleTo(character:GetScale() * k)
		return false
	end
	local neck = RiderSize.neck(character)
	local tall, wide, deep, head = humanoid:FindFirstChild("BodyHeightScale"), humanoid:FindFirstChild("BodyWidthScale"), humanoid:FindFirstChild("BodyDepthScale"), humanoid:FindFirstChild("HeadScale")
	local chest, arm = part(character, "UpperTorso"), part(character, "LeftUpperArm")
	if not neck or neck < 1 or not (tall and wide and deep and head and chest and arm) then return true end
	local k = math.clamp(NECK / neck, 0.3, 3)
	local w = math.clamp(WIDTH / (chest.Size.X + 2 * arm.Size.X), 0.2, 3)
	local d = math.clamp(DEPTH / chest.Size.Z, 0.2, 3)
	if math.max(math.abs(k - 1), math.abs(w - 1), math.abs(d - 1)) < 0.01 and math.abs(head.Value - HEAD) < 0.01 then return true end
	tall.Value = tall.Value * k
	wide.Value = wide.Value * w
	deep.Value = deep.Value * d
	head.Value = HEAD
	return false
end

-- Waits for it, as Roblox applies a new size a moment later
function RiderSize.fit(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end
	for _ = 1, 5 do
		if not character.Parent or step(character, humanoid) then return end
		task.wait(0.1)
	end
end

-- The shape: torso, arms and legs of the standard body (0), no slim or tall type. To be called once the player's own look is there,
-- and followed by fit. True when it is the standard body now
local PARTS = { "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }
function RiderSize.shape(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	for try = 1, 3 do
		if not humanoid or not character.Parent or humanoid.Health <= 0 then return false end
		local ok, done = pcall(function()
			local look = humanoid:GetAppliedDescription()
			local same = look.BodyTypeScale == 0 and look.ProportionScale == 0
			for _, name in ipairs(PARTS) do
				if look[name] ~= 0 then look[name], same = 0, false end
			end
			if same then return true end
			look.BodyTypeScale, look.ProportionScale = 0, 0
			look.HeightScale, look.WidthScale, look.DepthScale, look.HeadScale = 1, 1, 1, 1
			humanoid:ApplyDescriptionAsync(look)
			return true
		end)
		if ok and done then return true end
		if try == 3 then warn("The standard body could not be put on " .. character.Name .. ": " .. tostring(done)) end
		task.wait(1)
	end
	return false
end

return RiderSize
