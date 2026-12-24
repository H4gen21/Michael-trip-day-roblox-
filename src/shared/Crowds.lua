-- How crowded each stretch of road is: 1 quiet, 2 normal, 3 busy, 4 jammed.
-- By km along the commute from Gading Serpong to BINUS Anggrek. there: towards BINUS, back: the other way.
-- A typical weekday around 7:00, rated by eye in our own coarse words after looking at Google's typical traffic. That
-- shows how fast a road flows, not how many are on it, so quiet is a guess. Kms are good to 0.2 to 0.3.
-- By midday nearly everything is normal; around 17:30 the way back is the slow one.
local Crowds = {
	Commute = {
		{ from = 0, to = 1.1, there = 1, back = 1 }, -- Kelapa Kopyor 2, Kelapa Puan
		{ from = 1.1, to = 1.4, there = 2, back = 2 }, -- Boulevard Gading Serpong
		{ from = 1.4, to = 1.6, there = 3, back = 2 }, -- just before the monument roundabout
		{ from = 1.6, to = 6.0, there = 2, back = 2 }, -- Gading Utara, MH Thamrin, Raya Serpong
		{ from = 6.0, to = 15.3, there = 2, back = 2 }, -- Alam Sutera, Bhayangkara, Graha Raya, start of Hasyim Ashari
		{ from = 15.3, to = 16.2, there = 3, back = 2 }, -- Hasyim Ashari
		{ from = 16.2, to = 16.8, there = 2, back = 2 }, -- end of Hasyim Ashari
		{ from = 16.8, to = 17.1, there = 4, back = 2 }, -- short queue at the start of Cokroaminoto
		{ from = 17.1, to = 19.8, there = 2, back = 2 }, -- Cokroaminoto, Dr Sutomo, first part of Joglo Raya
		{ from = 19.8, to = 20.2, there = 3, back = 2 }, -- Joglo Raya, narrow part
		{ from = 20.2, to = 20.6, there = 2, back = 2 }, -- Joglo Raya
		{ from = 20.6, to = 20.95, there = 3, back = 2 }, -- before the crossing with H. Muchtar
		{ from = 20.95, to = 22.5, there = 2, back = 2 }, -- Joglo Raya, wide part
		{ from = 22.5, to = 23.3, there = 3, back = 2 }, -- end of Joglo Raya
		{ from = 23.3, to = 23.75, there = 4, back = 2 }, -- before the crossing with Srengseng Raya and Swadarma Raya
		{ from = 23.75, to = 24.6, there = 2, back = 2 }, -- Pos Pengumben, west part
		{ from = 24.6, to = 25.1, there = 3, back = 2 }, -- Pos Pengumben
		{ from = 25.1, to = 25.37, there = 4, back = 2 }, -- the queue at the big crossing with Jalan Panjang
		{ from = 25.37, to = 28, there = 2, back = 2 }, -- Kebayoran Lama, Rawa Belong
	},
	Other = 2, -- all other rides and crossing roads
	-- For each level: the share of all vehicles that is on the road, how fast they go, and how many of the riders who
	-- would ride against the traffic still do so
	Share = { 0.45, 0.7, 0.88, 1 },
	Speed = { 1.05, 1, 0.85, 0.6 },
	WrongWay = { 1, 0.7, 0.3, 0.1 },
}
-- The start of the commute has moved since the kms were noted. RouteData says by how much, so they can stay as they are.
local moved = require(game:GetService("ReplicatedStorage"):WaitForChild("RouteData")).KmMoved or 0
for _, stretch in ipairs(Crowds.Commute) do
	stretch.from, stretch.to = stretch.from - moved, stretch.to - moved
end
return Crowds
