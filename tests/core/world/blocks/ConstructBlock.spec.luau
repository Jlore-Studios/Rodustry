--!strict
-- Rodustry: original file (GPL-3.0).
-- The last blocks at world/blocks' root (src/core/world/blocks: ConstructBlock,
-- TileBitmask, UnitTetherBlock and ExplosionShield): the construct
-- blocks' defaults, their size registry and its bounds, the remotes' nil guards and
-- the paths that error, TileBitmask's table held to Java's vector
-- (data/upstream/vectors/tilebitmask.json), and every construct block in a content
-- build held to Java's initialized content dump through the content check's compare
-- (tools/content/parity.luau), which "block" pending whole would otherwise skip.

local Block = require("../../../../src/core/world/Block")
local ConstructBlock = require("../../../../src/core/world/blocks/ConstructBlock")
local ContentData = require("../../../../src/core/content/ContentData")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw") :: any
local ExplosionShield = require("../../../../src/core/world/blocks/ExplosionShield")
local Core: any = require("../../../../src/core/arc/Core")
local Shaders = require("../../../../src/core/graphics/Shaders") :: any
local TileBitmask = require("../../../../src/core/world/blocks/TileBitmask")
local UnitTetherBlock = require("../../../../src/core/world/blocks/UnitTetherBlock")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")
local assert = require("../../../assert")
local keep = require("../../../keep")
local draws = require("../../../productiondraws")
local drawn = require("../../../drawn")
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local lib = require("../../../../tools/content/lib")
local Num = require("../../../../src/core/java/Num")
local parity = require("../../../../tools/content/parity")
local sounds = require("../../../sounds")
local Tile = require("../../../../src/core/world/Tile")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function initializedBlock(name: string): { [string]: any }
	for _, entry in lib.decode(fs.readFile("data/upstream/content/initialized/block.json")).entries do
		if entry.name == name then
			return entry
		end
	end
	error(`no block {name} in the initialized dump`, 2)
end

