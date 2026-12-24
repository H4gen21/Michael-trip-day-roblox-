-- Server side of riding along: who is in which train or bus, and moving one ahead of its timetable. Everyone sees the same
-- trains and buses, so "Bring" moves one that nobody rides in, and "Skip" takes along everyone who is aboard.
local BRING = 10 -- a train or bus that is called comes this many seconds from now
local SKIP = 10 -- "Skip to" leaves this many seconds until the next stop
local FORGOTTEN = 7 -- seconds without a word from a rider's side until they no longer count as aboard
local GRACE = 5 -- seconds after a move in which riders may still be where they were
local LOAD = 3 -- the most seconds to wait until the ground at the new place has loaded for the riders
local SIGHT = 450 -- metres: an empty one that has to make way does not vanish while a player is this close
local LINGER = 40 -- but this many seconds at most
local GONE = 5e7 -- a shift so large that the run is over

local Players = game:GetService("Players")
local RunControl = {}

-- runs: RailRuns or BusRuns. attribute: what tells the other scripts that a player is aboard, on the player.
function RunControl.new(runs, attribute, event)
	local control = {}
	local folder = runs.folder
	local aboard = {} -- by player: { name, seen }
	local votes = {} -- by run: { about, by = { [player] = true } }
	local moved, busy = {}, {} -- by run: when it last moved, and whether it is about to
	local asked = {}
	local leaving = {} -- by run: when it was told to make way, and it is still in sight

	local function riders(name)
		local list = {}
		for player, a in pairs(aboard) do if a.name == name then table.insert(list, player) end end
		return list
	end
	local function taken(name) return busy[name] == true or next(riders(name)) ~= nil end
	local function count(name)
		local n = #riders(name)
		folder:SetAttribute("Riders_" .. name, n > 0 and n or nil)
	end
	local function off(player)
		local a = aboard[player]
		if not a then return end
		aboard[player] = nil
		if votes[a.name] then votes[a.name].by[player] = nil end
		count(a.name)
		player:SetAttribute(attribute, false)
	end
	-- For questions that cost work: at most two a second from each player
	local function tooSoon(player)
		if asked[player] and os.clock() - asked[player] < 0.5 then return true end
		asked[player] = os.clock()
		return false
	end
	local function shift(name, more)
		folder:SetAttribute(name, (runs.shifts[name] or folder:GetAttribute(name) or 0) + more)
		moved[name] = os.clock()
	end

	-- Whether a player is near enough to see it
	local function seen(name)
		local o = runs.state(name, runs.clock())
		if not o then return false end
		local spot = runs.at(o.line.track, o.s)
		for _, player in ipairs(Players:GetPlayers()) do
			local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if body and (body.Position - spot).Magnitude < SIGHT * runs.metre then return true end
		end
		return false
	end

	-- A player's side says every few seconds in which run they are, or nil when they are out
	function control.aboard(player, name)
		local a = aboard[player]
		if name == nil then return off(player) end
		if type(name) ~= "string" or #name > 40 then return end
		local character = player.Character
		local body = character and character:FindFirstChild("HumanoidRootPart")
		local lately = a and a.name == name and moved[name] and os.clock() - moved[name] < GRACE
		if not body or not lately and not runs.inside(name, runs.clock(), body.Position) then return off(player) end
		if a and a.name == name then
			a.seen = os.clock()
			return
		end
		off(player)
		aboard[player] = { name = name, seen = os.clock() }
		count(name)
		player:SetAttribute(attribute, true)
	end

	-- A rider wants to go on: more than half of those aboard have to want it
	function control.skip(player)
		local a = aboard[player]
		if not a or busy[a.name] or tooSoon(player) then return end
		local name = a.name
		local more, about, spot = runs.skip(name, runs.clock(), SKIP)
		if not more or more <= 0 then return end
		local vote = votes[name]
		if not vote or vote.about ~= about then
			vote = { about = about, by = {} }
			votes[name] = vote
		end
		vote.by[player] = true
		local all, wanted = riders(name), 0
		for _, rider in ipairs(all) do if vote.by[rider] then wanted = wanted + 1 end end
		if wanted * 2 <= #all then
			for _, rider in ipairs(all) do event:FireClient(rider, "votes", wanted, math.floor(#all / 2) + 1) end
			return
		end
		votes[name], busy[name] = nil, true
		-- the ground there first, for everyone aboard
		local waiting = #all
		for _, rider in ipairs(all) do
			task.spawn(function()
				pcall(function() rider:RequestStreamAroundAsync(spot, LOAD) end)
				waiting = waiting - 1
			end)
		end
		task.spawn(function()
			local from = os.clock()
			while waiting > 0 and os.clock() - from < LOAD do task.wait(0.1) end
			busy[name] = nil
			local now = runs.clock()
			local left, still = runs.skip(name, now, SKIP)
			if not left or still ~= about or left <= 0 then return end
			local room, gone = runs.room(name, left, now, taken)
			for _, other in ipairs(gone) do shift(other, GONE) end
			if room > 0 then shift(name, room) end
			if room < left - 1 then
				for _, rider in ipairs(riders(name)) do event:FireClient(rider, "behind") end
			end
		end)
	end

	-- Lets a run stand at a stop soon. wait: seconds until it would come by itself. Empty ones ahead make way. Gives how much
	-- sooner it comes, and tells the player when that is less than they may expect.
	function control.bring(player, name, wait, soonest)
		if aboard[player] or tooSoon(player) or taken(name) then
			if taken(name) then event:FireClient(player, "taken") end
			return 0
		end
		local more = wait - math.max(soonest or 0, BRING)
		if more <= 0 then
			event:FireClient(player, "soon")
			return 0
		end
		local room, gone = runs.room(name, more, runs.clock(), taken)
		for _, other in ipairs(gone) do
			if seen(other) then leaving[other] = leaving[other] or os.clock() else shift(other, GONE) end
		end
		leaving[name] = nil
		if room > 0 then shift(name, room) end
		if room < more - 1 then event:FireClient(player, "behind") end
		return room
	end

	Players.PlayerRemoving:Connect(function(player)
		off(player)
		asked[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(2)
			for player, a in pairs(table.clone(aboard)) do
				if os.clock() - a.seen > FORGOTTEN then off(player) end
			end
			for name, since in pairs(table.clone(leaving)) do
				if taken(name) then leaving[name] = nil -- someone got on just in time
				elseif os.clock() - since > LINGER or not seen(name) then
					leaving[name] = nil
					shift(name, GONE)
				end
			end
			-- what is over by the timetable as well needs no shift any more, and what is done early runs again at its own time
			local now = runs.clock()
			for name in pairs(folder:GetAttributes()) do
				if name:sub(1, 7) ~= "Riders_" and (runs.over(name, now) or runs.again(name, now)) and not taken(name) then
					folder:SetAttribute(name, nil)
					moved[name], votes[name] = nil, nil
				end
			end
		end
	end)
	return control
end

return RunControl
