--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/CampaignCompleteDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(planet) is showPlanet.

-- Tells a player that a planet's campaign is won, and how long it took.
local Actions = require("../../arc/scene/actions/Actions")
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Icon = require("../../gen/Icon")
local Interp = require("../../arc/math/Interp")
local Num = require("../../java/Num")
local UI = require("../../core/UI")
local Vars = require("../../Vars")

local CampaignCompleteDialog: any = setmetatable({}, BaseDialog)
CampaignCompleteDialog.__index = CampaignCompleteDialog
CampaignCompleteDialog.__newindex = (BaseDialog :: any).__newindex

export type CampaignCompleteDialog = any

function CampaignCompleteDialog.construct(self: any)
	BaseDialog.construct(self, "")

	self:addCloseListener()
	self.shouldPause = true

	self.buttons:defaults():size(210, 64)
	self.buttons:button("@menu", Icon.left, function()
		self:hide()
		Vars.ui.paused:runExitSave()
	end)

	self.buttons:button("@continue", Icon.ok, function()
		self:hide()
	end)
end

function CampaignCompleteDialog.new(): CampaignCompleteDialog
	local self = setmetatable({}, CampaignCompleteDialog)
	CampaignCompleteDialog.construct(self)
	return self
end

function CampaignCompleteDialog.showPlanet(self: CampaignCompleteDialog, planet: any)
	self.cont:clear()

	self.cont
		:add(
			Core.bundle:format(
				"campaign.complete",
				{ "[#" .. planet.iconColor:toString() .. "]" .. planet.localizedName .. "[]" }
			)
		)
		:row()

	local playtime = Num.f32(planet.sectors:sumf(function(s: any): number
		return if s:hasSave() then s.save.meta.timePlayed else 0
	end) / 1000)

	-- TODO needs more info?
	self.cont:add(Core.bundle:format("campaign.playtime", { UI.formatTime(playtime) })):left():row()

	self:setTranslation(0, -Core.graphics:getHeight())
	self.color.a = 0

	self:show(
		Core.scene,
		Actions.sequence(
			Actions.parallel(
				Actions.fadeIn(1.1, Interp.fade),
				Actions.translateBy(0, Core.graphics:getHeight(), 6, Interp.pow5Out)
			)
		)
	)
end

Class.define(CampaignCompleteDialog, {
	name = "mindustry.ui.dialogs.CampaignCompleteDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(CampaignCompleteDialog) :: any
