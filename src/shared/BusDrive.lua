-- For the bus that a player drives, on the player's own side: how it follows the height of the road, the view from the
-- driver's seat, and where you stand after getting off.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ROOT = 1.7 -- studs from the road to the middle of the root part
local FRONT, REAR = 2.6, 3.4 -- metres from the middle to the axles
local FARTHEST = 12 -- studs: how far the driver's view may be moved from the head of the player
local SOFT = 6 -- how fast it takes up an edge in the road: higher is harder
local BusDrive = {}
local function data() return require(ReplicatedStorage:WaitForChild("BusData")) end

-- The height of the road as the bus takes it: edges where a road slab starts or ends are rounded off, slopes are followed.
-- front, back: the height of the road under the axles, or nil. floor: the height to use while the road is still loading.
-- Returns how fast the bus has to go up or down, in studs per second, or nil when it has to fall.
local road, whose
-- ahead, behind: metres from its middle to the axles, for a car
function BusDrive.rise(root, front, back, floor, pitch, speed, dt, ahead, behind)
	ahead, behind = ahead or FRONT, behind or REAR
	local now = root.Position.Y - ROOT
	if whose ~= root or not road then road, whose = now, root end
	local want = front and back and back + (front - back) * behind / (ahead + behind) or front or back or floor
	if not want or now > want + 3 then -- nothing there, or far above it: it fell off something
		road = nil
		return nil
	end
	local slope = math.tan(pitch) * speed
	road = road + slope * dt
	road = math.clamp(road + (want - road) * math.min(SOFT * dt, 1), want - 2, want + 2)
	return math.clamp((road - now) * 12 + slope, -40, 40)
end

-- Its hidden balls carry the bus when nobody drives it. With a driver BusDrive.rise does that.
function BusDrive.balls(model, on)
	for _, part in ipairs(model:GetChildren()) do
		if part.Name == "Contact" then part.CanCollide = on end
	end
end

-- Where someone stands after getting off: on the platform when the doors on that side are open, or else beside the
-- front door, at the kerb.
function BusDrive.outside(model, humanoid, body)
	local bus = data()
	local M = bus.StudsPerMetre
	local platform = model:GetAttribute("Doors") == 1
	local look = model.Root.CFrame.LookVector
	local level = CFrame.new(model.Root.Position) * CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
	local up = humanoid.HipHeight + body.Size.Y / 2 + 0.3 - ROOT
	return level * (platform and CFrame.new(2.1 * M, up + bus.Floor * M, 0.4 * M) or CFrame.new(-2.2 * M, up, -4.2 * M))
end
-- The same for a car: beside the door they sat next to, or on the other side when something is in the way there
local function besideCar(model, humanoid, body, side)
	local shell, root = model.Shell, model.Root
	local look = root.CFrame.LookVector
	local level = CFrame.new(root.Position) * CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
	local away = shell.Size.X / 2 + 2
	local ignore = RaycastParams.new()
	ignore.FilterType, ignore.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { model, humanoid.Parent }
	if workspace:Raycast(level.Position, level.RightVector * side * (away + 1), ignore) then side = -side end
	return level * CFrame.new(side * away, humanoid.HipHeight + body.Size.Y / 2 + 0.3 - ROOT, 0)
end
-- SeatPart is empty a few frames before the weld to the seat is gone. Moving the player in between moves the whole bus.
local function welded(model, body)
	for _, seat in ipairs(model:GetChildren()) do
		local hold = seat:FindFirstChild("SeatWeld")
		if hold and (hold.Part1 == body or hold.Part0 == body) then return true end
	end
	return false
end
-- The camera at that spot: behind the player, looking along the bus and a little towards it, so it never stands inside.
-- The camera of Roblox goes on from the direction it finds.
local function lookAlong(model, spot)
	local camera = workspace.CurrentCamera
	local away = math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, 0.5, 16)
	local side = model.Root.CFrame:PointToObjectSpace(spot.Position).X < 0 and -1 or 1
	camera.CFrame = spot * CFrame.new(0, 1.5, 0) * CFrame.Angles(0, math.rad(15) * side, 0) * CFrame.Angles(math.rad(-12), 0, 0) * CFrame.new(0, 0, away)
end
-- Puts the player there. Done on their own side and for some frames: the box of the bus pushes whoever is inside it out
-- on any side, and a position from the server would lose against that.
function BusDrive.getOff(model, humanoid, side)
	task.spawn(function()
		local spot
		local body = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart")
		local since = os.clock()
		while body and welded(model, body) do
			if os.clock() - since > 2 then return end
			task.wait()
		end
		for _ = 1, 6 do
			local root, body = model.Parent and model:FindFirstChild("Root"), humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart")
			-- not when they changed seats, got another vehicle or were taken elsewhere
			if not root or not body or humanoid.SeatPart or humanoid.Health <= 0 or (body.Position - root.Position).Magnitude > 45 then return end
			spot = spot or (model:FindFirstChild("Shell") and besideCar(model, humanoid, body, side or -1) or BusDrive.outside(model, humanoid, body))
			body.CFrame = spot
			lookAlong(model, spot)
			body.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
			task.wait()
		end
	end)
end

-- The view from the driver's seat: the eye goes to a fixed place just behind the windscreen, clear of the frame and of the
-- pillar, however tall the player is. The windscreen itself is left out for the driver.
local running
function BusDrive.view(model, humanoid, on)
	if running then running() end
	if not on then return end
	local bus = data()
	local eye = CFrame.new(Vector3.new(0.45, bus.Floor + 1.22, -5.5) * bus.StudsPerMetre)
	local hidden = {}
	for _, part in ipairs(model.Looks:GetChildren()) do
		if part.Name == "Windscreen" then hidden[#hidden + 1] = part end
	end
	local function glass(how)
		for _, part in ipairs(hidden) do part.LocalTransparencyModifier = how end
	end
	glass(1)
	-- In a VehicleSeat the camera follows the seat, and then CameraOffset does nothing
	workspace.CurrentCamera.CameraSubject = humanoid
	local link = RunService.PreRender:Connect(function()
		local camera, body = workspace.CurrentCamera, humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart")
		if not body or not model.Parent or humanoid.SeatPart == nil then
			running()
			return
		end
		if camera.CameraSubject ~= humanoid then camera.CameraSubject = humanoid end
		if (camera.CFrame.Position - camera.Focus.Position).Magnitude > 2 then -- zoomed out
			humanoid.CameraOffset = Vector3.new(0, 0, 0)
			return
		end
		local off = (model.Root.CFrame * CFrame.new(0, -ROOT, 0) * eye).Position - camera.CFrame.Position
		if off.Magnitude > 0.05 and off.Magnitude < 40 then
			local offset = humanoid.CameraOffset + body.CFrame:VectorToObjectSpace(off) * 0.4
			humanoid.CameraOffset = offset.Magnitude > FARTHEST and offset.Unit * FARTHEST or offset
		end
	end)
	running = function()
		running = nil
		link:Disconnect()
		humanoid.CameraOffset = Vector3.new(0, 0, 0)
		if humanoid.SeatPart then workspace.CurrentCamera.CameraSubject = humanoid.SeatPart end -- outside: the whole bus again
		glass(0)
	end
end

return BusDrive
