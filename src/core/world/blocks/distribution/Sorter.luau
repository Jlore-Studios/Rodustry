--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Sorter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but the language.

-- The conveyors' sorter: the configured item passes straight instantly, anything
-- else goes to the sides; inverted, the configured item is the side one.
--
-- The translation: Item.class, the config key, is the Item module (Block's
-- header), and the handlers are upstream's assignments to the building's
-- sortItem, live on anything holding that field, as DuctRouter's are.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Core = require("../../../arc/Core")
local DirectionalItemBuffer = require("../../DirectionalItemBuffer")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Idle = require("../../../entities/Idle")
local Integer = require("../../../java/Integer")
local Item = require("../../../type/Item")
local ItemSelection = require("../ItemSelection")
local Mathf = require("../../../arc/math/Mathf")
local Vars = require("../../../Vars")

local Sorter = setmetatable({}, Block)
Sorter.__index = Sorter

export type Sorter = any

function Sorter.construct(self: Sorter, name: string)
	Block.construct(self, name)
	self.cross = nil
	self.invert = false

	self.update = false
	self.destructible = true
	self.underBullets = true
	self.instantTransfer = true
	self.group = BlockGroup.transportation
	self.configurable = true
	self.unloadable = false
	self.saveConfig = true
	self.clearOnDoubleTap = true
	self.drawCached = true
	self.drawDynamic = false

	self:config(Item, function(tile: any, item: any)
		tile.sortItem = item
	end)
	self:configClear(function(tile: any)
		tile.sortItem = nil
	end)
end

function Sorter.new(name: string): Sorter
	local self = setmetatable({}, Sorter)
	Sorter.construct(self, name)
	return self
end

function Sorter.drawPlanConfig(self: Sorter, plan: any, _list: any)
	self:drawPlanConfigCenter(plan, plan.config, "center", true)
end

function Sorter.outputsItems(_self: Sorter): boolean
	return true
end

function Sorter.minimapColor(_self: Sorter, tile: any): number
	local build = tile.build
	return if build == nil or build.sortItem == nil then 0 else build.sortItem.color:rgba()
end

function Sorter.icons(self: Sorter): { any }
	return { Core.atlas:find("source-bottom"), self.region }
end

-- Java's Sorter.SorterBuild.
local SorterBuild = setmetatable({}, Building)
SorterBuild.__index = SorterBuild
Sorter.SorterBuild = SorterBuild
Sorter.buildClass = SorterBuild

function SorterBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.sortItem = nil
end

function SorterBuild.configured(self: any, player: any, value: any)
	Building.configured(self, player, value)

	if not Vars.headless then
		self:recache()
		local renderer: any = Vars.renderer
		renderer.minimap:update(self.tile)
	end
end

function SorterBuild.draw(self: any)
	local x, y = self.x, self.y
	if self.sortItem == nil then
		Draw.rect(self.block.cross, x, y)
	else
		Draw.color(self.sortItem.color)
		Fill.square(x, y, Vars.tilesize / 2 - 0.00001)
		Draw.color()
	end

	Building.draw(self)
end

function SorterBuild.drawSelect(self: any)
	Building.drawSelect(self)
	self:drawItemSelection(self.sortItem)
end

function SorterBuild.acceptItem(self: any, source: any, item: any): boolean
	local to = self:getTileTarget(item, source, false)

	return to ~= nil and to:acceptItem(self, item) and to.team == self.team
end
-- It takes what one of those around it does.
Idle.accepting(SorterBuild, function(self: any, source: any, who: any, depth: number): boolean
	if depth >= 3 then
		return false
	end
	Idle.follow(self, who)
	local instant = source.block.instantTransfer
	for _, other in self.proximity.items do
		if
			other ~= source
			-- never three in a row
			and not (instant and other.block.instantTransfer)
			and not Idle.watchAccept(other, self, who, depth + 1)
		then
			return false
		end
	end
	return true
end)

function SorterBuild.handleItem(self: any, source: any, item: any)
	self:getTileTarget(item, source, true):handleItem(self, item)
end

function SorterBuild.isSame(_self: any, other: any): boolean
	return other ~= nil and other.block.instantTransfer
end

function SorterBuild.getTileTarget(self: any, item: any, source: any, flip: boolean): any?
	local dir = source:relativeTo(self.tile.x, self.tile.y)
	if dir == -1 then
		return nil
	end
	local to

	if ((item == self.sortItem) ~= self.block.invert) == self.enabled then
		--prevent 3-chains
		if self:isSame(source) and self:isSame(self:nearby(dir)) then
			return nil
		end
		to = self:nearby(dir)
	else
		local a = self:nearby(Mathf.modInt(dir - 1, 4))
		local b = self:nearby(Mathf.modInt(dir + 1, 4))
		local ac = a ~= nil
			and not (a.block.instantTransfer and source.block.instantTransfer)
			and a:acceptItem(self, item)
		local bc = b ~= nil
			and not (b.block.instantTransfer and source.block.instantTransfer)
			and b:acceptItem(self, item)

		if ac and not bc then
			to = a
		elseif bc and not ac then
			to = b
		elseif not bc then
			return nil
		else
			to = if Integer.band(self.rotation, Integer.shl(1, dir)) == 0 then a else b
			if flip then
				self.rotation = Integer.bxor(self.rotation, Integer.shl(1, dir))
			end
		end
	end

	return to
end

function SorterBuild.buildConfiguration(self: any, table: any)
	local block = self.block
	ItemSelection.buildTable(block, table, Vars.content:items(), function(): any
		return self.sortItem
	end, function(value: any)
		self:configure(value)
	end, block.selectionRows, block.selectionColumns)
end

function SorterBuild.config(self: any): any
	return self.sortItem
end

function SorterBuild.version(_self: any): number
	return 2
end

function SorterBuild.write(self: any, write: any)
	Building.write(self, write)
	write:s(if self.sortItem == nil then -1 else self.sortItem.id)
end

function SorterBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.sortItem = Vars.content:item(read:s())

	if revision == 1 then
		DirectionalItemBuffer.new(20):read(read)
	end
end

-- Whether x is a Sorter: its class, or a superclass of its class, is Sorter.
function Sorter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Sorter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Sorter
