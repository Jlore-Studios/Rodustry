--!strict
-- Rodustry: original file (GPL-3.0).
-- The world that plays by itself behind a menu ("show", src/core/modes/Show): its four battles, which begin with it.
local Api = require("../../src/api")
local Groups: any = require("../../src/core/gen/Groups")

return table.freeze({
	about = "the four battles of the show, which nobody plays in",
	seed = 5,
	-- Until the first attackers are at the turrets everywhere.
	warm = 1200,
	ticks = 300,

	start = function(seed: number): Api.World
		return Api.createWorld({ mode = "show", seed = seed })
	end,

	stop = function(world: Api.World)
		world:close()
	end,

	standing = function(): number
		return Groups.build:size()
	end,

	act = function(_world: Api.World, _tick: number) end,
})
