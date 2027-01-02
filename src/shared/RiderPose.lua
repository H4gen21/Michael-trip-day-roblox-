-- Puts everyone on a motorbike in a riding position: hands on the grips, feet on the floorboard, elbows down. Passengers sit too:
-- behind the rider with the feet on the pegs, and in cars and buses with bent knees and the hands on them.
-- Roblox only has one way to sit, with the arms and legs in the air. Each player's side does this for everyone it sees, also a character
-- that is no player, as it has no animations and would stand on the seat; so nothing
-- is sent. It writes the joints right after the animations did; when someone gets off or falls, it stops and the animations go on.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local M = require(ReplicatedStorage:WaitForChild("RouteData")).StudsPerMetre
local RideFeel = require(ReplicatedStorage:WaitForChild("RideFeel"))
local RiderPose = {}

local FAR = 60 * M -- further away nobody sees it
local IN = 0.25 -- seconds to get from the usual pose to this one
local STRETCH = 0.96 -- arms and legs are never quite straight
local LEAN = math.rad(38) -- forward at most, for riders with short arms
local FORWARD, FORWARD_MOST = 0.05 * M, 0.22 * M -- riders of 1.6 m sit a little forward on the seat, those with short legs or arms further
local EASY = math.rad(30) -- leaning more than this, they rather slide forward
local BACK = 0.08 * M -- the feet stay on the floorboard: at most this far behind where they would like to be, and higher if need be
local FOOT = 0.02 * M -- how far before the middle of the floorboard the ankles would like to be
-- Who sits behind the rider: hands at the rider's waist, feet on the pegs, in metres from the top of their own seat
local WAIST, PEG = Vector3.new(0.19, 0.2, -0.38), Vector3.new(0.21, -0.44, -0.25)
-- Who sits in a car or a bus, the same way: hands on the thighs, feet on the floor, which is SEAT below the seat in a bus
local LAP, SEAT = Vector3.new(0.12, 0.19, -0.27), 0.465
local ASTRIDE, AHEAD, LOW = 0.11, 0.28, 0.55 -- where the feet are: beside the middle, before the hips, and further for each metre the seat is lower
local CAR_FLOOR, ROOT = 0.36, 1.7 -- of a car: metres above the road, and studs from there to the middle of its root
local ELBOW = 0.2 -- how far the elbows point outwards, for 1 downwards
local SINK = 0.45 -- the thighs go this part of their thickness into the seat, as a soft seat gives way
local X = Vector3.new(1, 0, 0)
local LIMBS = { "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot" }

-- The joints of a character, by the part they carry: { joint, at, to }. `at` is in the part before it, `to` in the part itself.
-- Characters have Motor6Ds or, since the new avatar joints, AnimationConstraints. nil: not complete yet, or an R6 body
function RiderPose.joints(character)
	local joints = {}
	local function find(name)
		local p = character:FindFirstChild(name)
		for _, j in ipairs(p and p:GetChildren() or {}) do
			if j:IsA("Motor6D") then
				joints[name] = { j, j.C0, j.C1, p }
				return true
			elseif j:IsA("AnimationConstraint") and j.Attachment0 and j.Attachment1 and j.Attachment1.Parent == p then
				joints[name] = { j, j.Attachment0.CFrame, j.Attachment1.CFrame, p }
				return true
			end
		end
		return false
	end
	for _, name in ipairs({ "LowerTorso", "UpperTorso", "Head" }) do if not find(name) then return nil end end
	for _, side in ipairs({ "Left", "Right" }) do
		for _, limb in ipairs(LIMBS) do if not find(side .. limb) then return nil end end
	end
	return joints
end

-- A frame whose -Y points along `down` and whose X is as near to `right` as that allows
local function limb(at, down, right)
	local y = -down.Unit
	local x = (right - y * right:Dot(y)).Unit
	return CFrame.fromMatrix(at, x, y, x:Cross(y))
end

