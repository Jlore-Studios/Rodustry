--!strict
-- Rodustry: original file (GPL-3.0).
-- The launch pad and the accelerator open the planets' dialog itself, and get back the sector that is picked there.
-- PlanetDialog.spec holds the dialog to Java, and BlockMenus.spec and AcceleratorLaunch.spec the blocks, each with a
-- stand-in for the other: this is the two together. The dialog is shown for real, without what
-- it draws and its tables.
local assert = require("../../../../assert")
local dialogs = require("../../../../editordialogs")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local Accelerator = require("../../../../../src/core/world/blocks/campaign/Accelerator") :: any
local BaseDialog = require("../../../../../src/core/ui/dialogs/BaseDialog") :: any
local Core = require("../../../../../src/core/arc/Core") :: any
local GameState = require("../../../../../src/core/core/GameState")
local ItemModule = require("../../../../../src/core/world/modules/ItemModule") :: any
local LaunchPad = require("../../../../../src/core/world/blocks/campaign/LaunchPad") :: any
local OwnedCampaign = require("../../../../../src/core/net/OwnedCampaign") :: any
local PlanetDialog = require("../../../../../src/core/ui/dialogs/PlanetDialog") :: any
local PlanetGrid = require("../../../../../src/core/graphics/g3d/PlanetGrid")
local PlanetParams = require("../../../../../src/core/graphics/g3d/PlanetParams") :: any
local Planets = require("../../../../../src/core/content/Planets") :: any
local Sector = require("../../../../../src/core/type/Sector") :: any
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Settings = require("../../../../../src/core/arc/Settings")
local Styles = require("../../../../../src/core/ui/Styles") :: any
local Time = require("../../../../../src/core/arc/util/Time") :: any
local Universe = require("../../../../../src/core/game/Universe") :: any
local Vars = require("../../../../../src/core/Vars") :: any

-- For the letters' sizes and the texts.
local vectors = json.decode(fs.readFile("data/upstream/vectors/planet-dialog.json"))

-- The dialog with its own methods but none of its tables, and a game in the first sector of Serpulo.
local function opened(run: (dialog: any, from: any, log: { string }) -> ())
	local log: { string } = {}
	local undo: { () -> () } = {}
	local function set(object: any, field: string, value: any)
		local was = object[field]
		table.insert(undo, function()
			object[field] = was
		end)
		object[field] = value
	end
	local ok, err = pcall(dialogs.hosted, vectors, function()
		for _, planet in { Planets.serpulo, Planets.erekir } do
			local sectors = Seq.new()
			for _, tile in PlanetGrid.create(2).tiles do
				sectors:add(Sector.new(planet, tile))
			end
			set(planet, "sectors", sectors)
		end
		local from = Planets.serpulo.sectors:get(1)
		Vars.state = GameState.new()
		Vars.state.rules.sector = from
		set(Core, "settings", Settings.new())
		Vars.universe = Universe.new()
		Vars.net = {
			client = function(): boolean
				return false
			end,
		}
		Vars.control = {
			saves = {
				getCurrent = function(): any
					return nil
				end,
			},
		}
		-- A dialog, with the planets' dialog's methods, but for the two that fill its tables.
		local dialog: any = setmetatable(BaseDialog.new("", Styles.fullDialog) :: any, PlanetDialog)
		dialog.state = PlanetParams.new()
		dialog.zoom = 1
		dialog.sectorTop = { color = { a = 1 } }
		rawset(dialog, "updateSelected", function() end)
		rawset(dialog, "rebuildExpand", function() end)
		rawset(dialog, "hide", function()
			table.insert(log, "hide")
		end)
		dialog.state.planet = Planets.serpulo
		Vars.ui = { planet = dialog }
		run(dialog, from, log)
	end, vectors.bundle)
	for i = #undo, 1, -1 do
		undo[i]()
	end
	if not ok then
		error(err, 0)
	end
end

local function settled(sector: any): any
	sector.save = {}
	sector.info.hasCore = true
	return sector
end

-- What the owner of a campaign that a server plays asks it for, whose client this is then (OwnedCampaign).
local function owning(): { any }
	local asked: { any } = {}
	Vars.net.client = function(): boolean
		return true
	end
	OwnedCampaign.ask = function(intent: any)
		table.insert(asked, intent)
	end
	return asked
end

