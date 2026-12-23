--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapResizeDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a ResizeListener is a function.

-- Asks for a map's new size, and how far to shift what's on it.
--
-- The translation: the fields width and height, which hide an element's own, are mapWidth and mapHeight.
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local Class = require("../java/Class")
local Mathf = require("../arc/math/Mathf")
local Strings = require("../arc/util/Strings")
local Table = require("../arc/scene/ui/layout/Table")
local TextField = require("../arc/scene/ui/TextField")
local Vars = require("../Vars")

local MapResizeDialog: any = setmetatable({}, BaseDialog)
MapResizeDialog.__index = MapResizeDialog
MapResizeDialog.__newindex = BaseDialog.__newindex

export type MapResizeDialog = any

MapResizeDialog.minSize, MapResizeDialog.maxSize, MapResizeDialog.increment = 50, 800, 50

-- cons: called with the width, the height, and the shifts along x and y.
function MapResizeDialog.construct(self: any, cons: (number, number, number, number) -> ())
	BaseDialog.construct(self, "@editor.resizemap")
	self.mapWidth, self.mapHeight, self.shiftX, self.shiftY = 0, 0, 0, 0

	self:closeOnBack()
	self:shown(function()
		self.cont:clear()
		self.mapWidth = Vars.editor:width()
		self.mapHeight = Vars.editor:height()

		local root = Table.new()

		for _, w in Mathf.booleans do
			root:add(if w then "@width" else "@height"):padRight(8)
			root:defaults():height(60):padTop(8)

			root:fieldFilter(
				tostring(if w then self.mapWidth else self.mapHeight),
				TextField.TextFieldFilter.digitsOnly,
				function(value)
					local val = Strings.parseInt(value)
					if w then
						self.mapWidth = val
					else
						self.mapHeight = val
					end
				end
			)
				:valid(function(value: string): boolean
					return Strings.canParsePositiveInt(value)
						and Strings.parseInt(value) <= MapResizeDialog.maxSize
						and Strings.parseInt(value) >= MapResizeDialog.minSize
				end)
				:maxTextLength(3)

			root:row()
		end

		for _, x in Mathf.booleans do
			root:add(if x then "@editor.shiftx" else "@editor.shifty"):padRight(8)
			root:defaults():height(60):padTop(8)

			root:field(tostring(if x then self.shiftX else self.shiftY), function(value)
				local val = Strings.parseInt(value)
				if x then
					self.shiftX = val
				else
					self.shiftY = val
				end
			end)
				:valid(Strings.canParseInt)
				:maxTextLength(4)

			root:row()
		end

		self.cont:row()
		self.cont:add(root)
	end)

	self.buttons:defaults():size(200, 50)
	self.buttons:button("@cancel", function()
		self:hide()
	end)
	self.buttons:button("@ok", function()
		cons(self.mapWidth, self.mapHeight, self.shiftX, self.shiftY)
		self:hide()
	end)
end

function MapResizeDialog.new(cons: (number, number, number, number) -> ()): MapResizeDialog
	local self = setmetatable({}, MapResizeDialog)
	MapResizeDialog.construct(self, cons)
	return self
end

Class.define(MapResizeDialog, {
	name = "mindustry.editor.MapResizeDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return MapResizeDialog