-- Two bones from `start` to `goal`, bending towards `pole`. upper and lower: joints of those parts; last: the joint after them.
-- Returns where both parts are. The shoulder joint sits beside the middle of the arm, so it takes a few rounds to get it exact.
-- hinge: 1 for a knee, which bends to the front, -1 for an elbow.
local function twoBones(hinge, start, goal, pole, upper, lower, last)
	local side = lower[2].Position - upper[3].Position -- from the first joint to the second, in the upper part
	local a, b = math.abs(side.Y), (last[2].Position - lower[3].Position).Magnitude
	local off = Vector3.new(side.X, 0, side.Z)
	local first, frame, knee = start, nil, nil
	for _ = 1, 10 do
		local way = goal - first
		local d = math.clamp(way.Magnitude, math.abs(a - b) + 0.01, a + b - 0.001)
		way = way.Unit
		local bend = (pole - way * pole:Dot(way)).Unit
		local along = (a * a - b * b + d * d) / (2 * d)
		knee = first + way * along + bend * math.sqrt(math.max(a * a - along * along, 0))
		frame = limb(Vector3.new(), knee - first, way:Cross(bend) * hinge)
		first = first:Lerp(start + frame * off, 0.6)
	end
	local top = frame + (start - frame * upper[3].Position)
	local elbow = top * lower[2].Position
	return top, elbow
end

-- Where each part of the body is from the HumanoidRootPart, and the lean that brings the arms within reach.
-- grips, feet: for -1 (left) and 1 (right). A grip is a frame with X to the right along the bar; a foot the place of the ankle.
-- forward, down: how far the hips are from where Roblox puts them
function RiderPose.solve(joints, grips, feet, forward, down)
	local pose = {}
	local hips = CFrame.new(0, -down, -forward) * joints.LowerTorso[2] * joints.LowerTorso[3]:Inverse()
	pose.LowerTorso = hips
	local waist = hips * joints.UpperTorso[2]
	local hands = {}
	for side, name in pairs({ [-1] = "Left", [1] = "Right" }) do
		-- The bar lies in the closed hand, its back up and forward; the arm comes from above and behind
		local back = (Vector3.new(0, 0.45, 1)).Unit
		local bar = grips[side].RightVector * side
		back = (back - bar * back:Dot(bar)).Unit
		local hand = CFrame.fromMatrix(grips[side].Position, back:Cross(bar), back, bar)
		hands[side] = { name = name, hand = hand, wrist = hand * joints[name .. "Hand"][3].Position }
	end
	-- Lean forward only as far as needed
	local lean, chest = 0, nil
	local along = grips[1].Position - grips[-1].Position
	local twist = math.atan2(-along.Z, along.X) * 0.5 -- the shoulders turn along with the handlebar
	while true do
		chest = waist * CFrame.Angles(-lean, 0, 0) * CFrame.Angles(0, twist, 0) * joints.UpperTorso[3]:Inverse()
		local most = 0
		for side, h in pairs(hands) do
			local upper, lower, last = joints[h.name .. "UpperArm"], joints[h.name .. "LowerArm"], joints[h.name .. "Hand"]
			local out = lower[2].Position - upper[3].Position
			local long = math.abs(out.Y) + (last[2].Position - lower[3].Position).Magnitude
			h.start = chest * upper[2].Position
			most = math.max(most, (h.wrist - h.start - chest.RightVector * out.X).Magnitude / long)
		end
		local there = most <= STRETCH - 0.015
		if there then -- the elbow turns the shoulder joint a little: only now it is certain that a wide arm reaches
			for side, h in pairs(hands) do
				local lower, last = joints[h.name .. "LowerArm"], joints[h.name .. "Hand"]
				local _, elbow = twoBones(-1, h.start, h.wrist, Vector3.new(side * ELBOW, -1, 0.25), joints[h.name .. "UpperArm"], lower, last)
				if math.abs((h.wrist - elbow).Magnitude - (last[2].Position - lower[3].Position).Magnitude) > 0.002 then there = false end
			end
		end
		if there or lean >= LEAN then break end
		lean = math.min(lean + math.rad(2), LEAN)
	end
	pose.UpperTorso = chest
	pose.Head = chest * joints.Head[2] * CFrame.Angles(0, -twist, 0) * CFrame.Angles(lean * 0.8, 0, 0) * joints.Head[3]:Inverse() -- still looks at the road

	local lifted = 0 -- how far the feet stay above the floorboard
	for side, h in pairs(hands) do
		local upper, lower = joints[h.name .. "UpperArm"], joints[h.name .. "LowerArm"]
		local top, elbow = twoBones(-1, h.start, h.wrist, Vector3.new(side * ELBOW, -1, 0.25), upper, lower, joints[h.name .. "Hand"])
		pose[h.name .. "UpperArm"] = top
		-- The forearm takes half of the twist between elbow and hand
		local right = (top.RightVector + h.hand.RightVector).Unit
		local fore = limb(Vector3.new(), h.wrist - elbow, right)
		pose[h.name .. "LowerArm"] = fore + (elbow - fore * lower[3].Position)
		pose[h.name .. "Hand"] = h.hand

		local thigh, shin, foot = joints[h.name .. "UpperLeg"], joints[h.name .. "LowerLeg"], joints[h.name .. "Foot"]
		local hip = hips * thigh[2].Position
		-- As far forward on the floorboard as the legs allow. Legs that are too short for it do not reach down to it
		local ankle = feet[side]
		local bone = shin[2].Position - thigh[3].Position
		local reach = (math.abs(bone.Y) + (foot[2].Position - shin[3].Position).Magnitude) * STRETCH
		local dx, dy = ankle.X - hip.X, hip.Y - ankle.Y
		local z = math.clamp(hip.Z - math.sqrt(math.max(reach * reach - dx * dx - dy * dy, 0)), ankle.Z, ankle.Z + BACK)
		local low = math.sqrt(math.max(reach * reach - dx * dx - (z - hip.Z) ^ 2, 0))
		lifted = math.max(lifted, dy - low)
		ankle = Vector3.new(ankle.X, math.max(ankle.Y, hip.Y - low), z)
		local upperLeg, knee = twoBones(1, hip, ankle, Vector3.new(side * 0.12, 0.5, -1), thigh, shin, foot)
		pose[h.name .. "UpperLeg"] = upperLeg
		local lowerLeg = limb(Vector3.new(), ankle - knee, X)
		pose[h.name .. "LowerLeg"] = lowerLeg + (knee - lowerLeg * shin[3].Position)
		pose[h.name .. "Foot"] = CFrame.Angles(0, -side * math.rad(6), 0) * (foot[3] - foot[3].Position):Inverse() + ankle
		pose[h.name .. "Foot"] = pose[h.name .. "Foot"] * CFrame.new(-foot[3].Position)
	end
	return pose, lean, lifted
