--!strict
-- Rodustry: original file (GPL-3.0).
-- How much work the making of a world does without letting its host rest (Threads.rest). Roblox stops a script for good
-- that runs some ten seconds without a pause, and a server that is slow is as many times slower in all of it. So it is
-- counted in steps, one for each run of a loop's body (tests/steps), and not in seconds.

local Api = require("../../src/api")
local assert = require("../assert")
local baseparts = require("../baseparts")
local Core = require("../../src/core/arc/Core")
local fs = require("@lune/fs")
local keep = require("../keep")
local steps = require("../steps")
local Vars = require("../../src/core/Vars") :: any

-- In Roblox Studio, on a computer that was busy, 7.7 million took 2.9 seconds. So this is a tenth of a second there.
local MOST = 300000

-- Upstream's files, where they are fetched: a map, and all of the enemies' base parts, of which the specs have a few.
local ASSETS = "upstream/mindustry/core/assets/"
local MAP = ASSETS .. "maps/default/glacier.msav"

local function read(path: string): buffer?
	if fs.isFile(ASSETS .. path) then
		return buffer.fromstring(fs.readFile(ASSETS .. path))
	end
	return baseparts.read(path)
end

return keep({ Core, Vars }, {
	["nor is any of what a large base takes as it falls"] = function()
		local counted = steps.new()
		local api = counted.require("src/api")
		local last, longest, where = 0, 0, ""
		local function rest()
			local now = counted.steps()
			if now - last > longest then
				longest, where = now - last, debug.traceback()
			end
			last = now
		end
		-- An enemy's batteries, all in one power network.
		local blocks: { any } = {
			{ block = "core-shard", x = 5, y = 5, team = "sharded" },
			{ block = "core-shard", x = 55, y = 45, team = "crux" },
		}
		for x = 10, 49 do
			for y = 10, 39 do
				table.insert(blocks, { block = "battery", x = x, y = y, team = "crux" })
			end
		end
		local world =
			api.createWorld({ map = { width = 60, height = 50, floor = "sand-floor", blocks = blocks }, seed = 3 })
		world:step()
		local crux = counted.require("src/core/game/Team").crux
		local function falls(name: string, run: () -> ())
			local began = counted.steps()
			api.setRest(rest)
			last, longest = began, 0
			run()
			rest()
			api.setRest(nil)
			local all = counted.steps() - began
			assert.truthy(all > MOST, `{name}: {all} steps`)
			assert.truthy(longest <= MOST, `{name}: {longest} steps of {all} without a rest, until {where}`)
		end
		falls("an explosion", function()
			counted.require("src/core/entities/Damage").damage(nil, 160, 160, 40, 1e6, true)
		end)
		falls("the capture", function()
			crux:data():destroyToDerelict()
		end)
		world:close()
	end,

	["nor is any of what a player's reader does with the world they get"] = function()
		local counted = steps.new()
		local api = counted.require("src/api")
		local world = api.createWorld({ mode = "hexPvp", seed = 1 })
		local reader = api.packetReader()
		world:join({ id = "ana", name = "Ana", client = true, deltas = true, names = reader.names })
		local packet = world:packets("ana")[1].data
		local last, longest, where = counted.steps(), 0, ""
		local began = last
		local function rest()
			local now = counted.steps()
			if now - last > longest then
				longest, where = now - last, debug.traceback()
			end
			last = now
		end
		api.setRest(rest)
		assert.truthy(reader:read(packet).inflated)
		rest()
		api.setRest(nil)
		local all = counted.steps() - began
		assert.truthy(all > MOST * 2, `{all} steps`)
		assert.truthy(longest <= MOST, `{longest} steps of {all} without a rest, until {where}`)
		world:close()
	end,

	["no part of what makes a world is long"] = function()
		local other = Api.createWorld({ mode = "hexPvp", seed = 1 })
		local save = other:save()
		other:close()

		local counted = steps.new()
		local api = counted.require("src/api")
		api.useFiles(read)
		local last, rests, longest, where = 0, 0, 0, ""
		local function rest()
			local now = counted.steps()
			if now - last > longest then
				longest, where = now - last, debug.traceback()
			end
			last = now
			rests += 1
		end
		api.setRest(rest)
		-- The first has the content made too. How many steps all of it is, at least: what counts nothing finds nothing.
		local function made(name: string, least: number, make: () -> any)
			local began = counted.steps()
			last, rests, longest = began, 0, 0
			local world = make()
			rest()
			local all = counted.steps() - began
			assert.truthy(all > least, `{name}: {all} steps`)
			assert.truthy(longest <= MOST, `{name}: {longest} steps of {all} without a rest, until {where}`)
			world:close()
		end
		made("the first world", 2e6, function(): any
			return api.createWorld({
				map = { width = 50, height = 40, blocks = { { block = "core-shard", x = 10, y = 10 } } },
				seed = 3,
			})
		end)
		-- 2.9 million since the grid keeps which middles can be nearest (#564).
		made("Hex PvP", 2e6, function(): any
			return api.createWorld({ mode = "hexPvp", seed = 1 })
		end)
		made("Tower Defense", 2e5, function(): any
			return api.createWorld({ mode = "towerDefense", seed = 1 })
		end)
		made("a save", 1e6, function(): any
			return api.loadWorld(save)
		end)
		if fs.isFile(MAP) then
			made("a map of upstream's", 1e6, function(): any
				return api.createWorld({ map = buffer.fromstring(fs.readFile(MAP)), mode = "survival", seed = 1 })
			end)
		end
	end,
})
