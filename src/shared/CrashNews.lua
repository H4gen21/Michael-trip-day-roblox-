-- What the server tells the players' sides about the people and the ambulance after a crash, as one small message, ten
-- times a second: CrashScene packs it, CrashView draws it. Every message holds everything, so a lost one does no harm.
local News = {}
News.Poses = { "stand", "shock", "phone", "film", "drag", "tend", "carry", "lead", "sit" }
local numbers = {}
for i, name in ipairs(News.Poses) do numbers[name] = i end
local HEAD, PERSON, AMBULANCE, BED = 20, 23, 17, 14

local function putYaw(out, at, yaw) buffer.writei16(out, at, math.floor(((yaw + math.pi) % (2 * math.pi) - math.pi) * 10000)) end
local function putPlace(out, at, x, y, z)
	buffer.writef32(out, at, x)
	buffer.writef32(out, at + 4, y)
	buffer.writef32(out, at + 8, z)
end
local function place(data, at) return buffer.readf32(data, at), buffer.readf32(data, at + 4), buffer.readf32(data, at + 8) end

-- road(s, side): where that is
function News.pack(scene, road)
	local people, beds = {}, {}
	for _, who in ipairs(scene.people) do if not who.gone then table.insert(people, who) end end
	for _, load in ipairs(scene.loads or {}) do if load.bed then table.insert(beds, load.bed) end end
	local a = scene.ambulance
	local out = buffer.create(HEAD + (a and AMBULANCE or 0) + #people * PERSON + #beds * BED)
	buffer.writeu16(out, 0, scene.id)
	buffer.writef32(out, 2, scene.age)
	buffer.writeu8(out, 6, #people + (a and 128 or 0))
	buffer.writeu8(out, 7, #beds + (scene.loaded and 128 or 0))
	putPlace(out, 8, scene.x, scene.y, scene.z)
	local at = HEAD
	if a then
		putPlace(out, at, a.x or 0, a.y, a.z or 0)
		putYaw(out, at + 12, a.yaw or 0)
		buffer.writeu16(out, at + 14, math.floor(a.speed * 100))
		buffer.writeu8(out, at + 16, (a.loud and 1 or 0) + (a.ghost and 2 or 0))
		at = at + AMBULANCE
	end
	for _, who in ipairs(people) do
		local lies = who.lying
		buffer.writeu8(out, at, who.id)
		buffer.writeu8(out, at + 1, numbers[who.pose] + (who.stride > 0.3 and 32 or 0) + (lies and 64 or 0) + (who.toS and 128 or 0))
		if lies then putPlace(out, at + 2, lies[1], lies[2], lies[3]) else putPlace(out, at + 2, road(who.s, who.side)) end
		putYaw(out, at + 14, lies and lies[4] or who.yaw)
		for i = 1, 3 do buffer.writeu8(out, at + 15 + i, math.clamp(math.floor(who.shirt[i]), 0, 255)) end
		for i = 1, 3 do buffer.writeu8(out, at + 18 + i, who.trousers[i]) end
		buffer.writeu8(out, at + 22, math.min(math.floor((who.speed or 0) * 50), 255))
		at = at + PERSON
	end
	for _, bed in ipairs(beds) do
		putPlace(out, at, bed[1], bed[2], bed[3])
		putYaw(out, at + 12, bed[4])
		at = at + BED
	end
	return out
end

function News.unpack(data)
	local many, beds = buffer.readu8(data, 6), buffer.readu8(data, 7)
	local x, y, z = place(data, 8)
	local news = { id = buffer.readu16(data, 0), age = buffer.readf32(data, 2), loaded = beds >= 128, x = x, y = y, z = z, people = {}, beds = {} }
	local at = HEAD
	if many >= 128 then
		local ax, ay, az = place(data, at)
		local flags = buffer.readu8(data, at + 16)
		news.ambulance = { x = ax, y = ay, z = az, yaw = buffer.readi16(data, at + 12) / 10000, speed = buffer.readu16(data, at + 14) / 100, loud = flags % 2 == 1, ghost = flags >= 2 }
		at = at + AMBULANCE
	end
	for i = 1, many % 128 do
		local flags = buffer.readu8(data, at + 1)
		local px, py, pz = place(data, at + 2)
		local shirt, trousers = {}, {}
		for k = 1, 3 do shirt[k], trousers[k] = buffer.readu8(data, at + 15 + k), buffer.readu8(data, at + 18 + k) end
		news.people[i] = {
			id = buffer.readu8(data, at), pose = News.Poses[flags % 32], strides = math.floor(flags / 32) % 2 == 1, lies = math.floor(flags / 64) % 2 == 1, walks = flags >= 128,
			x = px, y = py, z = pz, yaw = buffer.readi16(data, at + 14) / 10000, shirt = shirt, trousers = trousers, speed = buffer.readu8(data, at + 22) / 50,
		}
		at = at + PERSON
	end
	for i = 1, beds % 128 do
		local bx, by, bz = place(data, at)
		news.beds[i] = { x = bx, y = by, z = bz, yaw = buffer.readi16(data, at + 12) / 10000 }
		at = at + BED
	end
	return news
end

return News
