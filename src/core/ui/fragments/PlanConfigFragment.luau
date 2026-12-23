--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/PlanConfigFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Displays the configuration UI for build plans before they have been placed.
-- Shamelessly stolen from Foo's Client.
local Actions = require("../../arc/scene/actions/Actions")
local Align = require("../../arc/util/Align")
local Core = require("../../arc/Core")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Interp = require("../../arc/math/Interp")
local ItemSelection = require("../../world/blocks/ItemSelection")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Seq = require("../../arc/struct/Seq")
local Table = require("../../arc/scene/ui/layout/Table")
local UnlockableContent = require("../../ctype/UnlockableContent")
local Vars = require("../../Vars")

local f32 = Num.f32

local PlanConfigFragment = {}
PlanConfigFragment.__index = PlanConfigFragment

export type PlanConfigFragment = any

function PlanConfigFragment.new(): PlanConfigFragment
	local self: any = setmetatable({}, PlanConfigFragment)
	self.table = Table.new()
	self.selected = nil
	return self
end

function PlanConfigFragment.build(self: PlanConfigFragment, parent: any)
	self.table.visibleField = false
	parent:addChild(self.table)

	Events.on(EventType.ResetEvent, function()
		self:forceHide()
	end)
end

function PlanConfigFragment.showConfig(self: PlanConfigFragment, plan: any)
	if self.selected == plan or plan.block == nil then
		self:hide()
		return
	end
	local block = plan.block
	if not block.configurable then
		return
	end
	self.selected = plan
	local into = self.table
	into:clear()

	local options = Seq.new()
	block:getPlanConfigs(options)

	if options:isEmpty() then
		return
	end

	ItemSelection.buildTable(into, options, function(): any
		local selected = self.selected
		return if selected ~= nil and Obj.instanceOf(selected.config, UnlockableContent) then selected.config else nil
	end, function(content: any)
		self.selected.config = content
		self:hide()
	end, block.selectionRows, block.selectionColumns)
	into:pack()
	into:setTransform(true)
	into.visibleField = true
	into:actions({
		Actions.scaleTo(0, 1),
		Actions.visible(true),
		Actions.scaleTo(1, 1, f32(0.07), Interp.pow3Out),
	})
	into:update(function()
		into:setOrigin(Align.center)
		local player = Vars.player
		if
			plan:isDone()
			or not (Vars.control.input.selectPlans:contains(plan) or player:dead() or player.unit.plans:contains(plan))
		then
			self:hide()
			return
		end
		local pos =
			Core.input:mouseScreen(plan:drawx(), f32(f32(plan:drawy() - f32(block.size * Vars.tilesize / 2)) - 1))
		into:setPosition(pos.x, pos.y, Align.top)
	end)
end

function PlanConfigFragment.forceHide(self: PlanConfigFragment)
	self.table.visibleField = false
	self.selected = nil
end

function PlanConfigFragment.hide(self: PlanConfigFragment)
	self.selected = nil
	self.table:actions({ Actions.scaleTo(0, 1, f32(0.06), Interp.pow3Out), Actions.visible(false) })
end

return PlanConfigFragment
