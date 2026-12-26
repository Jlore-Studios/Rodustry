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

-- Nothing answers the client in these, so it leaves its game after some seconds: each is shorter than that, and says so.
local function game(test: (shown: clients.Shown, hud: any) -> ()): () -> ()
	return eased(ingame(function(shown)
		shown.frame(60)
		local hud = Core.scene.panes
		assert.equal({ hud.eased, hud.longest, hud.tells }, { true, 0.5, 0.25 } :: { any })
		test(shown, hud)
		assert.equal(Vars.state:isGame(), true)
	end))
end

tests["what changes is there within half a second"] = game(function(shown, hud)
	-- Each pane that is seen has its turn in that time, and isn't acted in each frame.
	local last: { [any]: number } = {}
	local acted, frames = 0, 0
	for frame = 1, 180 do
		shown.frame(1)
		for _, one in hud.panes do
			if one.seen and one.holder.seen then
				frames += 1
				if one.acted == hud.clock and last[one] ~= hud.clock then
					last[one] = hud.clock
					acted += 1
				end
			end
		end
		if frame > LONGEST then
			for _, one in hud.panes do
				if one.seen and one.holder.seen then
					local stood = (hud.clock - one.acted) * 60
					assert.truthy(stood <= LONGEST, `{one.element.name} stands for {stood} frames`)
				end
			end
		end
	end
	assert.truthy(acted * STANDS < frames, `{acted} times in {frames}`)
end)

tests["a number that says something else is there within a quarter of a second"] = game(function(shown, hud)
	-- One that changes now and then, and one that runs: for how long what is shown hasn't been so.
	local number, core = label("coreinfo"), pane("coreinfo")
	local value, on = 0, 0
	local since: { [number]: number } = {}
	for _, every in { 41, 29, 3, 1 } do
		for frame = 1, 90 do
			if frame % every == 0 then
				value += 1
				since[value], number.says = hud.clock, tostring(value)
			end
			shown.frame(1)
			if not core.owed then
				on = tonumber(number.text()) or 0
			end
			if on < value then
				local late = (hud.clock - since[on + 1]) * 60
				assert.truthy(late <= TELLS + 0.01, `a number that changes every {every} frames is {late} late`)
			end
		end
	end
end)

tests["what follows a press is there as soon as ever"] = game(function(shown, hud)
	for wait = 31, 43, 6 do
		shown.frame(wait)
		assert.equal(hud.eased, true)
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
		-- Every other frame, and one more if that draws the world.
		for _ = 1, BRISK // 3 - 2 do
			local clock = hud.clock
			shown.frame(3)
			assert.truthy(hud.clock > clock, "it stands after a press")
			assert.equal({ hud.eased, hud.longest, hud.tells }, { false, 0.2, 0 } :: { any })
		end
	end
end)

tests["a dialog that stands there is drawn ten times a second, and in every frame as soon as the player does something"] = game(
	function(shown, hud)
		-- In how many of so many frames the interface has its turn.
		local function turns(frames: number): number
			local count, clock = 0, hud.clock
			for _ = 1, frames do
				shown.frame(1)
				if hud.clock ~= clock then
					count, clock = count + 1, hud.clock
				end
			end
			return count
		end
		-- Nobody pressed anything for a while, as when the server opens one. It fades in as ever.
		shown.frame(BRISK + 10)
		assert.equal(hud.eased, true)
		Vars.ui.settings:show()
		assert.truthy(turns(6) >= 5, "it opens")
		shown.frame(60)
		assert.truthy(turns(60) <= 60 // 6 + 1, "it stands")
		-- A key that is held, as the editor's view asks for.
		shown.player.uis.InputBegan:fire(players.event("Keyboard", "Semicolon"), false)
		assert.equal(turns(60), 60, "a key is held")
		shown.player.uis.InputEnded:fire(players.event("Keyboard", "Semicolon"), false)
		assert.equal(turns(BRISK - 2), BRISK - 2, "right after it")
		shown.frame(20)
		assert.truthy(turns(60) <= 60 // 6 + 1, "it stands again")
		-- Something that is never done, as a planet.
		local dialog = hud:find(Vars.ui.settings)
		dialog.restless = true
		assert.equal(turns(1), 1, "what turns by itself")
		dialog.restless = false
		shown.frame(BRISK + 10)
		assert.truthy(turns(30) <= 30 // 6 + 1, "it is done")
		assert.equal(hud.eased, true)
		Vars.ui.settings:hide()
		assert.truthy(turns(6) >= 5, "it closes")
	end
)

tests["how the player's unit is, and that the core is attacked, is there as soon as the interface is"] = game(
	function(shown, hud)
		local unit = Vars.player.unit
		local status, core = pane("overlaymarker"), pane("coreinfo")
		for wait = 31, 43, 6 do
			shown.frame(wait)
			unit.health -= 1
			local since = hud.clock
			local took = until_(shown, STANDS + 1, function(): boolean
				return status.drawn > since
			end)
			assert.truthy(took <= STANDS, `its health after {wait}`)
			shown.frame(wait)
			Vars.ui.hudfrag.coreAttackTime, since = 240, hud.clock
			took = until_(shown, STANDS + 1, function(): boolean
				return core.drawn > since
			end)
			assert.truthy(took <= STANDS, `the core after {wait}`)
			Vars.ui.hudfrag.coreAttackTime = 0
		end
	end
)

tests["once nothing changes, the picture is the same as ever"] = eased(ingame(function(shown)
	local function same(when: string)
		shown.frame(90)
		local kept = pictures.of(shown.player)
		assert.truthy(#kept > 0, when)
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
		assert.equal(without, {}, when)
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
