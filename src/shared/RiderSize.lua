-- Every player's character gets the size of a real rider, so that a tall or bulky avatar does not hide the motorbike.
-- Used on the server; the size reaches all players from there.
local RiderSize = {}

local STUDS = 1 / 0.28
RiderSize.Height = 1.6 * STUDS -- standing, to the top of the head
local WIDTH = 0.66 * STUDS -- over both arms, at most
local DEPTH = 0.25 * STUDS -- of the chest, at most: arms and legs get as deep as the chest, and more than this makes slabs of them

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
-- Its height standing, whatever it is doing now, without hair and hats
function RiderSize.height(character)
	local humanoid, root, head = character:FindFirstChildOfClass("Humanoid"), part(character, "HumanoidRootPart"), part(character, "Head")
	if not humanoid or not root or not head then return nil end
	if humanoid.RigType == Enum.HumanoidRigType.R6 then return 5 / 2 * root.Size.Y end
	return humanoid.HipHeight + root.Size.Y / 2 + rise(character, "HumanoidRootPart", "LowerTorso", "Root") + rise(character, "LowerTorso", "UpperTorso", "Waist")
		+ rise(character, "UpperTorso", "Head", "Neck") + head.Size.Y / 2
end

-- One step towards the right size; true when nothing had to change
local function step(character, humanoid)
	local height = RiderSize.height(character)
	if not height or height < 1 then return true end
	local k = math.clamp(RiderSize.Height / height, 0.3, 3)
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		if math.abs(k - 1) < 0.01 then return true end
		character:ScaleTo(character:GetScale() * k)
		return false
	end
	local tall, wide, deep, head = humanoid:FindFirstChild("BodyHeightScale"), humanoid:FindFirstChild("BodyWidthScale"), humanoid:FindFirstChild("BodyDepthScale"), humanoid:FindFirstChild("HeadScale")
	local chest, arm = part(character, "UpperTorso"), part(character, "LeftUpperArm")
	if not (tall and wide and deep and head and chest and arm) then return true end
	-- Width and depth grow and shrink with the height, unless that is still too much
	local w = math.min(k, WIDTH / (chest.Size.X + 2 * arm.Size.X))
	local d = math.min(k, DEPTH / chest.Size.Z)
	if math.abs(k - 1) < 0.01 and w > 0.98 and d > 0.98 then return true end
	tall.Value = tall.Value * k
	wide.Value = wide.Value * w
	deep.Value = deep.Value * d
	head.Value = head.Value * math.min(k, math.max(w, 0.85)) -- a head as wide as before on narrow shoulders looks like a doll
	return false
end

-- Waits for it, as Roblox applies a new size a moment later
function RiderSize.fit(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end
	for _ = 1, 4 do
		if not character.Parent or step(character, humanoid) then return end
		task.wait(0.1)
	end
end

return RiderSize
