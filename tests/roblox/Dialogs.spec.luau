--!strict
-- Rodustry: original file (GPL-3.0).
-- What isn't done while a dialog is open: the world behind it is drawn less often (roblox/client/Behind), and the database acts and
-- draws the icons in view alone, and makes them as it fades in.
local Actions = require("../../src/core/arc/scene/actions/Actions") :: any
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
local guis = require("./guis") :: any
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
			-- The loading screen goes 21 frames sooner than upstream's (Answers), and with that all that the world does by the time.
			shown.frame(60 - 21)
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
				-- Every 300 frames the floor is looked through again, for which the world is drawn in four in a row. The first time is in these.
				shown.frame(36)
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
			-- Nothing of the world is seen through this one, so there is no picture of it.
			local dark = BaseDialog.new("dark", Styles.fullDialog)
			dark:show()
			shown.frame(30)
			assert.equal(draws(60), 0)
			dark:hide()
			assert.equal(draws(1), 1, "dark goes")
			-- The floor isn't looked through again in what follows.
			shown.frame(110 + 21)
			assert.equal(draws(64), 32)
		end
	),

	["a dialog that goes has the frames in which it fades, but for the first"] = ingame(function(shown: clients.Shown)
		local drawn = 0
		local draw = Renderer.draw
		Renderer.draw = function(self: any)
			drawn += 1
			draw(self)
		end
		local function draws(frames: number): number
			drawn = 0
			shown.frame(frames)
			return drawn
		end
		local dark = BaseDialog.new("dark", Styles.fullDialog)
		for _, dialog in { Vars.ui.settings, dark } do
			dialog:show()
			shown.frame(40)
			dialog:hide()
			-- Each picture of a busy world is a heavy frame, and so is one of the planets' map.
			assert.equal(draws(1), 1, "the world is back in the first")
			local fades, came = 0, 0
			while dialog:isShown() or dialog.parent ~= nil do
				came += draws(1)
				fades += 1
			end
			assert.truthy(fades >= 4 and fades <= 12, `{fades} frames`)
			assert.equal(came, 0, "and is drawn again when it is gone")
			assert.truthy(draws(3) >= 1, "which is at once")
			-- A press is the world's again.
			dialog:show()
			shown.frame(40)
			dialog:hide()
			shown.frame(2)
			shown.player.uis.InputBegan:fire(players.event("Keyboard", "Semicolon"), false)
			assert.truthy(draws(2) >= 1, "a press")
			shown.player.uis.InputEnded:fire(players.event("Keyboard", "Semicolon"), false)
			shown.frame(40)
		end
	end),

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

	["under a dialog of full black no sprite is in the camera's view, the game goes on, and all is back in one frame"] = ingame(
		function(shown: clients.Shown)
			local world = shown.player.world
			local camera = shown.player.camera
			local seen: { any } = {}
			local WorldView = world.load("roblox/client/render/WorldView")
			local show = WorldView.show
			local pictures_ = 0
			WorldView.show = function(self: any, ...: any): any
				pictures_ += 1
				seen[1] = self
				return show(self, ...)
			end
			shown.frame(4)
			local backend = seen[1].backend
			-- How many parts the camera has in its view, which looks straight down.
			local function inView(): number
				local count = 0
				local at = camera.CFrame.Position
				local tall = math.tan(math.rad(camera.FieldOfView) / 2)
				local wide = tall * camera.ViewportSize.X / camera.ViewportSize.Y
				for _, part in backend.folder:GetChildren() do
					local x, y, z = part.CFrame.X, part.CFrame.Y, part.CFrame.Z
					local down = at.Y - y
					if down > 0 and math.abs(x - at.X) <= wide * down and math.abs(z - at.Z) <= tall * down then
						count += 1
					end
				end
				return count
			end
			-- What waits to be another sprite isn't.
			local all, stands = #backend.folder:GetChildren(), inView()
			assert.truthy(stands > 0 and all - stands >= 50, `{stands} of {all}`)

			local dark, over = BaseDialog.new("dark", Styles.fullDialog), BaseDialog.new("over")
			local before = camera.CFrame
			dark:show()
			shown.frame(30)
			assert.equal({ inView(), backend.seen } :: any, { 0, false } :: any)
			-- Another one lies over it, and the game goes on, with a picture's turn twice a second for what waits for one.
			over:show()
			local tick, clock, sounds = Vars.state.tick, Time.time, 0
			local update = Vars.control.sound.update
			Vars.control.sound.update = function(self: any)
				sounds += 1
				update(self)
			end
			pictures_ = 0
			local near, turns = FarUnits.update, 0
			FarUnits.update = function(draws: boolean, rests: boolean?, drawsNext: boolean?)
				turns += if drawsNext then 1 else 0
				near(draws, rests, drawsNext)
			end
			shown.frame(60)
			assert.equal({ pictures_, inView(), sounds, turns }, { 0, 0, 60, 2 })
			assert.near(Vars.state.tick - tick, 60, 0.1)
			assert.near(Time.time - clock, 60, 0.1)
			over:hide()
			shown.frame(20)
			assert.equal({ pictures_, inView() }, { 0, 0 })
			dark:hide()
			shown.frame(1)
			assert.equal({ pictures_, backend.seen } :: any, { 1, true } :: any)
			assert.truthy(inView() >= stands * 0.9, `{inView()} of {stands}`)
			assert.near(camera.CFrame.Position.Y, before.Position.Y, 1e-3)
			-- The black under all is under all again.
			assert.truthy(before.Position.Y > 0)
			Vars.control.sound.update, FarUnits.update, WorldView.show = update, near, show
		end
	),

	["what lies behind a dialog waits, and a dialog behind another one isn't seen"] = ingame(
		function(shown: clients.Shown)
			local hud = Core.scene.panes
			local function pane(element: any): any
				return hud:find(element)
			end
			local minimap = Core.scene.root:find("minimap")
			local acts = 0
			local act = minimap.act
			minimap.act = function(self: any, delta: number)
				acts += 1
				act(self, delta)
			end
			-- What moves there all the time.
			minimap:addAction(Actions.forever(Actions.rotateBy(360, 1)))
			shown.frame(30)
			assert.truthy(acts >= 28, tostring(acts))
			local before = pictures.of(shown.player)
			Vars.ui.paused:show()
			shown.frame(30)
			acts = 0
			shown.frame(60)
			assert.truthy(acts >= 1 and acts <= 3, `{acts} in a second`)

			local paused, settings = Vars.ui.paused, Vars.ui.settings
			local alone = pictures.of(shown.player)
			-- How often its title is on the screen. The button in the corner has the same name.
			local function titles(): number
				local count = 0
				for _, object in clients.interface(shown.player) do
					if object.ClassName == "TextLabel" and object.Text == "Menu" and object.Position.X.Offset > 200 then
						count += 1
					end
				end
				return count
			end
			assert.equal(titles(), 1)
			settings:show()
			shown.frame(4)
			local own = pane(paused).view
			assert.equal(own.backend.seen, true, "while the other fades in")
			shown.frame(30)
			assert.equal(own.backend.seen, false)
			assert.equal(pane(settings).view.backend.seen, true)
			-- Only its black is there.
			assert.equal(titles(), 0)
			settings:hide()
			shown.frame(1)
			assert.equal(pane(paused).view, own)
			assert.equal(own.backend.seen, true, "as the other goes")
			shown.frame(30)
			assert.equal(pictures.differs(pictures.of(shown.player), alone), {})
			paused:hide()
			acts = 0
			shown.frame(1)
			assert.equal(acts, 1)
			minimap:clearActions()
			minimap.act = act
			minimap.rotation = 0
			assert.truthy(#before > 0)
		end
	),

	["a loading screen under a notice goes in the half second that it takes without one"] = ingame(
		function(shown: clients.Shown)
			local ui = Vars.ui
			-- As long as upstream's. This host's is shorter (Answers).
			ui.loadfrag.fades = 0.5
			-- How many frames it takes to be gone.
			local function goes(notice: boolean): number
				ui.loadfrag:show()
				shown.frame(10)
				assert.equal(ui.loadfrag:shown(), true)
				if notice then
					ui:showInfo("It didn't come")
					shown.frame(20)
				end
				ui.loadfrag:hide()
				if notice then
					Core.scene:getDialog():toFront()
				end
				local frames = 0
				while ui.loadfrag:shown() and frames < 200 do
					shown.frame(1)
					frames += 1
				end
				return frames
			end
			local alone = goes(false)
			assert.truthy(alone >= 28 and alone <= 34, tostring(alone))
			assert.near(goes(true), alone, 2)
			-- And nothing of it is left on the screen.
			local loading = 0
			shown.frame(2)
			for _, object in clients.interface(shown.player) do
				loading += if object.ClassName == "TextLabel" and object.Text == "Loading..." then 1 else 0
			end
			assert.equal(loading, 0)
			Core.scene:getDialog():hide()
			shown.frame(30)
		end
	),

	["a dialog fades in though the frame that made it was long"] = ingame(function(shown: clients.Shown)
		local paused = Vars.ui.paused
		paused:show()
		-- It has its action from here on.
		shown.frame(1)
		local seen = {}
		for i = 1, 4 do
			shown.frame(1, 1 / 5)
			seen[i] = paused.color.a
		end
		assert.truthy(seen[1] > 0 and seen[1] < 0.6, `{seen[1]}`)
		assert.truthy(seen[2] > seen[1] and seen[2] < 1, `{seen[2]}`)
		assert.equal(seen[4], 1)
		paused:hide()
		shown.frame(1, 1 / 5)
		assert.truthy(paused.color.a > 0.4, `{paused.color.a}`)
		shown.frame(4, 1 / 5)
		assert.equal(paused:isShown(), false)
	end),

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

	["the tree of the research moves as one, and looks as if each of its nodes had moved"] = ingame(
		function(shown: clients.Shown)
			local Panes = require("../../src/view/Panes") :: any
			local width, height = Core.graphics:getWidth(), Core.graphics:getHeight()
			-- What is seen, with where that is on the whole, and what lies in the frame that moves, by itself.
			local function look(): ({ string }, { string }, any)
				local lines, within, moves = {}, {}, nil :: any
				-- The small map's units have a frame of their own too.
				local pane = Core.scene.panes:find(Vars.ui.research)
				local own = if pane ~= nil and pane.view ~= nil then pane.view.backend.gui else nil
				local function gather(parent: any, x: number, y: number, depth: number, moved: boolean)
					for _, object in parent:GetChildren() do
						if not object.Visible then
							continue
						end
						local at = object.Position
						if object.Name == "Layer" then
							local moving = depth > 0 and parent.gui == own
							moves = if moving then object else moves
							gather(object, x + at.X.Offset, y + at.Y.Offset, depth + 1, moving)
							continue
						end
						local left, top, size = x + at.X.Offset, height + y + at.Y.Offset, object.Size
						-- Lune has no value for a property that wasn't set.
						local _, text = pcall(function(): any
							return if object.ClassName == "TextLabel" then object.Text else object.Image
						end)
						text = if type(text) == "string" then text else ""
						if moved then
							table.insert(within, `{object.Position} {size} {text}`)
						end
						if
							left < width
							and top < height
							and left + size.X.Offset > 0
							and top + size.Y.Offset > 0
							and at.Y.Scale == 1
						then
							table.insert(lines, `{object.ClassName} {left} {top} {size} {text}`)
						end
					end
				end
				gather(guis.of(shown.player.parent), 0, 0, 0, false)
				table.sort(lines)
				return lines, within, moves
			end
			local dialog = Vars.ui.research
			local view = dialog.view
			local root = dialog.root.node
			root:each(function(node: any)
				node.content:unlock()
			end)
			dialog:show()
			-- What tells of the unlocked is gone by then. What the chat says of the mode would go between two of the looks.
			shown.frame(400)
			Vars.ui.chatfrag:clearMessages()
			-- What is behind the dialog is drawn twice a second.
			shown.frame(40)
			-- The same twice: as one, and each node by itself.
			local function both(name: string)
				shown.frame(4)
				local one, within = look()
				assert.truthy(#within > 20, `{name}: {#within} of the tree`)
				Panes.SLIDES = false
				Core.scene.panes:forget()
				shown.frame(4)
				local apart, none = look()
				Panes.SLIDES = true
				Core.scene.panes:forget()
				shown.frame(4)
				assert.equal(#none, 0)
				assert.equal(pictures.differs(one, apart), {}, name)
			end
			both("at first")
			local _, before, moves = look()
			local x = moves.Position.X.Offset
			view.panX += 40
			view.panY += 24
			shown.frame(4)
			-- More of it is there from the first time on.
			_, before, moves = look()
			assert.equal(moves.Position.X.Offset, x + 40)
			for _ = 1, 10 do
				view.panX += 6
				view.panY -= 4
				shown.frame(1)
			end
			shown.frame(3)
			local _, after, moved = look()
			assert.equal(moved.Position.X.Offset, x + 100)
			assert.equal(after, before)
			both("a little way")
			view.panX -= 700
			view.panY += 300
			both("far")
			view:setScale(0.5)
			both("small")
			view.panX += 200
			both("small and moved")
			-- However small it is, only the frame moves, and there is no more in it than twice what is seen of it.
			for _, scale in { 1, 0.7, 0.45 } do
				view.panX, view.panY = 0, 0
				view:setScale(scale)
				both(`at {scale}`)
				view.panX += 1
				shown.frame(4)
				local _, stood, at = look()
				local from = at.Position.X.Offset
				for _ = 1, 10 do
					view.panX += 6 / scale
					shown.frame(1)
				end
				shown.frame(3)
				local seen, dragged, now = look()
				assert.near(now.Position.X.Offset - from, 60, 1)
				assert.equal(dragged, stood, `at {scale}`)
				assert.truthy(#dragged < 2 * #seen, `at {scale}: {#dragged} for {#seen}`)
			end
			view:setScale(1)
			for _, button in view.children do
				view.hoverNode = if button.userObject == root then button else view.hoverNode
			end
			view:rebuild()
			view.panX, view.panY = 0, -100
			both("with details")
			-- What lies over the tree in the dialog lies over the frame.
			_, _, moves = look()
			local over = 0
			for _, object in moves.Parent:GetChildren() do
				if object.ClassName == "TextLabel" and object.Visible then
					over += utf8.len(object.Text) or 0
					assert.truthy(object.ZIndex > moves.ZIndex)
				end
			end
			assert.truthy(over > 10, "the letters of the buttons' texts")
			dialog:hide()
			shown.frame(30)
			-- Its layer may be another dialog's now.
			Vars.ui.settings:show()
			shown.frame(30)
			local _, left = look()
			assert.equal(#left, 0)
		end
	),

	["the database shows the same with all of its icons acted and drawn"] = ingame(function(shown: clients.Shown)
		local database = Vars.ui.database
		database:show()
		-- It stands still in two frames of three from when it is whole, and what is counted below begins with one of those.
		shown.frame(29)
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
		shown.frame(4)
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
