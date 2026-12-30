--!strict
-- Rodustry: original file (GPL-3.0).
-- What an element does as it is acted besides its own picture: it hides what is done with, counts how long something is held, moves
-- a camera, keeps the music quiet. In panes (src/view/Panes) an element isn't acted in every frame, and none of that may be late.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local DataAssetType = require("../../src/core/mod/data/DataAssetType") :: any
local Dialog = require("../../src/core/arc/scene/ui/Dialog") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local ingame = require("./ingame")
local keep = require("../keep")
local Obj = require("../../src/core/java/Obj") :: any
local Planets = require("../../src/core/content/Planets") :: any
local players = require("./players")
local HintsFragment = require("../../src/core/ui/fragments/HintsFragment") :: any
local Team = require("../../src/core/game/Team") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

local roblox = require("@lune/roblox") :: any

-- Longer than a pane waits, so that all of them wait for as long as they may.
local LONG = 90

local function point(shown: clients.Shown, x: number, y: number)
	shown.player.mouse = roblox.Vector2.new(x, y)
	shown.player.uis.InputChanged:fire(players.event("MouseMovement"), false)
end

return keep({ Core, FileSystem, Time, UI, Vars }, {
	["what is open of a building goes with it"] = ingame(function(shown, built)
		local input = Vars.control.input
		local build = built("container", Vars.player.team)
		build.items:set(Vars.content:item("copper"), 100)
		input.inv:showFor(build)
		shown.frame(LONG)
		assert.equal(input.inv.table.visibleField, true)
		build.tile:setAir()
		shown.frame(3)
		assert.truthy(input.inv.buildField == nil, "what is in it")

		build = built("sorter", Vars.player.team)
		input.config:showConfig(build)
		shown.frame(LONG)
		assert.equal(input.config:isShown(), true)
		build.tile:setAir()
		shown.frame(3)
		assert.truthy(input.config:getSelected() == nil, "its options")
	end),

	["an item is held for as long as upstream has it"] = ingame(function(shown, built)
		local input = Vars.control.input
		local build = built("container", Vars.player.team)
		build.items:set(Vars.content:item("copper"), 100)
		input.inv:showFor(build)
		local taken: { number } = {}
		input.inv.takeItem = function(_: any, amount: number)
			table.insert(taken, amount)
		end
		-- However long the pane has waited as it is pressed.
		shown.frame(LONG)
		for wait = 13, 25, 2 do
			input.inv.holding, input.inv.holdTime = false, 0
			shown.frame(wait)
			input.inv.lastItem, input.inv.holding = Vars.content:item("copper"), true
			shown.player.uis.InputBegan:fire(players.event("Keyboard", "Semicolon"), false)
			shown.frame(1)
			shown.player.uis.InputEnded:fire(players.event("Keyboard", "Semicolon"), false)
			shown.frame(16)
			assert.equal(taken, {}, `after {wait}`)
		end
		shown.frame(6)
		assert.equal(taken, { 1 })
		shown.frame(40)
		assert.equal(taken, { 1, 1, 1 })
	end),

	["the hint of a derelict building sees the pointer pass over one"] = ingame(function(shown)
		local hints = Vars.ui.hints
		local x, y = Core.graphics:getWidth() / 2, Core.graphics:getHeight() / 2
		-- None is there to be shown now.
		hints.current = nil
		hints.hints:clear()
		hints.hints:add(HintsFragment.DefaultHint.derelict)
		point(shown, x, y)
		shown.frame(LONG)
		local input = Core.input
		Vars.world
			:tileWorld(input:mouseWorldX(), input:mouseWorldY())
			:setBlock(Vars.content:block("copper-wall"), Team.derelict, 0)
		point(shown, 5, y)
		shown.frame(LONG)
		for wait = 13, 25, 2 do
			hints.events:clear()
			shown.frame(wait)
			assert.equal(hints.events:contains("derelictmouse"), false)
			point(shown, x, y)
			shown.frame(1)
			point(shown, 5, y)
			shown.frame(1)
			assert.equal(hints.events:contains("derelictmouse"), true, `after {wait}`)
		end
	end),

	["the editor's view moves by the same in every frame, and its music waits for a sound"] = clients.playing(
		false,
		function(shown: clients.Shown)
			shown.load()
			Vars.ui.editor:show()
			shown.frame(LONG)
			local view = Vars.ui.editor:getView()
			local function steps(name: string): { number }
				local out = {}
				shown.player.uis.InputBegan:fire(players.event("Keyboard", name), false)
				local last = view.offsetx
				for i = 1, 12 do
					shown.frame(1)
					out[i] = math.round((last - view.offsetx) * view.zoomField * 100) / 100
					last = view.offsetx
				end
				shown.player.uis.InputEnded:fire(players.event("Keyboard", name), false)
				shown.frame(LONG)
				return out
			end
			assert.equal(steps("D"), table.create(12, 15))

			local assets = Vars.ui.editor.infoDialog.patches
			assets:show()
			assets:changeType(DataAssetType.sound)
			shown.frame(LONG)
			local sound = Vars.control.sound
			local told = 0
			local quiet = sound.keepSilent
			sound.keepSilent = function(self: any)
				told += 1
				quiet(self)
			end
			-- Whether each frame's music was told to wait.
			local playing = {
				countPlaying = function()
					return 1
				end,
				stop = function() end,
			}
			for _, one in assets.views do
				one.lastPlaying = playing
			end
			for i = 1, 20 do
				told = 0
				shown.frame(1)
				assert.truthy(told > 0, `frame {i}`)
			end
			assets:hide()
			shown.frame(LONG)
			told = 0
			shown.frame(10)
			assert.equal(told, 0)
		end
	),

	["the planets' camera turns in every frame"] = clients.playing(false, function(shown: clients.Shown)
		shown.load()
		local planet = Vars.ui.planet
		planet:show()
		shown.frame(LONG)
		local state = planet.state
		state.planet = Planets.serpulo
		planet.selected = state.planet.sectors:get(100)
		planet.launching = true
		local last = state.camPos:cpy()
		for i = 1, 20 do
			shown.frame(1)
			assert.truthy(state.camPos:dst(last) > 0.001, `frame {i}`)
			last:set(state.camPos)
		end
	end),

	["the planets rest while nobody turns them"] = clients.playing(false, function(shown: clients.Shown)
		shown.load()
		local planet = Vars.ui.planet
		planet:show()
		shown.frame(LONG)
		local acted = 0
		local act = planet.act
		planet.act = function(self: any, delta: number)
			acted += 1
			act(self, delta)
		end
		-- The question which campaign to play first lies over it.
		shown.frame(120)
		assert.truthy(acted >= 1 and acted <= 4, `{acted} of 120 frames under a dialog`)
		local children = Core.scene.root.children
		for i = children.size - 1, 0, -1 do
			local one = children:get(i)
			if Obj.instanceOf(one, Dialog) and one ~= planet and one.visibleField then
				one:hide()
			end
		end
		shown.frame(LONG)
		acted = 0
		shown.frame(60)
		local still = acted
		assert.truthy(still >= 10 and still <= 20, `{still} of 60 frames`)
		-- Zooming has every frame again until it is done.
		planet.zoom += 0.3
		acted = 0
		shown.frame(12)
		assert.truthy(acted >= 8, `{acted} of 12 frames`)
	end),

	["what moves in steps has each of them in its frame"] = ingame(function(shown: clients.Shown)
		local state = Vars.state
		shown.frame(60)
		-- The text that a mode or a map's processor shows, in steps of so many frames. The first finds it asleep.
		for _, long in { 8, 20, 45 } do
			local late = 0
			for step = 1, 5 do
				local text = `{long}steps{step}x`
				Vars.ui.hudfrag:setHudText(text)
				for frame = 1, long do
					shown.frame(1)
					if frame >= 2 and step > 1 and not shown.reads(text) then
						late += 1
					end
				end
			end
			assert.equal(late, 0, `steps of {long}`)
		end
		-- The clock to the next wave.
		Core.bundle:getProperties():put("wave.waiting", "Wave in {0}")
		state.rules.waves, state.rules.waveTimer, state.rules.mission = true, true, nil
		local late, seconds, last = 0, 0, -1
		local clock = 20 * 60
		for _ = 1, 200 do
			clock -= 1
			state.wavetime = clock
			shown.frame(1)
			local now = math.floor(state.wavetime / 60)
			if now ~= last then
				seconds, last = seconds + 1, now
			elseif seconds > 2 and not shown.reads(`Wavein{now}`) then
				late += 1
			end
		end
		assert.truthy(seconds >= 4, tostring(seconds))
		assert.equal(late, 0, "the wave's clock")
	end),
})
