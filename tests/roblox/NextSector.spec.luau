--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the owner of a campaign on a server goes from a sector that is captured (src/view/NextSector.luau), and from the next one when
-- that is lost while the first still stands: with the server and the whole client.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameOverDialog = require("../../src/core/ui/dialogs/GameOverDialog")
local HintsFragment = require("../../src/core/ui/fragments/HintsFragment") :: any
local keep = require("../keep")
local losing = require("./losing")
local NextSector = require("../../src/view/NextSector")
local owning = require("./owning")
local Vars = require("../../src/core/Vars") :: any

local function box(): any
	return Vars.ui.hudGroup:find(NextSector.NAME)
end

-- How often a text is in the box.
local function count(text: string): number
	local found = 0
	box():forEach(function(element: any)
		if element.setWrap ~= nil and element.getText ~= nil then
			found += #string.split(tostring(element:getText()), text) - 1
		end
	end)
	return found
end

local function says(text: string): boolean
	return count(text) > 0
end

local function call(): any
	return require("../../src/core/gen/Call")
end

local ids: { [string]: any } = {}

-- Ana owns the campaign and Bo is her guest. The server plays it once for all of the tests.
local played: losing.Moments? = nil
local function serve(): losing.Moments
	local all = played
		or losing.serve({ "Ana" }, function(it)
			local world = it.served.game.world
			it.enter("Bo")
			it.during("bo", 2)
			it.arrive()
			it.during("joined", 40)
			for _, name in { "groundZero", "frozenForest" } do
				ids[name] = { planet = "serpulo", id = Vars.content:sector(name).sector.id }
			end
			-- The tutorial is over, and its waves aren't.
			for i = 0, Vars.state.rules.objectives.all.size - 1 do
				call().completeObjective(i)
			end
			it.during("told", 40)
			for _, name in { "copper", "lead" } do
				Vars.state.rules.defaultTeam:core().items:set(Vars.content:item(name), 4000)
			end
			call().sectorCapture()
			it.during("captured", 40)
			Vars.content:sector("frozenForest"):unlock()
			it.during("open", 40)
			it.send("Ana", { type = "playSector", sector = ids.frozenForest, items = { copper = 100 } })
			it.during("launched", 1)
			it.arrive()
			it.during("there", 40)
			Vars.state.rules.defaultTeam:core():kill()
			it.during("lost", 280)
			assert.equal(world:campaign().lost, true)
		end)
	played = all
	return all
end

