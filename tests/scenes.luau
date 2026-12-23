--!strict
-- Rodustry: original file (GPL-3.0).
-- For the scene's specs: what tools/extract/VectorsArcScene.java's scripts run on. A host that is the test's, elements that
-- tell the log what they're asked, and an element's state as the vectors write it.
local Application = require("../src/core/arc/Application")
local Batch = require("../src/core/arc/graphics/g2d/Batch")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local Element = require("../src/core/arc/scene/Element")
local Fi = require("../src/core/arc/files/Fi")
local Group = require("../src/core/arc/scene/Group")
local MockApplication = require("../src/core/arc/mock/MockApplication")
local MockGraphics = require("../src/core/arc/mock/MockGraphics")
local MockInput = require("../src/core/arc/mock/MockInput")
local Num = require("../src/core/java/Num")
local Obj = require("../src/core/java/Obj")
local Timer = require("../src/core/arc/util/Timer")

local scenes = {} :: any

-- What was told since the script's step began.
scenes.log = {} :: { string }

local f32 = Num.f32

local scratch = buffer.create(4)
function scenes.float(x: number): number
	buffer.writeu32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

-- Floats' bits, apart by spaces, as the vectors write them. A number no float has was never rounded.
function scenes.bits(...: number): string
	local out = {}
	for i = 1, select("#", ...) do
		local x = (select(i, ...))
		if x == x and f32(x) ~= x then
			error(`{x} isn't a float`, 2)
		end
		out[i] = string.format("%d", Num.floatToIntBits(x) % 4294967296)
	end
	return table.concat(out, " ")
end

function scenes.tell(...: any)
	local words = {}
	for i = 1, select("#", ...) do
		words[i] = tostring((select(i, ...)))
	end
	table.insert(scenes.log, table.concat(words, " "))
end

-- A font's file with this text, as FontData reads one.
function scenes.fontFile(text: string): any
	local Memory: any = setmetatable({}, Fi :: any)
	Memory.__index = Memory
	function Memory.read(_self: any): any
		return ByteArrayInputStream.new(buffer.fromstring(text))
	end
	return setmetatable(Fi.new("fonts/font.fnt") :: any, Memory)
end

local App: any = setmetatable({}, MockApplication :: any)
App.__index = App
function App.getType(self: any): any
	return self.type
end

local Screen: any = setmetatable({}, MockGraphics :: any)
Screen.__index = Screen
function Screen.getWidth(self: any): number
	return self.width
end
function Screen.getHeight(self: any): number
	return self.height
end
Screen.getBackBufferWidth = Screen.getWidth
Screen.getBackBufferHeight = Screen.getHeight
function Screen.getDeltaTime(_self: any): number
	return 0.25
end
function Screen.getDensity(self: any): number
	return self.density
end
function Screen.requestRendering(_self: any)
	scenes.tell("render")
end
function Screen.setSystemCursor(_self: any, cursor: any)
	scenes.tell("cursor", cursor:toString())
end

local Pointer: any = setmetatable({}, MockInput :: any)
Pointer.__index = Pointer
function Pointer.mouseX(self: any): number
	return self.x
end
function Pointer.mouseY(self: any): number
	return self.y
end
function Pointer.isTouched(self: any, pointer: number?): boolean
	return self.touched[pointer or 0] == true
end
function Pointer.getCurrentEventTime(self: any): number
	return self.now
end
function Pointer.keyDown(self: any, _key: any): boolean
	return self.held
end

-- A batch that draws nothing, and keeps each call it's given.
local Blank: any = setmetatable({}, Batch :: any)
Blank.__index = Blank
function Blank.draw(_self: any) end
function Blank.drawVertices(_self: any) end
function Blank.flush(_self: any) end
function Blank.call(self: any, call: any)
	table.insert(self.calls, call)
end

