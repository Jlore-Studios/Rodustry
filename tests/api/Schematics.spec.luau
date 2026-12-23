--!strict
-- Rodustry: original file (GPL-3.0).
-- Schematics on the public API: Java's texts read and written again to the letter, what is wrong with a stranger's, and
-- one built by a player. The format itself is held to Java in tests/core/game/Schematics.spec.luau, whose vectors
-- (tools/extract/VectorsLiquidsSchematics.java) these are.
local fs = require("@lune/fs")
local Api = require("../../src/api")
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder")
local Core: any = require("../../src/core/arc/Core")
local Host = require("../../src/api/Host")
local LegacyBlock = require("../../src/core/world/blocks/legacy/LegacyBlock")
local Vars: any = require("../../src/core/Vars")
local Zlib = require("../../src/core/java/Zlib")
local assert = require("../assert")
local json = require("../../tools/json")
local keep = require("../keep")

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-schematics.json"), { null = "null" })

local open: { Api.World } = {}

local function closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		for _, world in open do
			world:close()
		end
		table.clear(open)
		if not ok then
			error(err, 0)
		end
	end
end

local function create(options: any?): Api.World
	local made: any = {
		map = { width = 40, height = 40, blocks = { { block = "core-shard", x = 10, y = 10 } } },
		mode = "sandbox",
	}
	for key, value in options or {} :: any do
		made[key] = value
	end
	local world = Api.createWorld(made)
	table.insert(open, world)
	return world
end

-- A config of the vectors' as the API gives it.
local function plainOf(config: any): any
	if config == "null" then
		return nil
	end
	local kind, value = config[1], config[2]
	if kind == "content" then
		return { [value] = config[3] }
	elseif kind == "point" then
		return { point = { x = value, y = config[3] } }
	elseif kind == "points" then
		local points = {}
		for i = 2, #config, 2 do
			table.insert(points, { x = config[i], y = config[i + 1] })
		end
		return { points = points }
	elseif kind == "bytes" then
		return { bytes = Base64Coder.decode(value) }
	elseif kind == "float" then
		return nil
	end
	return value
end

-- A config that assert.equal can compare: it has no way into a buffer.
local function comparable(config: any): any
	return if type(config) == "table" and config.bytes ~= nil then { bytes = buffer.tostring(config.bytes) } else config
end

local function read(text: string): Api.Schematic
	local schematic, why = Api.readSchematic(text)
	return schematic or error(why)
end

local function written(schematic: any): string
	local text, why = Api.writeSchematic(schematic)
	return text or error(why)
end

local function small(blocks: { any }, more: { [string]: any }?): any
	local made: { [string]: any } = { width = 5, height = 5, blocks = blocks }
	for key, value in more or {} :: { [string]: any } do
		made[key] = value
	end
	return made
end

