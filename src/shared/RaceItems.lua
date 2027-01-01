-- What can be in the item boxes of a race. RaceItemServer decides who gets what and whom it hits, RaceItemClient shows it.
-- first, last: how often the first and the last rider get it; those between them something in between. alone: also without others
local RaceItems = {
	Kinds = {
		Fuel = { name = "FULL TANK", what = "Faster for a while", seconds = 4, first = 1, last = 5, alone = true },
		Helmet = { name = "HELMET", what = "Blocks the next item that hits you", seconds = 20, first = 3, last = 1 },
		Bump = { name = "POLISI TIDUR", what = "Drops a speed bump behind you", seconds = 60, first = 4, last = 1 },
		Horn = { name = "TELOLET", what = "Slows everyone close to you", seconds = 2, first = 2, last = 2 },
		Rain = { name = "HUJAN", what = "Rain on everyone ahead of you", seconds = 6, first = 0, last = 4 },
	},
	Order = { "Fuel", "Helmet", "Bump", "Horn", "Rain" },
	Faster = 1.35, -- the top speed with a full tank
	-- What the others do to you: top speed as a part of your own, how hard it brakes in m/s2, and for how many seconds
	Slows = { Bump = { part = 0.15, brakes = 30, seconds = 0.8 }, Horn = { part = 0.4, brakes = 9, seconds = 2 }, Rain = { part = 0.7, brakes = 5, seconds = 6 } },
}
return RaceItems
