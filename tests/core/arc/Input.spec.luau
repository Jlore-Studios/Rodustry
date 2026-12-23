--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.Input, arc.Graphics and arc.input, against Java's results in data/upstream/vectors/input.json: every KeyCode, and
-- scripts of events, keybinds, processors and touches. The rest is what Java can't show headless: the clock's part in
-- gestures, and a host's own Graphics.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Angles = require("../../../src/core/arc/math/Angles")
local Camera = require("../../../src/core/arc/graphics/Camera")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local GestureDetector = require("../../../src/core/arc/input/GestureDetector")
local Graphics = require("../../../src/core/arc/Graphics")
local Input = require("../../../src/core/arc/Input")
local InputMultiplexer = require("../../../src/core/arc/input/InputMultiplexer")
local InputProcessor = require("../../../src/core/arc/input/InputProcessor")
local JavaEnum = require("../../../src/core/java/JavaEnum")
local KeyBind = require("../../../src/core/arc/input/KeyBind")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local MockFiles = require("../../../src/core/arc/mock/MockFiles")
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics")
local MockInput = require("../../../src/core/arc/mock/MockInput")
local MockSettings = require("../../../src/core/arc/mock/MockSettings")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Time = require("../../../src/core/arc/util/Time")
local Vec3 = require("../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/input.json"))

local scratch = buffer.create(4)
local function float(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end
local function bits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readu32(scratch, 0)
end

local function key(ordinal: any): any
	return if type(ordinal) == "number" then KeyCode.byOrdinal(ordinal) else nil
end

local function ordinals(list: { any }): { any }
	local out = {}
	for i = 1, 3 do
		out[i] = if list[i] == nil then json.null else list[i].ordinal
	end
	return out
end

-- Runs with Core's fields as given, then puts them back.
local function with(fields: { [string]: any }, run: () -> ())
	local core = Core :: any
	local before = {}
	for _, name in { "app", "files", "graphics", "input", "settings", "camera" } do
		before[name] = core[name]
		core[name] = fields[name]
	end
	local ok, e = pcall(run)
	for _, name in { "app", "files", "graphics", "input", "settings", "camera" } do
		core[name] = before[name]
	end
	if not ok then
		error(e, 0)
	end
end

local ScriptInput: any = setmetatable({}, MockInput)
ScriptInput.__index = ScriptInput

local function scriptInput(): any
	local self: any = setmetatable({ x = 0, y = 0, now = 0, touched = {} }, ScriptInput)
	Input.construct(self)
	return self
end

function ScriptInput.mouseX(self: any): number
	return self.x
end
function ScriptInput.mouseY(self: any): number
	return self.y
end
function ScriptInput.isTouched(self: any, pointer: number?): boolean
	return self.touched[pointer or 0] == true
end
function ScriptInput.getCurrentEventTime(self: any): number
	return self.now
end

-- What run returns, or the name of the exception it raises.
local function attempted(run: () -> any): any
	local ok, result = pcall(run)
	if not ok then
		local message = tostring(result)
		if string.find(message, "index can't be", 1, true) then
			return "IndexOutOfBoundsException" -- Seq's say what Java's do, without the class
		end
		return string.match(message, "^(%a+)") or result
	end
	return if result == nil then json.null else result
end

local events: { [string]: (any) -> any } = {
	keyDown = function(m)
		return m:keyDown(KeyCode.a)
	end,
	keyUp = function(m)
		return m:keyUp(KeyCode.b)
	end,
	keyTyped = function(m)
		return m:keyTyped(string.byte("c"))
	end,
	touchDown = function(m)
		return m:touchDown(1, 2, 3, KeyCode.mouseLeft)
	end,
	touchUp = function(m)
		return m:touchUp(4, 5, 6, KeyCode.mouseRight)
	end,
	touchDragged = function(m)
		return m:touchDragged(7, 8, 9)
	end,
	mouseMoved = function(m)
		return m:mouseMoved(10, 11)
	end,
	scrolled = function(m)
		return m:scrolled(12, 13)
	end,
}

-- A GestureListener that keeps what it's told and answers what it's given.
local function listener(answers: { boolean }): any
	local self: any = setmetatable({ told = {} }, GestureDetector.GestureListener)
	local function tell(answer: number, name: string, button: any, ...: number): boolean
		local values = {}
		for i, x in { ... } do
			values[i] = bits(x)
		end
		table.insert(self.told, { name, if button == nil then json.null else button.ordinal, values })
		return answers[answer + 1]
	end
	function self.touchDown(_: any, x: number, y: number, pointer: number, b: any): boolean
		return tell(0, "touchDown", b, x, y, pointer)
	end
	function self.tap(_: any, x: number, y: number, count: number, b: any): boolean
		return tell(1, "tap", b, x, y, count)
	end
	function self.longPress(_: any, x: number, y: number): boolean
		return tell(2, "longPress", nil, x, y)
	end
	function self.fling(_: any, x: number, y: number, b: any): boolean
		return tell(3, "fling", b, x, y)
	end
	function self.pan(_: any, x: number, y: number, dx: number, dy: number): boolean
		return tell(4, "pan", nil, x, y, dx, dy)
	end
	function self.panStop(_: any, x: number, y: number, pointer: number, b: any): boolean
		return tell(5, "panStop", b, x, y, pointer)
	end
	function self.zoom(_: any, a: number, b: number): boolean
		return tell(6, "zoom", nil, a, b)
	end
	function self.pinch(_: any, a: any, b: any, c: any, d: any): boolean
		return tell(7, "pinch", nil, a.x, a.y, b.x, b.y, c.x, c.y, d.x, d.y)
	end
	function self.pinchStop(_: any)
		tell(0, "pinchStop", nil)
	end
	return self
end

local function frames(count: number)
	for _ = 1, count do
		Time.updateGlobal()
	end
end

return {
	["every key code is Java's, by name, ordinal, type and display name"] = function()
		with({}, function()
			assert.equal(#KeyCode.all, #vectors.codes.all)
			for i, row in vectors.codes.all do
				local code = KeyCode.all[i]
				assert.equal(
					{ code.name, code.type.name, code.value, code.axis, Obj.toString(code) } :: { any },
					row,
					row[1]
				)
				assert.equal(code.ordinal, i - 1)
				assert.equal(KeyCode[code.name], code)
			end
		end)
		for i, ordinal in vectors.codes.numbers do
			assert.equal(KeyCode.numbers[i].ordinal, ordinal)
		end
		assert.errors(function()
			KeyCode.byOrdinal(#KeyCode.all)
		end, "ArrayIndexOutOfBoundsException: Invalid key code: " .. #KeyCode.all)
		assert.errors(function()
			KeyCode.byOrdinal(-1)
		end, "Invalid key code: -1")
	end,

	["events reach the keyboard, and keys and keybinds read it as Java's do"] = function()
		with({}, function()
			local Axis = KeyBind.Axis
			local binds = {
				KeyBind.add("v1", KeyCode.a),
				KeyBind.add("v2", Axis.new(KeyCode.shiftLeft, KeyCode.controlLeft)),
				KeyBind.add("v3", Axis.new(KeyCode.scroll)),
				KeyBind.add("v4", Axis.new(KeyCode.mouseLeft, KeyCode.a)),
				KeyBind.add("v5", KeyCode.anyKey),
			}
			for s, script in vectors.keyboard.scripts do
				local input = scriptInput()
				local m = input:getInputMultiplexer()
				for i, step in script do
					local op, arg, pointer = step[1], step[2], step[3]
					local result = false
					if op == "keyDown" then
						result = m:keyDown(key(arg))
					elseif op == "keyUp" then
						result = m:keyUp(key(arg))
					elseif op == "touchDown" then
						input.touched[pointer] = true
						result = m:touchDown(1, 2, pointer, key(arg))
					elseif op == "touchUp" then
						input.touched[pointer] = false
						result = m:touchUp(1, 2, pointer, key(arg))
					elseif op == "scrolled" then
						result = m:scrolled(1, float(arg))
					else
						input:getKeyboard():postUpdate()
					end
					local down, tap, release, bind = {}, {}, {}, {}
					for k, ordinal in vectors.keyboard.keys do
						down[k], tap[k], release[k] =
							input:keyDown(key(ordinal)), input:keyTap(key(ordinal)), input:keyRelease(key(ordinal))
					end
					for k, b in binds do
						bind[k] = {
							input:keyDown(b),
							input:keyTap(b),
							input:keyRelease(b),
							bits(input:axis(b)),
							bits(input:axisTap(b)),
						} :: { any }
					end
					assert.equal(
						{
							result,
							down,
							tap,
							release,
							bits(input:axis(KeyCode.scroll)),
							input:getTouches(),
							{ input:shift(), input:ctrl(), input:alt() },
							bind,
						} :: { any },
						table.move(step, 4, 11, 1, {}),
						`script {s} step {i}: {op}`
					)
				end
			end
			for _, b in binds do
				KeyBind.all:remove(b)
			end
		end)
	end,

	["a keybind is changed, saved, loaded and reset as Java's is"] = function()
		local Axis = KeyBind.Axis
		local defaults = {
			KeyCode.q,
			Axis.new(KeyCode.scroll),
			Axis.new(KeyCode.left, KeyCode.right),
			KeyCode.unset,
		}
		for s, script in vectors.binds do
			with({ files = MockFiles.new() }, function()
				Core.settings = Settings.new()
				local bind = KeyBind.add("bind", defaults[script[1] + 1], if s % 2 == 1 then nil else "some")
				for i, step in script[2] do
					local op, args = step[1], step[2]
					if op == "key" then
						bind.value = Axis.new(key(args[1]))
					elseif op == "axis" then
						bind.value = Axis.new(key(args[1]), key(args[2]))
					elseif op == "resetAll" then
						KeyBind.resetAll()
					else
						bind[op](bind)
					end
					local saved = {}
					for k, suffix in { "-single", "-key", "-min", "-max" } do
						local value = Core.settings:get("keybind-default-keyboard-bind" .. suffix, nil)
						saved[k] = if value == nil then json.null else value
					end
					local value = bind.value
					assert.equal(
						{
							ordinals({ [1] = value.key, [2] = value.min, [3] = value.max }),
							bind:isDefault(),
							bind:isUnset(),
							saved,
						} :: { any },
						table.move(step, 3, 6, 1, {}),
						`script {s} step {i}: {op}`
					)
				end
				KeyBind.all:remove(bind)
				assert.equal(bind.category, if s % 2 == 1 then nil else "some")
			end)
		end
		assert.truthy(Axis.new(KeyCode.a):equals(Axis.new(KeyCode.a)))
		assert.truthy(not Axis.new(KeyCode.a):equals(Axis.new(KeyCode.a, KeyCode.b)))
		assert.truthy(not Axis.new(KeyCode.a, KeyCode.b):equals(Axis.new(KeyCode.a, KeyCode.c)))
		assert.truthy(not Axis.new(KeyCode.c, KeyCode.b):equals(Axis.new(KeyCode.a, KeyCode.b)))
		assert.truthy(not Axis.new(KeyCode.a):equals(KeyCode.a))
	end,

	["a multiplexer passes events on until one is handled, whatever its processors do to it"] = function()
		for s, script in vectors.multiplexer do
			local m = InputMultiplexer.new()
			local calls: { any } = {}
			local does: { any } = {}
			local all: { any } = {}
			for id = 0, 5 do
				local processor: any = setmetatable({}, InputProcessor)
				all[id + 1] = processor
				for name in events do
					processor[name] = function(_: any, ...: any): boolean
						local call: { any } = { id }
						for _, arg in { ... } do
							table.insert(call, if type(arg) == "table" then arg.ordinal else arg)
						end
						table.insert(calls, call)
						local act = does[id + 1][2]
						if act == 1 then
							m:removeProcessor(processor)
						elseif act == 2 then
							m:addProcessor(0, all[(id + 1) % 6 + 1])
						elseif act == 3 then
							m:clear()
						elseif act == 4 then
							error("RuntimeException: called", 0)
						end
						return does[id + 1][1]
					end
				end
			end
			for i, step in script do
				local op, arg = step[1], step[2]
				calls = {}
				local result = attempted(function(): any
					if op == "add" then
						m:addProcessor(all[arg + 1])
					elseif op == "insert" then
						m:addProcessor(arg[1], all[arg[2] + 1])
					elseif op == "removeInt" then
						m:removeProcessorInt(arg)
					elseif op == "remove" then
						m:removeProcessor(all[arg + 1])
					elseif op == "set" then
						local two = { all[arg[1] + 1], all[arg[2] + 1] }
						m:setProcessors(if i % 2 == 1 then two else Seq.with(table.unpack(two)))
					else
						does = arg
						return events[op](m)
					end
					return nil
				end)
				assert.equal(m:getProcessors().snapshots, 0, "the snapshot ended")
				local order = {}
				for k = 1, m:size() do
					order[k] = table.find(all, m:getProcessors():get(k - 1)) :: number - 1
				end
				assert.equal(
					{ result, calls, order } :: { any },
					table.move(step, 3, 5, 1, {}),
					`script {s} step {i}: {op}`
				)
			end
		end
		assert.errors(function()
			InputMultiplexer.new():addProcessor(nil)
		end, "NullPointerException: processor cannot be null")
		assert.errors(function()
			InputMultiplexer.new():addProcessor(0, nil)
		end, "NullPointerException: processor cannot be null")
		-- a processor of defaults handles nothing
		local m = InputMultiplexer.new({ setmetatable({}, InputProcessor) :: any })
		for name, event in events do
			assert.equal(event(m), false, name)
		end
	end,

	["touches become the gestures Java makes of them, to the bit"] = function()
		for s, script in vectors.gestures do
			local input = scriptInput()
			with({ input = input, app = MockApplication.new(), files = MockFiles.new() }, function()
				local heard = listener(script[2])
				local d = if script[1]
					then GestureDetector.new(8, 1000000, 1000000, 0.15, heard)
					else GestureDetector.new(12.5, 7.25, 1000000, 1000000, 0.3, heard)
				assert.equal(d:getListener(), heard)
				assert.equal(
					{ d.tapRectangleWidth, d.tapRectangleHeight },
					if script[1] then { 8, 8 } else { 12.5, 7.25 }
				)
				for i, step in script[3] do
					local op, args = step[1], step[2]
					heard.told = {}
					local result: any = json.null
					if op == "touchDown" or op == "touchUp" or op == "touchDragged" then
						local x, y, pointer = float(args[1]), float(args[2]), args[3]
						input.now = args[5]
						if op == "touchDown" then
							input.touched[pointer] = true
						elseif op == "touchUp" then
							input.touched[pointer] = false
						end
						if op == "touchDragged" then
							result = d:touchDragged(x, y, pointer)
						else
							result = d[op](d, x, y, pointer, key(args[4]))
						end
					elseif op == "longPress" then
						result = d.longPressTask:isScheduled()
						if result then
							d.longPressTask:cancel()
							d.longPressTask.run()
						end
					elseif op == "setTapCountInterval" then
						d:setTapCountInterval(float(args[1]))
					elseif op == "setTapRectangleSize" then
						local w, h = float(args[1]), float(args[2])
						if w == h then
							d:setTapSquareSize(w)
						else
							d:setTapRectangleSize(w, h)
						end
					elseif op == "setMaxFlingDelay" then
						d:setMaxFlingDelay(args[1])
					else
						d[op](d)
					end
					assert.equal(
						{
							result,
							heard.told,
							d:isPanning(),
							d.longPressTask:isScheduled(),
							d:isLongPressed(1e9),
							d:isLongPressed(-1e9),
						} :: { any },
						table.move(step, 3, 8, 1, {}),
						`script {s} step {i}: {op}`
					)
				end
				d.longPressTask:cancel()
			end)
		end
	end,

	["taps count and long presses fire by the simulation's clock"] = function()
		local input = scriptInput()
		with({ input = input, app = MockApplication.new(), files = MockFiles.new() }, function()
			local heard = listener({ false, false, true })
			local d = GestureDetector.new(heard)
			local function tapped(): any
				input.now = Time.nanos()
				d:touchDown(5, 5, 0, KeyCode.mouseLeft)
				d:touchUp(5, 5, 0, KeyCode.mouseLeft)
				return float(heard.told[#heard.told][3][3])
			end
			assert.equal(tapped(), 1)
			frames(23) -- 0.38 seconds: within 0.4 of the last tap
			assert.equal(tapped(), 2)
			frames(25) -- 0.42 seconds
			assert.equal(tapped(), 1)
			d:touchDown(5, 5, 0, KeyCode.mouseLeft)
			d:touchUp(5, 5, 1, KeyCode.mouseLeft)
			assert.equal(float(heard.told[#heard.told][3][3]), 1, "another finger's tap")

			frames(1)
			input.now = Time.nanos()
			d:touchDown(5, 5, 0, KeyCode.mouseLeft)
			local timer = d.longPressTask
			assert.equal(timer:getExecuteTimeMillis() - Time.millis(), 1100)
			frames(65) -- 1.083 seconds
			assert.equal(d:isLongPressed(), false)
			assert.equal(d:isLongPressed(1), true)
			frames(2)
			assert.equal(d:isLongPressed(), true)
			d:setLongPressSeconds(2)
			assert.equal(d:isLongPressed(), false)
			timer:cancel()
			timer.run()
			assert.equal(heard.told[#heard.told][1], "longPress")
			heard.told = {}
			timer.run()
			assert.equal(d:touchDragged(50, 50, 0), false)
			assert.equal(d:touchUp(50, 50, 0, KeyCode.mouseLeft), false)
			assert.equal(heard.told, {}, "a long press ends the gesture")
		end)
	end,

	["a fling is a lift within the delay of the last drag"] = function()
		local input = scriptInput()
		with({ input = input, app = MockApplication.new(), files = MockFiles.new() }, function()
			local heard = listener({})
			local d = GestureDetector.new(heard)
			assert.equal(d.maxFlingDelay, 150000000)
			d:setMaxFlingDelay(100)
			for wait, last in { [99] = "fling", [100] = "panStop" } do
				input.now = 1000
				d:touchDown(0, 0, 0, KeyCode.mouseLeft)
				d:touchDragged(50, 0, 0)
				input.now += wait
				d:touchUp(50, 0, 0, KeyCode.mouseLeft)
				assert.equal(heard.told[#heard.told][1], last)
			end
		end)
	end,

	["a listener's defaults handle nothing"] = function()
		local input = scriptInput()
		with({ input = input, app = MockApplication.new(), files = MockFiles.new() }, function()
			local d = GestureDetector.new(setmetatable({}, GestureDetector.GestureListener))
			assert.equal(d:touchDown(0, 0, 0, KeyCode.mouseLeft), false)
			assert.equal(d:touchUp(0, 0, 0, KeyCode.mouseLeft), false)
			d:touchDown(0, 0, 0, KeyCode.mouseLeft)
			d.longPressTask.run()
			assert.equal(d.longPressFired, false)
			assert.equal(d:touchDragged(90, 0, 0), false)
			assert.equal(d:touchUp(90, 0, 0, KeyCode.mouseLeft), false)
			d:touchDown(0, 0, 0, KeyCode.mouseLeft)
			d:touchDown(9, 9, 1, KeyCode.mouseLeft)
			assert.equal(d:touchDragged(90, 0, 1), false)
			assert.equal(d:touchUp(90, 0, 1, KeyCode.mouseLeft), false)
		end)
	end,

	["the mouse is put in the world, and Angles.mouseAngle and the aspect are Java's"] = function()
		for i, row in vectors.mouse do
			local graphics = MockGraphics.new()
			function graphics.getWidth(_: any): number
				return row[5]
			end
			function graphics.getHeight(_: any): number
				return row[6]
			end
			local input = scriptInput()
			input.x, input.y = row[7], row[8]
			with({ graphics = graphics, input = input, camera = Camera.new() }, function()
				local camera = Core.camera
				camera.position:set(float(row[1]), float(row[2]))
				camera.width, camera.height = float(row[3]), float(row[4])
				camera:update()
				local x, y = float(row[9]), float(row[10])
				local out: { any } = {}
				local function put(v: any)
					table.insert(out, bits(v.x))
					table.insert(out, bits(v.y))
				end
				put(input:mouseWorld())
				put({ x = input:mouseWorldX(), y = input:mouseWorldY() })
				put(input:mouseWorld(x, y))
				put(input:mouseScreen(x, y))
				table.insert(out, bits(Angles.mouseAngle(x, y)))
				local aspect = graphics:getAspect()
				assert.truthy(aspect ~= aspect or aspect == Num.f32(aspect), "a float")
				table.insert(out, bits(aspect))
				table.insert(out, graphics:isPortrait())
				table.insert(out, graphics:isHidden())
				assert.equal(out, table.move(row, 11, 22, 1, {}), `row {i}`)
			end)
		end
	end,

	["an input's other answers are upstream's defaults"] = function()
		local input: any = MockInput.new()
		assert.equal({ input:mouseX(), input:mouseY(1), input:deltaX(), input:deltaY(1) }, { 0, 0, 0, 0 })
		assert.equal({ input:isTouched(), input:justTouched() }, { false, false })
		assert.equal(input:getCurrentEventTime(), 0)
		assert.equal(input:useKeyboard(), false)
		input:setUseKeyboard(true)
		assert.equal(input:useKeyboard(), true)
		assert.equal(input:isCatch(KeyCode.back), false)
		input:setCatch(KeyCode.back, true)
		assert.equal(input:isCatch(KeyCode.back), true)
		input:setCatch(KeyCode.back, false)
		assert.equal(input:isCatch(KeyCode.back), false)
		assert.equal(input:getPressure(), 0)
		local touched = scriptInput()
		touched.touched[1] = true
		assert.equal({ touched:getPressure(), touched:getPressure(1) }, { 0, 1 })
		assert.equal(input:isPeripheralAvailable(Input.Peripheral.hardwareKeyboard), true)
		assert.equal(input:isPeripheralAvailable(Input.Peripheral.compass), false)
		assert.equal(input:getNativeOrientation(), Input.Orientation.landscape)
		assert.equal(input:getRotation(), 0)
		assert.equal(input:isShowingTextInput(), false)
		for _, v in { input:getAccelerometer(), input:getGyroscope(), input:getOrientation() } do
			assert.equal(v, Vec3.Zero)
		end
		local text = Input.TextInput.new()
		assert.equal({ text.multiline, text.allowEmpty, text.numeric }, { false, true, false })
		assert.equal({ text.title, text.text, text.message, text.maxLength } :: { any }, { "", "", "", -1 })
		text.accepted("")
		text.canceled()

		local processor = setmetatable({}, InputProcessor) :: any
		input:addProcessor(processor)
		assert.equal(input:getInputProcessors().size, 2)
		input:removeProcessor(processor)
		assert.equal(input:getInputProcessors().size, 1)
		assert.equal(input:getInputProcessors():first(), input:getKeyboard())
	end,

	["a key's name is the input's, if it has one, and stays"] = function()
		local input: any = MockInput.new()
		local code = KeyCode.backtick -- Core.input is nil in the first test, which caches every name
		assert.equal(code:getName(), "`")
		assert.equal(input:getKeyName(code), "`")
	end,

	["cursors go to the host, which hears of each once"] = function()
		local SystemCursor = Graphics.Cursor.SystemCursor
		local heard: { any } = {}
		local graphics: any = MockGraphics.new()
		function graphics.setCursor(_: any, cursor: any)
			table.insert(heard, { "own", cursor } :: any)
		end
		function graphics.setSystemCursor(_: any, cursor: any)
			table.insert(heard, { "system", cursor.name } :: any)
		end
		local disposed = 0
		local own = {
			dispose = function()
				disposed += 1
			end,
		}
		graphics:restoreCursor()
		graphics:restoreCursor()
		graphics:cursor(SystemCursor.hand)
		graphics:cursor(own)
		graphics:cursor(own)
		SystemCursor.ibeam:set(own)
		SystemCursor.crosshair:set(SystemCursor.arrow)
		graphics:cursor(SystemCursor.ibeam)
		assert.equal(heard, { { "system", "arrow" }, { "system", "hand" }, { "own", own }, { "own", own } } :: any)
		graphics:dispose()
		graphics:dispose()
		assert.equal(disposed, 1)
		assert.equal(SystemCursor.ibeam.cursor, nil)
		assert.equal(SystemCursor.crosshair.cursor, SystemCursor.arrow, "a system cursor isn't disposed")
		SystemCursor.crosshair:set(nil)
		assert.equal(#JavaEnum.values(SystemCursor), 6)
		assert.equal(graphics:newCursor(nil, 0, 0), nil)
		for _, name in { "newCursorString", "newCursorColor" } do
			assert.errors(function()
				graphics[name](graphics, "cursor", 2)
			end, "Not yet ported: Graphics." .. name)
		end
	end,

	["the headless graphics count frames by the simulation's clock"] = function()
		local graphics: any = MockGraphics.new()
		assert.equal({ graphics:getFrameId(), graphics:getDeltaTime(), graphics:getFramesPerSecond() }, { -1, 0, 0 })
		for i = 0, 130 do
			Time.updateGlobal()
			graphics:incrementFrameId()
			graphics:updateTime()
			assert.equal(graphics:getFrameId(), i)
			assert.near(graphics:getDeltaTime(), 1 / 60, 1e-6)
			assert.equal(graphics:getDeltaTime(), Num.f32(graphics:getDeltaTime()))
		end
		assert.equal(graphics:getFramesPerSecond(), 60)
		assert.equal(graphics:getSafeInsets(), { 0, 0, 0, 0 })
		assert.equal({ graphics:isGL30Available(), graphics:supportsInstancing() }, { false, false })
		assert.equal(graphics:setFullscreen(true), false)
		local cleared: { any } = {}
		function graphics.clearBuffer(_: any, ...: number)
			table.insert(cleared, { ... })
		end
		graphics:clear(0.25, 0.5, 0.75, 1)
		graphics:clear(Color.new(0.5, 0.25, 0.75, 1))
		assert.equal(cleared, { { 0.25, 0.5, 0.75, 1 }, { 0.5, 0.25, 0.75, 1 } })
		assert.equal(
			Obj.toString(Graphics.BufferFormat.new(8, 8, 8, 7, 24, 16, 4, false)),
			"r: 8, g: 8, b: 8, a: 7, depth: 24, stencil: 16, num samples: 4, coverage sampling: false"
		)
	end,

	["MockSettings doesn't stop a keybind"] = function()
		with({ files = MockFiles.new() }, function()
			Core.settings = MockSettings.new()
			local bind = KeyBind.add("mock", KeyCode.a)
			bind:save()
			bind:load()
			assert.equal(bind.value.key, KeyCode.a)
			KeyBind.all:remove(bind)
		end)
	end,
}