return keep({ Core, Vars }, {
	["Java's texts are read as plain data, and written to the same text"] = function()
		assert.equal(#java.written, 60)
		local same = 0
		for i, case in java.written do
			local text, want = case[3], case[4]
			local got = read(text)
			assert.equal({ got.width, got.height, #got.blocks }, { want[1], want[2], #want[5] }, `{i}`)
			assert.equal(got.labels, want[4], `{i}: labels`)
			local tags: { [string]: string } = {}
			for _, tag in want[3] do
				if tag[1] ~= "contentMap" and tag[1] ~= "labels" then
					tags[tag[1]] = tag[2]
				end
			end
			assert.equal({ got.name, got.description }, { tags.name, tags.description } :: { any }, `{i}`)
			tags.name, tags.description = nil :: any, nil :: any
			assert.equal(got.tags, tags, `{i}: tags`)
			local lossless = true
			for n, tile in want[5] do
				local block = got.blocks[n]
				local at = `{i}, block {n}`
				assert.equal({ block.block, block.x, block.y }, { tile[1], tile[2], tile[3] } :: { any }, at)
				assert.equal(block.rotation, tile[4] % 4, at)
				assert.equal(comparable(block.config), comparable(plainOf(tile[5])), at)
				lossless = lossless and tile[4] == block.rotation and (tile[5] == "null" or block.config ~= nil)
			end
			-- Written again it reads the same, and is Java's text unless Java's held what the plain one doesn't.
			local again = written(got)
			local back = read(again)
			assert.equal(#back.blocks, #got.blocks, `{i}: again`)
			for n, block in got.blocks do
				local other = back.blocks[n]
				assert.equal(comparable(other.config), comparable(block.config), `{i}, block {n}: again`)
				assert.equal(
					{ other.block, other.x, other.y, other.rotation },
					{ block.block, block.x, block.y, block.rotation } :: { any },
					`{i}, block {n}: again`
				)
			end
			if lossless then
				assert.equal(again, text, `{i}: text`)
				same += 1
			end
		end
		assert.truthy(same >= 20, `{same} were the same to the letter`)
		assert.equal(Host.current(), nil, "no world stays open for it")
	end,

	["what is read is frozen, and any space around a text is dropped"] = function()
		local text =
			written(small({ { block = "router", x = 1, y = 2, config = { item = "copper" } } }, { name = "R" }))
		local got = read(`\n  {text} \n`)
		assert.equal(
			got,
			{
				name = "R",
				labels = {},
				tags = {},
				width = 5,
				height = 5,
				blocks = { { block = "router", x = 1, y = 2, rotation = 0, config = { item = "copper" } } },
			} :: any
		)
		for _, part in { got, got.labels, got.tags, got.blocks, got.blocks[1], got.blocks[1].config } :: { any } do
			assert.truthy(table.isfrozen(part))
		end
	end,

	["every kind of config comes back as it was"] = function()
		local configs: { any } = {
			true,
			false,
			-7,
			"text",
			{ item = "lead" },
			{ liquid = "water" },
			{ block = "duo" },
			{ unit = "dagger" },
			{ command = "mine" },
			{ point = { x = -3, y = 4 } },
			{ points = {} },
			{ points = { { x = 1, y = -2 }, { x = 0, y = 5 } } },
			{ ints = {} },
			{ ints = { 1, -2 } },
			{ bytes = buffer.fromstring("abc") },
		}
		local blocks = {}
		for i, config in configs do
			blocks[i] = { block = "router", x = i, y = 0, config = config }
		end
		local got = read(written(small(blocks)))
		for i, config in configs do
			assert.equal(comparable(got.blocks[i].config), comparable(config), `{i}`)
		end
	end,

	["a text that is no schematic says why"] = function()
		local function why(text: any): string?
			local got, problem = Api.readSchematic(text)
			assert.equal(got, nil)
			return problem
		end
		local good = written(small({ { block = "router", x = 0, y = 0 } }))
		assert.equal(why(5), "a schematic is a text")
		assert.equal(why(""), "it is no schematic")
		assert.equal(why("hello"), "it is no schematic, or not all of one")
		assert.equal(why(Base64Coder.encode(buffer.fromstring("mschief"))), "it is from a newer version of the game")
		assert.equal(why(string.sub(good, 1, #good // 8 * 4)), "it is no schematic, or not all of one")
		assert.equal(why(string.rep("A", 1000001)), "it is longer than 1000000 letters")

		-- A stream that grows a thousandfold is stopped, and one that says it is wider than any.
		local function holding(content: buffer): string
			return Base64Coder.encode(buffer.fromstring("msch\1" .. buffer.tostring(Zlib.deflate(content))))
		end
		assert.equal(why(holding(buffer.create(5000000))), "it holds too much")
		local wide = buffer.create(20)
		buffer.writeu8(wide, 1, 129)
		assert.equal(why(holding(wide)), "it is larger than 128 x 128")

		-- As Java's fare with the strange texts of the vectors.
		for i, case in java.streams do
			local got = Api.readSchematic(case[1])
			assert.equal(got ~= nil, type(case[3]) ~= "string", `stream {i}`)
			if got ~= nil then
				local known = 0
				for _, tile in case[3][5] do
					known += if tile[1] == "null" then 0 else 1
				end
				assert.equal(#got.blocks, known, `stream {i}`)
			end
		end
	end,

	["a schematic that can't be written says why"] = closing(function()
		local function why(schematic: any): string?
			local text, problem = Api.writeSchematic(schematic)
			assert.equal(text, nil)
			return problem
		end
		local function one(changes: { [string]: any }): any
			local block: { [string]: any } = { block = "router", x = 0, y = 0 }
			for key, value in changes do
				block[key] = value
			end
			return small({ block })
		end
		assert.equal(why("x"), "the schematic is a table")
		assert.equal(why(small({}, { size = 1 })), "the schematic has a field it can't have")
		assert.equal(why(small({}, { width = 129 })), "width is 0 to 128")
		assert.equal(why({ width = 1, height = 1 }), "blocks is a list of up to 16384")
		assert.equal(why(one({ block = "ruter" })), "blocks[1].block is the name of a block")
		assert.equal(why(one({ x = 0.5 })), "blocks[1].x is a whole number")
		assert.equal(why(one({ y = 40000 })), "blocks[1].y is -32768 to 32767")
		assert.equal(why(one({ rotation = 4 })), "blocks[1].rotation is 0 to 3")
		assert.equal(why(one({ config = { item = "tin" } })), "blocks[1].config.item is the name of an item")
		assert.equal(why(small({}, { tags = { labels = "[]" } })), 'the tag "labels" isn\'t one to give')
		assert.equal(why(small({}, { tags = { [1] = "a" } })), "a tag's name is a text")
		assert.equal(why(small({}, { labels = { 1 } })), "labels[1] is a text")
		assert.equal(why(small({}, { name = string.rep("a", 65536) })), "name is a text")
		-- Java's strings take six bytes for what is four in a text.
		assert.equal(why(small({}, { name = string.rep(utf8.char(0x1F600), 15000) })), "a text in it is too long")
		assert.equal(Host.current(), nil)

		-- The most tags and kinds of block, and one more.
		local tags: { [string]: string } = {}
		for i = 1, 251 do
			tags[`tag {i}`] = "x"
		end
		local full = small({}, { tags = tags, name = "n", description = "d", labels = { "l" } })
		assert.equal(read(written(full)).tags, tags)
		tags.more = "x"
		assert.equal(why(small({}, { tags = tags })), "tags are up to 251")
		local blocks: { any } = {}
		-- A world, for its content.
		create()
		for _, block in Vars.content:blocks() do
			if #blocks < 128 and block.name ~= "air" and not LegacyBlock.instanceOf(block) then
				table.insert(blocks, { block = block.name, x = #blocks, y = 0 })
			end
		end
		assert.equal(#read(written(small(blocks))).blocks, 128)
		table.insert(blocks, { block = "world-processor", x = 0, y = 1 })
		assert.equal(why(small(blocks)), "blocks are of up to 128 kinds")
	end),

	["a player sets a target dummy, whose config is a list of numbers"] = closing(function()
		local world = create({
			map = {
				width = 40,
				height = 40,
				blocks = { { block = "core-shard", x = 10, y = 10 }, { block = "target-dummy", x = 14, y = 10 } },
			},
		})
		world:join({ id = "a", name = "a" })
		world:step(5)
		local intent =
			{ type = "tileConfig", build = { x = 14, y = 10 }, value = { ints = { 0, 1, 25, 60, 1090519040 } } }
		assert.equal({ world:apply("a", intent) }, { true })
		local dummy = Vars.world:build(14, 10)
		assert.equal(
			{ dummy.boosting, dummy.unitArmor, dummy.resetTime, dummy.dummySize },
			{ true, 25, 60, 8 } :: { any }
		)
	end),

	["a player builds a schematic from its plans, turned"] = closing(function()
		local world = create()
		world:join({ id = "a", name = "a" })
		world:step(5)
		local schematic = small({
			{ block = "conveyor", x = 1, y = 0, rotation = 0 },
			{ block = "sorter", x = 2, y = 0, config = { item = "lead" } },
			{ block = "bridge-conveyor", x = 0, y = 1, config = { point = { x = 3, y = 0 } } },
			-- one that nobody builds
			{ block = "spawn", x = 4, y = 4 },
		}, { width = 5, height = 5 })
		local plans = world:schematicPlans(schematic, 15, 14, 1)
		assert.truthy(table.isfrozen(plans) and table.isfrozen(plans[1]))
		assert.equal(#plans, 3)

		for _ = 1, 60 do
			assert.equal(
				{ world:apply("a", { type = "clientSnapshot", plans = plans, building = true }) },
				{ true } :: { any }
			)
			world:step(5)
		end
		-- A quarter turn around the middle, (2, 2) at (15, 14): right is up, and up is left.
		local conveyor, sorter = Vars.world:build(17, 13), Vars.world:build(17, 14)
		local bridge = Vars.world:build(16, 12)
		assert.equal({ conveyor.block.name, conveyor.rotation }, { "conveyor", 1 } :: { any })
		assert.equal({ sorter.block.name, sorter.sortItem.name }, { "sorter", "lead" })
		assert.equal({ bridge.block.name, bridge.tile.x, bridge.tile.y }, { "bridge-conveyor", 16, 12 } :: { any })

		assert.errors(function()
			world:schematicPlans(small({ { block = "no", x = 0, y = 0 } }), 5, 5)
		end, "blocks[1].block is the name of a block")
		assert.errors(function()
			world:schematicPlans(schematic, 5, 5, 4)
		end, "a rotation")
	end),

	["a world's packs are in its schematics, and nowhere else"] = closing(function()
		local world = create({
			packs = {
				'{"name": "tin", "content": [{"type": "block", "name": "tin-wall", "data": {"type": "Wall", "health": 7}}]}',
			},
		})
		local text = written(small({ { block = "dp-tin-wall", x = 0, y = 0 }, { block = "router", x = 1, y = 0 } }))
		assert.equal(#read(text).blocks, 2)
		world:close()
		assert.equal(#read(text).blocks, 1)
	end),
})
