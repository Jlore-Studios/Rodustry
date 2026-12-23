--!strict
-- Rodustry: original file (GPL-3.0).
-- GameOverDialog against upstream's: the "over" case of tools/extract/VectorsArcSaveDialogs.java.
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local savedialogs = require("../../../savedialogs")
local Core = require("../../../../src/core/arc/Core") :: any
local Difficulty = require("../../../../src/core/game/Difficulty") :: any
local EventType = require("../../../../src/core/game/EventType") :: any
local Events = require("../../../../src/core/arc/Events") :: any
local GameOverDialog = require("../../../../src/core/ui/dialogs/GameOverDialog")
local Planets = require("../../../../src/core/content/Planets") :: any
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local Team = require("../../../../src/core/game/Team") :: any
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars") :: any

local case = savedialogs.case
local tell = dialogs.tell

return keep({}, {
	["what a game came to, who won, and where to go from there"] = function()
		savedialogs.content()
		local sector, serpulo = SectorPresets.groundZero.sector, Planets.serpulo
		local attempts, allowed = sector.info.attempts, serpulo.allowCampaignRules
		local difficulty = serpulo.campaignRules.difficulty

		local ok, thrown = pcall(savedialogs.play, "over", function()
			savedialogs.slot(1, 1000, 65000, nil, 3, "{}"):setName("abc")
			Vars.player.team = Team.crux
			for _, name in { "WinEvent", "LoseEvent" } do
				Events.on(EventType[name], function()
					tell(name)
				end)
			end
			local stats = Vars.state.stats
			stats.wavesLasted = 14
			stats.unitsCreated = 3
			stats.enemyUnitsDestroyed = 1234
			stats.buildingsBuilt = 10
			stats.buildingsDestroyed = 0
			stats.buildingsDeconstructed = 9
			Vars.ui.hudfrag.shownField = true
			Time.delta = 1
			dialogs.all = { GameOverDialog.new() }
		end, {
			winner = function(v: number)
				dialogs.all[1]:show(if v < 0 then nil else Team.get(v))
			end,
			hud = function()
				tell(`{Vars.ui.hudfrag.shownField} {Vars.state.afterGameOver}`)
			end,
			pvp = function(v: number)
				Vars.state.rules.pvp = v > 0
			end,
			waves = function(v: number)
				Vars.state.rules.waves = v > 0
			end,
			high = function(v: number)
				case.high = v > 0
			end,
			tests = function(v: number)
				case.tests = v > 0
			end,
			reset = function()
				Events.fire(EventType.ResetEvent.new())
			end,
			delta = function(v: number)
				Time.delta = v
			end,
			sector = function(v: number)
				Vars.state.rules.sector = if v < 0 then nil else sector
			end,
			attempts = function(v: number)
				sector.info.attempts = v
			end,
			allowed = function(v: number)
				serpulo.allowCampaignRules = v > 0
			end,
			hard = function(v: number)
				serpulo.campaignRules.difficulty = Difficulty.all[v + 1]
			end,
			forget = function()
				Core.settings:remove("difficultyguide")
			end,
		})
		sector.info.attempts, serpulo.allowCampaignRules = attempts, allowed
		serpulo.campaignRules.difficulty = difficulty
		if not ok then
			error(thrown, 0)
		end
	end,
})
