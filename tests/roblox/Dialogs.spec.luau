--!strict
-- Rodustry: original file (GPL-3.0).
-- What isn't done while a dialog is open: the world behind it is drawn less often (roblox/client/Behind), and the database acts and
-- draws the icons in view alone, and makes them as it fades in.
local assert = require("../assert")
local BaseDialog = require("../../src/core/ui/dialogs/BaseDialog") :: any
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FarUnits = require("../../src/view/FarUnits") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Fx = require("../../src/core/content/Fx") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Group = require("../../src/core/arc/scene/Group") :: any
local Image = require("../../src/core/arc/scene/ui/Image") :: any
local ingame = require("./ingame")
local keep = require("../keep")
local Obj = require("../../src/core/java/Obj")
local pictures = require("./pictures")
local players = require("./players")
local Renderer = require("../../src/core/core/Renderer") :: any
local ScrollPane = require("../../src/core/arc/scene/ui/ScrollPane") :: any
local Styles = require("../../src/core/ui/Styles") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

local function each(element: any, run: (any) -> ())
	run(element)
	if Obj.instanceOf(element, Group) then
		for _, child in element:getChildren() do
			each(child, run)
		end
	end
end

return keep({ Core, FarUnits, FileSystem, Renderer, Time, UI, Vars }, {
	["the world is drawn twice a second behind a dialog, and as often as ever without one"] = ingame(
		function(shown: clients.Shown)
			local drawn, ticks = 0, 0
			local draw = Renderer.draw
			Renderer.draw = function(self: any)
				drawn += 1
				ticks += Time.delta
				draw(self)
			end
			-- In so many frames.
			local function draws(frames: number): number
				drawn = 0
				shown.frame(frames)
				return drawn
			end
			shown.frame(60)
			assert.equal(draws(64), 32)
			for _, name in { "paused", "settings", "database" } do
				Vars.ui[name]:show()
				-- It fades in.
				shown.frame(30)
				ticks = 0
				assert.equal(draws(60), 2, name)
				-- What fades by the time has all of it.
				assert.near(ticks, 60, 1e-6)
				-- A press is the dialog's.
				shown.frame(3)
				shown.player.uis.InputBegan:fire(players.event("Keyboard", "Semicolon"), false)
				assert.truthy(draws(8) <= 1, name)
				shown.player.uis.InputEnded:fire(players.event("Keyboard", "Semicolon"), false)
				shown.frame(4)
				Vars.ui[name]:hide()
				-- Nothing of the world waits once it goes.
				assert.equal(draws(1), 1, `{name} goes`)
				shown.frame(30)
				assert.equal(draws(64), 32, `after {name}`)
			end
			-- What waits for the world to be drawn, as a unit's legs, waits for one frame at most.
			Vars.ui.paused:show()
			shown.frame(30)
			local update, waited, waits = FarUnits.update, 0, {}
			FarUnits.update = function(near: boolean)
				waited = if near then waited + 1 else 0
				table.insert(waits, waited)
				update(near)
			end
			shown.frame(64)
			FarUnits.update = update
			assert.equal(#waits, 64)
			assert.equal(math.max(table.unpack(waits)), 1)
			Vars.ui.paused:hide()
			shown.frame(30)
			-- Nothing of the world is seen through this one.
			local dark = BaseDialog.new("dark", Styles.fullDialog)
			dark:show()
			shown.frame(30)
			assert.equal(draws(60), 2)
			dark:hide()
			shown.frame(30)
			assert.equal(draws(64), 32)
		end
	),

	["what is in the world stands still behind a dialog, without effects, and is back as it goes"] = ingame(
		function(shown: clients.Shown)
			local moved = 0
			local bulk = shown.player.world.workspace.BulkMoveTo
			shown.player.world.workspace.BulkMoveTo = function(...: any)
				moved += 1
				bulk(...)
			end
			local position = Core.camera.position
			local effects = 0
			local render = Fx.coreBurn.render
			Fx.coreBurn.render = function(...: any): any
				effects += 1
				return render(...)
			end
			local looks = 0
			local rig = shown.player.world.load("roblox/client/render/CameraRig")
			local look = rig.look
			rig.look = function(...: any)
				looks += 1
				look(...)
			end
			local function goes()
				moved, effects, looks = 0, 0, 0
				Fx.coreBurn:at(position.x, position.y)
				-- The camera goes on, as with a unit that drifts.
				for _ = 1, 28 do
					position.x += 3
					shown.frame(1)
				end
			end
			goes()
			assert.truthy(moved > 0 and effects > 0 and looks == 28, `{moved} {effects} {looks}`)
			Vars.ui.paused:show()
			shown.frame(10)
			goes()
			-- One picture may be due meanwhile.
			assert.equal(effects, 0)
			assert.truthy(moved <= 1 and looks <= 1, `{moved} {looks}`)
			-- Another picture a while later, and it stands again.
			goes()
			assert.equal(effects, 0)
			assert.truthy(moved <= 1 and looks <= 1, `{moved} {looks}`)
			Fx.coreBurn:at(position.x, position.y)
			Vars.ui.paused:hide()
			effects, looks = 0, 0
			shown.frame(1)
			assert.truthy(effects > 0 and looks == 1, `{effects} {looks}`)
			Fx.coreBurn.render, rig.look = render, look
		end
	),

	["a world that is paused and one's own isn't drawn again behind a dialog"] = ingame(function(shown: clients.Shown)
		local drawn = 0
		local draw = Renderer.draw
		Renderer.draw = function(self: any)
			drawn += 1
			draw(self)
		end
		Vars.ui.paused:show()
		shown.frame(30)
		local is, size = Vars.state.isPaused, Groups.player.size
		Vars.state.isPaused = function(): boolean
			return true
		end
		shown.frame(40)
		drawn = 0
		shown.frame(120)
		assert.equal(drawn, 0)
		-- Somebody else may do something in it.
		Groups.player.size = function(): number
			return 2
		end
		shown.frame(120)
		assert.equal(drawn, 4)
		Vars.state.isPaused, Groups.player.size = is, size
		Vars.ui.paused:hide()
		drawn = 0
		shown.frame(1)
		assert.equal(drawn, 1)
	end),

	["the database shows the same with all of its icons acted and drawn"] = ingame(function(shown: clients.Shown)
		local database = Vars.ui.database
		database:show()
		shown.frame(30)
		local pane: any = nil
		each(database, function(element)
			if Obj.instanceOf(element, ScrollPane) then
				pane = element
			end
		end)
		assert.truthy(pane:getMaxY() > 500, tostring(pane:getMaxY()))
		local places = { 0, 37, 300, 301, pane:getMaxY() }
		local function shows(): { { string } }
			local out = {}
			for i, y in places do
				pane:setScrollYForce(y)
				shown.frame(3)
				out[i] = pictures.of(shown.player)
				assert.truthy(#out[i] > 60, `at {y}: {#out[i]}`)
			end
			return out
		end
		local acted = 0
		each(database, function(element)
			if element.updateField ~= nil then
				local update = element.updateField
				element:update(function()
					acted += 1
					update()
				end)
			end
		end)
		local kept = shows()
		local some = acted
		local lists = 0
		each(database, function(element)
			if rawget(element, "draw") ~= nil and rawget(element, "act") ~= nil then
				lists += 1
				rawset(element, "draw", nil)
				rawset(element, "act", nil)
				element.cullingArea = nil
			end
		end)
		assert.truthy(lists >= 5, tostring(lists))
		acted = 0
		local whole = shows()
		for i, y in places do
			assert.equal(pictures.differs(kept[i], whole[i]), {}, `at {y}`)
		end
		assert.truthy(some < acted / 2, `{some} of {acted}`)
	end),

	["the database fills as it fades in, and nothing in it moves"] = ingame(function(shown: clients.Shown)
		local database = Vars.ui.database
		-- Where each element is, by its way from the top, and how many icons there are.
		local function places(): ({ [string]: string }, number)
			local out, icons = {}, 0
			local function walk(element: any, way: string)
				out[way] = `{element.x} {element.y} {element.width} {element.height}`
				if element.updateField ~= nil and Obj.instanceOf(element, Image) then
					icons += 1
				end
				if Obj.instanceOf(element, Group) then
					for i, child in element:getChildren() do
						walk(child, `{way}/{i}`)
					end
				end
			end
			walk(database.all, "")
			return out, icons
		end
		database:show()
		shown.frame(1)
		local first, few = places()
		shown.frame(5)
		assert.truthy(database.color.a < 1)
		local _, most = places()
		shown.frame(24)
		assert.equal(database.color.a, 1)
		local slowly, all = places()
		assert.truthy(few > 0 and few < all / 3, `{few} of {all}`)
		assert.equal(most, all)
		for way, at in first do
			assert.equal(at, slowly[way], way)
		end
		local picture = pictures.of(shown.player)

		-- As when they are made at once.
		database:rebuild()
		shown.frame(10)
		assert.equal((places()), slowly)
		assert.equal(pictures.differs(pictures.of(shown.player), picture), {})

		-- What is rebuilt in the meantime has none of the icons that were to come.
		local function search(text: string)
			database.search:setText(text)
			database:rebuild()
		end
		search("duo")
		shown.frame(10)
		local found = places()
		search("")
		database:hide()
		shown.frame(30)
		database:show()
		shown.frame(1)
		search("duo")
		shown.frame(30)
		assert.equal((places()), found)
		search("")

		-- One that was scrolled has all of them at once, where it was.
		database.paneField:setScrollYForce(300)
		database:hide()
		shown.frame(30)
		database:show()
		shown.frame(1)
		local _, icons = places()
		assert.equal(icons, all)
		assert.equal(database.paneField:getScrollY(), 300)
	end),
})
