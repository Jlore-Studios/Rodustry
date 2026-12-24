--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees who only watches (src/view/Watching.luau): the whole client (clients.luau), given what the server sent
-- their machine as the place had them watch.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local keep = require("../keep")
local players = require("./players")
local roblox: any = require("@lune/roblox")
local rounds = require("../../roblox/server/Rounds")
local Scl = require("../../src/core/arc/scene/ui/layout/Scl") :: any
local serving = require("./serving")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local Watching = require("../../src/view/Watching") :: any

type Fired = serving.Fired
type Shown = clients.Shown

-- What Ana's machine is fired at each of a few moments.
type Moments = { [string]: { { Fired } } }

-- Ana watches Bo, Cy plays too. In turn: she enters, she watches Bo, Bo moves, she goes to Cy, Cy dies, she plays again.
local function serve(how: any): (Moments, any)
	return table.unpack(serving.play(rounds, function(served: serving.Served): any
		local game, out = served.game, {} :: Moments
		local ana = served.ana.player
		local function mine(all: { Fired }): { Fired }
			local own = {}
			for _, one in all do
				if one.player == ana then
					table.insert(own, one)
				end
			end
			return own
		end
		local function run(name: string, ticks: number)
			local by = {}
			for i = 1, ticks do
				by[i] = mine(served.tick())
			end
			out[name] = by
		end
		local function come(name: string): any
			local machine = served.it.machine(name, name)
			machine.link:enter({})
			machine.link:send({ type = "connectConfirm" })
			return machine
		end
		served.ana.link:send({ type = "connectConfirm" })
		local bo, cy = come("Bo"), come("Cy")
		local others = come("Dee")
		-- She comes in as a player, and the place has her watch then.
		run("enters", 2)
		local by = how.watch
		how.watch = if by == "Bo" then bo.player.UserId else by
		assert.equal({ game:watch(ana, how) }, { true } :: any)
		assert.equal({ game:watch(others.player, { watch = cy.player.UserId }) }, { true } :: any)
		run("world", 2)
		-- The world went out with the first of them.
		served.ana.link:send({ type = "connectConfirm" })
		others.link:send({ type = "connectConfirm" })
		run("begins", 75)
		local ids = {}
		for _, player in Groups.player do
			ids[player.name] = player.id
			if player.name == "Bo" then
				player.unit:set(400, 300)
			end
		end
		run("moves", 20)
		served.ana.link:send({ type = "watch", step = 1 })
		run("steps", 20)
		for _, player in Groups.player do
			if player.name == "Cy" then
				player.unit:kill()
				player:clearUnit()
				player.deathTimer = -1e6
			end
		end
		run("dies", 20)
		served.ana.link:send({ type = "play" })
		run("plays", 2)
		served.ana.link:send({ type = "connectConfirm" })
		run("again", 20)
		local core = Team.sharded:core()
		return { out, { ids = ids, core = { x = core.x, y = core.y } } }
	end))
end

local function at(): (number, number)
	return Core.camera.position.x, Core.camera.position.y
end

local function near(x: number, y: number, what: string)
	local cx, cy = at()
	assert.truthy(math.abs(cx - x) < 12 and math.abs(cy - y) < 12, `{what}: {cx}, {cy} isn't {x}, {y}`)
end

local function sent(shown: Shown, kind: string): any
	local last = nil
	for _, intent in shown.player.sent do
		last = if intent.type == kind then intent else last
	end
	return last
end

-- In the world, as whoever watches there.
local function begin(shown: Shown, by: Moments)
	shown.load()
	shown.frame(30)
	Vars.ui.join:connect("roblox", Vars.port)
	shown.frame(5)
	for _, moment in { by.enters, by.world } do
		for _, all in moment do
			serving.fire(shown.player, all)
		end
		shown.frame(5)
		assert.equal(Vars.state:isGame(), true)
	end
	serving.show(shown.player, shown.frame, by.begins)
end

local function press(shown: Shown, name: string)
	local button = Core.scene:find(name)
	assert.truthy(button ~= nil, name)
	button:fireClick()
	shown.frame(2)
end