-- Runs with a screen, a pointer and a batch of the test's, then puts Core's back.
function scenes.hosted(run: () -> ())
	local core = Core :: any
	local names = { "app", "graphics", "input", "scene", "batch" }
	local before = {}
	for _, name in names do
		before[name] = core[name]
	end
	local app: any = setmetatable({ type = Application.ApplicationType.desktop }, App)
	local screen: any = setmetatable({ width = 800, height = 600, density = 1 }, Screen)
	local pointer: any = setmetatable({ now = 1000000000, touched = {}, held = false, x = 0, y = 0 }, Pointer)
	local batch: any = setmetatable({ calls = {} }, Blank)
	Batch.construct(batch)
	screen:restoreCursor()
	scenes.app, scenes.screen, scenes.pointer = app, screen, pointer
	core.app, core.graphics, core.input, core.batch = app, screen, pointer, batch
	scenes.log = {}
	local ok, e = xpcall(run, function(raised: any): any
		return `{raised}\n{debug.traceback()}`
	end)
	-- A long press or a scroll was to come.
	Timer.instance():clear()
	for _, name in names do
		core[name] = before[name]
	end
	if not ok then
		error(e, 0)
	end
end

-- The elements of a script, by number.
scenes.elements = {} :: { any }
function scenes.name(e: any): string
	if e == nil then
		return "-"
	end
	for i, element in scenes.elements do
		if element == e then
			return tostring(i - 1)
		end
	end
	return "?"
end

local function drawn(e: any)
	local t = Draw.trans()
	local own = `{scenes.bits(e.x, e.y, e.parentAlpha)} {scenes.bits(table.unpack(t.val, 1, 9))}`
	scenes.tell("draw", scenes.name(e), if e.parent == nil then own else `{own} {scenes.bits(e.parent.x, e.parent.y)}`)
end

-- An element that tells what its methods are asked.
function scenes.telling(base: any, prefWidth: number, prefHeight: number): any
	local class: any = setmetatable({}, base)
	class.__index = class
	class.__newindex = base.__newindex
	function class.new(id: number): any
		local self: any = setmetatable({}, class)
		rawset(self, "id", id)
		base.construct(self)
		return self
	end
	function class.draw(self: any)
		drawn(self)
		if base == Group then
			self:validate()
		end
		base.draw(self)
	end
	function class.layout(self: any)
		scenes.tell("layout", self.id)
	end
	function class.sizeChanged(self: any)
		-- Java's fields have no id yet while the constructor runs, and nothing there changes a size.
		scenes.tell("size", self.id)
		base.sizeChanged(self)
	end
	function class.getPrefWidth(self: any): number
		return f32(self.id * prefWidth)
	end
	function class.getPrefHeight(self: any): number
		return f32(self.id * prefHeight)
	end
	return class
end

local Leaf = scenes.telling(Element, 11.5, 7.25)
function Leaf.rotationChanged(self: any)
	scenes.tell("rotation", self.id)
end
function Leaf.isDisabled(self: any): boolean
	return self.disabled == true
end
function Leaf.setDisabled(self: any, disabled: boolean)
	self.disabled = disabled
end

local Branch = scenes.telling(Group, 31.5, 27.25)
function Branch.childrenChanged(self: any)
	scenes.tell("children", self.id)
end

function scenes.state(e: any): string
	local t = e.translation
	local s = `{scenes.bits(
		e.x,
		e.y,
		e.width,
		e.height,
		e.originX,
		e.originY,
		e.scaleX,
		e.scaleY,
		e.rotation,
		t.x,
		t.y,
		e.parentAlpha
	)} {e.visibleField} {e.touchableField.name} {e:needsLayout()} {scenes.name(e.parent)} {e:getZIndex()} {e:getScene() ~= nil} {e:getActions().size}`
	if Obj.instanceOf(e, Group) then
		local children = {}
		for _, child in e:getChildren() do
			table.insert(children, " " .. scenes.name(child))
		end
		s ..= ` [{table.concat(children)} ]`
	end
	return s
end

scenes.Leaf, scenes.Branch = Leaf, Branch

return scenes