end
-- How far forward someone sits: found once, with the handlebar straight, so that nobody slides about while steering
function RiderPose.slide(joints, grips, feet, down)
	local a, b = grips[-1].Position, grips[1].Position
	local straight = {}
	for side = -1, 1, 2 do straight[side] = CFrame.new(side * (b - a).Magnitude / 2, (a.Y + b.Y) / 2, (a.Z + b.Z) / 2) end
	local forward = FORWARD
	while forward < FORWARD_MOST do
		local _, lean, lifted = RiderPose.solve(joints, straight, feet, forward, down)
		if lean <= EASY and lifted <= 0.001 then break end
		forward = math.min(forward + 0.02 * M, FORWARD_MOST)
	end
	return forward
end

-- How far the hips go down to sit on the seat. Roblox leaves room under them, for legs that point straight ahead.
-- top: the top of the seat, from the HumanoidRootPart
function RiderPose.down(joints, top)
	local hips = joints.LowerTorso
	local under = (hips[2] * hips[3]:Inverse()).Position.Y - hips[4].Size.Y / 2
	return math.max(under - top - joints.LeftUpperLeg[4].Size.Z * (0.5 - SINK), 0)
end

local BEFORE = { LowerTorso = "HumanoidRootPart", UpperTorso = "LowerTorso", Head = "UpperTorso" }
for _, side in ipairs({ "Left", "Right" }) do
	BEFORE[side .. "UpperArm"], BEFORE[side .. "LowerArm"], BEFORE[side .. "Hand"] = "UpperTorso", side .. "UpperArm", side .. "LowerArm"
	BEFORE[side .. "UpperLeg"], BEFORE[side .. "LowerLeg"], BEFORE[side .. "Foot"] = "LowerTorso", side .. "UpperLeg", side .. "LowerLeg"
end
-- What each joint has to be set to for that pose
function RiderPose.turns(joints, pose)
	local turns = {}
	for name, joint in pairs(joints) do
		local before = pose[BEFORE[name]]
		local own = before and before:Inverse() * pose[name] or pose[name]
		turns[joint[1]] = joint[2]:Inverse() * own * joint[3]
	end
	return turns
end

-- What is there to hold and stand on. Motorbike: the grips and the floorboard, or nil for the driver of something else, or when it
-- is not here yet. Passengers: where the hands and soles go, from the top of their seat. seat: nil in a bus of the timetable
local function holds(model, seat)
	if seat and seat.Name == "Pillion" then return { looks = seat, hands = WAIST, feet = PEG } end
	if not seat or seat.Name:match("^Passenger") then
		local high, root = SEAT, seat and model:FindFirstChild("Root")
		if root and model:FindFirstChild("Shell") then
			high = (root.CFrame:PointToObjectSpace(seat.Position).Y + seat.Size.Y / 2 + ROOT) / M - CAR_FLOOR
		end
		high = math.clamp(high, 0.08, 0.5)
		return { looks = seat, hands = LAP, feet = Vector3.new(ASTRIDE, -high, -AHEAD - math.max(SEAT - high, 0) * LOW) }
	end
	local looks, root = model:FindFirstChild("Looks"), model:FindFirstChild("Root")
	if not looks or not root then return nil end
	local found = { looks = looks, floor = looks:FindFirstChild("Floor"), grips = {} }
	for _, p in ipairs(looks:GetChildren()) do
		if p.Name == "Grip" then found.grips[root.CFrame:PointToObjectSpace(p.Position).X < 0 and -1 or 1] = p end
	end
	return found.floor and found.grips[1] and found.grips[-1] and found or nil
