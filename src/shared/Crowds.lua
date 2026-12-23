-- How crowded each stretch of road is: 1 quiet, 2 normal, 3 busy, 4 jammed.
-- By km along the commute from Gading Serpong to BINUS Anggrek. there: towards BINUS, back: the other way.
-- These are guesses for a weekday morning. Replace the numbers with better ones; nothing else has to change.
return {
	Commute = {
		{ from = 0, to = 1.1, there = 1, back = 1 }, -- Sektor 1D, Kelapa Puan
		{ from = 1.1, to = 3.5, there = 2, back = 2 }, -- Gading Serpong, Gading Utara, MH Thamrin
		{ from = 3.5, to = 6.0, there = 3, back = 3 }, -- Jalan Raya Serpong
		{ from = 6.0, to = 8.8, there = 2, back = 2 }, -- Alam Sutera
		{ from = 8.8, to = 10.4, there = 2, back = 1 }, -- Bhayangkara, Silk Town
		{ from = 10.4, to = 14.9, there = 2, back = 1 }, -- Graha Raya
		{ from = 14.9, to = 18.4, there = 4, back = 3 }, -- Hasyim Ashari and Cokroaminoto, Ciledug
		{ from = 18.4, to = 20.8, there = 3, back = 2 }, -- Joglo Raya, first part
		{ from = 20.8, to = 23.7, there = 3, back = 2 }, -- Joglo Raya
		{ from = 23.7, to = 25.37, there = 4, back = 2 }, -- Pos Pengumben up to the big crossing
		{ from = 25.37, to = 27.2, there = 3, back = 2 }, -- to Kebayoran Lama and Rawa Belong
		{ from = 27.2, to = 28, there = 3, back = 3 }, -- Rawa Belong
	},
	Other = 2, -- all other rides and crossing roads
	-- For each level: the share of all vehicles that is on the road, how fast they go, and how many of the riders who
	-- would ride against the traffic still do so
	Share = { 0.35, 0.6, 0.85, 1 },
	Speed = { 1.05, 1, 0.85, 0.6 },
	WrongWay = { 1, 0.7, 0.3, 0.1 },
}
