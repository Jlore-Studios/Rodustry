--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/CampaignRulesDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(planet) is showPlanet; the campaign can be the player's own on a server (OwnedCampaign).

-- Picks a planet's campaign rules: how hard it is, and what a player may leave out.
local BaseDialog = require("./BaseDialog")
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local Call = require("../../gen/Call")
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Difficulty = require("../../game/Difficulty")
local OwnedCampaign = require("../../net/OwnedCampaign")
local Styles = require("../Styles")
local Tex = require("../../gen/Tex")
local Vars = require("../../Vars")

local CampaignRulesDialog: any = setmetatable({}, BaseDialog)
CampaignRulesDialog.__index = CampaignRulesDialog
CampaignRulesDialog.__newindex = (BaseDialog :: any).__newindex

export type CampaignRulesDialog = any

function CampaignRulesDialog.construct(self: any)
	BaseDialog.construct(self, "@campaign.difficulty")
	self.planet = nil
	self.current = nil

	self:addCloseButton()

	self:hidden(function()
		local planet = self.planet
		if planet ~= nil then
			if OwnedCampaign.ask ~= nil then
				OwnedCampaign.ask({ type = "campaignRules", planet = planet })
				return
			end
			planet:saveRules()

			local state = Vars.state
			if state:isGame() and state:isCampaign() and state:getPlanet() == planet then
				planet.campaignRules:apply(planet, state.rules)
				Call.setRules(state.rules)
			end
		end
	end)

	self:onResize(function()
		self:rebuild()
	end)
end

function CampaignRulesDialog.new(): CampaignRulesDialog
	local self = setmetatable({}, CampaignRulesDialog)
	CampaignRulesDialog.construct(self)
	return self
end

-- Package-private. A row for a rule, with what the bundle says of it as its tooltip. condition: whether it can be
-- changed, true if none is given.
function CampaignRulesDialog.check(
	self: CampaignRulesDialog,
	text: string,
	cons: (boolean) -> (),
	prov: () -> boolean,
	condition: (() -> boolean)?
)
	local infoText = string.sub(text, 2) .. ".info"
	local cell = self.current:check(text, cons):checked(prov()):update(function(a: any)
		a:setDisabled(condition ~= nil and not condition())
	end)
	if Core.bundle:has(infoText) then
		cell:tooltip(text .. ".info")
	end
	cell:get():left()
	self.current:row()
end

-- Package-private.
function CampaignRulesDialog.rebuild(self: CampaignRulesDialog)
	local planet = self.planet
	local rules = planet.campaignRules
	self.cont:clear()

	-- A row for the rule of a name.
	local function check(text: string, name: string)
		self:check(text, function(b)
			rules[name] = b
		end, function(): boolean
			return rules[name]
		end)
	end

	self.cont
		:top()
		:paneCons(function(inner: any)
			inner:top():left():defaults():fillX():left():pad(5)
			self.current = inner

			self.current
				:table(Tex.button, function(t: any)
					t:margin(10)
					local group = ButtonGroup.new()
					local style = Styles.flatTogglet

					t:defaults():size(140, 50)

					for _, diff in Difficulty.all do
						t:button(diff:localized(), style, function()
							rules.difficulty = diff
						end)
							:group(group)
							:checkedBoolf(function(_b: any): boolean
								return rules.difficulty == diff
							end)
							:tooltip(diff:info())

						if Core.graphics:isPortrait() and diff.ordinal % 2 == 1 then
							t:row()
						end
					end
				end)
				:left()
				:fillBool(false)
				:expandBool(false, false)
				:row()

			if planet.allowSectorInvasion then
				check("@rules.invasions", "sectorInvasion")
			end

			check("@rules.fog", "fog")
			check("@rules.hidespawns", "hideSpawns")
			check("@rules.randomwaveai", "randomWaveAI")
			check("@rules.pauseDisabled", "pauseDisabled")

			if planet.showRtsAIRule then
				check("@rules.rtsai.campaign", "rtsAI")
			end

			if not planet.clearSectorOnLose then
				check("@rules.clearsectoronloss", "clearSectorOnLose")
			end
		end)
		:growY()
end

function CampaignRulesDialog.showPlanet(self: CampaignRulesDialog, planet: any)
	self.planet = planet

	self:rebuild()
	self:show()
end

Class.define(CampaignRulesDialog, {
	name = "mindustry.ui.dialogs.CampaignRulesDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(CampaignRulesDialog) :: any