end

local riders = {} -- by character: { character, seat, holds, joints, turns, since, next }
local function near(a, b) return a and (a.Position - b.Position).Magnitude < 0.004 and a.RightVector:Dot(b.RightVector) > 0.99999 end

-- How far someone is thrown up off the seat by a speed bump, in studs. Your own motorbike knows that itself (RideFeel); of the
-- others the server says how high, in the attribute "Hop": a number that goes on, with the height in metres behind the dot
local HOP_FALL = 14 -- m/s2
local function hopOf(me, rider, now)
	if not rider.seat then return 0 end
	if me and not rider.holds.hands then return RideFeel.hop * M end
	local n = rider.seat.Parent:GetAttribute("Hop") or 0
	if rider.hopped and n ~= rider.hopped then rider.hopAt, rider.high = now, n % 1 end
	rider.hopped = n
	if not rider.hopAt then return 0 end
	local t = now - rider.hopAt
	local h = math.sqrt(2 * HOP_FALL * rider.high) * t - HOP_FALL / 2 * t * t
	if h < 0 then rider.hopAt = nil end
	return math.max(h, 0) * M
end

local SHIFTER, LIFT = math.rad(26), 0.035 * M -- how far the left toes go up or down to change gear, and the whole foot with them
local SQUEEZE = math.rad(14) -- how far the left hand rolls back with the clutch
local function changed(character, rider)
	for _, joint in pairs(rider.joints) do
		if joint[4].Parent ~= character or joint[1].Parent == nil then return true end
	end
	return rider.joints.UpperTorso[4].Size ~= rider.size
