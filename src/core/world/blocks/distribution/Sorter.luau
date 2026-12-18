--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Sorter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, the item config and minimapColor; no building or drawing.

-- The conveyors' sorter: the configured item passes straight instantly, anything
-- else goes to the sides; inverted, the configured item is the side one.
--
-- The translation: Item.class, the config key, is the Item module (Block's
-- header), and the handlers are upstream's assignments to the building's
-- sortItem, live on anything holding that field, as DuctRouter's are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: SorterBuild, upstream's inner class, comes with the
--     buildings, and with it the instant sorting and its configuration table
--     (ItemSelection). minimapColor reads only the build's sortItem, so it is live.
--   - Rendering: drawPlanConfig and icons (the atlas's source-bottom). The cross
--     region stays nil, as every block's regions do.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Item = require("../../../type/Item")

local Sorter = setmetatable({}, Block)
Sorter.__index = Sorter

export type Sorter = any

local function notPorted(what: string): never
	error(`Sorter: not yet ported ({what})`, 3)
end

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

function Sorter.drawPlanConfig(_self: Sorter, _plan: any, _list: any)
	notPorted("rendering")
end

function Sorter.outputsItems(_self: Sorter): boolean
	return true
end

function Sorter.minimapColor(_self: Sorter, tile: any): number
	local build = tile.build
	return if build == nil or build.sortItem == nil then 0 else build.sortItem.color:rgba()
end

function Sorter.icons(_self: Sorter): { any }
	return notPorted("rendering")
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
