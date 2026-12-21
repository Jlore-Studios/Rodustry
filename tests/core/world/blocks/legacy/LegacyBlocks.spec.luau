--!strict
-- Rodustry: original file (GPL-3.0).
-- The legacy blocks (src/core/world/blocks/legacy: LegacyBlock,
-- LegacyCommandCenter, LegacyMechPad and LegacyUnitFactory): their
-- defaults and constructors, removeSelf over a fake tile (the base takes
-- the block out; a factory puts its replacement in its place with the old
-- building's rotation, or 0 with no building), and every legacy block in
-- a content build held to Java's initialized content dump through the
-- content check's compare (tools/content/parity.luau), which "block"
-- pending whole would otherwise skip.

local Block = require("../../../../../src/core/world/Block")
local Blocks = require("../../../../../src/core/content/Blocks")
local ContentData = require("../../../../../src/core/content/ContentData")
local LegacyBlock = require("../../../../../src/core/world/blocks/legacy/LegacyBlock")
local LegacyCommandCenter = require("../../../../../src/core/world/blocks/legacy/LegacyCommandCenter")
local LegacyMechPad = require("../../../../../src/core/world/blocks/legacy/LegacyMechPad")
local LegacyUnitFactory = require("../../../../../src/core/world/blocks/legacy/LegacyUnitFactory")
local Vars = require("../../../../../src/core/Vars")
local assert = require("../../../../assert")
local fs = require("@lune/fs")
local lib = require("../../../../../tools/content/lib")
local parity = require("../../../../../tools/content/parity")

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

-- A fake tile for removeSelf: it records the remove and the setBlock it
-- is handed, and answers its team.
local function fakeTile(buildOrNil: any, team: any): any
	local tile: any = {}
	tile.build = buildOrNil
	tile.removedCount = 0
	tile.setType = nil
	tile.setTeamArg = nil
	tile.setRotation = nil
	function tile.remove(self: any)
		self.removedCount += 1
	end
	function tile.setBlock(self: any, typeArg: any, teamArg: any, rotation: number)
		self.setType = typeArg
		self.setTeamArg = teamArg
		self.setRotation = rotation
	end
	function tile.team(_self: any): any
		return team
	end
	return tile
end

return {
	["LegacyBlock hides from the editor and the icons, and removeSelf takes the block out"] = function()
		build()
		local legacy = LegacyBlock.new("legacyish")
		assert.truthy(LegacyBlock.instanceOf(legacy))
		assert.truthy(Block.instanceOf(legacy))
		assert.equal(legacy.inEditor, false, "past Block's true")
		assert.equal(legacy.generateIcons, false, "past UnlockableContent's true")
		assert.equal(legacy.update, false, "Block's: only its subclasses update")

		local tile = fakeTile({ rotation = 3 }, "teamish")
		legacy:removeSelf(tile)
		assert.equal(tile.removedCount, 1)
		assert.equal(tile.setType, nil, "the base replaces with nothing")
	end,

	["LegacyCommandCenter and LegacyMechPad have upstream's defaults"] = function()
		build()
		local center = LegacyCommandCenter.new("centerish")
		assert.truthy(LegacyCommandCenter.instanceOf(center))
		assert.truthy(LegacyBlock.instanceOf(center))
		assert.truthy(Block.instanceOf(center))
		assert.equal(center.update, true)
		assert.equal(center.hasPower, false, "Block's")
		assert.equal(center.inEditor, false, "LegacyBlock's")
		assert.equal(center.generateIcons, false, "LegacyBlock's")
		assert.equal(center.size, 1, "Block's: the content one's 2 is its Blocks initializer")

		local pad = LegacyMechPad.new("padish")
		assert.truthy(LegacyMechPad.instanceOf(pad))
		assert.truthy(LegacyBlock.instanceOf(pad))
		assert.truthy(Block.instanceOf(pad))
		assert.equal(pad.update, true)
		assert.equal(pad.hasPower, true)
		assert.equal(pad.hasItems, false, "Block's")
		assert.equal(pad.inEditor, false, "LegacyBlock's")
		assert.equal(pad.generateIcons, false, "LegacyBlock's")

		local tile = fakeTile(nil, "teamish")
		pad:removeSelf(tile)
		assert.equal(tile.removedCount, 1, "neither overrides removeSelf")
	end,

	["LegacyUnitFactory replaces itself, keeping the old building's rotation"] = function()
		build()
		local factory = LegacyUnitFactory.new("factoryish")
		assert.truthy(LegacyUnitFactory.instanceOf(factory))
		assert.truthy(LegacyBlock.instanceOf(factory))
		assert.truthy(Block.instanceOf(factory))
		assert.truthy(rawequal(factory.replacement, Blocks.air), "upstream's field default")
		assert.equal(factory.update, true)
		assert.equal(factory.hasPower, true)
		assert.equal(factory.hasItems, true)
		assert.equal(factory.solid, false)
		assert.equal(factory.inEditor, false, "LegacyBlock's")
		assert.equal(factory.generateIcons, false, "LegacyBlock's")

		local tile = fakeTile({ rotation = 2 }, "teamish")
		factory:removeSelf(tile)
		assert.equal(tile.removedCount, 0, "it sets, it does not remove")
		assert.truthy(rawequal(tile.setType, Blocks.air))
		assert.equal(tile.setTeamArg, "teamish", "the tile's team")
		assert.equal(tile.setRotation, 2, "the old building's rotation")

		local empty = fakeTile(nil, "teamish")
		factory:removeSelf(empty)
		assert.equal(empty.setRotation, 0, "no building, no rotation")
		assert.truthy(rawequal(empty.setType, Blocks.air))

		factory.replacement = Blocks.router
		local other = fakeTile({ rotation = 1 }, "teamish")
		factory:removeSelf(other)
		assert.truthy(rawequal(other.setType, Blocks.router), "the replacement field, as content sets it")
	end,

	["every legacy block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose legacy blocks this test holds to the dump.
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
			["mindustry.world.blocks.legacy.LegacyBlock"] = true,
			["mindustry.world.blocks.legacy.LegacyCommandCenter"] = true,
			["mindustry.world.blocks.legacy.LegacyMechPad"] = true,
			["mindustry.world.blocks.legacy.LegacyUnitFactory"] = true,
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

		-- By hand: the classes are the ported ones (the two factory variants and the
		-- command center are anonymous subclasses that only set fields upstream, so
		-- they are their superclass here), each block's shownPlanets is Java's, and
		-- the factories' replacements are the Blocks values.
		local content = Vars.content
		assert.truthy(LegacyMechPad.instanceOf(content:block("legacy-mech-pad")))
		assert.truthy(LegacyUnitFactory.instanceOf(content:block("legacy-unit-factory")))
		assert.truthy(LegacyUnitFactory.instanceOf(content:block("legacy-unit-factory-air")))
		assert.truthy(LegacyUnitFactory.instanceOf(content:block("legacy-unit-factory-ground")))
		assert.truthy(LegacyCommandCenter.instanceOf(content:block("command-center")))
		assert.equal((content:block("command-center") :: any).size, 2, "its Blocks initializer")
		assert.truthy(rawequal((content:block("legacy-unit-factory") :: any).replacement, Blocks.air))
		assert.truthy(rawequal((content:block("legacy-unit-factory-air") :: any).replacement, Blocks.airFactory))
		assert.truthy(rawequal((content:block("legacy-unit-factory-ground") :: any).replacement, Blocks.groundFactory))
		local names = {
			"legacy-mech-pad",
			"legacy-unit-factory",
			"legacy-unit-factory-air",
			"legacy-unit-factory-ground",
			"command-center",
		}
		for _, name in names do
			local block = content:block(name)
			assert.truthy(block ~= nil, name)
			assert.equal(ContentData.isStandIn(block), false, name)
			assert.truthy(LegacyBlock.instanceOf(block), name)
			assert.equal(
				parity.compare(initializedBlock(name).shownPlanets, block.shownPlanets),
				nil,
				`{name}'s shownPlanets`
			)
		end
	end,
}
