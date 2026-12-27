--!strict
-- Rodustry: original file (GPL-3.0).
-- banBlocks: a server's blocks that are in none of its worlds, whatever makes the world: a map, a save, a mode of rounds or a
-- campaign, and whatever its rules say.
local Api = require("../../src/api")
local Core: any = require("../../src/core/arc/Core")
local Rules: any = require("../../src/core/game/Rules")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local BANNED = { "logic-display", "large-logic-display", "tile-logic-display", "canvas", "large-canvas" }

local open: { Api.World } = {}

local function create(options: any): Api.World
	local world = Api.createWorld(options)
	table.insert(open, world)
	return world
end

local function load(data: buffer): Api.World
	local world = Api.loadWorld(data)
	table.insert(open, world)
	return world
end

-- Closes a test's worlds however it ends, and bans nothing any more.
local function closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		for _, world in open do
			world:close()
		end
		table.clear(open)
		Api.banBlocks({})
		if not ok then
			error(err, 0)
		end
	end
end

-- A display and a canvas between other things.
local function drawn(): any
	return {
		map = {
			width = 40,
			height = 40,
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "logic-display", x = 20, y = 20 },
				{ block = "micro-processor", x = 23, y = 20 },
				{ block = "canvas", x = 20, y = 25 },
				{ block = "copper-wall", x = 24, y = 25 },
			},
		},
		rules = { infiniteResources = true },
	}
end

-- What stands at a tile, by name.
local function at(x: number, y: number): string
	return Vars.world:tile(x, y):block().name
end

local function placeable(name: string): boolean
	return Vars.content:block(name):isPlaceable()
end