-- A drag of the mouse over the middle of the screen.
local function drag(shown: Shown, dx: number, dy: number)
	local player = shown.player
	local x, y = player.camera.ViewportSize.X / 2, player.camera.ViewportSize.Y / 2 - 40
	local function move(to: any)
		player.mouse = to
		player.uis.InputChanged:fire(players.event("MouseMovement"), false)
	end
	move(roblox.Vector2.new(x, y))
	shown.frame(2)
	player.uis.InputBegan:fire(players.event("MouseButton1", nil, x, y), false)
	shown.frame(2)
	for i = 1, 5 do
		move(roblox.Vector2.new(x + dx * i / 5, y + dy * i / 5))
		shown.frame(1)
	end
	player.uis.InputEnded:fire(players.event("MouseButton1", nil, x + dx, y + dy), false)
	shown.frame(2)
end

local tests = {}

tests["the camera follows whom they watch, and they fly it freely and go back"] = function()
	local by, state = serve({ watch = "Bo", canStep = true, canPlay = true })
	clients.playing(false, function(shown: Shown)
		begin(shown, by)
		assert.equal(Watching.now().follows, state.ids.Bo)
		local line = Core.scene:find("watching")
		assert.equal({ line ~= nil, Vars.player:dead(), Vars.player.team }, { true, true, Team.sharded } :: { any })
		-- Nothing to build, and nothing of theirs is taken by the game.
		local input = Vars.control.input
		assert.equal({ Vars.ui.hudfrag.blockfrag.toggler.visibleField, input:locked() }, { false, true })
		serving.show(shown.player, shown.frame, by.moves)
		shown.frame(120)
		local bo = Groups.player:getByID(state.ids.Bo)
		near(bo.unit.x, bo.unit.y, "with Bo")

		drag(shown, -80, 0)
		assert.equal(Watching.isFree(), true)
		local x = at()
		assert.truthy(x > bo.unit.x + 15, `{x}`)
		shown.frame(30)
		assert.equal((at()), x)
		-- A press, which isn't a drag.
		drag(shown, 1, 0)
		assert.equal(Watching.isFree(), false)
		shown.frame(120)
		near(bo.unit.x, bo.unit.y, "back with Bo")
		shown.player.uis.InputBegan:fire(players.event("Keyboard", "D"), false)
		shown.frame(20)
		shown.player.uis.InputEnded:fire(players.event("Keyboard", "D"), false)
		shown.frame(2)
		assert.equal(Watching.isFree(), true)
		press(shown, "watchname")
		assert.equal(Watching.isFree(), false)

		press(shown, "watchafter")
		assert.equal(sent(shown, "watch"), { type = "watch", step = 1 })
		press(shown, "watchbefore")
		assert.equal(sent(shown, "watch").step, -1)
		serving.show(shown.player, shown.frame, by.steps)
		assert.equal(Watching.now().follows, state.ids.Cy)
		serving.show(shown.player, shown.frame, by.dies)
		assert.equal(Groups.player:getByID(state.ids.Cy):dead(), true)
		shown.frame(120)
		near(state.core.x, state.core.y, "at the core")

		press(shown, "watchend")
		assert.equal(sent(shown, "play"), { type = "play" })
		for _, all in by.plays do
			serving.fire(shown.player, all)
		end
		shown.frame(5)
		serving.show(shown.player, shown.frame, by.again)
		assert.equal({ Watching.now(), Core.scene:find("watching") }, {})
		assert.equal({ Vars.player:dead(), input:locked() }, { false, false })
		shown.frame(2)
		assert.equal(Vars.ui.hudfrag.blockfrag.toggler.visibleField, true)
		-- Dee watches still, and Ana is among the players.
		assert.equal(#Watching.all(), 1)
	end)()
end

tests["everyone finds in the list of players who watches whom"] = function()
	local by, state = serve({ watch = "Bo" })
	clients.playing(false, function(shown: Shown)
		begin(shown, by)
		assert.equal(Watching.now().steps, false)
		assert.equal({ Core.scene:find("watchafter"), Core.scene:find("watchbefore") }, {})
		Vars.ui.listfrag:toggle()
		shown.frame(5)
		local texts: { string } = {}
		local function read(element: any)
			if element.getChildren ~= nil then
				for _, child in element:getChildren() do
					read(child)
				end
			elseif element.getText ~= nil then
				table.insert(texts, tostring(element:getText()))
			end
		end
		read(Vars.ui.listfrag.content)
		assert.equal(#texts, 4, table.concat(texts, " | "))
		local names = texts[1] .. texts[2]
		assert.truthy(string.find(names, "Bo", 1, true) and string.find(names, "Cy", 1, true), names)
		assert.truthy(string.find(texts[3], "Ana\n[lightgray]> ", 1, true), texts[3])
		assert.truthy(string.find(texts[3], "Bo", 1, true) and string.find(texts[4], "^Dee"), texts[4])
		-- One who may watch nobody else goes nowhere by it.
		assert.equal(Vars.control.input:spectate(Groups.player:getByID(state.ids.Cy).unit), false)
		assert.equal(sent(shown, "watch"), nil)
		Vars.ui.listfrag:toggle()

		-- The last button is the way out.
		press(shown, "watchend")
		shown.frame(30)
		assert.equal({ Vars.state:isMenu(), Watching.now() }, { true })
		assert.equal(sent(shown, "leave") ~= nil, true)
	end)()
end

tests["who sees everything looks at the core first, and a gamepad is enough"] = function()
	local by, state = serve({ everything = true, canStep = true })
	clients.playing(false, function(shown: Shown)
		local uis = shown.player.uis
		begin(shown, by)
		assert.equal(Watching.now().everything, true)
		near(state.core.x, state.core.y, "at the core")
		local Enum = roblox.Enum
		local function pad(event: string, key: string, x: number?, y: number?)
			uis[event]:fire({
				UserInputType = Enum.UserInputType.Gamepad1,
				KeyCode = Enum.KeyCode[key],
				Position = roblox.Vector3.new(x or 0, y or 0, 0),
			}, false)
			shown.frame(1)
		end
		pad("InputChanged", "Thumbstick1", 1, 0)
		shown.frame(20)
		local x, y = at()
		assert.truthy(x > state.core.x + 50 and math.abs(y - state.core.y) < 12, `{x}, {y}`)
		-- One that nobody holds is a little off.
		pad("InputChanged", "Thumbstick1", 0.1, 0.05)
		x = at()
		shown.frame(10)
		assert.equal((at()), x)
		pad("InputBegan", "ButtonR1")
		assert.equal(sent(shown, "watch"), { type = "watch", step = 1 })
		pad("InputBegan", "DPadLeft")
		assert.equal(sent(shown, "watch").step, -1)
		-- The game's pointer isn't there, nor its other buttons, but for the menu's: in that the gamepad is the pointer's.
		local pointer = shown.player.parent:FindFirstChild("RodustryPointer")
		assert.equal({ pointer.Enabled, Core.scene:hasDialog() }, { false, false })
		pad("InputBegan", "ButtonSelect")
		pad("InputEnded", "ButtonSelect")
		shown.frame(30)
		assert.equal(Vars.ui.paused:isShown(), true)
		x = at()
		local mouse, asked = Core.input:mouseX(), #shown.player.sent
		pad("InputBegan", "DPadLeft")
		pad("InputEnded", "DPadLeft")
		pad("InputChanged", "Thumbstick1", 1, 0)
		shown.frame(5)
		assert.equal({ pointer.Enabled, Core.input:mouseX() > mouse, (at()) == x }, { true, true, true })
		for i = asked + 1, #shown.player.sent do
			assert.equal(shown.player.sent[i].type ~= "watch", true)
		end
		pad("InputChanged", "Thumbstick1", 0, 0)
		pad("InputBegan", "ButtonB")
		pad("InputEnded", "ButtonB")
		shown.frame(30)
		assert.equal({ Vars.ui.paused:isShown(), pointer.Enabled }, { false, false })
		uis.PreferredInput = Enum.PreferredInput.Gamepad
		uis.preferred:fire()
		shown.frame(2)
		assert.truthy(string.find(Core.scene:find("watchend"):getText(), "Y", 1, true) ~= nil)
		pad("InputBegan", "ButtonY")
		shown.frame(30)
		assert.equal(Vars.state:isMenu(), true)
		-- Nothing of a gamepad is heard any more.
		assert.equal(#uis.GamepadDisconnected.heard, 0)
	end)()
end

tests["with fingers: a drag, a tap and two at once, and the next world"] = function()
	local by, state = serve({ watch = "Bo", canStep = true, canPlay = true })
	clients.playing(true, function(shown: Shown)
		begin(shown, by)
		local uis = shown.player.uis
		local wide, high = Core.graphics:getWidth(), Core.graphics:getHeight()
		local function finger(): (string, number, number) -> ()
			local input: any = players.event("Touch")
			return function(event: string, x: number, y: number)
				local insets = Core.graphics:getSafeInsets()
				input.Position = roblox.Vector3.new(x - insets[1], high - y - insets[3], 0)
				uis[event]:fire(input, false)
				shown.frame(2)
			end
		end
		-- The interface's own room: the line is on the screen, and its buttons are as large as others there.
		local ends = 0
		for _, name in { "watchbefore", "watchname", "watchafter", "watchend" } do
			local button = Core.scene:find(name)
			local corner = button:localToStageCoordinates(Vec2.new(0, 0))
			assert.truthy(corner.x >= ends - 1 and corner.y >= 0, name)
			ends = corner.x + button:getWidth()
			assert.truthy(ends <= Core.scene:getWidth(), name)
			assert.truthy(button:getWidth() >= Scl.scl(48) and button:getHeight() >= Scl.scl(48), name)
		end
		assert.equal(Vars.control.input.uiGroup.visibleField, false)
		local locks = Vars.control.input.inputLocks.size
		shown.frame(120)

		local one, two = finger(), finger()
		local x, y = at()
		one("InputBegan", wide / 2, high / 2)
		for i = 1, 4 do
			one("InputChanged", wide / 2, high / 2 + i * 20)
		end
		one("InputEnded", wide / 2, high / 2 + 80)
		local fx, fy = at()
		assert.equal(Watching.isFree(), true)
		assert.truthy(fy < y - 5 and math.abs(fx - x) < 1, `{fx}, {fy} from {x}, {y}`)
		-- Two fingers are the zoom's, and end in no press.
		one("InputBegan", wide / 2 - 60, high / 2)
		two("InputBegan", wide / 2 + 60, high / 2)
		one("InputChanged", wide / 2 - 90, high / 2)
		two("InputEnded", wide / 2 + 60, high / 2)
		one("InputEnded", wide / 2 - 90, high / 2)
		assert.equal(Watching.isFree(), true)
		one("InputBegan", wide / 2, high / 2)
		one("InputEnded", wide / 2, high / 2)
		assert.equal(Watching.isFree(), false)

		-- A finger is over nothing until it is there, and the last one was somewhere else. So what counts is where this one came
		-- down: after a button the world, and after the world something of the interface.
		local menu = Core.scene:find("menu")
		local function middle(element: any): (number, number)
			local corner = element:localToStageCoordinates(Vec2.new(0, 0))
			return corner.x + element:getWidth() / 2, corner.y + element:getHeight() / 2
		end
		local bx, by_ = middle(Core.scene:find("watchname"))
		one("InputBegan", bx, by_)
		one("InputEnded", bx, by_)
		shown.frame(30)
		one("InputBegan", wide / 2, high / 2)
		for i = 1, 4 do
			one("InputChanged", wide / 2, high / 2 + i * 20)
		end
		one("InputEnded", wide / 2, high / 2 + 80)
		assert.equal(Watching.isFree(), true, "a drag after a button")
		shown.frame(30)
		local mx, my = middle(menu)
		assert.equal(Core.scene:hasMouse(mx, my), true)
		one("InputBegan", mx, my)
		one("InputEnded", mx, my)
		assert.equal(Watching.isFree(), true, "a press on the interface is none on the world")

		-- The next world: they watch it as this one, once its server says so.
		for _, all in by.world do
			serving.fire(shown.player, all)
		end
		shown.frame(5)
		assert.equal({ Watching.now(), Core.scene:find("watching") }, {})
		assert.equal(Vars.control.input:locked(), false)
		serving.show(shown.player, shown.frame, by.begins)
		assert.equal(Watching.now().follows, state.ids.Bo)
		local lines = 0
		for _, child in Vars.ui.hudGroup:getChildren() do
			lines += if child.name == "watching" then 1 else 0
		end
		assert.equal({ lines, Vars.control.input.inputLocks.size }, { 1, locks })
	end)()
end

return keep({ Core, Vars, FileSystem }, tests)
