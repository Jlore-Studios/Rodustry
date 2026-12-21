--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/storage/StorageBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: partial: the data, outputsItems and incinerateEffect; no building.

-- A block that only holds items, each up to its own capacity: beside a core it joins
-- the core's network (coreMerge), sharing the core's items and capacity.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: StorageBuild, upstream's inner class, comes with the buildings,
--     and with it the core linking. incinerateEffect is live over Edges; the burn it
--     plays errors with Effect's at (M9) once the chance and the edges pass.
local Block = require("../../Block")
local Edges = require("../../Edges")
local Fx = require("../../../content/Fx")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Mathf = require("../../../arc/math/Mathf")

local StorageBlock = setmetatable({}, Block)
StorageBlock.__index = StorageBlock

export type StorageBlock = any

function StorageBlock.construct(self: StorageBlock, name: string)
	Block.construct(self, name)
	self.coreMerge = true

	self.hasItems = true
	self.solid = true
	self.update = false
	self.sync = true
	self.destructible = true
	self.separateItemCapacity = true
	self.group = BlockGroup.transportation
	self.flags = EnumSet.of(BlockFlag.storage)
	self.allowResupply = true
	self.envEnabled = Env.any
	self.drawCached = true
	self.drawDynamic = false
end

function StorageBlock.new(name: string): StorageBlock
	local self = setmetatable({}, StorageBlock)
	StorageBlock.construct(self, name)
	return self
end

function StorageBlock.outputsItems(_self: StorageBlock): boolean
	return false
end

function StorageBlock.incinerateEffect(build: any, source: any)
	if Mathf.chance(0.3) then
		local edge = Edges.getFacingEdge(source, build)
		local edge2 = Edges.getFacingEdge(build, source)
		if edge ~= nil and edge2 ~= nil and build.wasVisible then
			Fx.coreBurn:at((edge:worldx() + edge2:worldx()) / 2, (edge:worldy() + edge2:worldy()) / 2)
		end
	end
end

-- Whether x is a StorageBlock: its class, or a superclass of its class, is StorageBlock.
function StorageBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StorageBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StorageBlock
