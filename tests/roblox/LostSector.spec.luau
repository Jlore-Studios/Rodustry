--!strict
-- Rodustry: original file (GPL-3.0).
-- The owner of a campaign on a server gives the only sector they have up (docs/API.md, "The campaign"), with the server and the whole
-- client: what they are asked, that nothing of the lost world is left on the screen, that no way leads back into it, and that they start again.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameOverDialog = require("../../src/core/ui/dialogs/GameOverDialog")
local keep = require("../keep")
local KeyCode = require("../../src/core/arc/input/KeyCode")
local losing = require("./losing")
local owning = require("./owning")
local PlanetDialog = require("../../src/core/ui/dialogs/PlanetDialog") :: any
local Vars = require("../../src/core/Vars") :: any

local function press(dialog: any, key: any)
	for _, listener in dialog:getListeners() do
		if listener.keyDown ~= nil then
			listener:keyDown({ targetActor = dialog }, key)
		end
	end
end

return keep({ Core, Vars, FileSystem }, {
	["who gives their only sector up reads what that does, and has one way on: to start it again"] = function()
		local ground = { planet = "serpulo", id = 170 }
		local fresh: any
		local all = losing.serve({ "Ana" }, function(it)
			local world = it.served.game.world
			it.arrive()
			it.during("joined", 40)
			fresh = world:campaign().sector.items
			local core = Vars.state.rules.defaultTeam:core()
			core.items:set(Vars.content:item("copper"), 500)
			it.during("played", 40)
			assert.equal(world:status().paused, false)
			it.send("Ana", { type = "abandonSector", sector = ground })
			it.during("lost", 20)
			assert.equal(world:campaign().lost, true)
			it.during("later", 260)
			-- It stands still, as on the machine of upstream's host.
			assert.equal(world:status().paused, true)
			local tick = world:status().tick
			it.during("still", 30)
			assert.equal(world:status().tick, tick)
			it.send("Ana", { type = "playSector", sector = ground })
			it.served.take()
			-- A new world, with what a new campaign has.
			assert.equal({ world:campaign().lost, world:status().paused }, { false, false })
			assert.equal(world:campaign().sector.items, fresh)
			assert.truthy(Vars.state.rules.objectives:any())
		end)

		losing.client(all, "Ana", { "joined", "played" }, function(shown, during)
			local ui = Vars.ui
			local paused, restart = ui.paused, ui.restart
			assert.equal(ui.hudfrag:shown(), true)
			assert.truthy(Vars.state.rules.objectives:any())
			paused:show()
			shown.frame(10)
			for _, one in paused.cont:getChildren() do
				if one.getText ~= nil and one:getText() == Core.bundle:get("abandon") then
					one:fireClick()
				end
			end
			shown.frame(10)
			local asks = false
			Core.scene.root:forEach(function(element: any)
				asks = asks or (element.getText ~= nil and tostring(element:getText()) == PlanetDialog.ABANDON)
			end)
			assert.truthy(asks, "what giving up does")
			shown.click("OK")
			assert.equal(owning.sent(shown, "abandonSector"), { { type = "abandonSector", sector = ground } })

			-- Nothing of it is left at once, though the dialog comes three seconds after.
			during("lost")
			assert.equal({ Vars.state.gameOver, restart:isShown() }, { true, false })
			assert.equal(ui.hudfrag:shown(), false)
			assert.equal(Vars.state.rules.objectives.all.size, 0)
			assert.equal(ui.hints.group.visibility(), false)
			during("later")
			-- (Two of the server's ticks are a frame here.)
			shown.frame(80)
			assert.equal(restart:isShown(), true)
			during("still")
			assert.equal(Vars.state:isPaused(), true)
			assert.equal(losing.buttons(restart), { GameOverDialog.AGAIN })

			-- The key for the menu opens it, and it leads back here. So does the map, however it was opened.
			press(restart, KeyCode.escape)
			shown.frame(20)
			assert.equal(paused:isShown(), true)
			paused:hide()
			shown.frame(40)
			assert.equal({ paused:isShown(), restart:isShown() }, { false, true })
			restart:hide()
			ui.planet:show()
			shown.frame(40)
			assert.equal({ restart:isShown(), ui.planet:isShown() }, { false, true })
			ui.planet:hide()
			shown.frame(40)
			assert.equal({ restart:isShown(), ui.planet:isShown() }, { true, false })
			restart:hide()
			shown.frame(40)
			assert.equal(restart:isShown(), true)
			assert.equal(ui.hudfrag:shown(), false)

			-- Who lost it before is asked first whether to change the difficulty, as upstream asks on the way to the map, and once.
			local sector = Vars.state:getSector()
			sector.info.attempts = 2
			table.clear(shown.player.sent)
			restart.buttons:find("again"):fireClick()
			shown.frame(40)
			local guide = Core.scene:getDialog()
			assert.equal(tostring(guide.title:getText()), Core.bundle:get("difficulty.guide.title"))
			assert.equal(owning.sent(shown, "playSector"), {})
			assert.equal(
				losing.buttons(guide),
				{ Core.bundle:get("hide"), Core.bundle:get("difficulty.guide.confirm") }
			)
			guide.buttons:getChildren():get(1):fireClick()
			shown.frame(40)
			assert.equal(ui.campaignRules:isShown(), true)
			ui.campaignRules:hide()
			shown.frame(40)
			assert.equal(rawequal(Core.scene:getDialog(), restart), true)

			restart.buttons:find("again"):fireClick()
			shown.frame(40)
			assert.equal(owning.sent(shown, "playSector"), { { type = "playSector", sector = ground } })
			assert.equal(restart:isShown(), false)
			-- Until the new world comes. If it doesn't, the choice is there again.
			shown.frame(200)
			assert.equal(restart:isShown(), true)
		end)
	end,
})