return keep({ Core, Vars }, {
	["a player builds one only where it isn't banned, and all else as before"] = closing(function()
		for _, banned in { false, true } do
			Api.banBlocks(if banned then BANNED else {})
			local world = create({
				map = { width = 40, height = 40, blocks = { { block = "core-shard", x = 10, y = 10 } } },
				rules = { infiniteResources = true },
			})
			world:join({ id = "a", name = "a" })
			world:step(5)
			local plans = {
				{ block = "logic-display", x = 14, y = 10, rotation = 0 },
				{ block = "conveyor", x = 14, y = 14, rotation = 0 },
			}
			for _ = 1, 100 do
				world:apply("a", { type = "clientSnapshot", plans = plans, building = true })
				world:step(5)
			end
			assert.equal({ at(14, 10), at(14, 14) }, { if banned then "air" else "logic-display", "conveyor" })
			world:close()
		end
	end),

	["what stands of them is gone as a world begins, from a map, a save or another's"] = closing(function()
		local before = create(drawn())
		assert.equal({ at(20, 20), at(20, 25) }, { "logic-display", "canvas" })
		before:step(10)
		local save = before:save()
		before:close()

		Api.banBlocks(BANNED)
		for _, make in
			{
				function()
					create(drawn())
				end,
				function()
					load(save)
				end,
			}
		do
			make()
			-- All of its tiles, and nothing beside them.
			for x = 19, 22 do
				for y = 19, 27 do
					assert.equal(at(x, y), "air", `{x}, {y}`)
				end
			end
			assert.equal({ at(23, 20), at(24, 25), at(10, 10) }, { "micro-processor", "copper-wall", "core-shard" })
			open[#open]:step(30)
			open[#open]:close()
		end

		-- And they are back in what a server makes that has them.
		Api.banBlocks({})
		load(save)
		assert.equal({ at(20, 20), at(20, 25) }, { "logic-display", "canvas" })
	end),

	["no rule of a world gives one back"] = closing(function()
		Api.banBlocks(BANNED)
		create(drawn())
		local block, rules = Vars.content:block("canvas"), Vars.state.rules
		local function none(when: string)
			assert.equal({ block:isBanned(), block:isVisible(), block:isPlaceable() }, { true, false, false }, when)
		end
		none("as it is")
		rules.bannedBlocks:add(block)
		rules.blockWhitelist = true
		none("a list of what is allowed")
		rules.revealedBlocks:add(block)
		rules.editor = true
		none("the editor")
		rules.editor, rules.blockWhitelist = false, false
		assert.equal(placeable("duo"), true)
	end),

	["a mode of rounds has none either"] = closing(function()
		Api.banBlocks(BANNED)
		local world = create({ mode = "towerDefense", seed = 3 })
		assert.equal(placeable("logic-display"), false)
		assert.equal(placeable("duo"), true)
		world:step(10)
	end),

	["a schematic is read without them"] = closing(function()
		local text = Api.writeSchematic({
			width = 4,
			height = 4,
			blocks = {
				{ block = "canvas", x = 0, y = 0 },
				{ block = "duo", x = 3, y = 3 },
			},
		} :: any) :: string
		assert.equal(#(Api.readSchematic(text) :: any).blocks, 2)
		Api.banBlocks(BANNED)
		local read = Api.readSchematic(text) :: any
		assert.equal({ #read.blocks, read.blocks[1].block }, { 1, "duo" } :: any)
	end),

	["a campaign has none in any sector, and nobody researches one"] = closing(hostcampaign.closing(function()
		local world, act = hostcampaign.twoBases()
		local spots = {}
		local function put(sector: string)
			local core = hostcampaign.core().tile
			spots[sector] = { core.x + 6, core.y }
			hostcampaign.put("logic-display", core.x + 6, core.y)
			assert.equal(at(core.x + 6, core.y), "logic-display")
		end
		put("frozenForest")
		assert.equal(act({ type = "playSector", sector = "groundZero" }), { true })
		put("groundZero")
		local state = world:saveCampaign()
		world:close()

		Api.banBlocks(BANNED)
		world = hostcampaign.create({ planets = { "serpulo", "erekir" }, campaign = { state = state } })
		world:join({ id = "a", name = "Ana", owner = true })
		assert.equal(at(spots.groundZero[1], spots.groundZero[2]), "air")
		assert.equal(
			{ world:apply("a", { type = "research", content = "logic-display" }) },
			{ false, "logic-display isn't in this game" } :: any
		)
		assert.equal({ world:apply("a", { type = "playSector", sector = "frozenForest" }) }, { true })
		assert.equal(at(spots.frozenForest[1], spots.frozenForest[2]), "air")
		assert.equal(placeable("logic-display"), false)
	end)),

	["of the tech trees, a branch is left out where all of it is banned"] = closing(function()
		create(drawn())
		local function nowhere(): { [string]: boolean }
			local out = {}
			for _, name in { "message", "logic-display", "large-logic-display", "memory-cell", "canvas" } do
				out[name] = Vars.content:block(name).techNode:isNowhere()
			end
			return out
		end
		local none = {
			message = false,
			["logic-display"] = false,
			["large-logic-display"] = false,
			["memory-cell"] = false,
			canvas = false,
		}
		assert.equal(nowhere(), none)
		open[1]:close()
		Api.banBlocks(BANNED)
		create(drawn())
		local all = table.clone(none)
		all["logic-display"], all["large-logic-display"], all.canvas = true, true, true
		assert.equal(nowhere(), all)
		open[2]:close()
		-- What is below it has to be reached.
		Api.banBlocks({ "logic-display", "message" })
		create(drawn())
		assert.equal(nowhere(), none)
	end),

	["what can't be banned is refused, and leaves no world"] = closing(function()
		for name, why in
			{
				["logic-screen"] = `no block "logic-screen"`,
				["core-shard"] = `"core-shard" is a core, and can't be banned`,
				stone = `nobody can build the block "stone" as it is`,
			}
		do
			Api.banBlocks({ name })
			assert.errors(function()
				create(drawn())
			end, why)
		end
		assert.errors(function()
			Api.banBlocks("canvas" :: any)
		end, "banBlocks takes a list of blocks by name")
		assert.errors(function()
			Api.banBlocks({ 5 } :: any)
		end, "banBlocks takes blocks by name, not 5")
		Api.banBlocks({})
		create(drawn())
		assert.errors(function()
			Api.banBlocks(BANNED)
		end, "banBlocks comes before a world, and one is open")
		assert.equal(next(Rules.nowhere), nil)
	end),
})
