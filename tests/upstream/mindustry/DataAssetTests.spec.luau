--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/DataAssetTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: basicUnit's unit isn't made yet; the game is tests/patches.luau's.

-- Content that data packs add. Each test keeps its Java name.
local assert = require("../../assert")
local patches = require("../../patches")
local Class = require("../../../src/core/java/Class")
local ContentAsset = require("../../../src/core/mod/data/ContentAsset")
local ContentType = require("../../../src/core/ctype/ContentType")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars") :: any

local function find(type: any, name: string): any
	return Vars.content:getByName(type, "dp-" .. name)
end

local function loadContent(type: any, name: string, data: string)
	Vars.state.data:load(Seq.with(ContentAsset.new(name .. ".json", type, data)))
end

local function near(actual: number, expected: number)
	assert.truthy(math.abs(actual - expected) <= 0.001, `expected {expected}, got {actual}`)
end

return patches.suite({
	basicItem = function()
		local totalItems = Vars.content:items().size

		loadContent(
			ContentType.item,
			"testitem",
			[[
name: 'Test Item'
hardness: 10
]]
		)

		local it = find(ContentType.item, "testitem")
		assert.truthy(it)
		near(it.hardness, 10)
		assert.equal(it.localizedName, "Test Item")

		patches.reset()

		assert.equal(Vars.content:items().size, totalItems, "Item content must be properly reset")
		assert.equal(find(ContentType.item, "testitem"), nil, "Item must be properly removed from map")
	end,

	basicUnit = function()
		loadContent(
			ContentType.unit,
			"testunit",
			[[
name: 'Test Unit'
type: tank
weapons: [
    {
        mirror: true
        bullet: {
            damage: 10
            type: Laser
            length: 1000
        }
    }
]
]]
		)

		local it = find(ContentType.unit, "testunit")

		assert.truthy(it)
		-- Upstream: assertTrue(it.create(Team.sharded) instanceof TankUnit). It waits for UnitType.create (the units lane).
		assert.errors(function()
			it:create(Team.sharded)
		end, "UnitType: not yet ported")
		assert.equal(it.localizedName, "Test Unit")
		assert.equal(it.weapons.size, 2)
		local bullet = it.weapons:get(0).bullet
		assert.equal((Class.of(bullet) :: any).name, "mindustry.entities.bullet.LaserBulletType")
		near(bullet.length, 1000)
	end,

	noContentAddedWithError = function()
		loadContent(
			ContentType.block,
			"badblock",
			[[
name: 'This will explode'
type: Bad
]]
		)

		assert.equal(find(ContentType.block, "badblock"), nil, "Content should not be loaded when an error occurs")
		assert.equal(Vars.state.data:getContent():first().warnings.size, 1)
	end,

	noNullFieldsAllowed = function()
		loadContent(
			ContentType.block,
			"badblock",
			[[
name: 'This will explode'
flags: null
]]
		)

		assert.equal(find(ContentType.block, "badblock"), nil, "Content should not be loaded when an error occurs")
		local warnings = Vars.state.data:getContent():first().warnings
		assert.equal(warnings.size, 1)
		assert.truthy(
			string.find(warnings:toString(), "null", 1, true),
			`Warnings must contain mention of field being null: {warnings:toString()}`
		)
	end,
})
