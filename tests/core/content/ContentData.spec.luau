--!strict
-- Rodustry: original file (GPL-3.0).
-- ContentData (src/core/content/ContentData.luau) builds the base content from the dump: ported classes as themselves,
-- the rest as stand-ins, every value decoded by its marker.

local assert = require("../../assert")
local Block = require("../../../src/core/world/Block")
local ConstructBlock = require("../../../src/core/world/blocks/ConstructBlock")
local ContentData = require("../../../src/core/content/ContentData")
local Core = require("../../../src/core/arc/Core") :: any
local ContentType = require("../../../src/core/ctype/ContentType")
local Fx = require("../../../src/core/content/Fx")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Item = require("../../../src/core/type/Item")
local Items = require("../../../src/core/content/Items")
local Liquid = require("../../../src/core/type/Liquid")
local Liquids = require("../../../src/core/content/Liquids")
local ObjectFloatMap = require("../../../src/core/arc/struct/ObjectFloatMap")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Seq = require("../../../src/core/arc/struct/Seq")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local UnitStance = require("../../../src/core/ai/UnitStance")
local Vars = require("../../../src/core/Vars")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

local function block(name: string): any
	return Vars.content:getByName(ContentType.block, name)
end

return {
	["a ported class's content is an instance of it"] = function()
		build()
		assert.truthy(Item.instanceOf(Items.copper))
		assert.truthy(Liquid.instanceOf(Liquids.water))
		assert.truthy(not ContentData.isStandIn(Items.copper))
		assert.equal(Items.copper.hardness, 1)
		assert.equal(Items.copper.cost, 0.5)
		assert.equal(Items.lead.cost, 0.699999988079071, "0.7f, the float")
		assert.equal(Items.copper.color:toString(), "d99d73ff")
	end,

	["no block is a stand-in now: the construct blocks, the last of them, are their class"] = function()
		build()
		-- the conveyor, then the mechanical drill, then the vault, then the launch pad, then
		-- the message block, then a construct block used to be the stand-in here; ConstructBlock
		-- is ported now, and with it every block class in the dump, so no block is a stand-in.
		-- A float marker is a turret's shootY now, held to the dump in Turrets.spec.
		local blocks = Vars.content:getBy(ContentType.block)
		assert.truthy(blocks.size > 0)
		for i = 0, blocks.size - 1 do
			assert.equal(ContentData.isStandIn(blocks:get(i)), false, blocks:get(i).name)
		end
		local pad = block("build1")
		assert.truthy(ConstructBlock.instanceOf(pad))
		assert.equal(pad.id, 5)
		assert.equal(pad.name, "build1")
		assert.equal(pad:getContentType(), ContentType.block)
		assert.equal(Vars.content:getByName(ContentType.block, "build1"), pad)
		assert.equal(pad.size, 1)
		assert.errors(function()
			pad:update(nil)
		end)
		Vars.content:init()
		assert.equal(pad.databaseTag, "distribution", "init runs over it: postInit sets its category's name")
	end,

	["a reference is the content it names, by name or, for a bullet, by id"] = function()
		build()
		assert.equal(Liquids.water.effect, StatusEffects.wet)
		-- duo's ammoTypes decoded as a stand-in's $map of pairs once; ItemTurret is ported, so its
		-- constructor's OrderedMap is refilled with the same references instead.
		local ammo = block("duo").ammoTypes
		assert.equal(ammo:get(Items.copper), Vars.content:getByID(ContentType.bullet, 113))
		assert.equal(ammo:get(Items.graphite), Vars.content:getByID(ContentType.bullet, 114))
		assert.equal(ammo.size, 3)
		-- The constructor's ObjectFloatMap is refilled the same way (it was the dump's $map of pairs until ContentData
		-- could fill one).
		local multipliers = block("combustion-generator").itemDurationMultipliers
		assert.truthy(ObjectFloatMap.instanceOf(multipliers))
		assert.equal(multipliers.size, 1)
		assert.equal(multipliers:get(Items.pyratite, 0), 3)
	end,

	["a holder's fields name its content, and effects and tech nodes resolve"] = function()
		build()
		assert.equal(ContentData.field("Blocks.duo"), block("duo"))
		assert.equal(ContentData.field("Items.copper"), Items.copper)
		assert.equal(Fx.none, ContentData.effects()[1])
		assert.equal(Fx.none.id, 0)
		assert.equal(Liquids.water.particleEffect, Fx.none)
		assert.truthy(Fx.vapor ~= nil and Fx.vapor ~= Fx.none)
		local node = ContentData.techNodes()[204]
		assert.equal(Items.copper.techNode, node)
		assert.equal(node.content, Items.copper)
	end,

	["a ported object's list or set is refilled in place"] = function()
		build()
		assert.truthy(Seq.instanceOf(Items.copper.techNodes))
		assert.equal(Items.copper.techNodes.size, 1)
		assert.equal(Items.copper.techNodes:get(0), Items.copper.techNode)
		local stayOn = Liquids.oil.canStayOn
		assert.equal(stayOn.size, 1)
		assert.truthy(stayOn:contains(Liquids.water))
	end,

	["a ported object's map is refilled in place"] = function()
		build()
		local transitions = StatusEffects.burning.transitions
		assert.truthy(ObjectMap.instanceOf(transitions), "the constructor's ObjectMap, not a decoded map")
		assert.equal(transitions.size, 0, "the dump's, before init")
		Vars.content:init()
		assert.equal(StatusEffects.burning.transitions, transitions)
		assert.equal(transitions.size, 3)
	end,

	["a ported Bits takes the dump's long words as its halves, and init sets them as Java's does"] = function()
		build()
		assert.equal(table.concat(UnitStance.mineAuto.incompatibleStanceBits.bits, ","), "0,0", "constructed: one word")
		Vars.content:init()
		local bits = UnitStance.mineAuto.incompatibleStanceBits
		assert.equal(table.concat(bits.bits, ","), "1073741568,0")
		assert.equal(bits:get(8), true)
		assert.equal(bits:get(7), false)
		assert.equal(table.concat(UnitStance.patrol.incompatibleCommandBits.bits, ","), "14,0")
		assert.equal(UnitStance.patrol.incompatibleCommandBits:get(1), true)
	end,

	["longHalves splits a word low half first, two's complement for a negative one"] = function()
		assert.equal(
			table.concat(ContentData.longHalves({ 0, 14, -1, 2 ^ 40 + 5, -(2 ^ 32) }), ","),
			table.concat({
				0,
				0,
				14,
				0,
				0xffffffff,
				0xffffffff,
				5,
				256,
				0,
				0xffffffff,
			}, ",")
		)
		assert.errors(function()
			ContentData.longHalves({ 2 ^ 53 })
		end, "isn't exact")
		assert.errors(function()
			ContentData.longHalves({ 0.5 })
		end, "isn't exact")
	end,

	["an object met again in an entry is the same object"] = function()
		build()
		local press = block("multi-press")
		assert.equal(press.consumeBuilder:get(0), press.consPower)
		assert.truthy(press.consumeBuilder:get(1) ~= press.consPower)
		assert.equal(press.consumeBuilder:get(1)["$class"], "mindustry.world.consumers.ConsumeItems")
	end,

	["a content block's configs keep the handlers its constructor made, under the port's keys"] = function()
		build()
		Vars.content:init()
		local handlers = 0
		for _, one in Vars.content:blocks() do
			for _, entry in one.configurations do
				local at = `{one.name}'s config`
				assert.equal(type(entry.value), "function", at)
				assert.truthy(type(entry.key) ~= "table" or entry.key["$javaclass"] == nil, `{at} has a ported key`)
				handlers += 1
			end
		end
		assert.truthy(handlers > 80, `it saw {handlers} handlers`)
		assert.truthy(block("power-node").configurations:containsKey(Block.INTEGER))
		assert.truthy(block("power-node").configurations:containsKey(Block.POINT2_ARRAY))
		assert.truthy(block("bridge-conveyor").configurations:containsKey(Point2))
		assert.truthy(block("sorter").configurations:containsKey(Block.VOID))
	end,

	["a content block's consumers have a multiplier to call"] = function()
		build()
		Vars.content:init()
		for _, one in Vars.content:blocks() do
			for _, consumer in one.consumers do
				assert.equal(type(consumer.multiplier), "function", one.name)
			end
		end
		assert.equal(block("combustion-generator").consumers[1].multiplier(nil), 1)
	end,

	["a lambda a dumped object holds keeps its marker"] = function()
		build()
		-- Fx.none, then the launch pad, then the message block, then a construct block used to
		-- be the stand-in here; every block class is real now, so the marker case moves to a
		-- dumped consumer a real block holds: before init converts it, the payload loader's
		-- power consumer is the dump's table, its multiplier lambda a marker finish does not
		-- invent a function for.
		local pad = block("payload-loader")
		assert.equal(ContentData.isStandIn(pad), false)
		assert.equal(pad.consPower["$class"], "mindustry.world.consumers.ConsumePower")
		assert.equal(pad.consPower.multiplier["$lambda"], "mindustry.world.consumers.Consume")
	end,

	["Items' lists are upstream's, and a rebuilt game's hold its own items"] = function()
		build()
		build()
		assert.equal(Items.serpuloItems.size, 16)
		assert.equal(Items.serpuloItems:first(), Items.scrap, "this game's scrap")
		assert.equal(Items.erekirItems.size, 12)
		local only = {}
		for _, item in Items.erekirOnlyItems do
			table.insert(only, item.name)
		end
		assert.equal(table.concat(only, ","), "beryllium,tungsten,oxide,carbide,fissile-matter,dormant-cyst")
	end,

	["content has its texts from the bundle, as Java's constructors read them"] = function()
		local bundle = Core.bundle
		Core.bundle = I18NBundle.createEmptyBundle()
		local texts = ObjectMap.new()
		for key, text in
			{
				["item.copper.name"] = "Copper",
				["item.copper.description"] = "Used in all types of construction.",
				["item.copper.details"] = "Abnormally abundant.",
				["block.duo.name"] = "Duo",
				-- An ore is called what its item is, and has a description of its own.
				["block.ore-copper.name"] = "nobody reads this",
				["block.ore-copper.description"] = "Copper in the ground.",
				["sector.groundZero.name"] = "Ground Zero",
				["unit.alpha.name"] = "Alpha",
				["status.wet.name"] = "Wet",
			}
		do
			texts:put(key, text)
		end
		Core.bundle:setProperties(texts)
		local ok, err = pcall(build)
		Core.bundle = bundle
		assert.truthy(ok, err)
		local function names(type_: any, list: { string }): { string }
			local out = {}
			for i, name in list do
				out[i] = Vars.content:getByName(type_, name).localizedName
			end
			return out
		end
		assert.equal(names(ContentType.item, { "copper", "lead" }), { "Copper", "lead" })
		assert.equal(Items.copper.description, "Used in all types of construction.")
		assert.equal(Items.copper.details, "Abnormally abundant.")
		assert.equal(
			names(ContentType.block, { "duo", "ore-copper", "ore-wall-thorium", "router" }),
			{ "Duo", "Copper", "thorium", "router" }
		)
		assert.equal(block("ore-copper").description, "Copper in the ground.")
		assert.equal(names(ContentType.sector, { "groundZero" }), { "Ground Zero" })
		assert.equal(names(ContentType.unit, { "alpha" }), { "Alpha" })
		-- A status that has a name is one the database lists.
		assert.equal(StatusEffects.wet:isHidden(), false)
		assert.equal(StatusEffects.freezing:isHidden(), true)
	end,

	["a rebuilt game gets new content with the same ids"] = function()
		build()
		local first = Items.copper
		build()
		assert.truthy(Items.copper ~= first)
		assert.equal(Items.copper.id, first.id)
		assert.equal(Vars.content:item("copper"), Items.copper)
	end,
}
