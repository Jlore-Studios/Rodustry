--!strict
-- Rodustry: original file (GPL-3.0).
-- What the place plays (roblox/server/Playlist): each mode's worlds, its maps in turn, and what is wrong with a choice.
local Api = require("../../src/api") :: any
local assert = require("../assert")
local fs = require("@lune/fs")
local host = require("./host")
local Vars = require("../../src/core/Vars") :: any

local baseparts = require("../baseparts")
local FileSystem = require("../../src/core/java/FileSystem") :: any

local ASSETS = "upstream/mindustry/core/assets/"

local function read(path: string): buffer?
	return if fs.isFile(ASSETS .. path) then buffer.fromstring(fs.readFile(ASSETS .. path)) else nil
end

local function new(options: { [string]: any }): (number) -> (any, string?)
	options.read = options.read or read
	return host.new().load("roblox/server/Playlist").new(options)
end

-- What a world of a round is: its mode, its size and its map's name of its own.
local function world(options: any, ticks: number?): any
	local made = Api.createWorld(options)
	made:step(ticks or 0)
	local tiles, rules = Vars.world.tiles, Vars.state.rules
	local out = {
		mode = if made:status().round ~= nil then made:status().round.mode else rules:mode().name,
		width = tiles.width,
		map = made:status().round and made:status().round.map,
		name = Vars.state.map:name(),
		planet = rules.planet.name,
		-- How many teams have a core.
		sides = Vars.state.teams:getActive():count(function(team: any): boolean
			return team:hasCore()
		end),
		crux = Vars.state.rules.waveTeam:cores().size,
		over = Vars.state.gameOver,
	}
	made:close()
	return out
end

-- With the parts of the enemy's bases, as the place's server has them.
local function withFiles(body: () -> ()): () -> ()
	return function()
		local before = FileSystem.current.resource
		Api.useFiles(baseparts.read)
		local ok, err = pcall(body)
		Api.useFiles(before)
		if not ok then
			error(err, 0)
		end
	end
end

local function refuses(options: { [string]: any }, why: string)
	local ok, err = pcall(new, options)
	assert.equal(ok, false)
	assert.truthy(string.find(tostring(err), why, 1, true), tostring(err))
end

return {
	["without a choice it is survival on the demo's own map"] = function()
		local rounds = new({ seed = 5 })
		local first, name = rounds(1)
		local second = rounds(2)
		assert.equal({ first.mode, name, first.seed, second.seed }, { "survival", "Ridges", 6, 7 } :: any)
		assert.equal(world(first).width, 150)
		assert.equal((new({ mode = "sandbox" })(1)).mode, "sandbox")
		-- Studio's empty attribute is none.
		assert.equal(select(2, new({ mode = "survival", maps = " , " })(3)), "Ridges")
	end,

	["a server's seed is one that a world takes"] = function()
		assert.equal((new({ seed = 4294967295 })(1)).seed, 0)
		assert.equal((new({})(1)).seed, 1)
	end,

	["upstream's maps are played in turn, by the names of their files"] = withFiles(function()
		local rounds = new({ mode = "survival", maps = "fork, ridges ,glacier" })
		local seen = {}
		for round = 1, 4 do
			local options, name = rounds(round)
			seen[round] = if type(options.map) == "buffer" then world(options).name else name
		end
		assert.equal(seen, { "Fork", "Ridges", "Glacier", "Fork" })
	end),

	["attack and pvp have maps with an enemy's core"] = withFiles(function()
		for mode, map in { attack = "glacier", pvp = "veins" } do
			-- For five seconds: without an enemy a round is over at once.
			local made = world(new({ mode = mode, maps = map })(1), 300)
			assert.equal({ made.mode, made.planet, made.over }, { mode, "serpulo", false } :: any)
			assert.equal({ made.sides, made.crux }, { 2, 1 })
			refuses({ mode = mode, maps = `{map}, fortress` }, 'and "fortress" has none')
			refuses({ mode = mode }, `"{mode}" needs maps with an enemy's core`)
			refuses({ mode = mode, maps = `{map}, ridges` }, `"{mode}" needs maps with an enemy's core`)
		end
	end),

	["a map is for attack if its file has two teams' cores, whatever its name"] = function()
		local function named(file: string): (string) -> buffer?
			return function(path: string): buffer?
				return if path == "maps/default/mine.msav" then read(`maps/default/{file}.msav`) else nil
			end
		end
		assert.equal((new({ mode = "attack", maps = "mine", read = named("glacier") })(1)).mode, "attack")
		refuses({ mode = "attack", maps = "mine", read = named("fortress") }, 'and "mine" has none')
		-- The other modes take it.
		assert.equal((new({ mode = "sandbox", maps = "mine", read = named("fortress") })(1)).mode, "sandbox")
	end,

	["Hex PvP makes its maps, another one each round"] = function()
		local rounds = new({ mode = "hexPvp", seed = 9 })
		local options, name = rounds(3)
		assert.equal({ options, name }, { { mode = "hexPvp", seed = 12 }, "Hexes" } :: any)
		local made = world(options)
		assert.equal({ made.mode, made.planet }, { "hexPvp", "serpulo" })
	end,

	["Tower Defense plays all its maps in turn, or those named"] = function()
		local rounds = new({ mode = "towerDefense" })
		local names = {}
		for round = 1, 4 do
			local options, name = rounds(round)
			names[round] = name
			assert.equal(world(options).map, name)
		end
		assert.equal(names, { "Switchback", "Spiral", "Longshore", "Switchback" })
		rounds = new({ mode = "towerDefense", maps = "Longshore,Spiral" })
		assert.equal({ select(2, rounds(1)), (select(2, rounds(2))) }, { "Longshore", "Spiral" } :: any)
	end,

	["a choice that can't be played is an error at once, which says why"] = function()
		refuses({ mode = "chess" }, 'no mode "chess" (RodustryMode)')
		refuses({ mode = "hexPvp", maps = "fork" }, '"hexPvp" makes its own maps')
		refuses({ mode = "towerDefense", maps = "Spiral, fork" }, 'no map "fork" (RodustryMaps): "towerDefense" has Sw')
		refuses({ maps = "ridges, nowhere" }, 'no map "nowhere" (RodustryMaps)')
		-- A name is no path.
		refuses({ maps = "../erekir/onset" }, 'no map "../erekir/onset"')
		refuses({
			maps = "fork",
			read = function(): buffer?
				return nil
			end,
		}, 'no map "fork"')
	end,
}
