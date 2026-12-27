--!strict
-- Rodustry: original file (GPL-3.0).
-- Three moments of the planets' dialog as tools/sight/globe looks at them all: what the client shows, beside upstream's shaders.
local assert = require("../assert")
local compare = require("../../tools/sight/compare")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Planets = require("../../tools/sight/planets")
local screens = require("./screens")
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

local WIDTH, HEIGHT = 640, 360

return keep({ Core, Vars, Time, FileSystem }, {
	["the planets are as upstream's shaders draw them, with the air, a sector's sides and the way to another"] = screens.playing(
		"window",
		function(it)
			local globes = Planets.open(it, WIDTH, HEIGHT)
			for _, name in { "launch", "serpuloAirDark", "serpuloSide" } do
				local look = globes.look(name)
				assert.truthy(not look.more, `{name}: {look.pixels} for {look.known}\n{compare.text(look.patches, 3)}`)
				-- And both have a planet.
				local lit = 0
				for _, picture in { look.kept, look.plain } do
					for i = 0, buffer.len(picture.data) - 12, 12 do
						lit += if buffer.readf32(picture.data, i) > 8 then 1 else 0
					end
				end
				assert.truthy(lit > 10000, `{name}: {lit}`)
			end
		end
	),
})