return keep({ Vars, Time, OwnedCampaign }, {
	["on a server, its owner's launch pad and accelerator ask for what is picked, and a guest's open nothing"] = function()
		opened(function(dialog, from, _log)
			local to = settled(Planets.serpulo.sectors:get(5))
			local pad: any = setmetatable({ deselect = function() end }, LaunchPad.LaunchPadBuild)
			local click: any = nil
			local into = {
				button = function(_: any, _icon: any, _style: any, clicked: () -> ()): any
					click = clicked
					return { size = function() end }
				end,
			}
			Vars.net.client = function(): boolean
				return true
			end
			pad:buildConfiguration(into)
			assert.equal(click, nil)
			local asked = owning()
			pad:buildConfiguration(into)
			click()
			dialog.selected = to
			dialog:playSelected()
			assert.equal({ #asked, asked[1].type }, { 1, "launchPadDestination" } :: { any })
			assert.truthy(asked[1].build == pad and asked[1].sector == to)

			local accelerator: any = setmetatable({
				block = { powerBufferRequirement = 0, launchCandidates = Seq.with(Planets.erekir) },
				canLaunch = function(): boolean
					return true
				end,
				deselect = function() end,
				-- That is for the server to do.
				consume = function()
					error("it launched")
				end,
			}, Accelerator.AcceleratorBuild)
			accelerator:buildConfiguration(nil)
			local start = Planets.erekir.sectors:get(Planets.erekir.startSector)
			dialog:playSelected()
			assert.equal({ #asked, asked[2].type }, { 2, "accelerate" } :: { any })
			assert.truthy(asked[2].build == accelerator and asked[2].sector == start)
			assert.truthy(Vars.state.rules.sector == from)
		end)
	end,

	["a launch pad's button opens the dialog, and its destination is the sector picked there"] = function()
		opened(function(dialog, from, log)
			local to, empty = settled(Planets.serpulo.sectors:get(5)), Planets.serpulo.sectors:get(6)
			local elsewhere = settled(Planets.erekir.sectors:get(5))
			local pad: any = setmetatable({}, LaunchPad.LaunchPadBuild)
			function pad.deselect()
				table.insert(log, "deselect")
			end
			local click: any = nil
			pad:buildConfiguration({
				button = function(_: any, _icon: any, _style: any, clicked: () -> ()): any
					click = clicked
					return { size = function() end }
				end,
			})
			assert.equal(dialog:isShown(), false)
			click()
			assert.equal(dialog:isShown(), true)
			assert.equal(table.concat(log, " "), "deselect")
			assert.equal(dialog.mode.name, "select")
			assert.truthy(dialog.launchSector == from and dialog.state.planet == Planets.serpulo)

			assert.equal(dialog:canSelect(to), true, "a base of the same planet")
			assert.equal(dialog:canSelect(empty), false, "a sector without a base")
			assert.equal(dialog:canSelect(elsewhere), false, "a base of another planet")

			dialog.selected = to
			dialog:playSelected()
			assert.truthy(from.info.destination == to, "the pad's sector sends to the one picked")
			assert.equal(table.concat(log, " "), "deselect hide")
		end)
	end,

	["an accelerator opens the dialog on the planet it launches to, and launches to the sector picked there"] = function()
		opened(function(dialog, from, log)
			local ready = false
			local kind: any = { powerBufferRequirement = 7 }
			local b: any = setmetatable(
				{ block = kind, items = ItemModule.new(), progressField = 1 },
				Accelerator.AcceleratorBuild
			)
			b.power = {
				graph = {
					useBatteries = function(_: any, amount: number)
						table.insert(log, `uses {amount}`)
					end,
				},
			}
			function b.canLaunch(): boolean
				return ready
			end
			function b.deselect()
				table.insert(log, "deselect")
			end
			function b.consume()
				table.insert(log, "consume")
			end
			function b.launchDuration(): number
				return 60
			end
			Vars.renderer = {
				showLaunch = function(_: any, animator: any)
					table.insert(log, if animator == b then "launch" else "launch of another")
				end,
			}
			Time.runTask = function(delayTicks: number)
				table.insert(log, `lands in {delayTicks}`)
			end

			b:buildConfiguration(nil)
			assert.equal(table.concat(log, " "), "deselect")
			assert.equal(dialog:isShown(), false, "one that can't launch opens nothing")

			-- The game's own planets name none to launch to, so nothing is picked yet.
			ready = true
			b:buildConfiguration(nil)
			assert.equal(table.concat(log, " "), "deselect deselect")
			assert.equal(dialog:isShown(), true)
			assert.equal(dialog.mode.name, "planetLaunch")
			assert.truthy(dialog.launchSector == from and dialog.selected == nil)
			assert.truthy(dialog.state.planet == Planets.serpulo)

			-- A mod's accelerator can: its planet's first sector is picked already.
			kind.launchCandidates = Seq.with(Planets.erekir)
			table.clear(log)
			b:buildConfiguration(nil)
			local start = Planets.erekir.sectors:get(Planets.erekir.startSector)
			assert.truthy(dialog.launchSector == from and dialog.state.planet == Planets.erekir)
			assert.truthy(dialog.selected == start)

			dialog:playSelected()
			assert.equal(table.concat(log, " "), "deselect consume uses 7 launch lands in 54 hide")
			assert.equal(b.progressField, 0)
		end)
	end,
})