return keep({ Core, Vars, FileSystem }, {
	["a capture says where to go next, and a sector that is lost can be launched to again"] = function()
		losing.client(serve(), "Ana", { "bo", "joined" }, function(shown, during)
			local ui, content = Vars.ui, Vars.content
			local forest = content:sector("frozenForest").sector
			local planet, restart = ui.planet, ui.restart
			assert.equal(box(), nil)
			local announced: { string } = {}
			local announce = ui.announce
			ui.announce = function(self: any, text: string, ...: any)
				table.insert(announced, text)
				announce(self, text, ...)
			end
			during("told")
			assert.equal(announced, { string.format(NextSector.HOLD, 10) })
			assert.equal(box(), nil)
			during("captured")
			ui.announce = nil
			assert.equal(announced[2], "@sector.capture.current")
			-- It isn't open yet: the box says what for, and so does the map.
			assert.equal(rawequal(NextSector.find(), forest), true)
			assert.truthy(says(string.format(NextSector.NEXT, forest:name())))
			-- By name, though neither is in reach yet, and once each.
			for _, name in { "junction", "router" } do
				assert.equal(count(content:block(name).localizedName), 1)
			end
			assert.equal(says("???"), false)
			-- It stays, and upstream's hint, which says the same, waits.
			local hints = ui.hints
			local launch = HintsFragment.DefaultHint.launch
			hints:hide()
			hints.hints:clear()
			hints.hints:add(launch)
			assert.truthy(launch:show() and not launch:complete())
			shown.frame(600)
			assert.truthy(box() ~= nil and box().visibleField ~= false)
			assert.equal(hints.current == launch, false)

			-- The tree opens at what leads to the first of them and can be had now, with what's to know of it.
			local research = ui.research
			box():find("research"):fireClick()
			shown.frame(30)
			local view = research.view
			assert.equal(research:isShown(), true)
			assert.equal(view.hoverNode.userObject.content.name, "conveyor")
			assert.truthy(view.infoTable.parent ~= nil)
			local info = view.infoTable
			assert.truthy(info.x >= 0 and info:getRight() <= Core.graphics:getWidth(), "its details are in view")
			research:hide()
			shown.frame(40)
			assert.truthy(box() ~= nil)
			during("open")
			assert.truthy(says(string.format(NextSector.NEXT, forest:name())))
			assert.equal({ says("Junction"), box():find("research") ~= nil }, { false, false })

			-- Put away, it leaves the hint its place.
			box():find("put away"):fireClick()
			shown.frame(60)
			assert.equal({ box() == nil, hints.current == launch }, { true, true })
			NextSector.open()
			shown.frame(10)
			assert.equal(hints.current == launch, false)
			assert.equal(box():find("planetmap"):getText(), Core.bundle:get("planetmap"))
			box():find("planetmap"):fireClick()
			shown.frame(10)
			assert.equal({ planet:isShown(), box() ~= nil }, { true, false })
			assert.equal(rawequal(planet.selected, forest), true)
			assert.equal(planet:canPlaySector(forest), true)
			-- It is marked there.
			local OwnedCampaign = require("../../src/core/net/OwnedCampaign")
			assert.equal(OwnedCampaign.isNext(forest), true)
			assert.equal(OwnedCampaign.isNext(content:sector("groundZero").sector), false)
			local marked: { [any]: boolean } = {}
			local draw = planet.planets.drawBorders
			planet.planets.drawBorders = function(self: any, sector: any, ...: any)
				marked[sector] = true
				draw(self, sector, ...)
			end
			planet:selectSector(nil)
			shown.frame(60)
			planet.planets.drawBorders = nil
			assert.equal(marked[forest], true)
			planet:hide()
			shown.frame(40)

			during("launched")
			during("there")
			assert.equal(OwnedCampaign.isNext(forest), false)
			during("lost")
			shown.frame(80)
			assert.equal(losing.buttons(restart), { GameOverDialog.AGAIN, Core.bundle:get("continue") })

			-- The map, and back: not into the lost world.
			owning.press(restart, "continue")
			shown.frame(40)
			assert.equal({ restart:isShown(), planet:isShown() }, { false, true })
			owning.press(planet, "back")
			shown.frame(40)
			assert.equal({ restart:isShown(), planet:isShown() }, { true, false })

			-- What a launch from the other sector takes is asked as from the map, and nobody has to.
			table.clear(shown.player.sent)
			restart.buttons:find("again"):fireClick()
			shown.frame(10)
			assert.equal(planet.loadouts:isShown(), true)
			owning.press(planet.loadouts, "back")
			shown.frame(40)
			assert.equal({ restart:isShown(), planet.loadouts:isShown() }, { true, false })
			restart.buttons:find("again"):fireClick()
			shown.frame(10)
			owning.press(planet.loadouts, "launch.text")
			shown.frame(40)
			local sent = owning.sent(shown, "playSector")
			assert.equal({ #sent, sent[1].sector } :: { any }, { 1, ids.frozenForest })
			assert.equal(sent[1].loadout, "core-shard")
			assert.equal(restart:isShown(), false)
		end)
	end,

	["a guest reads that it was captured, as upstream's do, and has no map to go to"] = function()
		losing.client(serve(), "Bo", { "bo", "joined" }, function(shown, during)
			during("told")
			during("captured")
			shown.frame(20)
			assert.truthy(shown.reads("Captured!"), "the capture is told")
			assert.equal(box(), nil)
		end)
	end,
})
