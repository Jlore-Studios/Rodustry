--!strict
-- Rodustry: original file (GPL-3.0).
-- The campaign on a small phone, by presses alone: the planets, a base with all there is to say of it, launching to
-- another sector, and back. What lies on top is looked at after each press (screens.luau).
local assert = require("../assert")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local screens = require("./screens")
local Core = require("../../src/core/arc/Core") :: any
local SectorInfo = require("../../src/core/game/SectorInfo") :: any
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["a phone launches from a base to another sector, and goes back"] = screens.playing("small", function(it)
	Core.settings:put("campaignselect", true)
	local zero = Vars.content:sector("groundZero").sector
	local forest = Vars.content:sector("frozenForest").sector

	local function look(what: string)
		it.settle()
		assert.equal(table.concat(it.faults(), "\n"), "", what)
	end
	local function press(text: string)
		local button = screens.find(text)
		assert.truthy(button ~= nil, `no button {text}`)
		it.press(button)
		look(text)
	end
	local function arrive(sector: any)
		for _ = 1, 200 do
			it.settle()
			if Vars.state:isGame() and Vars.state:getSector() == sector and not Vars.player:dead() then
				-- Nothing lies over the game.
				for _ = 1, 20 do
					if screens.top() == Core.scene.root then
						break
					end
					it.settle()
				end
				assert.truthy(screens.top() == Core.scene.root)
				return
			end
		end
		error(`the player isn't in {sector}`)
	end
	local function choose(sector: any)
		Vars.ui.planet:lookAt(sector)
		Vars.ui.planet:selectSector(sector)
		look("a sector chosen")
	end

	Vars.control:playSector(zero)
	arrive(zero)
	for _, item in Vars.content:items() do
		for _, stats in { zero.info.production, zero.info.export, zero.info.imports } do
			local stat = SectorInfo.ExportStat.new()
			stat.mean = 3.5
			stats:put(item, stat)
		end
		zero.info.resources:add(item)
		Vars.player.team:core().items:set(item, 4000)
	end
	zero.info.destination = forest

	-- Under attack, with all there is to say of it.
	it.press(Core.scene:find("menu"))
	press("Planet Map")
	choose(zero)
	press("Stats")
	press("Back")
	press("Resume")

	-- Nobody attacks it any more: it can send a core.
	Vars.state.rules.waves, zero.info.waves = false, false
	forest.preset:quietUnlock()
	Vars.ui.planet:show()
	choose(forest)
	press("Launch")
	assert.truthy(string.find(screens.name(screens.top()), "Configure Loadout", 1, true) ~= nil)
	press("Launch")
	arrive(forest)

	Vars.ui.planet:show()
	choose(zero)
	press("Go")
	arrive(zero)
end)

return keep({ Core, Vars, FileSystem }, tests)
