--!strict
-- Rodustry: original file (GPL-3.0).
-- ContentInfoDialog against upstream's: the "info" case of tools/extract/VectorsSystemsDialogs.java.
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local logicdialogs = require("../../../logicdialogs")
local Blocks = require("../../../../src/core/content/Blocks") :: any
local ContentLoader = require("../../../../src/core/core/ContentLoader")
local Core = require("../../../../src/core/arc/Core") :: any
local Items = require("../../../../src/core/content/Items") :: any
local Liquids = require("../../../../src/core/content/Liquids") :: any
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local StatusEffects = require("../../../../src/core/content/StatusEffects") :: any
local Team = require("../../../../src/core/game/Team")
local TeamEntry = require("../../../../src/core/type/TeamEntry")
local Time = require("../../../../src/core/arc/util/Time")
local UnitTypes = require("../../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../../src/core/Vars") :: any
local Weathers = require("../../../../src/core/content/Weathers") :: any

return keep({ Core, Vars, Time }, {
	["it shows each content's description, stats and details as upstream does"] = function()
		logicdialogs.content()
		local lead = Items.lead
		local crux: any = nil
		logicdialogs.play("info", function()
			dialogs.all = { Vars.ui.content }
			local copper = Items.copper
			copper.description = "abc :water: cab bca abc cab bca abc cab bca abc cab bca abc cab bca abc cab bca"
			copper.details = "a :slag: b"
			copper.hideDetails = false
			lead.description = "cab"
			lead.details = "bca"
			lead.hideDetails = false
			lead.credit = "abc"
			Items.sporePod.description = "bab"
			Items.sporePod.details = "x"
			Items.sporePod.alwaysUnlocked = true
			lead.minfo.mod = { meta = { name = "abc", displayName = "cab" } } :: any
			Blocks.router.description = "xx"
			StatusEffects.burning.details = "ab"
			-- upstream has the class, but no entry yet: it joins a loader that is thrown away
			local content = Vars.content
			Vars.content = ContentLoader.new()
			crux = TeamEntry.newTeam(Team.crux)
			Vars.content = content
			crux.uiIcon = Core.atlas:find("team-crux")
			crux.fullIcon = crux.uiIcon
			crux.localizedName = crux.name
			-- a description of what has no stats
			crux.description = "cab"
			logicdialogs.patched[copper] = true
			logicdialogs.patched[Blocks.duo] = true
		end, {
			info = function(v)
				local shown = {
					Items.copper,
					Blocks.duo,
					UnitTypes.dagger,
					Liquids.water,
					StatusEffects.burning,
					crux,
					Blocks.graphitePress,
					lead,
					Weathers.rain,
					SectorPresets.groundZero,
					Blocks.router,
					Items.sporePod,
				}
				dialogs.all[1]:show(shown[v + 1])
			end,
		})
	end,
})
