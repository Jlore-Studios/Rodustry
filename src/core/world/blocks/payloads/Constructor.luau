--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/Constructor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the building's field recipe is recipeField.

-- Configurable BlockProducer variant: the player picks a block between
-- minBlockSize and maxBlockSize (and in filter, when it has one), and it
-- builds that.
--
-- The translation: Block.class, the config key, is the Block module, and the
-- handler writes the building's recipe and progress as upstream's does (the
-- clear handler is installed twice upstream, and twice here).
local Block = require("../../Block")
local BlockProducer = require("./BlockProducer")
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local ItemSelection = require("../ItemSelection")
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
		tile.recipeField = nil
	end)
	self:config(Block, function(tile: any, block: any)
		if tile.recipeField ~= block then
			tile.progressField = 0
		end
		if self:canProduce(block) then
			tile.recipeField = block
		end
	end)
	self:configClear(function(tile: any)
		tile.recipeField = nil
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

-- ConstructorBuild: its recipe is a field and a method upstream, so the field is recipeField.
local BlockProducerBuild = BlockProducer.BlockProducerBuild
local ConstructorBuild = setmetatable({}, BlockProducerBuild)
ConstructorBuild.__index = ConstructorBuild
Constructor.ConstructorBuild = ConstructorBuild
Constructor.buildClass = ConstructorBuild

export type ConstructorBuild = any

function ConstructorBuild.construct(self: ConstructorBuild, block: any)
	BlockProducerBuild.construct(self, block)
	self.recipeField = nil
end

function ConstructorBuild.recipe(self: ConstructorBuild): any?
	return self.recipeField
end

function ConstructorBuild.buildConfiguration(self: ConstructorBuild, into: any)
	local block = self.block
	ItemSelection.buildTable(
		block,
		into,
		if block.filter:isEmpty()
			then Vars.content:blocks():select(function(b: any): boolean
				return block:canProduce(b)
			end)
			else block.filter,
		function(): any
			return self.recipeField
		end,
		function(value: any)
			self:configure(value)
		end,
		block.selectionRows,
		block.selectionColumns
	)
end

function ConstructorBuild.config(self: ConstructorBuild): any?
	return self.recipeField
end

function ConstructorBuild.drawSelect(self: ConstructorBuild)
	local recipe = self.recipeField
	if recipe ~= nil then
		local size = self.block.size
		local dx, dy = self.x - size * Vars.tilesize / 2, self.y + size * Vars.tilesize / 2
		local icon = recipe.uiIcon
		Draw.mixcol(Color.darkGray, 1)
		--Fixes size because modded content icons are not scaled
		Draw.rect(icon, dx - 0.7, dy - 1, Draw.sclField * Draw.xscl * 24, Draw.sclField * Draw.yscl * 24)
		Draw.reset()
		Draw.rect(icon, dx, dy, Draw.sclField * Draw.xscl * 24, Draw.sclField * Draw.yscl * 24)
	end
end

function ConstructorBuild.write(self: ConstructorBuild, write: any)
	BlockProducerBuild.write(self, write)
	write:s(if self.recipeField == nil then -1 else self.recipeField.id)
end

function ConstructorBuild.read(self: ConstructorBuild, read: any, revision: number)
	BlockProducerBuild.read(self, read, revision)
	self.recipeField = Vars.content:block(read:s())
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
