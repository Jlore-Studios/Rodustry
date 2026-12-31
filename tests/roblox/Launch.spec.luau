--!strict
-- Rodustry: original file (GPL-3.0).
-- What a launch costs a client: the loadout's dialog tells Roblox nothing once it stands, and a core that starts or lands moves its own sprites, its lines
-- and its dust. The counts of tools/states launch, for what a spec can hold.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local ingame = require("./ingame")
local keep = require("../keep")
local SectorPresets = require("../../src/core/content/SectorPresets") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

return keep({ Core, Time, UI, Vars }, {
	["the loadout stands once it is there, and nothing of the map below it is drawn in each frame"] = ingame(
		function(shown: clients.Shown)
			local loadouts = Vars.ui.planet.loadouts
			local core = Vars.player:bestCore()
			loadouts:showCoreBlock(
				core.block,
				SectorPresets.groundZero.sector,
				SectorPresets.frozenForest.sector,
				function() end
			)
			shown.frame(90)
			assert.equal(loadouts:isShown(), true)
			local panes, changed = Core.scene.panes, 0
			for _ = 1, 60 do
				shown.frame(1)
				for _, pane in panes.changed do
					changed += if pane.element == loadouts then 1 else 0
				end
			end
			assert.truthy(changed <= 2, `it was shown anew {changed} times`)
			loadouts:hide()
			shown.frame(30)
		end
	),

	["a core that starts or lands moves some hundred sprites, and none once it is over"] = ingame(
		function(shown: clients.Shown)
			local moved, workspace = 0, shown.player.world.workspace
			local bulk = workspace.BulkMoveTo
			workspace.BulkMoveTo = function(own: any, parts: { any }, ...: any)
				moved += #parts
				bulk(own, parts, ...)
			end
			local core, renderer = Vars.player:bestCore(), Vars.renderer
			local function told(frames: number): number
				moved = 0
				shown.frame(frames)
				return moved / frames
			end
			shown.frame(60)
			for _, way in { "showLaunch", "showLanding" } do
				local ticks = math.floor(core:launchDuration())
				renderer[way](renderer, core)
				assert.truthy(renderer.landTime > 0)
				local flies = told(ticks - 1)
				-- A hundred lines, the core's parts, and the dust.
				assert.truthy(flies >= 100 and flies <= 300, `{way}: {flies} sprites moved a frame`)
				shown.frame(120)
				assert.equal(renderer.landTime <= 0, true)
				local rests = told(60)
				assert.truthy(rests <= 5, `after {way}: {rests} sprites moved a frame`)
			end
		end
	),
})
