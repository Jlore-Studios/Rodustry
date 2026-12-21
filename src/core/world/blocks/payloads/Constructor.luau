--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/Constructor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the live config, the producible read and setStats; no building.

-- Configurable BlockProducer variant: the player picks a block between
-- minBlockSize and maxBlockSize (and in filter, when it has one), and it
-- builds that.
--
-- The translation: Block.class, the config key, is the Block module, and the
-- handler writes the building's recipe and progress as upstream's does (the
-- clear handler is installed twice upstream, and twice here). canProduce
-- ends at environmentBuildable, which errors until the planets' read lands
-- (Block's header), so a block that passes every other clause errors there.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ConstructorBuild, upstream's inner class, comes with
--     the buildings.
local Block = require("../../Block")
local BlockProducer = require("./BlockProducer")
local Rules = require("../../../game/Rules")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local Vars = require("../../../Vars")

local Constructor = setmetatable({}, BlockProducer)
Constructor.__index = Constructor

export type Constructor = any

function Constructor.construct(self: Constructor, name: string)
	BlockProducer.construct(self, name)
	-- Empty seq for no filter.
	self.filter = Seq.new()
	self.minBlockSize = 1
	self.maxBlockSize = 2

	self.size = 3
	self.configurable = true
	self.clearOnDoubleTap = true

	self:configClear(function(tile: any)
		tile.recipe = nil
	end)
	self:config(Block, function(tile: any, block: any)
		if tile.recipe ~= block then
			tile.progress = 0
		end
		if self:canProduce(block) then
			tile.recipe = block
		end
	end)
	self:configClear(function(tile: any)
		tile.recipe = nil
	end)
end

function Constructor.new(name: string): Constructor
	local self = setmetatable({}, Constructor)
	Constructor.construct(self, name)
	return self
end

function Constructor.setStats(self: Constructor)
	BlockProducer.setStats(self)

	self.stats:add(
		Stat.output,
		"@x@ ~ @x@",
		{ self.minBlockSize, self.minBlockSize, self.maxBlockSize, self.maxBlockSize }
	)
	self.stats:addPercent(Stat.buildSpeed, self.buildSpeed)
end

function Constructor.getPlanConfigs(self: Constructor, options: any)
	options:addSeq(Vars.content:blocks():select(function(b: any): boolean
		return self:canProduce(b)
	end))
end

function Constructor.canProduce(self: Constructor, b: any): boolean
	local CoreBlock = (require :: any)("../storage/CoreBlock")
	return b:isVisible()
		and b.size >= self.minBlockSize
		and b.size <= self.maxBlockSize
		and not CoreBlock.instanceOf(b)
		and not Rules.isBanned(Vars.state.rules, b)
		and b:environmentBuildable()
		and (self.filter:isEmpty() or self.filter:contains(b))
end

-- Whether x is a Constructor: its class, or a superclass of its class, is Constructor.
function Constructor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Constructor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Constructor