end
local function pose(me, rider, root, now)
	local character, seat = rider.character, rider.seat
	if not rider.joints or not rider.holds or seat and rider.holds.looks.Parent ~= seat.Parent then
		if now < rider.next then return end
		rider.next = now + 0.5
		rider.holds = holds(seat and seat.Parent, seat)
		rider.joints = rider.holds and RiderPose.joints(character)
		rider.turns, rider.forward = nil, nil
		if not rider.joints then return end
		rider.size = rider.joints.UpperTorso[4].Size
		rider.since = rider.since or now
	elseif changed(character, rider) then -- got another size or body: read the joints again
		rider.joints = nil
		return
	end
	local spot, h = root.CFrame, rider.holds
	if h.hands then
		-- All of it is fixed to the seat, so it is worked out once
		if not rider.turns then
			-- in a bus of the timetable BusSeats holds them, half a stud above the seat
			local top = seat and spot:ToObjectSpace(seat.CFrame) * CFrame.new(0, seat.Size.Y / 2, 0) or CFrame.new(0, -root.Size.Y / 2 - 0.5, 0)
			local hand, foot = h.hands * M, h.feet * M
			local grips, feet = {}, {}
			for side, name in pairs({ [-1] = "Left", [1] = "Right" }) do
				grips[side] = top * CFrame.new(hand.X * side, hand.Y, hand.Z)
				local sole = character[name .. "Foot"].Size.Y / 2 + rider.joints[name .. "Foot"][3].Position.Y
				feet[side] = top * Vector3.new(foot.X * side, foot.Y + sole, foot.Z)
			end
			rider.turns = RiderPose.turns(rider.joints, (RiderPose.solve(rider.joints, grips, feet, 0, RiderPose.down(rider.joints, top.Position.Y))))
		end
		local part = math.min((now - rider.since) / IN, 1)
		for joint, turn in pairs(rider.turns) do joint.Transform = part < 1 and joint.Transform:Lerp(turn, part) or turn end
		local hop, hips = hopOf(me, rider, now), rider.joints.LowerTorso[1]
		if hop > 0 then hips.Transform = CFrame.new(0, hop, 0) * hips.Transform end
		return
	end
	local left, right, floor = spot:ToObjectSpace(h.grips[-1].CFrame), spot:ToObjectSpace(h.grips[1].CFrame), spot:ToObjectSpace(h.floor.CFrame)
	local hop = hopOf(me, rider, now)
	local tap = me and RideFeel.foot or 0
	if hop ~= (rider.hop or 0) or tap ~= (rider.tap or 0) then rider.hop, rider.tap, rider.turns = hop, tap, nil end
	if not rider.turns or not (near(rider.left, left) and near(rider.right, right) and near(rider.floor, floor)) then
		rider.left, rider.right, rider.floor = left, right, floor
		local feet = {}
		for side, name in pairs({ [-1] = "Left", [1] = "Right" }) do
			local ankle, foot = rider.joints[name .. "Foot"][3].Position, character[name .. "Foot"].Size
			local wide = math.min(rider.joints[name .. "UpperLeg"][2].Position.X * side, math.max(h.floor.Size.X / 2 - foot.X * 0.4, 0.05 * M))
			feet[side] = floor * Vector3.new(side * math.abs(wide), h.floor.Size.Y / 2 + foot.Y / 2 + ankle.Y, -FOOT)
			if side < 0 and tap > 0 then feet[side] = feet[side] + Vector3.new(0, tap * LIFT, 0) end
		end
		local grips = { [-1] = left, [1] = right }
		rider.down = rider.forward and rider.down or RiderPose.down(rider.joints, spot:ToObjectSpace(rider.seat.CFrame).Position.Y + rider.seat.Size.Y / 2)
		rider.forward = rider.forward or RiderPose.slide(rider.joints, grips, feet, rider.down)
		rider.turns = RiderPose.turns(rider.joints, (RiderPose.solve(rider.joints, grips, feet, rider.forward, rider.down - hop)))
	end
	local part = math.min((now - rider.since) / IN, 1)
	for joint, turn in pairs(rider.turns) do joint.Transform = part < 1 and joint.Transform:Lerp(turn, part) or turn end
	if RideFeel.foot ~= 0 and me then
		local ankle = rider.joints.LeftFoot[1]
		ankle.Transform = ankle.Transform * CFrame.Angles(RideFeel.foot * SHIFTER, 0, 0)
	end
	if RideFeel.clutch ~= 0 and me then
		local wrist = rider.joints.LeftHand[1]
		wrist.Transform = wrist.Transform * CFrame.Angles(RideFeel.clutch * SQUEEZE, 0, 0)
	end
end

-- Characters that are no player, on the seats of the players' vehicles. Looked up now and then
local others, lookAt = {}, 0
local function findOthers(now)
	if now < lookAt then return end
	lookAt = now + 0.5
	others = {}
	for _, model in ipairs(workspace:GetChildren()) do
		if model.Name:match("_Motor$") then
			for _, seat in ipairs(model:GetChildren()) do
				local who = (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant
				if who and who.Parent and not Players:GetPlayerFromCharacter(who.Parent) then table.insert(others, who.Parent) end
			end
		end
	end
end
-- One character, this frame. True when it sits on something that has a pose
local function one(character, player, now)
	local humanoid, root = character:FindFirstChildOfClass("Humanoid"), character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then return false end
	local seat, me = humanoid.SeatPart, player ~= nil and player == Players.LocalPlayer
	if seat then
		if not seat.Parent then return false end
		if not (seat:IsA("VehicleSeat") and seat.Name == "Seat" or seat.Name == "Pillion" or seat.Name:match("^Passenger")) then return false end
	elseif not (player and player:GetAttribute("BusSeat")) or me and not humanoid.Sit then
		return false
	end
	local rider = riders[character]
	if (root.Position - workspace.CurrentCamera.CFrame.Position).Magnitude < FAR then
		if not rider or rider.seat ~= seat then
			rider = { character = character, seat = seat, next = 0, alone = player == nil }
			riders[character] = rider
		end
		pose(me, rider, root, now)
	end
	return true
end
function RiderPose.start()
	RunService.PreSimulation:Connect(function() -- after the animations, before anything is drawn
		local now, sits = os.clock(), {}
		for _, player in ipairs(Players:GetPlayers()) do
			if player.Character then sits[player.Character] = one(player.Character, player, now) end
		end
		findOthers(now)
		for _, character in ipairs(others) do sits[character] = one(character, nil, now) end
		for character, rider in pairs(riders) do
			if not sits[character] then
				riders[character] = nil
				-- no animation takes over the joints of these
				if rider.alone then for joint in pairs(rider.turns or {}) do joint.Transform = CFrame.new() end end
			end
		end
	end)
end

return RiderPose
