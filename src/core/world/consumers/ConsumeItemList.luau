--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemList.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: build and display wait for the UI tables and Stats, as ConsumeItemFilter's do.

-- A ConsumeItemFilter over a fixed list of items, each with its own efficiency multiplier.
--
-- The translation: Java's varargs (Item... and setMultipliers' Object...) take a Luau array (CLAUDE.md,
-- rule 3). The no-argument constructor's filter reads itemMultipliers live, so an item put there later is
-- consumed too, as upstream's is.
local ConsumeItemFilter = require("./ConsumeItemFilter")
local ObjectFloatMap = require("../../arc/struct/ObjectFloatMap")

local ConsumeItemList = setmetatable({}, ConsumeItemFilter)
ConsumeItemList.__index = ConsumeItemList

export type ConsumeItemList = any

-- The constructor's filter lambda, over this instance: port-only installFilter, as ConsumeCoolant's
-- header says, since this class's filter is always that lambda. It also puts a dumped
-- itemMultipliers (ContentData's plain $map table, Block's header) back in its map, which the
-- filter and efficiencyMultiplier read as one.
function ConsumeItemList.installFilter(self: ConsumeItemList)
	local multipliers = self.itemMultipliers
	if type(multipliers) == "table" and getmetatable(multipliers) == nil and multipliers["$map"] ~= nil then
		local map = ObjectFloatMap.new()
		for _, pair in multipliers["$map"] do
			map:put(pair[1], pair[2])
		end
		self.itemMultipliers = map
	end
	self.filter = function(item: any): boolean
		return self.itemMultipliers:containsKey(item)
	end
end

-- new(items) and new(): every listed item starts at a multiplier of 1.
function ConsumeItemList.construct(self: ConsumeItemList, items: { any }?)
	ConsumeItemFilter.construct(self)
	self.itemMultipliers = ObjectFloatMap.new()
	ConsumeItemList.installFilter(self)
	if items ~= nil then
		for _, item in items do
			self.itemMultipliers:put(item, 1)
		end
	end
end

function ConsumeItemList.new(items: { any }?): ConsumeItemList
	local self = setmetatable({}, ConsumeItemList)
	ConsumeItemList.construct(self, items)
	return self
end

-- Initializes item efficiency multiplier map. Format: [item1, mult1, item2, mult2...]
function ConsumeItemList.setMultipliers(self: ConsumeItemList, objects: { any })
	for i = 1, #objects, 2 do
		self.itemMultipliers:put(objects[i], objects[i + 1])
	end
end

function ConsumeItemList.efficiencyMultiplier(self: ConsumeItemList, build: any): number
	local item = self:getConsumed(build)
	return self.itemMultipliers:get(item, 1)
end

function ConsumeItemList.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemList then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemList
