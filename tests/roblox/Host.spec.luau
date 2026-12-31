--!strict
-- Rodustry: original file (GPL-3.0).
-- Roblox as the game's host (roblox/client/host), under Lune: its events become the game's input, what is typed reaches a
-- text field, and the application runs its listeners. Roblox's services are stand-ins.

local assert = require("../assert")
local keep = require("../keep")
local players = require("./players")
local roblox: any = require("@lune/roblox")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Element = require("../../src/core/arc/scene/Element") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Font = require("../../src/core/arc/graphics/g2d/Font") :: any
local HostFonts = require("../../src/view/HostFonts") :: any
local Keys = require("../../roblox/client/host/Keys")
local Input = require("../../src/core/arc/Input") :: any
local InputProcessor = require("../../src/core/arc/input/InputProcessor") :: any
local KeyCode = require("../../src/core/arc/input/KeyCode") :: any
local Locale = require("../../src/core/java/Locale") :: any
local Scene = require("../../src/core/arc/scene/Scene") :: any
local SystemCursor = (require("../../src/core/arc/Graphics") :: any).Cursor.SystemCursor
local TextField = require("../../src/core/arc/scene/ui/TextField") :: any
local Threads = require("../../src/core/arc/util/Threads")
local Time = require("../../src/core/arc/util/Time") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local Soloud = require("../../src/core/arc/audio/Soloud") :: any
local Vars = require("../../src/core/Vars") :: any

local Vector2 = roblox.Vector2
local event, setup = players.event, players.setup

type Player = players.Player

local function started(player: Player): any
	local world = player.world
	-- Whole frames, whatever the machine's speed: Pace.spec has those in slices.
	world.load("roblox/client/Pace").BUDGET = math.huge
	local files = world.load("roblox/client/host/HostFiles").new(nil, world.load("roblox/client/Files").new().resource)
	return world.load("roblox/client/host/HostApplication").new(player.parent, player.assets, files)
end

-- What the game's processors hear, as lines.
local function recorder(): (any, { string })
	local heard: { string } = {}
	local processor: any = setmetatable({}, InputProcessor)
	local function note(name: string)
		processor[name] = function(_self: any, ...: any): boolean
			local out = { name }
			for _, x in { ... } :: { any } do
				table.insert(out, if type(x) == "table" then x.name else tostring(x))
			end
			table.insert(heard, table.concat(out, " "))
			return false
		end
	end
	for _, name in { "keyDown", "keyUp", "keyTyped", "touchDown", "touchUp", "touchDragged", "mouseMoved", "scrolled" } do
		note(name)
	end
	return processor, heard
end

-- Runs with an application whose input's events are recorded.
local function run(player: Player, body: (app: any, heard: { string }, said: (want: { string }) -> ()) -> ())
	local app = started(player)
	app:init()
	local processor, heard = recorder()
	Core.input:addProcessor(processor)
	body(app, heard, function(want: { string })
		assert.equal(table.concat(heard, "; "), table.concat(want, "; "))
		table.clear(heard)
	end)
end

local function letters(): any
	local face = {
		metrics = function(size: number): any
			return { ascender = size, descender = 0, height = size, xHeight = size / 2, capHeight = size }
		end,
		advance = function(_code: number, size: number): number?
			return size / 2
		end,
	}
	local parameter = { size = 10, characters = "\0", borderWidth = 0, shadowOffsetY = 0, spaceX = 0, fallback = {} }
	local font = HostFonts.new("a", face, parameter)
	assert.equal(getmetatable(font), Font)
	return font
end

-- A scene with a text field in all of it, which has the keyboard.
local function fielded(text: string): any
	Core.scene = Scene.new()
	local style = TextField.TextFieldStyle.new()
	style.font, style.fontColor = letters(), Color.white:cpy()
	local field = TextField.new(text, style)
	field:setBounds(0, 0, 200, 100)
	Core.scene:add(field)
	Core.input:addProcessor(Core.scene)
	return field
end

local tests = {
	["every key has a name of the game's"] = function()
		local count = 0
		for name, code in Keys do
			count += 1
			assert.truthy(KeyCode[code] ~= nil, `{name}: {code}`)
			assert.equal(roblox.Enum.KeyCode[name].Name, name)
		end
		assert.truthy(count > 90)
		assert.equal(Keys.A, "a")
		assert.equal(Keys.Z, "z")
		assert.equal(Keys.F12, "f12")
	end,

	["what is pressed or let go is in a hurry, and a mouse that moves isn't"] = function()
		local player = setup()
		run(player, function(app)
			local hurried = 0
			app.input.hurry = function()
				hurried += 1
			end
			local function after(what: string, name: string, ...: any): { any }
				hurried = 0
				player.uis[what]:fire(event(name, ...), false)
				app:frame(1 / 60)
				return { hurried, app.input:held() }
			end
			player.mouse = Vector2.new(50, 30)
			assert.equal(after("InputChanged", "MouseMovement"), { 0, false } :: { any })
			assert.equal(after("InputBegan", "MouseButton1"), { 1, true } :: { any })
			assert.equal(after("InputChanged", "MouseMovement"), { 0, true } :: { any })
			assert.equal(after("InputEnded", "MouseButton1"), { 1, false } :: { any })
			assert.equal(after("InputBegan", "Keyboard", "W"), { 1, false } :: { any })
			assert.equal(after("InputEnded", "Keyboard", "W"), { 1, false } :: { any })
			local finger = event("Touch", nil, 5, 5)
			player.uis.InputBegan:fire(finger, false)
			app:frame(1 / 60)
			assert.equal(app.input:held(), true)
			player.uis.InputEnded:fire(finger, false)
			app:frame(1 / 60)
			assert.equal(app.input:held(), false)
		end)
	end,

	["events wait for the frame, and then come in order"] = function()
		local player = setup()
		run(player, function(app, _, said)
			player.mouse = Vector2.new(50.7, 30.2)
			player.uis.InputChanged:fire(event("MouseMovement"), false)
			player.uis.InputBegan:fire(event("MouseButton1"), false)
			player.uis.InputBegan:fire(event("Keyboard", "W"), false)
			said({})
			local tapped, x, dy
			app:addListener({
				update = function()
					tapped, x, dy = Core.input:keyTap(KeyCode.w), Core.input:mouseX(), Core.input:deltaY()
				end,
			})
			app:frame(1 / 60)
			said({ "mouseMoved 50 70", "touchDown 50 70 0 mouseLeft", "keyDown w" })
			assert.equal(tapped, true)
			assert.equal(x, 50)
			assert.equal(dy, 70)
			assert.equal(Core.input:isTouched(), true)
			assert.equal(Core.input:isTouched(0), false)

			app:frame(1 / 60)
			assert.equal(tapped, false)
			assert.equal(dy, 0)
			assert.equal(Core.input:keyDown(KeyCode.w), true)

			-- With a button down, a move is a drag.
			player.mouse = Vector2.new(60, 40)
			player.uis.InputChanged:fire(event("MouseMovement"), false)
			player.mouse = Vector2.new(61, 40)
			player.uis.InputEnded:fire(event("MouseButton1"), false)
			player.uis.InputEnded:fire(event("Keyboard", "W"), false)
			app:frame(1 / 60)
			said({ "touchDragged 60 60 0", "touchDragged 61 60 0", "touchUp 61 60 0 mouseLeft", "keyUp w" })
			player.mouse = Vector2.new(62, 40)
			player.uis.InputChanged:fire(event("MouseMovement"), false)
			player.uis.InputChanged:fire(event("MouseWheel", nil, 0, 0, 1), false)
			app:frame(1 / 60)
			said({ "mouseMoved 62 60", "scrolled 0 -1" })
			player.uis.InputBegan:fire(event("MouseButton2"), false)
			player.uis.InputBegan:fire(event("MouseButton3"), false)
			app:frame(1 / 60)
			said({ "touchDown 62 60 0 mouseRight", "touchDown 62 60 0 mouseMiddle" })
		end)
	end,

	["a gamepad's right stick moves a pointer, its left one steers, and its buttons are the mouse's and the keys"] = function()
		local player = setup()
		-- A console.
		player.uis.PreferredInput = roblox.Enum.PreferredInput.Gamepad
		player.uis.MouseEnabled, player.uis.KeyboardEnabled = false, false
		local guis = player.world.services.GuiService
		run(player, function(app, _, said)
			local uis = player.uis
			local function press(name: string)
				uis.InputBegan:fire(event("Gamepad1", name), false)
			end
			local function leave(name: string)
				uis.InputEnded:fire(event("Gamepad1", name), false)
			end
			local function stick(name: string, x: number, y: number)
				uis.InputChanged:fire(event("Gamepad1", name, x, y), false)
			end
			local function pointer(): any
				return player.parent:FindFirstChild("RodustryPointer")
			end
			local playing = Vars.state
			local menu = false
			Vars.state = {
				isMenu = function(): boolean
					return menu
				end,
			}
			-- One that only lies there does nothing.
			assert.equal({ pointer() }, {})
			stick("Thumbstick2", 0.1, -0.1)
			app:frame(1 / 60)
			said({})
			assert.equal({ pointer().Enabled, guis.GuiNavigationEnabled }, { false, false })

			-- From the middle of the screen, in whole pixels, faster the further it leans.
			stick("Thumbstick2", 1, 0)
			app:frame(0)
			said({ "mouseMoved 100 50" })
			app:frame(0.1)
			said({ "mouseMoved 113 50" })
			stick("Thumbstick2", 0, 0.6)
			app:frame(0.1)
			said({ "mouseMoved 113 53" })
			stick("Thumbstick2", 0, 0)
			app:frame(0.1)
			said({})
			assert.equal(pointer().Enabled, true)
			assert.equal(uis.MouseIconEnabled, false)
			local at = pointer():FindFirstChildOfClass("Frame").Position
			assert.equal({ at.X.Offset, at.Y.Offset }, { 113, 47 })

			-- Two buttons that are the same to the game are down until both are up, and a move is a drag.
			press("ButtonA")
			press("ButtonR2")
			app:frame(0)
			said({ "touchDown 113 53 0 mouseLeft" })
			stick("Thumbstick2", -1, 0)
			leave("ButtonA")
			app:frame(0.1)
			said({ "touchDragged 100 53 0" })
			stick("Thumbstick2", 0, 0)
			leave("ButtonR2")
			app:frame(0.1)
			said({ "touchUp 100 53 0 mouseLeft" })

			stick("Thumbstick1", 0.7, 0.7)
			app:frame(0.1)
			said({ "keyDown d", "keyDown w" })
			stick("Thumbstick1", 1, 0.1)
			app:frame(0.1)
			said({ "keyUp w" })
			-- In a menu it moves the pointer.
			menu = true
			app:frame(0)
			said({ "keyUp d" })
			app:frame(0.1)
			said({ "mouseMoved 113 55" })
			stick("Thumbstick1", 0, 0)

			-- B goes back there, and elsewhere it is the mouse's right button.
			press("ButtonB")
			menu = false
			leave("ButtonB")
			press("ButtonB")
			app:frame(0)
			said({ "keyDown escape", "keyUp escape", "touchDown 113 55 0 mouseRight" })
			leave("ButtonB")
			app:frame(0)
			said({ "touchUp 113 55 0 mouseRight" })

			-- A bumper that is held goes on.
			press("ButtonR1")
			app:frame(0.1)
			said({ "scrolled 0 -1" })
			app:frame(0.2)
			said({})
			app:frame(0.15)
			said({ "scrolled 0 -1" })
			leave("ButtonR1")
			press("ButtonL1")
			leave("ButtonL1")
			app:frame(1)
			said({ "scrolled 0 1" })

			-- Roblox's menu lets go of all of it, and has the gamepad while it is open.
			press("DPadDown")
			leave("DPadDown")
			app:frame(0.1)
			said({ "keyDown period", "keyUp period" })
			-- With Y the D-pad has its other keys.
			press("ButtonY")
			press("DPadDown")
			leave("ButtonY")
			app:frame(0)
			said({ "keyDown controlLeft", "keyDown space", "keyUp controlLeft" })
			press("ButtonA")
			stick("Thumbstick1", -1, 0)
			app:frame(0.1)
			said({ "touchDown 113 55 0 mouseLeft", "keyDown a" })
			guis.MenuOpened:fire()
			guis.MenuIsOpen = true
			press("ButtonB")
			stick("Thumbstick2", 1, 0)
			app:frame(0.1)
			said({ "keyUp a", "keyUp space", "touchUp 113 55 0 mouseLeft" })
			leave("ButtonA")
			leave("DPadDown")
			guis.MenuIsOpen = false
			app:frame(0.1)
			said({})
			stick("Thumbstick2", 0, 0)

			-- So does a window over the game, for as long as Roblox has something of it selected.
			press("ButtonA")
			stick("Thumbstick1", -1, 0)
			app:frame(0.1)
			said({ "touchDown 113 55 0 mouseLeft", "keyDown a" })
			guis.SelectedObject = pointer()
			press("ButtonB")
			stick("Thumbstick1", 0, 1)
			app:frame(0.1)
			said({ "keyUp a", "touchUp 113 55 0 mouseLeft" })
			leave("ButtonA")
			-- The button that closes it is still down then.
			press("ButtonA")
			guis.SelectedObject = nil
			leave("ButtonA")
			app:frame(0.1)
			said({})
			press("ButtonA")
			leave("ButtonA")
			app:frame(0.1)
			said({ "touchDown 113 55 0 mouseLeft", "touchUp 113 55 0 mouseLeft" })

			-- Who takes a mouse has that one's.
			player.mouse = Vector2.new(60, 40)
			uis.InputChanged:fire(event("MouseMovement"), false)
			app:frame(0)
			said({ "mouseMoved 60 60" })
			assert.equal({ pointer().Enabled, uis.MouseIconEnabled }, { false, true })
			Vars.state = playing
		end)
	end,

	["a gamepad does nothing in a game for fingers"] = function()
		local player = setup()
		player.uis.PreferredInput = roblox.Enum.PreferredInput.Touch
		run(player, function(app, _, said)
			player.uis.InputBegan:fire(event("Gamepad1", "ButtonA"), false)
			player.uis.InputChanged:fire(event("Gamepad1", "Thumbstick2", 1, 0), false)
			player.uis.InputEnded:fire(event("Gamepad1", "ButtonA"), false)
			app:frame(1)
			said({})
			assert.equal(player.parent:FindFirstChild("RodustryPointer"), nil)
		end)
	end,

	["what Roblox's interface took, the game doesn't hear"] = function()
		local player = setup()
		run(player, function(app, _, said)
			player.uis.InputBegan:fire(event("MouseButton1"), true)
			player.uis.InputEnded:fire(event("MouseButton1"), true)
			player.uis.InputBegan:fire(event("Keyboard", "W"), true)
			player.uis.InputEnded:fire(event("Keyboard", "W"), true)
			player.uis.InputChanged:fire(event("MouseWheel", nil, 0, 0, 1), true)
			player.uis.InputBegan:fire(event("Touch", nil, 5, 5), true)
			player.uis.InputEnded:fire(event("Touch", nil, 5, 5), true)
			player.mouse = Vector2.new(0, 100)
			app:frame(1 / 60)
			said({})
		end)
	end,

	["backspace goes back, and a key keeps its name until it's up"] = function()
		local player = setup()
		run(player, function(app, _, said)
			player.uis.InputBegan:fire(event("Keyboard", "Backspace"), false)
			player.uis.InputBegan:fire(event("Keyboard", "Backspace"), false)
			player.uis.InputEnded:fire(event("Keyboard", "Backspace"), false)
			player.uis.InputEnded:fire(event("Keyboard", "Backspace"), false)
			player.uis.InputBegan:fire(event("Keyboard", "Euro"), false)
			player.uis.InputBegan:fire(event("Keyboard", "Return"), false)
			app:frame(1 / 60)
			said({ "keyDown escape", "keyUp escape", "keyDown unknown", "keyDown enter", "keyTyped 13" })
			-- So does the key under Escape.
			player.uis.InputBegan:fire(event("Keyboard", "Backquote"), false)
			player.uis.InputEnded:fire(event("Keyboard", "Backquote"), false)
			app:frame(1 / 60)
			said({ "keyDown escape", "keyUp escape" })
		end)
	end,

	["Roblox's menu, by Escape, lets go of what is held and has the keys while it is open"] = function()
		local player = setup()
		local uis, guis = player.uis, player.world.services.GuiService
		run(player, function(app, _, said)
			local function down(name: string, processed: boolean?)
				uis.InputBegan:fire(event("Keyboard", name), processed == true)
			end
			local function up(name: string)
				uis.InputEnded:fire(event("Keyboard", name), false)
			end
			down("W")
			uis.InputBegan:fire(event("MouseButton1"), false)
			app:frame(1 / 60)
			said({ "keyDown w", "mouseMoved 0 100", "touchDown 0 100 0 mouseLeft" })
			for _, processed in { true, false } do
				-- It opens, before or after the game hears of the key.
				down("Escape", processed)
				guis.MenuOpened:fire()
				guis.MenuIsOpen = true
				up("Escape")
				app:frame(1 / 60)
				said(if processed then { "keyUp w", "touchUp 0 100 0 mouseLeft" } else { "keyUp d" })
				-- What is pressed in it is nothing to the game, and W may be let go of or not.
				down("A")
				down("Backspace")
				up("Backspace")
				up("W")
				app:frame(1 / 60)
				said({})
				down("Escape", processed)
				guis.MenuIsOpen = false
				up("Escape")
				up("A")
				app:frame(1 / 60)
				said({})
				-- All goes on as before.
				down("W")
				up("W")
				down("D")
				app:frame(1 / 60)
				said({ "keyDown w", "keyUp w", "keyDown d" })
			end
			up("D")
			app:frame(1 / 60)
			said({ "keyUp d" })
		end)
	end,

	["a field gives the keyboard to Roblox's menu, and has it again after"] = function()
		local player = setup()
		local guis = player.world.services.GuiService
		run(player, function(app)
			local field = fielded("ab")
			local box = player.boxes[1]
			Core.scene:setKeyboardFocus(field)
			field:setCursorPosition(2)
			app:frame(1 / 60)
			assert.equal(box.focused, true)
			guis.MenuOpened:fire()
			guis.MenuIsOpen = true
			box.focused = false
			for _ = 1, 3 do
				app:frame(1 / 60)
				assert.equal(box.focused, false)
			end
			guis.MenuIsOpen = false
			app:frame(1 / 60)
			assert.equal(box.focused, true)
			-- There the key under Escape writes what is on it.
			player.uis.InputBegan:fire(event("Keyboard", "Backquote"), true)
			box.write("`")
			app:frame(1 / 60)
			assert.equal(field:getText(), "ab`")
			assert.equal(Core.input:keyDown(KeyCode.escape), false)
		end)
	end,

	["leaving the window lets go of everything"] = function()
		local player = setup()
		run(player, function(app, _, said)
			player.uis.InputBegan:fire(event("Keyboard", "W"), false)
			player.uis.InputBegan:fire(event("Keyboard", "A"), false)
			player.uis.InputBegan:fire(event("MouseButton1"), false)
			app:frame(1 / 60)
			said({ "keyDown w", "keyDown a", "mouseMoved 0 100", "touchDown 0 100 0 mouseLeft" })
			player.uis.WindowFocusReleased:fire()
			app:frame(1 / 60)
			said({ "keyUp a", "keyUp w", "touchUp 0 100 0 mouseLeft" })
			player.uis.InputEnded:fire(event("Keyboard", "W"), false)
			app:frame(1 / 60)
			said({})
			app:close()
			player.uis.InputBegan:fire(event("Keyboard", "W"), false)
			app:frame(1 / 60)
			said({})
			for _, name in { "InputBegan", "InputChanged", "InputEnded", "WindowFocused", "WindowFocusReleased" } do
				assert.equal(#player.uis[name].heard, 0)
			end
		end)
	end,

	["a finger that Roblox takes away without a word is let go of"] = function()
		for _, taken in
			{
				-- A call, or another app in front.
				function(player: Player)
					player.uis.WindowFocusReleased:fire()
					player.uis.WindowFocused:fire()
				end,
				function(player: Player)
					player.world.services.GuiService.MenuOpened:fire()
				end,
			}
		do
			local player = setup()
			player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
			run(player, function(app, _, said)
				local a, b, c = event("Touch", nil, 20, 30), event("Touch", nil, 40, 50), event("Touch", nil, 7, 8)
				player.uis.InputBegan:fire(a, false)
				player.uis.InputBegan:fire(b, false)
				app:frame(1 / 60)
				said({
					"touchDown 20 60 0 mouseLeft",
					"touchDragged 20 60 0",
					"touchDown 40 40 1 mouseLeft",
					"touchDragged 40 40 1",
				})
				taken(player)
				app:frame(1 / 60)
				said({ "touchUp 20 60 0 mouseLeft", "touchUp 40 40 1 mouseLeft" })
				assert.equal(Core.input:isTouched(), false)
				-- The next finger is the first again, and what Roblox still says of the others is about nothing.
				player.uis.InputBegan:fire(c, false)
				a.Position = roblox.Vector3.new(45, 48, 0)
				player.uis.InputChanged:fire(a, false)
				player.uis.InputEnded:fire(a, false)
				app:frame(1 / 60)
				said({ "touchDown 7 82 0 mouseLeft", "touchDragged 7 82 0" })
			end)
		end
	end,

	["while a prompt asks for a text, a touch beside it isn't the game's"] = function()
		local player = setup()
		player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
		run(player, function(app, _, said)
			Core.bundle = {
				get = function(_self: any, name: string): string
					return name
				end,
			}
			local input = Input.TextInput.new()
			input.accepted = function() end
			Core.input:getTextInput(input)
			local a, b = event("Touch", nil, 20, 30), event("Touch", nil, 40, 50)
			player.uis.InputBegan:fire(a, false)
			app:frame(1 / 60)
			player.uis.InputChanged:fire(a, false)
			player.uis.InputBegan:fire(event("MouseButton1"), false)
			app:frame(1 / 60)
			said({})
			assert.equal(Core.input:isShowingTextInput(), true)
			player.buttons[2].Activated:fire()
			player.uis.InputEnded:fire(a, false)
			player.uis.InputBegan:fire(b, false)
			app:frame(1 / 60)
			said({ "touchDown 40 40 0 mouseLeft", "touchDragged 40 40 0" })
		end)
	end,

	["a player with fingers is on a phone, whatever else their device says that it has"] = function()
		local kinds = roblox.Enum.PreferredInput
		-- What Roblox takes the player to use, and whether the device has a touch screen, a mouse and a keyboard.
		for what, case in
			{
				phone = { kinds.Touch, true, false, false, true },
				["a phone that says it has a mouse and a keyboard"] = { kinds.Touch, true, true, true, true },
				["a phone with a gamepad"] = { kinds.Gamepad, true, false, false, true },
				["a laptop with a touch screen"] = { kinds.KeyboardAndMouse, true, true, true, false },
				["a tablet with a keyboard"] = { kinds.KeyboardAndMouse, true, false, true, false },
				["a computer"] = { kinds.KeyboardAndMouse, false, true, true, false },
				["a console"] = { kinds.Gamepad, false, false, false, false },
			} :: { [string]: { any } }
		do
			local player = setup()
			local uis = player.uis
			uis.PreferredInput, uis.TouchEnabled, uis.MouseEnabled, uis.KeyboardEnabled =
				case[1], case[2], case[3], case[4]
			run(player, function(app)
				assert.equal(app:isAndroid(), case[5], what)
			end)
		end
	end,

	["fingers take the lowest free pointer"] = function()
		local player = setup()
		player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
		run(player, function(app, _, said)
			assert.equal(app:isAndroid(), true)
			local a, b, c = event("Touch", nil, 20, 30), event("Touch", nil, 40, 50), event("Touch", nil, 7, 8)
			player.uis.InputBegan:fire(a, false)
			player.uis.InputBegan:fire(b, false)
			local just
			app:addListener({
				update = function()
					just = Core.input:justTouched()
				end,
			})
			app:frame(1 / 60)
			-- The top bar's 10 are above what Roblox counts from.
			said({
				"touchDown 20 60 0 mouseLeft",
				"touchDragged 20 60 0",
				"touchDown 40 40 1 mouseLeft",
				"touchDragged 40 40 1",
			})
			assert.equal(just, true)
			assert.equal(Core.input:getTouches(), 2)
			assert.equal(Core.input:mouseX(1), 40)
			assert.equal(Core.input:mouseY(1), 40)
			assert.equal(Core.input:mouseX(), 20)

			b.Position = roblox.Vector3.new(45, 48, 0)
			player.uis.InputChanged:fire(b, false)
			local moved
			app:addListener({
				update = function()
					moved = `{Core.input:deltaX(1)} {Core.input:deltaY(1)} {Core.input:deltaX()} {Core.input:deltaY()}`
				end,
			})
			app:frame(1 / 60)
			said({ "touchDragged 45 42 1" })
			assert.equal(just, false)
			assert.equal(moved, "5 2 0 0")
			player.uis.InputEnded:fire(a, false)
			player.uis.InputBegan:fire(c, false)
			b.Position = roblox.Vector3.new(46, 48, 0)
			player.uis.InputEnded:fire(b, false)
			app:frame(1 / 60)
			said({
				"touchUp 20 60 0 mouseLeft",
				"touchDown 7 82 0 mouseLeft",
				"touchDragged 7 82 0",
				"touchDragged 46 42 1",
				"touchUp 46 42 1 mouseLeft",
			})
			assert.equal(moved, "0 0 0 0")
			assert.equal(Core.input:isTouched(), true)
			assert.equal(Core.input:isTouched(1), false)
			assert.equal(Core.input:mouseX(1), 0)
			player.uis.InputEnded:fire(c, false)
			app:frame(1 / 60)
			assert.equal(Core.input:isTouched(), false)
		end)
	end,

	["typing goes to the field that has the keyboard"] = function()
		local player = setup()
		run(player, function(app)
			local field = fielded("")
			local box = player.boxes[1]
			app:frame(1 / 60)
			assert.equal(box.focused, false)
			Core.scene:setKeyboardFocus(field)
			app:frame(1 / 60)
			assert.equal(box.focused, true)
			-- Roblox says that the box took the keys. The game hears of them too.
			player.uis.InputBegan:fire(event("Keyboard", "H"), true)
			box.write("Hé")
			box.write("中")
			app:frame(1 / 60)
			assert.equal(Core.input:keyDown(KeyCode.h), true)
			assert.equal(field:getText(), "Hé中")
			box.write("😀")
			app:frame(1 / 60)
			assert.equal(field:getText(), "Hé中😀")
			field:setText("abcd")
			field:setCursorPosition(4)
			-- A backspace takes the mark, and it comes back. The key itself goes nowhere else.
			player.uis.InputBegan:fire(event("Keyboard", "Backspace"), true)
			box.Text = ""
			box.Text = ""
			app:frame(1 / 60)
			assert.equal(field:getText(), "ab")
			assert.equal(Core.input:keyDown(KeyCode.escape), false)
			-- Delete is a key that writes nothing in the box.
			field:setCursorPosition(0)
			player.uis.InputBegan:fire(event("Keyboard", "Delete"), true)
			app:frame(1 / 60)
			assert.equal(field:getText(), "b")
			-- An Enter is heard as a key, once.
			local entered = 0
			local listener = recorder()
			function listener.keyTyped(_self: any, character: number): boolean
				entered += if character == 13 or character == 10 then 1 else 0
				return false
			end
			-- Before the scene, which takes it.
			Core.input:getInputMultiplexer():addProcessor(0, listener)
			player.uis.InputBegan:fire(event("Keyboard", "Return"), true)
			box.write("\n")
			app:frame(1 / 60)
			assert.equal(entered, 1)

			-- A click elsewhere takes Roblox's focus from the box, which gets it back while the field has the keyboard.
			box.focused = false
			app:frame(1 / 60)
			assert.equal(box.focused, true)
			Core.scene:setKeyboardFocus(nil)
			app:frame(1 / 60)
			assert.equal(box.focused, false)
		end)
	end,

	["Ctrl+V pastes what was copied last"] = function()
		local player = setup()
		run(player, function(app)
			local field = fielded("")
			local box = player.boxes[1]
			Core.scene:setKeyboardFocus(field)
			app:frame(1 / 60)
			local function paste(system: string)
				player.uis.InputBegan:fire(event("Keyboard", "V"), true)
				box.write(system)
				app:frame(1 / 60)
				player.uis.InputEnded:fire(event("Keyboard", "V"), true)
				app:frame(1 / 60)
			end
			player.uis.InputBegan:fire(event("Keyboard", "LeftControl"), true)
			paste("system")
			assert.equal(field:getText(), "system")
			field:setText("")
			Core.app:setClipboardText("game")
			assert.equal(Core.app:getClipboardText(), "game")
			paste("system")
			assert.equal(field:getText(), "game")
			-- They went to another window, where they may have copied something.
			field:setText("")
			player.uis.WindowFocusReleased:fire()
			app:frame(1 / 60)
			player.uis.InputBegan:fire(event("Keyboard", "LeftControl"), true)
			paste("newer")
			assert.equal(field:getText(), "newer")
		end)
	end,

	["on a phone, a field asks in a prompt"] = function()
		local player = setup()
		player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
		run(player, function(app)
			Core.bundle = {
				get = function(_self: any, name: string): string
					return `<{name}>`
				end,
			}
			local field = fielded("old")
			field:setMaxLength(4)
			local touch = event("Touch", nil, 20, 30)
			local function tap()
				player.uis.InputBegan:fire(touch, false)
				player.uis.InputEnded:fire(touch, false)
				app:frame(1 / 60)
			end
			tap()
			assert.equal(player.boxes[1].focused, false)
			assert.equal(Core.input:isShowingTextInput(), true)
			local box = player.boxes[2]
			assert.equal(box.focused, true)
			assert.equal(box.Text, "old")
			assert.equal(box.MultiLine, false)
			local cancel, ok = player.buttons[1], player.buttons[2]
			assert.equal(cancel.Text, "<cancel>")
			-- What a small phone's keyboard leaves free, below the top bar.
			local panel = player.parent:FindFirstChild("RodustryPrompt"):GetChildren()[1]
			assert.equal(panel.Position.Y.Offset, 0)
			for _, part in { box, cancel, ok } do
				assert.truthy(part.Position.Y.Offset + part.Size.Y.Offset <= 110)
			end
			assert.truthy(panel.Size.X.Offset <= 640)
			assert.equal(ok.Text, "<ok>")
			box.Text = "héllo"
			ok.Activated:fire()
			-- The answer waits for the game's next frame, and is given once.
			assert.equal(field:getText(), "old")
			assert.equal(Core.input:isShowingTextInput(), false)
			cancel.Activated:fire()
			box.FocusLost:fire(true)
			app:frame(1 / 60)
			assert.equal(field:getText(), "héll")

			tap()
			player.boxes[3].Text = "no"
			player.buttons[3].Activated:fire()
			app:frame(1 / 60)
			assert.equal(field:getText(), "héll")
			assert.equal(Core.scene:getKeyboardFocus(), nil)
		end)
	end,

	["a prompt is on the screen as a whole, whatever its width, and shows all it asks"] = function()
		local player = setup()
		run(player, function(app)
			Core.bundle = {
				get = function(_self: any, name: string): string
					return name
				end,
			}
			-- Held upright, an old small phone, and a tablet.
			for i, width in { 390, 568, 1024 } do
				player.camera.ViewportSize = Vector2.new(width, 700)
				app:frame(1 / 60)
				app:frame(1 / 60)
				local input = Input.TextInput.new()
				input.title, input.message = "Vote-Kick Reason", "Are you sure?\nIf yes, please enter the reason:"
				input.accepted, input.canceled = function() end, function() end
				Core.input:getTextInput(input)
				local panel = player.parent:FindFirstChild("RodustryPrompt"):GetChildren()[1]
				local limit = panel:FindFirstChildOfClass("UISizeConstraint")
				local wide = panel.Size.X.Offset + panel.Size.X.Scale * width
				if limit ~= nil then
					wide = math.min(wide, limit.MaxSize.X)
				end
				assert.equal(wide, math.min(width, 600))
				-- The field, what cancels it and what sends it are beside each other.
				local right = 0
				for _, part in { player.boxes[i + 1], player.buttons[2 * i - 1], player.buttons[2 * i] } do
					local x = part.Position.X.Scale * wide + part.Position.X.Offset
					local size = part.Size.X.Scale * wide + part.Size.X.Offset
					assert.truthy(x >= right + 8 and size >= 90, `{x}, {size}`)
					right = x + size
					assert.truthy(part.Position.Y.Offset + part.Size.Y.Offset <= 110)
				end
				assert.truthy(right <= wide - 8)
				-- A line of 20 points for each of the message's.
				local label = panel:FindFirstChildOfClass("TextLabel")
				assert.equal(label.Text, input.message)
				assert.truthy(label.Size.Y.Offset >= 2 * 20)
				player.buttons[2 * i].Activated:fire()
			end
		end)
	end,

	["a prompt for a number takes digits, and one that needs an answer isn't given none"] = function()
		local player = setup()
		run(player, function(app)
			Core.bundle = {
				get = function(_self: any, name: string): string
					return name
				end,
			}
			local input = Input.TextInput.new()
			local got
			input.title, input.message, input.numeric, input.allowEmpty = "a title", "a message", true, false
			input.accepted = function(text: string)
				got = text
			end
			Core.input:getTextInput(input)
			local box = player.boxes[2]
			box.Text = "abc"
			box.FocusLost:fire(false)
			box.FocusLost:fire(true)
			app:frame(1 / 60)
			assert.equal(got, nil)
			assert.equal(Core.input:isShowingTextInput(), true)
			box.Text = "a1 2b3"
			box.FocusLost:fire(true)
			app:frame(1 / 60)
			assert.equal(got, "123")
			-- Another question takes the place of one that wasn't answered, which hears that it won't be.
			local canceled = 0
			input.canceled = function()
				canceled += 1
			end
			Core.input:getTextInput(input)
			app:frame(1 / 60)
			assert.equal(canceled, 0)
			Core.input:getTextInput(input)
			app:frame(1 / 60)
			assert.equal(canceled, 1)
			local guis = 0
			for _, child in player.parent:GetChildren() do
				guis += if child.Name == "RodustryPrompt" then 1 else 0
			end
			assert.equal(guis, 1)
		end)
	end,

	["a phone's prompt shows all of what it asks and of what is typed"] = function()
		local player = setup()
		run(player, function(app)
			Core.bundle = {
				get = function(_self: any, name: string): string
					return name
				end,
			}
			player.camera.ViewportSize = Vector2.new(720, 302)
			app:frame(1 / 60)
			app:frame(1 / 60)
			-- Asks, and returns the field, its panel and the texts there, each of which has room for all its lines.
			local function ask(title: string, message: string): (any, any, { any })
				local input = Input.TextInput.new()
				input.title, input.message, input.maxLength, input.allowEmpty = title, message, 150, false
				Core.input:getTextInput(input)
				app:frame(1 / 60)
				local panel
				for _, child in player.parent:GetChildren() do
					panel = if child.Name == "RodustryPrompt" then child:GetChildren()[1] else panel
				end
				local texts = {}
				for _, part in panel:GetDescendants() do
					if part.ClassName == "TextLabel" then
						local room = Vector2.new(part.Size.X.Offset + part.Size.X.Scale * 600, 1e5)
						local TextService = player.world.services.TextService
						local lines = TextService:GetTextSize(part.Text, part.TextSize, part.Font, room).Y
						assert.truthy(part.Size.Y.Offset >= lines, part.Text)
						table.insert(texts, part)
					end
				end
				return player.boxes[#player.boxes], panel, texts
			end
			local function bottom(part: any): number
				return part.Position.Y.Offset + part.Size.Y.Offset
			end

			-- Roblox moves a text along with the cursor only if it isn't wrapped, and leaves out wrapped lines that have no
			-- room.
			local box, panel, texts = ask("Rename", "New name:")
			assert.equal(box.TextWrapped, false)
			assert.equal(box.ClipsDescendants, true)
			assert.equal(#texts, 2)
			assert.truthy(bottom(texts[2]) <= box.Position.Y.Offset)
			assert.equal(box.focused, true)
			assert.truthy(panel.Size.Y.Offset <= 112)

			-- Two lines are above it, as the reason for a vote is asked for.
			box, panel, texts =
				ask("Vote-Kick Reason", 'Are you sure you want to vote-kick "Bo"?\nIf yes, please enter the reason:')
			assert.equal(#texts, 1)
			assert.truthy(bottom(texts[1]) <= box.Position.Y.Offset)
			assert.equal(box.focused, true)
			-- For more, the keyboard leaves no room above the field: it is under it, and the keyboard waits.
			box, panel, texts = ask("Shop", "one\ntwo\nthree")
			assert.equal(#texts, 2)
			assert.truthy(bottom(box) <= 60)
			assert.equal(box.focused, false)
			local pane = texts[1].Parent
			assert.truthy(pane.Position.Y.Offset >= bottom(box))
			assert.equal(pane.Size.Y.Offset, pane.CanvasSize.Y.Offset)
			-- As much as a server likes to write scrolls.
			box, panel, texts = ask("Shop", string.rep("a word ", 300))
			pane = texts[1].Parent
			assert.truthy(pane.CanvasSize.Y.Offset > pane.Size.Y.Offset)
			assert.truthy(bottom(texts[2]) <= pane.CanvasSize.Y.Offset)
			assert.truthy(panel.Size.Y.Offset <= 240)

			-- OK looks as if it would do something only when it does, and no more can be written than is taken.
			local ok = player.buttons[#player.buttons]
			assert.truthy(ok.TextTransparency > 0)
			box.Text = "  "
			assert.truthy(ok.TextTransparency > 0)
			box.Text = string.rep("b", 160)
			assert.equal(ok.TextTransparency, 0)
			assert.equal(box.Text, string.rep("b", 150))
		end)
	end,

	["the application runs its listeners as upstream's desktop does"] = function()
		local player = setup()
		run(player, function(app)
			local told: { string } = {}
			local listener: any = {}
			for _, name in { "init", "update", "resize", "pause", "resume" } do
				listener[name] = function(_self: any, ...: any)
					table.insert(told, table.concat({ name, ... } :: { any }, " "))
				end
			end
			app:addListener(listener)
			local function said(want: string)
				assert.equal(table.concat(told, "; "), want)
				table.clear(told)
			end
			local before, time = Core.graphics:getFrameId(), Time.globalTime
			app:post(function()
				table.insert(told, "posted")
			end)
			app:frame(0.25)
			said("update; posted")
			assert.equal(Core.graphics:getFrameId(), before + 1)
			assert.equal(Core.graphics:getDeltaTime(), 0.25)
			assert.truthy(Time.globalTime > time)
			assert.equal(Core.graphics:getWidth(), 200)
			player.camera.ViewportSize = Vector2.new(300.5, 100)
			app:frame(0.25)
			app:frame(0.25)
			said("resize 300 100; update; update")
			app:frame(0.25)
			app:frame(0.25)
			assert.equal(Core.graphics:getFramesPerSecond(), 3)
			table.clear(told)
			player.uis.WindowFocusReleased:fire()
			player.uis.WindowFocused:fire()
			app:frame(0.25)
			said("update; pause; resume")
			assert.equal(app:isDesktop(), true)
			app:exit()
			assert.equal((player :: any).kicked, nil)
			app:frame(0.25)
			assert.truthy((player :: any).kicked ~= nil)
		end)
	end,

	["a phone's notch is part of the window, and what isn't free is the scene's margins"] = function()
		local player = setup()
		player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
		-- The phone that Roblox's docs measure (GuiService:GetInsetArea).
		player.camera.ViewportSize = Vector2.new(733, 371)
		player.edges, player.bars = { 59, 0, 59, 21 }, { 0, 58, 0, 0 }
		run(player, function(app, _, said)
			local sizes = {}
			app:addListener({
				update = function() end,
				resize = function(_self: any, width: number, height: number)
					table.insert(sizes, `{width} {height} {table.concat(Core.graphics:getSafeInsets(), " ")}`)
				end,
			})
			app:frame(1 / 60)
			assert.equal(#sizes, 0)
			assert.equal(Core.graphics:getWidth(), 851)
			assert.equal(Core.graphics:getHeight(), 392)
			assert.equal(table.concat(Core.graphics:getSafeInsets(), " "), "59 59 58 21")
			-- 313 pixels are free, for 500 units.
			assert.near(Core.graphics:phoneScale(), 0.626, 1e-9)
			-- A finger's place is from below the top bar and beside the notch.
			player.uis.InputBegan:fire(event("Touch", nil, 0, 0), false)
			app:frame(1 / 60)
			said({ "touchDown 59 334 0 mouseLeft", "touchDragged 59 334 0" })
			-- Turned over, with one edge now narrower: the same size, and other margins.
			player.edges = { 118, 0, 0, 21 }
			app:frame(1 / 60)
			app:frame(1 / 60)
			assert.equal(table.concat(sizes, "; "), "851 392 118 0 58 21")
		end)
	end,

	["a long frame has breaks, and a short one none"] = function()
		local player = setup()
		local world = player.world
		local before = Time.millis()
		world.date = 1766448000000
		local app = started(player)
		local date = Time.millis()
		Time.setMillis(before)
		assert.equal(date, 1766448000000)

		local Breaks = world.load("roblox/client/Breaks")
		local breaks, steps = 0, 0
		world.task.wait = function()
			breaks += 1
			coroutine.yield()
		end
		local function work()
			for _ = 1, 3 do
				Threads.rest()
				steps += 1
			end
		end
		app:post(work)
		app:step(1 / 60, true)
		assert.equal({ steps, breaks }, { 3, 0 })

		-- Each piece of the work is now too long.
		Breaks.LONGEST = -1
		app:post(work)
		local frame = coroutine.create(app.step)
		for i = 1, 3 do
			assert.truthy(coroutine.resume(frame, app, 1 / 60, true))
			assert.equal({ steps, breaks, coroutine.status(frame) }, { 2 + i, i, "suspended" })
			-- Roblox's next frame isn't one of the game's.
			app:step(1 / 60, true)
			assert.equal(steps, 2 + i)
		end
		assert.truthy(coroutine.resume(frame))
		assert.equal({ steps, coroutine.status(frame) }, { 6, "dead" })

		Threads.setRest(nil)
		Threads.setBeside(nil)
		Threads.rest()
		assert.equal(breaks, 3)
	end,

	["what Java gives another thread runs beside the frames, a bit in each"] = function()
		local player = setup()
		local world = player.world
		local app = started(player)
		local Breaks = world.load("roblox/client/Breaks")
		-- Roblox's next frame goes on with what waits.
		local waiting: { thread } = {}
		world.task.wait = function()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end
		world.task.spawn = function(what: () -> ())
			assert.truthy(coroutine.resume(coroutine.create(what)))
		end
		local function frame()
			app:step(1 / 60, true)
			local now = waiting
			waiting = {}
			for _, thread in now do
				assert.truthy(coroutine.resume(thread))
			end
		end
		local log: { string } = {}
		local function work(name: string, pieces: number): () -> ()
			return function()
				for i = 1, pieces do
					table.insert(log, name .. i)
					Threads.rest()
				end
			end
		end

		-- Each piece is a frame's share. The game's own frames have no breaks here, however slow the machine is.
		Breaks.SHARE, Breaks.LONGEST = -1, math.huge
		app:post(function()
			Threads.beside(work("a", 3))
			Threads.beside(function()
				error("no planet")
			end)
			Threads.beside(work("b", 1))
			table.insert(log, "asked")
		end)
		app:step(1 / 60, true)
		assert.equal(log, { "asked" }, "not in the frame that asks for it")
		frame()
		assert.equal(log, { "asked", "a1" })
		frame()
		assert.equal(log, { "asked", "a1", "a2" })
		-- The game's own rest isn't one of these.
		app:post(work("game", 2))
		frame()
		assert.equal(log, { "asked", "a1", "a2", "game1", "game2", "a3" })
		for _ = 1, 4 do
			frame()
		end
		assert.equal(log, { "asked", "a1", "a2", "game1", "game2", "a3", "b1" }, "one after another")
		assert.equal(#world.warnings, 1)
		assert.truthy(string.find(world.warnings[1], "no planet", 1, true) ~= nil)
		assert.equal(#waiting, 0)

		-- With time for more than a piece in a frame, all goes in one. And the next work begins anew.
		Breaks.SHARE = 10
		Threads.beside(work("c", 5))
		frame()
		assert.equal(log[#log], "c5")

		-- Without a host it is done at once.
		Threads.setRest(nil)
		Threads.setBeside(nil)
		Threads.beside(work("d", 2))
		assert.equal(log[#log], "d2")
	end,

	["the screen's insets and cursors are Roblox's"] = function()
		local player = setup()
		player.assets:add({ ["cursor/drill"] = { image = "rbxassetid://5", width = 32, height = 32 } })
		run(player, function()
			assert.equal(table.concat(Core.graphics:getSafeInsets(), " "), "0 3 10 4")
			-- A phone's points have 1.5 units, or more where fewer than 500 would be left of the height.
			local function scale(height: number): number
				player.camera.ViewportSize = Vector2.new(800, height)
				Core.graphics:tick(0)
				return Core.graphics:phoneScale()
			end
			assert.near(scale(1024), 2 / 3, 1e-9)
			assert.near(scale(390), 2 / 3, 1e-9)
			assert.near(scale(314), 0.6, 1e-9)
			-- One too small for that isn't made unreadable.
			assert.equal(scale(200), 0.5)
			local drill = Core.graphics:newCursorString("drill", 1)
			Core.graphics:cursor(drill)
			assert.equal(player.uis.MouseIcon, "rbxassetid://5")
			Core.graphics:cursor(SystemCursor.hand)
			assert.equal(player.uis.MouseIcon, "rbxasset://SystemCursors/PointingHand")
			Core.graphics:restoreCursor()
			assert.equal(player.uis.MouseIcon, "")
			assert.equal(Core.graphics:newCursorString("nope", 1), nil)
		end)
	end,

	["a click presses what is under it"] = function()
		local player = setup()
		run(player, function(app)
			Core.scene = Scene.new()
			Core.input:addProcessor(Core.scene)
			local clicks = 0
			local button = Element.new()
			button:setBounds(20, 10, 30, 30)
			button:clicked(function()
				clicks += 1
			end)
			Core.scene:add(button)
			for _, at in { Vector2.new(30, 80), Vector2.new(30, 20) } do
				player.mouse = at
				player.uis.InputBegan:fire(event("MouseButton1"), false)
				player.uis.InputEnded:fire(event("MouseButton1"), false)
				app:frame(1 / 60)
			end
			assert.equal(clicks, 1)
		end)
	end,

	["the interface loads, shows a dialog and hears a click on it"] = function()
		local player = setup()
		player.camera.ViewportSize = Vector2.new(800, 600)
		run(player, function(app)
			local Interface = player.world.load("roblox/client/Interface")
			Interface.load()
			local screen = player.world.load("roblox/client/Screen").new(player.assets, player.parent)
			local dialog = player.world.load("roblox/client/DemoScreen").show()
			app:addListener({
				update = function()
					screen:frame(Interface.update)
				end,
			})
			local function frames()
				for _ = 1, 30 do
					app:frame(1 / 60)
				end
			end
			-- What the gui says from left to right, in lines from the top.
			local function read(): string
				local lines: { [number]: { any } } = {}
				local places: { number } = {}
				local function letter(object: any, x: number, y: number)
					if lines[y] == nil then
						lines[y] = {}
						table.insert(places, y)
					end
					-- The spaces in a text that is one object are no letters.
					table.insert(lines[y], { x = x, text = (string.gsub(object.Text, " ", "")) })
				end
				for _, object in screen.backend.gui:GetChildren() do
					if object.Visible and object.ClassName == "TextLabel" then
						letter(object, object.Position.X.Offset, object.Position.Y.Offset)
					end
				end
				table.sort(places)
				local out = {}
				for _, y in places do
					table.sort(lines[y], function(a, b)
						return a.x < b.x
					end)
					local text = {}
					for _, one in lines[y] do
						table.insert(text, one.text)
					end
					table.insert(out, table.concat(text))
				end
				return table.concat(out, "|")
			end
			frames()
			local before = read()
			assert.truthy(string.find(before, "Rodustry", 1, true) ~= nil, before)
			assert.truthy(string.find(before, "Pressthebutton", 1, true) ~= nil, before)

			-- A click on the first button, through Roblox's own events.
			local button = dialog.cont:getCells():get(1):get()
			local at = button:localToStageCoordinates(Vec2.new(button:getWidth() / 2, button:getHeight() / 2))
			player.mouse = Vector2.new(at.x, Core.graphics:getHeight() - at.y)
			player.uis.InputBegan:fire(event("MouseButton1"), false)
			frames()
			player.uis.InputEnded:fire(event("MouseButton1"), false)
			frames()
			local after = read()
			assert.truthy(string.find(after, "Pressed1times", 1, true) ~= nil, after)

			-- Backspace closes it, and nothing is left on the screen.
			player.uis.InputBegan:fire(event("Keyboard", "Backspace"), false)
			frames()
			assert.equal(read(), "")
			for _, object in screen.backend.gui:GetChildren() do
				assert.equal(object.Visible, false)
			end
		end)
	end,

	["the texts are in the player's language, and settings are kept"] = function()
		local player = setup()
		player.world.services.LocalizationService.RobloxLocaleId = "pt-br"
		player.files = {
			locales = "en\nuk_UA\npt_BR\nde\n",
			["bundles/bundle.properties"] = "back = Back\nok = OK\nonly = English",
			["bundles/bundle_pt_BR.properties"] = "back = Voltar\nok = Certo",
			["bundles/global.properties"] = "discord = here",
		}
		run(player, function(app)
			local Interface = player.world.load("roblox/client/Interface")
			local default = Locale.getDefault()
			Interface.load()
			local bundle = Core.bundle
			Locale.setDefault(default)
			assert.equal(
				{ bundle:get("back"), bundle:get("only"), bundle:get("discord") },
				{ "Voltar", "English", "here" }
			)
			local names = {}
			for _, locale in Vars.locales do
				table.insert(names, locale:toString())
			end
			assert.equal(names, { "de", "en", "pt_BR", "uk_UA", "router" })
			assert.equal(#player.world.warnings, 0)

			local kept: { any } = {}
			function app.keep(changes: { any })
				table.insert(kept, changes)
			end
			app:frame(1)
			Core.settings:put("name", "Ana")
			app:frame(5)
			assert.equal(#kept, 0)
			app:frame(5)
			assert.equal(#kept, 1)
			assert.equal({ #kept[1], kept[1][1].name }, { 1, "settings.bin" } :: { any })
			app:frame(11)
			assert.equal(#kept, 1)
			-- Leaving the window may be the last there is of them.
			Core.settings:put("name", "Bo")
			player.uis.WindowFocusReleased:fire()
			app:frame(1 / 60)
			assert.equal(#kept, 2)
		end)
	end,

	["in a game, the interface has every other frame, and each while it is touched or moves"] = function()
		local player = setup()
		player.camera.ViewportSize = Vector2.new(800, 600)
		run(player, function(app)
			player.world.load("roblox/client/Interface").load()
			local screen = player.world.load("roblox/client/Screen").new(player.assets, player.parent)
			local menu = false
			Vars.state = {
				isMenu = function(): boolean
					return menu
				end,
			}
			local drawn: { { seconds: number, ticks: number } } = {}
			local rests: boolean? = nil
			app:addListener({
				update = function()
					-- The game's clock, as Time.update has it.
					Time.delta = Core.graphics:getDeltaTime() * 60
					local ticks = Time.delta
					screen:turn(function()
						table.insert(drawn, { seconds = Core.graphics:getDeltaTime(), ticks = Time.delta })
					end, rests)
					assert.equal(Time.delta, ticks, "the game's frame is as long as it was")
				end,
			})
			local function frames(count: number, seconds: number): number
				table.clear(drawn)
				for _ = 1, count do
					app:frame(seconds)
				end
				return #drawn
			end
			-- To just after one of its frames: it would stand in the next.
			local function fresh()
				local count = 0
				while count == 0 do
					count = frames(1, 1 / 60)
				end
			end
			-- Every other one at 60 a second, which hears of both.
			fresh()
			assert.equal(frames(60, 1 / 60), 30)
			for _, one in drawn do
				assert.near(one.seconds, 1 / 30, 1e-9)
				assert.near(one.ticks, 2, 1e-9)
			end
			-- Every other one with fewer too, however few. 30 a second at most.
			fresh()
			assert.equal(frames(30, 1 / 30), 15)
			fresh()
			assert.equal(frames(20, 1 / 20), 10)
			for _, one in drawn do
				assert.near(one.seconds, 1 / 10, 1e-9)
				assert.near(one.ticks, 6, 1e-9)
			end
			fresh()
			assert.equal(frames(30, 1 / 15), 15)
			fresh()
			assert.equal(frames(10, 1 / 10), 5)
			assert.equal(frames(10, 1 / 3), 5)
			fresh()
			assert.equal(frames(120, 1 / 120), 30)
			-- Each while the menu is up.
			menu = true
			assert.equal(frames(60, 1 / 60), 60)
			menu = false

			-- A key, a click and a wheel are heard in the frame they come in.
			local function heard(what: string, fire: () -> ())
				fresh()
				fire()
				assert.equal(frames(1, 1 / 60), 1, what)
			end
			heard("a key", function()
				player.uis.InputBegan:fire(event("Keyboard", "F7"), false)
			end)
			heard("its end", function()
				player.uis.InputEnded:fire(event("Keyboard", "F7"), false)
			end)
			heard("a click", function()
				player.uis.InputBegan:fire(event("MouseButton1"), false)
			end)
			player.uis.InputEnded:fire(event("MouseButton1"), false)
			fresh()
			assert.equal(frames(1, 1 / 60), 0)

			-- When the world is drawn in every other frame, it has the others.
			for _, first in { true, false } do
				fresh()
				rests = first
				for _ = 1, 10 do
					local was = rests
					local count = frames(1, 1 / 60)
					assert.truthy(count == 0 or was, "both in one frame")
					rests = not was
				end
				table.clear(drawn)
				local both = 0
				for _ = 1, 10 do
					both += frames(1, 1 / 60)
					rests = not rests
				end
				assert.equal(both, 5)
				rests = nil
			end
			fresh()

			-- And each frame while something in it has the finger, or is written in.
			Core.scene.touchFocuses.size = 1
			assert.equal(frames(10, 1 / 60), 10)
			Core.scene.touchFocuses.size = 0
			-- A list that was let go of may slide for a second.
			assert.equal(frames(30, 1 / 60), 30)
			frames(60, 1 / 60)
			fresh()
			assert.equal(frames(10, 1 / 60), 5)
			local field = Element.new()
			Core.scene:add(field)
			Core.scene:setKeyboardFocus(field)
			assert.equal(frames(10, 1 / 60), 10)
			Core.scene:setKeyboardFocus(nil)
			fresh()
			assert.equal(frames(10, 1 / 60), 5)

			-- And while something in it fades, if it is seen.
			local action = {
				setActor = function() end,
			}
			field.actionsField:add(action)
			assert.equal(frames(10, 1 / 60), 10)
			field.visibleField = false
			fresh()
			assert.equal(frames(10, 1 / 60), 5)
			field.actionsField:clear()

			-- And while the mouse moves over it, but not beside it.
			local over = true
			function Core.scene.hasMouse(): boolean
				return over
			end
			local function mice(): number
				local count = 0
				for i = 1, 10 do
					Core.input.mouseX = function(): number
						return i
					end
					count += frames(1, 1 / 60)
				end
				Core.input.mouseX = nil
				return count
			end
			assert.equal(mice(), 10)
			over = false
			fresh()
			assert.equal(mice(), 5)
		end)
	end,
}

return keep({ Core, Vars, FileSystem, Soloud }, tests)
