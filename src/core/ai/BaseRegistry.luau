--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/BaseRegistry.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: load() waits for Schematics.

-- The parts that enemy bases are built from: schematics that come with the game, sorted by what they cost, and the ores
-- of each item. Vars.bases.
--
-- Partial (port/status.json): load() errors "not yet ported" until the port has game/Schematics, whose read() turns a
-- part's file into its schematic. Until then a test can put its own in BaseRegistry.schematics.
local CoreBlock = require("../world/blocks/storage/CoreBlock")
local BuildVisibility = require("../world/meta/BuildVisibility")
local Core = require("../arc/Core")
local Drill = require("../world/blocks/production/Drill")
local ItemSource = require("../world/blocks/sandbox/ItemSource")
local LiquidSource = require("../world/blocks/sandbox/LiquidSource")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local OreBlock = require("../world/blocks/environment/OreBlock")
local Pump = require("../world/blocks/production/Pump")
local Seq = require("../arc/struct/Seq")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")

local f32, idiv, toInt = Num.f32, Num.idiv, Num.toInt

local tilesize = Vars.tilesize

local BaseRegistry = {}
BaseRegistry.__index = BaseRegistry

-- What stands in for game/Schematics until it is ported: its read(file) and rotate(schematic, times).
BaseRegistry.schematics = nil :: any

-- One schematic, and what it is for.
local BasePart = {}
BasePart.__index = BasePart
BaseRegistry.BasePart = BasePart

export type BasePart = typeof(setmetatable(
	{} :: {
		schematic: any,
		-- offsets for drills
		centerX: number,
		centerY: number,
		-- an item or a liquid, or nil
		required: any,
		-- the core it has, or nil
		core: any,
		-- total build cost
		tier: number,
	},
	BasePart
))

function BasePart.new(schematic: any): BasePart
	return setmetatable({
		schematic = schematic,
		centerX = 0,
		centerY = 0,
		required = nil,
		core = nil,
		tier = 0,
	}, BasePart)
end

function BasePart.compareTo(self: BasePart, other: BasePart): number
	return Obj.compareTo(self.tier, other.tier)
end

type Fields = {
	-- cores, sorted by tier
	cores: Seq.Seq,
	-- parts with no requirement
	parts: Seq.Seq,
	reqParts: any,
	ores: any,
	oreFloors: any,
}

export type BaseRegistry = typeof(setmetatable({} :: Fields, BaseRegistry))

function BaseRegistry.new(): BaseRegistry
	return setmetatable(
		{
			cores = Seq.new(),
			parts = Seq.new(),
			reqParts = ObjectMap.new(),
			ores = ObjectMap.new(),
			oreFloors = ObjectMap.new(),
		} :: Fields,
		BaseRegistry
	)
end

function BaseRegistry.forResource(self: BaseRegistry, item: any): Seq.Seq
	return self.reqParts:getProv(item, Seq.new)
end

function BaseRegistry.load(self: BaseRegistry)
	self.cores:clear()
	self.parts:clear()
	self.reqParts:clear()

	-- load ore types and corresponding items
	for _, block in Vars.content:blocks() do
		if
			OreBlock.instanceOf(block)
			and block.itemDrop ~= nil
			and not block.wallOre
			and not self.ores:containsKey(block.itemDrop)
		then
			self.ores:put(block.itemDrop, block)
		elseif
			block:isFloor()
			and block:asFloor().itemDrop ~= nil
			and not self.oreFloors:containsKey(block:asFloor().itemDrop)
		then
			self.oreFloors:put(block:asFloor().itemDrop, block:asFloor())
		end
	end

	local Schematics = BaseRegistry.schematics or error("BaseRegistry: not yet ported (Schematics)", 2)
	local names = string.split(Core.files:internal("basepartnames"):readString(), "\n")

	for _, name in names do
		local schem = Schematics.read(Core.files:internal("baseparts/" .. name))

		local part = BasePart.new(schem)
		Tmp.v1:setZero()
		local drills = 0

		for _, tile in schem.tiles do
			local block = tile.block
			-- keep track of core type
			if CoreBlock.instanceOf(block) then
				part.core = block
			end

			-- save the required resource based on item source - multiple sources are not allowed
			if ItemSource.instanceOf(block) then
				if tile.config ~= nil then
					part.required = tile.config
				end
			end

			-- same for liquids - this is not used yet
			if LiquidSource.instanceOf(block) then
				if tile.config ~= nil then
					part.required = tile.config
				end
			end

			-- calculate averages
			if Drill.instanceOf(block) or Pump.instanceOf(block) then
				Tmp.v1:add(f32(tile.x * tilesize + block.offset), f32(tile.y * tilesize + block.offset))
				drills += 1
			end
		end
		schem.tiles:removeAll(function(s: any): boolean
			return s.block.buildVisibility == BuildVisibility.sandboxOnly
		end)

		part.tier = schem.tiles:sumf(function(s: any): number
			return Mathf.pow(f32(s.block.buildTime / s.block.buildCostMultiplier), f32(1.4))
		end)

		if part.core ~= nil then
			self.cores:add(part)
		elseif part.required == nil then
			self.parts:add(part)
		end

		if drills > 0 then
			Tmp.v1:scl(f32(1 / drills)):scl(1 / tilesize)
			part.centerX = toInt(Tmp.v1.x)
			part.centerY = toInt(Tmp.v1.y)
		else
			part.centerX = idiv(part.schematic.width, 2)
			part.centerY = idiv(part.schematic.height, 2)
		end

		if part.required ~= nil and part.core == nil then
			self.reqParts:getProv(part.required, Seq.new):add(part)
		end
	end

	self.cores:sortFloatf(function(b: any): number
		return b.tier
	end)
	self.parts:sort()
	for _, arr in self.reqParts:values() do
		arr:sort()
	end
end

return BaseRegistry
