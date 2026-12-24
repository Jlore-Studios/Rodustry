--!strict
-- Rodustry: original file (GPL-3.0).
-- `factory` larger: 6,000 conveyors with items on all of them, 312 drills and 500 crafters, in fifty halls.
local factory = require("./factory")

return table.freeze(factory.of({
	about = "300 by 210 tiles, 6,000 conveyors, 312 drills, 500 crafters",
	width = 300,
	height = 210,
	cores = { 40, 120, 200 },
	halls = 50,
	across = 5,
}))
