--!strict
-- Rodustry: original file (GPL-3.0).
-- What the owner of a campaign on a server has outside of the planets' map: hints, and a few buttons. With the server and the whole
-- client (docs/API.md, "The campaign"): the one on a landing pad that has the other sectors send its item here, and the
-- one that goes on after a sector is lost.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local owning = require("./owning")
local serving = require("./serving")
local Table = require("../../src/core/arc/scene/ui/layout/Table") :: any
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

return keep({ Core, Vars, FileSystem }, {
	["an owner has other sectors send to a landing pad, loses the sector, and goes on in another"] = function()
		local redirect: any, on: any
		local x, y = 0, 0
		local all = owning.serve(function(served: serving.Served, during, enter)
			local world, link = served.game.world, served.ana.link
			local content = Vars.content
			local ground, frozen = content:sector("groundZero").sector, content:sector("frozenForest").sector
			local function core(): any
				return Vars.state.rules.defaultTeam:core()
			end
			local function go(name: string, sector: any)
				link:send({ type = "playSector", sector = { planet = "serpulo", id = sector.id } })
				local moved = served.tick()
				assert.equal(rawequal(Vars.state:getSector(), sector), true)
				enter(name, moved)
			end
			enter("joined")
			-- Its map has that later: until then nobody can call a wave.
			Vars.state.rules.waveSending = true
			(require("../../src/core/gen/Call") :: any).setRules(Vars.state.rules)
			during("waves", 5)
			assert.equal(Vars.state.wave, 1)
			link:send({ type = "skipWave" })
			during("skipped", 5)
			assert.equal(Vars.state.wave, 2)
			for _, name in { "copper", "lead" } do
				core().items:set(content:item(name), 4000)
			end
			(require("../../src/core/gen/Call") :: any).sectorCapture()
			content:sector("frozenForest"):unlock()
			during("captured", 40)
			go("launched", frozen)
			go("back", ground)

			-- Frozen Forest makes copper, and sends it nowhere yet.
			local SectorInfo = require("../../src/core/game/SectorInfo") :: any
			local stat = SectorInfo.ExportStat.new()
			stat.mean = 2
			frozen.info.export:put(content:item("copper"), stat)
			frozen.info.destination = nil
			frozen:saveInfo()
			x, y = core():tileX() + 8, core():tileY()
			Vars.world:tile(x, y):setNet(content:block("landing-pad"), Team.sharded, 0)
			Vars.world:build(x, y):configure(content:item("copper"))
			during("pad", 60)
			redirect = { type = "redirectExports", build = { x = x, y = y } }
			link:send(redirect)
			during("redirected", 5)
			assert.equal(rawequal(frozen.info.destination, ground), true)

			for _, one in Vars.state.rules.defaultTeam:cores():copy() do
				one:kill()
			end
			during("lost", 60)
			assert.equal(world:campaign().lost, true)
			on = { type = "playSector", sector = { planet = "serpulo", id = frozen.id } }
			go("on", frozen)
		end)

		owning.client(all, function(shown, during)
			local content = Vars.content
			local ground, frozen = content:sector("groundZero").sector, content:sector("frozenForest").sector
			-- The planets' map opens on the sector that was played last.
			local function last(): any
				return content:planet("serpulo"):getLastSector()
			end
			-- Upstream's host needn't wait for the next wave.
			local skip = Vars.ui.hudGroup:find("skip")
			shown.frame(2)
			assert.equal(skip:isDisabled(), true)
			during("waves")
			shown.frame(2)
			assert.equal({ Vars.state.wave, skip:isDisabled() }, { 1, false })
			skip:fireClick()
			assert.equal(owning.sent(shown, "skipWave"), { { type = "skipWave" } })
			assert.equal(Vars.state.wave, 1)
			during("skipped")
			assert.equal(Vars.state.wave, 2)
			during("captured")
			during("launched")
			assert.equal(rawequal(last(), frozen), true)
			during("back")
			assert.equal(rawequal(last(), ground), true)
			during("pad")
			table.clear(shown.player.sent)

			local pad = Vars.world:build(x, y)
			assert.equal({ pad.block.name, pad.configField.name }, { "landing-pad", "copper" })
			assert.equal({ frozen:hasBase(), frozen.info.destination ~= nil }, { true, false })
			local into = Table.new()
			pad:buildConfiguration(into)
			local rows = into:getChildren()
			local button = rows:get(rows.size - 1):getChildren():first()
			into:act(0)
			assert.equal(button:isDisabled(), false)
			button:fireClick()
			assert.equal(owning.sent(shown, "redirectExports"), { redirect })
			during("redirected")
			assert.equal(rawequal(frozen.info.destination, ground), true)
			into:act(0)
			assert.equal(button:isDisabled(), true)

			-- Upstream's host gives the sector up from the paused game too.
			local paused = Vars.ui.paused
			paused:rebuild()
			local abandon: any = nil
			for _, one in paused.cont:getChildren() do
				if one.getText ~= nil and one:getText() == Core.bundle:get("abandon") then
					abandon = one
				end
			end
			paused.cont:act(0)
			assert.equal(abandon:isDisabled(), false)
			abandon:fireClick()
			shown.frame(10)
			shown.click("OK")
			assert.equal(
				owning.sent(shown, "abandonSector"),
				{ { type = "abandonSector", sector = { planet = "serpulo", id = ground.id } } }
			)

			-- Upstream shows it a moment after.
			local ui = Vars.ui
			assert.equal(ui.restart:isShown(), false)
			during("lost")
			shown.frame(200)
			assert.equal({ Vars.state.gameOver, ui.restart:isShown() }, { true, true })
			assert.equal(ground:hasBase(), false)
			owning.press(ui.restart, "continue")
			shown.frame(40)
			assert.equal({ ui.restart:isShown(), ui.planet:isShown() }, { false, true })
			assert.equal(owning.sent(shown, "lookAtMap"), { { type = "lookAtMap" } })
			ui.planet:selectSector(frozen)
			shown.frame(5)
			ui.planet:playSelected()
			assert.equal(owning.sent(shown, "playSector"), { on })
			during("on")
			assert.equal({ rawequal(Vars.state.rules.sector, frozen), Vars.state.gameOver }, { true, false })

			-- Whoever hosts a campaign gets its hints, from eight seconds on.
			assert.equal(ui.hints:shown(), false)
			shown.frame(500)
			assert.equal({ Vars.state:isGame(), ui.hints:shown() }, { true, true })
		end)
	end,
})
