--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapLoadDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Asks which map to load.
local Align = require("../arc/util/Align")
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local BorderImage = require("../ui/BorderImage")
local ButtonGroup = require("../arc/scene/ui/ButtonGroup")
local Class = require("../java/Class")
local Core = require("../arc/Core")
local Icon = require("../gen/Icon")
local Num = require("../java/Num")
local Scaling = require("../arc/util/Scaling")
local Scl = require("../arc/scene/ui/layout/Scl")
local ScrollPane = require("../arc/scene/ui/ScrollPane")
local Styles = require("../ui/Styles")
local Table = require("../arc/scene/ui/layout/Table")
local Vars = require("../Vars")

local MapLoadDialog: any = setmetatable({}, BaseDialog)
MapLoadDialog.__index = MapLoadDialog
MapLoadDialog.__newindex = BaseDialog.__newindex

export type MapLoadDialog = any

function MapLoadDialog.construct(self: any, loader: (any) -> ())
	BaseDialog.construct(self, "@editor.loadmap")
	self.selected = nil

	local function rebuild()
		self:rebuild()
	end
	self:shown(rebuild)
	self:hidden(function()
		self.selected = nil
	end)
	self:onResize(rebuild)

	self.buttons:defaults():size(210, 64)
	self.buttons:button("@cancel", Icon.cancel, function()
		self:hide()
	end)
	self.buttons
		:button("@load", Icon.ok, function()
			if self.selected ~= nil then
				loader(self.selected)
				self:hide()
			end
		end)
		:disabledBoolf(function(_b): boolean
			return self.selected == nil
		end)
	self:addCloseListener()
	self:makeButtonOverlay()
end

function MapLoadDialog.new(loader: (any) -> ()): MapLoadDialog
	local self = setmetatable({}, MapLoadDialog)
	MapLoadDialog.construct(self, loader)
	return self
end

function MapLoadDialog.rebuild(self: MapLoadDialog)
	local cont = self.cont
	cont:clear()
	local group = ButtonGroup.new()

	local i = 0
	local cols = math.max(Num.toInt(Num.f32(Core.graphics:getWidth() / Scl.scl(300))), 1)

	local root = Table.new()
	root:defaults():size(250, 90):pad(4)
	root:margin(10)

	local pane = ScrollPane.new(root)
	pane:setFadeScrollBars(false)
	pane:setScrollingDisabledX(true)

	for _, map in Vars.maps:all() do
		root:buttonCons(
			function(b)
				b:add(BorderImage.new(map:safeTexture(), 2):setScaling(Scaling.fit)):padLeft(5):size(16 * 4)
				b:add(map:name()):wrap():grow():labelAlign(Align.center):padLeft(5)
			end,
			Styles.squareTogglet,
			function()
				self.selected = map
			end
		)
			:group(group)
			:margin(8)
			:checkedBoolf(function(_b): boolean
				return self.selected == map
			end)

		i += 1
		if i % cols == 0 then
			root:row()
		end
	end

	group:uncheckAll()

	if Vars.maps:all():isEmpty() then
		root:add("@maps.none"):center()
	else
		cont:add("@editor.selectmap")
	end

	cont:row()
	cont:add(pane)
end

Class.define(MapLoadDialog, {
	name = "mindustry.editor.MapLoadDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(MapLoadDialog) :: any
