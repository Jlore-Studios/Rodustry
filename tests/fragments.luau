--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of mindustry.ui.fragments: data/upstream/vectors/units-fragments.json, and what
-- tools/extract/VectorsUnitsFragments.java runs its cases on: the camera, the net, and the steps they share.
local fs = require("@lune/fs")
local json = require("../tools/json")
local screens = require("./screens")
local Camera = require("../src/core/arc/graphics/Camera")
local ContentLoader = require("../src/core/core/ContentLoader")
local Core = require("../src/core/arc/Core") :: any
local Events = require("../src/core/arc/Events")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local InputEvent = require("../src/core/arc/scene/event/InputEvent")
local KeyCode = require("../src/core/arc/input/KeyCode")
local ObjectMap = require("../src/core/arc/struct/ObjectMap")
local Time = require("../src/core/arc/util/Time")
local Touchable = require("../src/core/arc/scene/event/Touchable")
local UI = require("../src/core/core/UI") :: any
local Vars = require("../src/core/Vars") :: any
local Vec2 = require("../src/core/arc/math/geom/Vec2")

local fragments = { client = false, told = {} :: { string } }

local vectors: any = nil

-- Words, a float as its bits: give those as fragments.bits(x).
fragments.bits = screens.bits
function fragments.tell(...: any)
	local words = {}
	for i = 1, select("#", ...) do
		local word = select(i, ...)
		words[i] = if word == nil then "null" else tostring(word)
	end
	table.insert(fragments.told, table.concat(words, " ") .. ";")
end

local function send(_self: any, packet: any, reliable: boolean)
	if packet.call == "requestItem" then
		fragments.tell("requestItem", packet.build.block.name, packet.item.name, packet.amount, reliable)
	elseif packet.call == "requestBlockSnapshot" then
		fragments.tell("requestBlockSnapshot", packet.pos, reliable)
	elseif packet.call == "pingLocation" then
		fragments.tell("pingLocation", screens.bits(packet.x), screens.bits(packet.y), packet.text, reliable)
	else
		fragments.tell(packet.call)
	end
end

-- Runs as the recorder's cases do. The content is the fragments' specs' own. A spec wraps its tests with keep.
local content: any = nil
function fragments.hosted(run: () -> ())
	if vectors == nil then
		vectors = json.decode(fs.readFile("data/upstream/vectors/units-fragments.json"))
	end
	local billions, millions, thousands = UI.billions, UI.millions, UI.thousands
	local ok, e = pcall(screens.hosted, vectors, function()
		-- a module that listens as it loads, as Logic does, is no part of this: keep puts what it added back
		Events.clear()
		Core.bundle = I18NBundle.createEmptyBundle()
		local map = ObjectMap.new()
		for key, text in vectors.bundle do
			map:put(key, text)
		end
		Core.bundle:setProperties(map)
		UI.loadUnits()
		Core.input.mouseReturn = Vec2.new()
		Core.camera = Camera.new()
		Core.camera.position:set(80.5, 60.25)
		Core.camera:resize(200, 150)
		Core.camera:update()
		if content == nil then
			content = ContentLoader.new()
			Vars.content = content
			content:createBaseContent()
			content:init()
		end
		Vars.content = content
		for _, item in content:items() do
			item.uiIcon = Core.atlas:find(item.name .. "-shown")
			item.localizedName = item.name
		end
		Core.graphics.setSystemCursor = function(_self: any, cursor: any)
			fragments.tell("cursor", cursor:toString())
		end
		fragments.client = false
		local function client(): boolean
			return fragments.client
		end
		Vars.net = {
			active = client,
			client = client,
			server = function(): boolean
				return false
			end,
			send = send,
		}
		run()
	end)
	UI.billions, UI.millions, UI.thousands = billions, millions, thousands
	if not ok then
		error(e, 0)
	end
end

local function touch(n: number, kind: any): boolean
	local event = InputEvent.new()
	local e = screens.element(n)
	event.type = kind
	event.pointer = 0
	event.keyCode = KeyCode.mouseLeft
	local at = e:localToStageCoordinates(Vec2.new(2, 3))
	event.stageX, event.stageY = at.x, at.y
	e:fire(event)
	return event.handled
end

-- Whether the pointer can touch an element: it is still there, and in a table that isn't disabled, as one that hides is.
local function touches(n: number): boolean
	local e, shown = screens.element(n), screens.element(1)
	return e ~= nil and e:isDescendantOf(shown) and shown.touchableField ~= Touchable.disabled
end

-- A case, whose own steps are ops.
function fragments.play(name: string, build: (any) -> (), ops: { [string]: (number) -> () })
	fragments.playSteps(vectors.cases[name], build, ops)
end

-- A tree, with the last one's parts where it has "=".
local function whole(tree: any, last: any): any
	if tree == "=" then
		return last
	end
	if tree.children == nil or last == nil or last.children == nil then
		return tree
	end
	local out = table.clone(tree)
	out.children = table.clone(tree.children)
	for i, child in tree.children do
		if last.children[i] ~= nil then
			out.children[i] = whole(child, last.children[i])
		end
	end
	return out
end

-- whole: whether the trees are the whole scene's, as the case's whole says.
function fragments.playSteps(written: { any }, build: (any) -> (), ops: { [string]: (number) -> () }, whole_: boolean?)
	local steps = table.clone(written)
	local last: any = nil
	for i, step in steps do
		local tree = step[3]
		if tree == "=" or type(tree) == "table" and tree.class ~= nil then
			last = whole(tree, last)
			steps[i] = table.clone(step)
			steps[i][3] = last
		elseif type(tree) == "number" then
			last = steps[tree + 1][3]
		end
	end
	local shared: { [string]: (number) -> () } = {
		over = function(v)
			Core.scene.mouseOverElement = screens.element(v)
			if v < 0 then
				Core.scene.mouseOverElement = nil
			end
		end,
		press = function(v)
			if touches(v) then
				fragments.tell("pressed", touch(v, InputEvent.InputEventType.touchDown))
			end
		end,
		release = function(v)
			if touches(v) then
				touch(v, InputEvent.InputEventType.touchUp)
			end
		end,
		delta = function(v)
			Time.delta = v
		end,
		margin = function(v)
			Core.scene.marginLeft, Core.scene.marginBottom = v, v * 2
		end,
	}
	for op, run in ops do
		shared[op] = run
	end
	Core.graphics:restoreCursor()
	fragments.told = {}
	screens.play(steps, build, shared, fragments.told, whole_)
end

return fragments
