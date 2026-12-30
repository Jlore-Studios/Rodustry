--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/CoreItemsDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host can say how many items stand beside each other.

-- What the player's core has of each item it has had.
--
-- `across`, which a host sets, is how many of them are in a row, in place of upstream's four. With it the display has no
-- background of its own and no margin: it is then part of something that has them. Call rebuild after setting it.
local Class = require("../java/Class")
local ObjectSet = require("../arc/struct/ObjectSet")
local Styles = require("./Styles")
local Table = require("../arc/scene/ui/layout/Table")
local UI = require("../core/UI")
local Vars = require("../Vars")

local CoreItemsDisplay: any = setmetatable({}, Table)
CoreItemsDisplay.__index = CoreItemsDisplay
CoreItemsDisplay.__newindex = (Table :: any).__newindex

export type CoreItemsDisplay = any

function CoreItemsDisplay.construct(self: any)
	Table.construct(self)
	self.usedItems = ObjectSet.new()
	self.core = nil
	-- The host's.
	self.across = nil :: number?
	self:rebuild()
end

function CoreItemsDisplay.new(): CoreItemsDisplay
	local self = setmetatable({}, CoreItemsDisplay)
	CoreItemsDisplay.construct(self)
	return self
end

function CoreItemsDisplay.resetUsed(self: CoreItemsDisplay)
	self.usedItems:clear()
	self:background(nil)
end

function CoreItemsDisplay.rebuild(self: CoreItemsDisplay)
	local usedItems = self.usedItems
	self:clear()
	if self.across ~= nil then
		self:background(nil)
		self:margin(0)
	elseif usedItems.size > 0 then
		self:background(Styles.black6)
		self:margin(4)
	end

	self:update(function()
		self.core = Vars.player.team:core()

		if
			Vars.content:items():containsBoolf(function(item)
				return self.core ~= nil and self.core.items:get(item) > 0 and usedItems:add(item)
			end)
		then
			self:rebuild()
		end
	end)

	local i, across = 0, self.across or 4

	for _, item in Vars.content:items() do
		if usedItems:contains(item) then
			self:image(item.uiIcon):size(Vars.iconSmall):padRight(3):tooltipCons(function(t)
				t:background(Styles.black6):margin(4):add(item.localizedName):style(Styles.outlineLabel)
			end)
			self:label(function()
				return if self.core == nil then "0" else UI.formatAmount(self.core.items:get(item))
			end)
				:padRight(3)
				:minWidth(52)
				:left()
				:tooltipCons(function(t)
					t:background(Styles.black6)
						:margin(4)
						:label(function()
							return if self.core == nil then "0" else tostring(self.core.items:get(item))
						end)
						:style(Styles.outlineLabel)
				end)

			i += 1
			if i % across == 0 then
				self:row()
			end
		end
	end
end

Class.define(CoreItemsDisplay, {
	name = "mindustry.ui.CoreItemsDisplay",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	make = "0",
	opaque = true,
})

return table.freeze(CoreItemsDisplay) :: any
