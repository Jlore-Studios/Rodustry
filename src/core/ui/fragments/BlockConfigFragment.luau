--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/BlockConfigFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- The table a building is configured with, under the building.
local Actions = require("../../arc/scene/actions/Actions")
local Align = require("../../arc/util/Align")
local Core = require("../../arc/Core")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Interp = require("../../arc/math/Interp")
local Num = require("../../java/Num")
local Table = require("../../arc/scene/ui/layout/Table")
local Vars = require("../../Vars")

local f32 = Num.f32

local BlockConfigFragment = {}
BlockConfigFragment.__index = BlockConfigFragment

export type BlockConfigFragment = any

function BlockConfigFragment.new(): BlockConfigFragment
	local self: any = setmetatable({}, BlockConfigFragment)
	self.table = Table.new()
	self.selected = nil
	return self
end

function BlockConfigFragment.build(self: BlockConfigFragment, parent: any)
	self.table.visibleField = false
	parent:addChild(self.table)

	Events.on(EventType.ResetEvent, function()
		self:forceHide()
	end)
end

function BlockConfigFragment.forceHide(self: BlockConfigFragment)
	self.table.visibleField = false
	self.selected = nil
end

function BlockConfigFragment.isShown(self: BlockConfigFragment): boolean
	return self.table.visibleField and self.selected ~= nil
end

function BlockConfigFragment.getSelected(self: BlockConfigFragment): any
	return self.selected
end

function BlockConfigFragment.showConfig(self: BlockConfigFragment, tile: any)
	if self.selected ~= nil then
		self.selected:onConfigureClosed()
	end
	if tile:configTapped() then
		self.selected = tile

		local into = self.table
		into.visibleField = true
		into:clear()
		into:background(nil)
		tile:buildConfiguration(into)
		into:pack()
		into:setTransform(true)
		into:actions({
			Actions.scaleTo(0, 1),
			Actions.visible(true),
			Actions.scaleTo(1, 1, f32(0.07), Interp.pow3Out),
		})

		into:update(function()
			local selected = self.selected
			if selected ~= nil and selected:shouldHideConfigure(Vars.player) then
				self:hideConfig()
				return
			end

			into:setOrigin(Align.center)
			selected = self.selected
			if selected == nil or selected.block == Vars.content:block("air") or not selected:isValid() then
				self:hideConfig()
			else
				selected:updateTableAlign(into)
			end
		end)
	end
end

function BlockConfigFragment.hasConfigMouse(self: BlockConfigFragment): boolean
	local e = Core.scene:getHoverElement()
	return e ~= nil and (e == self.table or e:isDescendantOf(self.table))
end

function BlockConfigFragment.hideConfig(self: BlockConfigFragment)
	if self.selected ~= nil then
		self.selected:onConfigureClosed()
	end
	self.selected = nil
	self.table:actions({ Actions.scaleTo(0, 1, f32(0.06), Interp.pow3Out), Actions.visible(false) })
end

return BlockConfigFragment
