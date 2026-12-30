--!strict
-- Rodustry: original file (GPL-3.0).
-- A friend in someone's campaign whose sector is lost, and whoever comes while it is, with the server and the whole client of each: only
-- the owner chooses where to go on, and the others come along.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameOverDialog = require("../../src/core/ui/dialogs/GameOverDialog")
local keep = require("../keep")
local losing = require("./losing")
local owning = require("./owning")
local Vars = require("../../src/core/Vars") :: any

local ground = { planet = "serpulo", id = 170 }

-- Ana and Cy own the campaign, Bo is there from the start, and Cy and Di come once the sector is lost. The server plays it once for all of the tests.
local played: losing.Moments? = nil
local function serve(): losing.Moments
	local all = played
		or losing.serve({ "Ana", "Cy" }, function(it)
			local world = it.served.game.world
			it.arrive()
			it.enter("Bo")
			it.during("bo", 2)
			it.arrive()
			it.during("joined", 40)
			Vars.state.rules.defaultTeam:core():kill()
			it.during("lost", 280)
			assert.equal(world:campaign().lost, true)
			it.enter("Cy")
			it.enter("Di")
			it.during("come", 2)
			it.arrive()
			it.during("there", 40)
			-- Not a guest's to say.
			it.send("Bo", { type = "playSector", sector = ground })
			it.during("refused", 2)
			assert.equal(world:campaign().lost, true)
			it.send("Cy", { type = "playSector", sector = ground })
			it.during("again", 1)
			assert.equal(world:campaign().lost, false)
			it.arrive()
			it.during("on", 150)
			assert.equal(#world:players(), 4)
		end)
	played = all
	return all
end

local function alive()
	local ui = Vars.ui
	assert.equal({ Vars.state.gameOver, ui.restart:isShown(), Vars.state:isPaused() }, { false, false, false })
	assert.equal(ui.hudfrag:shown(), true)
	assert.truthy(Vars.state.rules.objectives:any())
	assert.equal(Vars.player:dead(), false)
end

return keep({ Core, Vars, FileSystem }, {
	["a guest waits, and comes along"] = function()
		losing.client(serve(), "Bo", { "bo", "joined" }, function(shown, during)
			local restart = Vars.ui.restart
			assert.equal(Vars.ui.hudfrag:shown(), true)
			during("lost")
			shown.frame(80)
			assert.equal(restart:isShown(), true)
			assert.equal(Vars.ui.hudfrag:shown(), false)
			assert.equal(losing.buttons(restart), { Core.bundle:get("gameover.disconnect") })
			-- However it goes away, it comes back.
			restart:hide()
			shown.frame(40)
			assert.equal(restart:isShown(), true)
			for _, moment in { "come", "there", "refused", "again", "on" } do
				during(moment)
			end
			shown.frame(30)
			alive()
		end)
	end,

	["an owner who comes to a sector that is lost gets the choice, and not its world"] = function()
		losing.client(serve(), "Cy", { "come", "there" }, function(shown, during)
			local restart = Vars.ui.restart
			shown.frame(50)
			assert.equal(restart:isShown(), true)
			assert.equal(Vars.ui.hudfrag:shown(), false)
			assert.equal(losing.buttons(restart), { GameOverDialog.AGAIN })
			restart.buttons:find("again"):fireClick()
			shown.frame(1)
			assert.equal(owning.sent(shown, "playSector"), { { type = "playSector", sector = ground } })
			for _, moment in { "refused", "again", "on" } do
				during(moment)
			end
			shown.frame(30)
			alive()
		end)
	end,

	["a guest who comes to a sector that is lost waits as well"] = function()
		losing.client(serve(), "Di", { "come", "there" }, function(shown)
			shown.frame(50)
			assert.equal(Vars.ui.restart:isShown(), true)
			assert.equal(losing.buttons(Vars.ui.restart), { Core.bundle:get("gameover.disconnect") })
			assert.truthy(shown.reads("Waitingfornextmap..."))
		end)
	end,
})
