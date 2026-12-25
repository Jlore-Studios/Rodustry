--!strict
-- Rodustry: original file (GPL-3.0).
-- The late game of sector 27 as a scene of the bench, which bench/pair and bench/native-falls.sh take by its path:
--
--   lune run tools/bases/long --length 3 --as native --minutes 5 --keep build/late.campaign      writes the game, once
--   sh bench/native-falls.sh tools/bases/late 60 spent                                           where an update goes, by function
--   lune run bench/pair build/before tools/bases/late --ticks 100                                two versions, update by update
--
-- FROM is another kept game, LENGTH the ticks of an update (3), WARM the updates before the first that counts (60).
local process = require("@lune/process") :: any

local FileSystem = require("../../src/core/java/FileSystem")
local host = require("../../tests/hostcampaign")
local start = require("./start")

local length = tonumber(process.env.LENGTH) or 3
local before: any

return table.freeze({
	seed = 0,
	warm = tonumber(process.env.WARM) or 60,
	ticks = 100,

	start = function(_seed: number): any
		before = FileSystem.current.resource
		;(require("../../src/api") :: any).useFiles(host.read)
		local world = start(function(path: string): any
			return (require :: any)(`../../{path}`)
		end, host, "serpulo-27", process.env.FROM or "build/late.campaign")
		return {
			step = function()
				world:step(length, length)
			end,
			hash = function(): string
				return world:hash()
			end,
			close = function()
				world:close()
			end,
		}
	end,

	stop = function(world: any)
		world.close()
		;(require("../../src/api") :: any).useFiles(before)
	end,

	act = function(_world: any, _tick: number) end,
})