return keep({ Core }, {
	["ConstructBlock has upstream's defaults and size registry"] = function()
		build()
		assert.equal(Vars.maxBlockSize, 16)
		local content = Vars.content
		for size = 1, 16 do
			assert.truthy(
				rawequal(ConstructBlock.get(size), content:block("build" .. size)),
				`get({size}) is the content's build{size}`
			)
		end

		-- Hand-made ones take their content names, so they are made in a fresh game:
		-- after a content build, Java's name check refuses a second build3, and so does this.
		Vars.init()
		local hand = ConstructBlock.new(3)
		assert.truthy(ConstructBlock.instanceOf(hand))
		assert.truthy(Block.instanceOf(hand))
		assert.equal(hand.name, "build3")
		assert.equal(hand.size, 3)
		assert.equal(hand.update, true)
		assert.equal(hand.health, 10)
		assert.equal(hand.consumesTap, true)
		assert.equal(hand.solidifes, true)
		assert.equal(hand.generateIcons, false)
		assert.equal(hand.inEditor, false)
		assert.equal(hand.sync, true)
		assert.equal(hand:isHidden(), true, "always hidden, whatever its visibility")

		assert.truthy(rawequal(ConstructBlock.get(3), hand), "the last block made of a size is its get")

		-- ContentData's way in: the dump's name.
		local byName = ConstructBlock.new("build7")
		assert.equal(byName.size, 7)
		assert.equal(byName.name, "build7")
		assert.truthy(rawequal(ConstructBlock.get(7), byName))
	end,

	["ConstructBlock keeps Java's bounds on sizes"] = function()
		build()
		assert.errors(function()
			ConstructBlock.new(3)
		end, "Two content objects defined with the same name: 'build3'", "a second of a size is refused by name")
		assert.errors(function()
			ConstructBlock.get(17)
		end, "IllegalArgumentException: No. Don't place ConstructBlocks of size greater than 16")
		assert.errors(function()
			ConstructBlock.get(0)
		end, "Index -1 out of bounds for length 16")
		assert.errors(function()
			ConstructBlock.new(17)
		end, "Index 16 out of bounds for length 16", "the registry write is where Java's array throws")
		assert.errors(function()
			ConstructBlock.new(0)
		end, "Index -1 out of bounds for length 16")
		assert.errors(function()
			ConstructBlock.new("conveyor")
		end, "no size in the block name 'conveyor'")
		assert.truthy(rawequal(ConstructBlock.get(16), Vars.content:block("build16")), "the largest is fine")
	end,

	["ConstructBlock's remotes guard a nil tile, and its sounds keep their distance"] = function()
		build()
		ConstructBlock.deconstructFinish(nil, nil, nil)
		ConstructBlock.constructFinish(nil, nil, nil, 0, nil, nil)

		local millis = Time.millis()
		Time.setMillis(5000)
		ConstructBlock.lastPlayed = 0
		assert.equal(ConstructBlock.shouldPlay(), true)
		assert.equal(ConstructBlock.shouldPlay(), false, "one sound at a time")
		Time.setMillis(5031)
		assert.equal(ConstructBlock.shouldPlay(), false)
		Time.setMillis(5032)
		assert.equal(ConstructBlock.shouldPlay(), true, "every 32 milliseconds")

		Vars.headless = true
		ConstructBlock.lastPlayed = 0
		ConstructBlock.playRepairSound(nil, {}) -- headless: no sound, and no clock read
		assert.equal(ConstructBlock.lastPlayed, 0)
		Vars.headless = false
		ConstructBlock.lastTime, ConstructBlock.pitchSeq = 5032, 14
		local tile = Tile.new(3, 4)
		local heard = sounds.heard(function()
			ConstructBlock.playRepairSound(nil, tile)
			ConstructBlock.playRepairSound(nil, tile) -- too soon
		end)
		-- the 15th of 30 steps up to 2.9 times the pitch
		assert.equal(heard, { { "blockRepair", 24, 32, Num.f32(1.95), 1 } } :: { sounds.Heard })
		ConstructBlock.lastPlayed, ConstructBlock.lastTime, ConstructBlock.pitchSeq = 0, 0, 0
		Time.setMillis(millis)
	end,

	["a site gives the shader how far it is, in a color between accent and remove"] = function()
		local list = drawn.setup()
		local region = Core.atlas:find("duo")
		local site = setmetatable({
			x = 40,
			y = 48,
			previous = Vars.content:block("air"),
			current = {
				regionRotated1 = -1,
				regionRotated2 = -1,
				rotate = false,
				getGeneratedIcons = function(): any
					return { region }
				end,
			},
			constructColor = 0,
			progressField = 0.25,
		}, ConstructBlock.ConstructBuild)
		list:begin()
		Draw.reset()
		Draw.shader(Shaders.blockbuild, true);
		(site :: any):draw()
		list:finish()
		assert.equal(Shaders.blockbuild.progress, 0.25)
		assert.truthy(Shaders.blockbuild.region == region)
	end,

	["TileBitmask's table is Java's, and its loads cut the atlas's sprites"] = function()
		local vectors = json.decode(fs.readFile("data/upstream/vectors/tilebitmask.json"))
		assert.equal(#vectors.values, 256)
		assert.equal(#TileBitmask.values, 256)
		for i = 1, 256 do
			assert.equal(TileBitmask.values[i], vectors.values[i], `Java's values[{i - 1}]`)
		end
		assert.equal(TileBitmask.values[1], 39, "no like neighbours")
		assert.equal(TileBitmask.values[256], 13, "every neighbour alike")
		draws.with(function()
			local one, two = TileBitmask.load("colored-floor"), TileBitmask.loadVariants("metal-tiles", 2)
			assert.equal(#one, 47)
			assert.equal(one[47], Core.atlas:find("colored-floor-46"))
			assert.equal(#two, 2)
			assert.equal(#two[2], 47)
			assert.equal(two[2][1], Core.atlas:find("metal-tiles-2-0"))
		end)
	end,

	["the interfaces are types"] = function()
		assert.equal(next(UnitTetherBlock), nil, "no defaults: the module is its type")
		assert.equal(next(ExplosionShield), nil, "no defaults either")

		-- A building implements one by defining the method, as the type spells it.
		local spawnedId: number? = nil
		local tether: UnitTetherBlock.UnitTetherBlock = {
			spawned = function(_self: any, id: number)
				spawnedId = id
			end,
		}
		tether:spawned(42)
		assert.equal(spawnedId, 42)
		local shield: ExplosionShield.ExplosionShield = {
			absorbExplosion = function(_self: any, _x: number, _y: number, damage: number): boolean
				return damage < 100
			end,
		}
		assert.equal(shield:absorbExplosion(0, 0, 50), true)
		assert.equal(shield:absorbExplosion(0, 0, 150), false)
	end,

	["every construct block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose construct blocks this test holds to the dump.
		local skip = {
			bullet = true,
			effect = true,
			item = true,
			liquid = true,
			planet = true,
			sector = true,
			status = true,
			techtree = true,
			unit = true,
			unitCommand = true,
			unitStance = true,
			weather = true,
		}
		local ours = {
			["mindustry.world.blocks.ConstructBlock"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree gets its planet
				-- from Block.postInit instead, and is held to the dump below (PowerBlocks.spec).
				if mismatch.field ~= "shownPlanets" then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported one, each block's shownPlanets is Java's, and the
		-- registry and constructor data are real after init.
		local content = Vars.content
		for size = 1, 16 do
			local name = "build" .. size
			local block = content:block(name)
			assert.truthy(block ~= nil, name)
			assert.truthy(ConstructBlock.instanceOf(block), name)
			assert.equal(ContentData.isStandIn(block), false, name)
			assert.truthy(rawequal(ConstructBlock.get(size), block), name)
			assert.truthy(rawequal(block.subclass, ConstructBlock), name)
			assert.equal(block.size, size, name)
			assert.equal(
				parity.compare(initializedBlock(name).shownPlanets, block.shownPlanets),
				nil,
				`{name}'s shownPlanets`
			)
		end
		assert.equal((content:block("build1") :: any).health, initializedBlock("build1").health)
		assert.equal((content:block("build16") :: any).sync, true)
	end,
})
