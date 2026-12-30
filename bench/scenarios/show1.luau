--!strict
-- Rodustry: original file (GPL-3.0).
-- "show", of which somebody looks at one battle: the others rest once each has begun (World.look).
local Api = require("../../src/api")
local Groups: any = require("../../src/core/gen/Groups")

return table.freeze({
	about = "the show with somebody at one of its battles",
	seed = 5,
	-- As "show", whose world it is until then. All four battles are on by now.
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

	act = function(world: Api.World, tick: number)
		if tick == 1200 then
			world:look({ world:views()[2] })
		end
	end,
})
