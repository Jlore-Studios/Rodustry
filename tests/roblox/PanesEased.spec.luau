--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface of a client that has much to do (roblox/client/Ease), at its last step: how late what it shows may be, what may not be late at
-- all, and that nothing is off once it rests. That the steps come and go with the load is Ease.spec's, and what a crowd's dots on the small map
-- may be off ScreenSpecks.spec's.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Label = require("../../src/core/arc/scene/ui/Label") :: any
local ingame = require("./ingame")
local keep = require("../keep")
local Panes = require("../../src/view/Panes") :: any
local pictures = require("./pictures")
local players = require("./players")
local PanesBeyond = require("./PanesBeyond.spec") :: { [string]: () -> () }
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

-- In frames of a 60th of a second: how long the interface stands, a number that says something else, and what changes once in a while. One pass more than Screen has,
-- since a pane whose turn has come waits for the interface's.
local STANDS, TELLS, LONGEST = 7, 15 + 7, 30 + 7
-- How long after the player did something all is as soon as ever.
local BRISK = 30

-- Runs a test whose clients all are at the last step.
local function eased(test: () -> ()): () -> ()
	return function()
		local entry = clients.entry
		clients.entry = function(player: players.Player): (any, { [string]: boolean })
			local rendered, hidden = entry(player)
			local Ease = player.world.load("roblox/client/Ease")
			assert.equal({ Ease.MOST, Ease.LEAST }, { 2, 0 })
			Ease.LEAST = Ease.MOST
			return rendered, hidden
		end
		local ok, thrown = pcall(test)
		clients.entry = entry
		if not ok then
			error(thrown, 0)
		end
	end
end

-- A label in the pane of the HUD that has a name, which says what `says` has.
local function label(name: string): { says: string, text: () -> string }
	local made: any = Label.new("")
	local self = { says = "0" } :: any
	made:setTextProv(function(): string
		return self.says
	end)
	function self.text(): string
		return made.text
	end
	local found: any = Core.scene.root:find(name)
	assert.truthy(found ~= nil, name)
	found:addChild(made)
	return self
end

local function pane(name: string): any
	for _, one in Core.scene.panes.panes do
		if one.element.name == name then
			return one
		end
	end
	error(`no pane {name}`)
end

-- How many frames go by until something is so, and no more than `most`.
local function until_(shown: clients.Shown, most: number, is: () -> boolean): number
	for frames = 1, most do
		shown.frame(1)
		if is() then
			return frames
		end
	end
	return math.huge
end

local tests: { [string]: () -> () } = {}

-- What an element does besides its picture is no later than on a client with time. Only a text that says something else once in a while may be,
-- by TELLS.
local STEPS = "what moves in steps has each of them in its frame"
assert.truthy(PanesBeyond[STEPS] ~= nil)
for name, test in PanesBeyond do
	if name ~= STEPS then
		tests[`{name}, with much to do`] = eased(test)
	end
end

tests["what changes is there within half a second, a number within a quarter, and what follows a press as soon as ever"] =
	eased(ingame(function(shown)
		shown.frame(120)
		local hud = Core.scene.panes
		assert.equal({ hud.eased, hud.longest, hud.tells }, { true, 0.5, 0.25 } :: { any })

		-- Each pane that is seen has its turn in that time, and isn't acted in each frame.
		local last: { [any]: number } = {}
		for frame = 1, 240 do
			shown.frame(1)
			for _, one in hud.panes do
				if one.seen and one.holder.seen then
					if one.acted == hud.clock then
						last[one] = frame
					end
					assert.truthy(frame - (last[one] or 0) <= LONGEST, `{one.element.name} stands for too long`)
				end
			end
		end

		-- A number that changes now and then, and one that runs: for how long what is shown hasn't been so.
		local number, core = label("coreinfo"), pane("coreinfo")
		shown.frame(60)
		local value, on = 0, 0
		local since: { [number]: number } = {}
		for _, every in { 41, 47, 53, 3, 1 } do
			for frame = 1, 240 do
				if frame % every == 0 then
					value += 1
					since[value], number.says = hud.clock, tostring(value)
				end
				shown.frame(1)
				if not core.owed then
					on = tonumber(number.text()) :: number
				end
				if on < value then
					local late = (hud.clock - since[on + 1]) * 60
					assert.truthy(late <= TELLS + 0.01, `a number that changes every {every} frames is {late} late`)
				end
			end
		end

		-- A press, however long the interface stood: all panes are acted in its frame, as without this. And what comes of it meanwhile is as soon.
		for wait = 31, 43, 3 do
			shown.frame(wait)
			shown.player.uis.InputBegan:fire(players.event("Keyboard", "Semicolon"), false)
			shown.frame(1)
			assert.equal(hud.eased, false)
			for _, one in hud.panes do
				if one.seen and one.holder.seen then
					assert.equal(one.acted, hud.clock, `{one.element.name} after {wait}`)
				end
			end
			shown.player.uis.InputEnded:fire(players.event("Keyboard", "Semicolon"), false)
			shown.frame(1)
			for _ = 1, BRISK // 2 - 3 do
				local clock = hud.clock
				shown.frame(2)
				assert.truthy(hud.clock > clock, "it stands after a press")
				assert.equal({ hud.eased, hud.longest, hud.tells }, { false, 0.2, 0 } :: { any })
			end
		end
	end))

tests["how the player's unit is, and that the core is attacked, is there as soon as the interface is"] =
	eased(ingame(function(shown)
		shown.frame(120)
		local hud, unit = Core.scene.panes, Vars.player.unit
		local status, core = pane("overlaymarker"), pane("coreinfo")
		for wait = 31, 43, 3 do
			shown.frame(wait)
			unit.health -= 1
			local since = hud.clock
			assert.truthy(until_(shown, STANDS, function(): boolean
				return status.drawn > since
			end) <= STANDS, `its health after {wait}`)
			shown.frame(wait)
			Vars.ui.hudfrag.coreAttackTime = 240
			since = hud.clock
			assert.truthy(until_(shown, STANDS, function(): boolean
				return core.drawn > since
			end) <= STANDS, `the core after {wait}`)
			Vars.ui.hudfrag.coreAttackTime = 0
		end
	end))

tests["once nothing changes, the picture is the same as ever"] = eased(ingame(function(shown)
	local function same(label: string)
		shown.frame(90)
		local kept = pictures.of(shown.player)
		assert.truthy(#kept > 0, label)
		Panes.KEEPS = false
		local without: { string } = {}
		for _ = 1, 15 do
			shown.frame(3)
			without = pictures.differs(kept, pictures.of(shown.player))
			if #without == 0 then
				break
			end
		end
		Panes.KEEPS = true
		assert.equal(without, {}, label)
	end
	same("the game")
	Vars.control.input.block = Vars.content:block("conveyor")
	same("a block to build")
	Vars.control.input.block = nil
	Vars.ui.hudfrag:setHudText("a warning")
	same("a text")
	Vars.ui.hudfrag:toggleHudText(false)
	Vars.ui.hudfrag:toggleMenus()
	same("no menus")
	Vars.ui.hudfrag:toggleMenus()
	same("with menus")
end))

return keep({ Core, FileSystem, Panes, Time, UI, Vars }, tests)
