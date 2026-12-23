--!strict
-- Rodustry: original file (GPL-3.0).
-- The widgets of the map filters' options against upstream's: each case of tools/extract/VectorsMapsFilterOptions.java
-- builds options into a table, then drags, presses and picks from them in a scene (tests/dialogs.luau).
local assert = require("../../../assert")
local dialogs = require("../../../dialogs")
local maptiles = require("../../../maptiles")
local scenes = require("../../../scenes")
local screens = require("../../../screens")
local Blocks = require("../../../../src/core/content/Blocks")
local Button = require("../../../../src/core/arc/scene/ui/Button")
local CheckBox = require("../../../../src/core/arc/scene/ui/CheckBox")
local Core = require("../../../../src/core/arc/Core")
local FilterOption = require("../../../../src/core/maps/filters/FilterOption")
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local LogicFilter = require("../../../../src/core/maps/filters/LogicFilter")
local Obj = require("../../../../src/core/java/Obj")
local Slider = require("../../../../src/core/arc/scene/ui/Slider")
local Table = require("../../../../src/core/arc/scene/ui/layout/Table")
local Vars = require("../../../../src/core/Vars")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local vectors = dialogs.vectors("filteroptions")
local Type = InputEvent.InputEventType
local tell = dialogs.tell

local function changed()
	tell("changed")
end

local function root(options: { any }): any
	local made = Table.new()
	made:setFillParent(true)
	Core.scene:add(made)
	for _, option in options do
		option:build(made)
	end
	return made
end

-- A press on an element, this far across it.
local function touch(e: any, key: any, across: number)
	local at = e:localToStageCoordinates(Vec2.new(e:getWidth() * across, e:getHeight() / 2))
	local x, y = math.modf(at.x), math.modf(at.y)
	Core.scene:touchDown(x, y, 0, key)
	tell("|")
	Core.scene:touchUp(x, y, 0, key)
end

-- The nth element of a class, from 0.
local function nth(class: any, n: number): any
	local i = 0
	while screens.element(i) ~= nil do
		if Obj.instanceOf(screens.element(i), class) then
			if n == 0 then
				return screens.element(i)
			end
			n -= 1
		end
		i += 1
	end
	error("no such element")
end

local function sliders()
	local value = { 30.253999710083008, 0.5, 2 }
	local ops: { [string]: (number) -> () } = {}
	for i = 1, 3 do
		ops[`slide{i - 1}`] = function(v)
			nth(Slider, i - 1):setValue(v)
		end
		ops[`touch{i - 1}`] = function(v)
			touch(nth(Slider, i - 1), KeyCode.mouseLeft, v)
		end
		ops[`set{i - 1}`] = function(v)
			value[i] = v
		end
	end
	dialogs.play("sliders", function()
		local options = {}
		for i = 1, 3 do
			local function get(): number
				return value[i]
			end
			local function set(v: number)
				value[i] = v
				tell(`{i - 1}={screens.bits(v)}`)
			end
			options[i] = if i == 2
				then FilterOption.SliderOption.new("scale", get, set, 0, 1)
				else FilterOption.SliderOption.new("octaves", get, set, i - 1, 40, if i == 1 then 1 else 0.5)
			options[i].changed = changed
		end
		options[3].displayField = false
		assert.equal(Vars.updateEditorOnChange, false)
		local made = root({ options[1], options[2] })
		Vars.updateEditorOnChange = true
		options[3]:build(made)
		Vars.updateEditorOnChange = false
	end, ops, vectors)
end

local function toggles()
	local value = { true, false }
	dialogs.play("toggles", function()
		local options = {}
		for i = 1, 2 do
			options[i] = FilterOption.ToggleOption.new(if i == 1 then "rotate" else "loop", function(): boolean
				return value[i]
			end, function(v: boolean)
				value[i] = v
				tell(`{i - 1}={v}`)
			end)
			options[i].changed = changed
		end
		root(options)
	end, {
		touch = function(v)
			touch(nth(CheckBox, v), KeyCode.mouseLeft, 0.5)
		end,
	}, vectors)
end

local CLIPS = { "no such block", "cliff", "copper-wall", "air", "deep-water" }

-- A picker of this many blocks, air first, or of the first dozen without it.
local function blocks(case: string, many: number)
	maptiles.withContent()
	local value: any = if many == 0 then Blocks.stone else Blocks.air
	local clipboard: string? = nil
	local icons, ui = {}, Vars.ui
	local function button(key: any): (number) -> ()
		return function()
			touch(nth(Button, 0), key, 0.5)
		end
	end
	local function picked(i: number): any
		for _, child in Core.scene.root:getChildren() do
			if child.cont ~= nil then
				return child.cont:getChildren():first():getWidget():getChildren():get(i)
			end
		end
		error("no dialog")
	end
	local ok, why = pcall(dialogs.play, case, function()
		for _, block in Vars.content:blocks() do
			if block.id < 120 then
				icons[block] = { block.uiIcon }
				block.uiIcon = Core.atlas:find(`block-{block.name}-ui`)
			end
		end
		function scenes.app.getClipboardText(_: any): string?
			return clipboard
		end
		function scenes.app.setClipboardText(_: any, text: string)
			clipboard = text
			tell("copied:" .. text)
		end
		Vars.ui = {
			showInfoFade = function(_: any, info: string)
				tell(info)
			end,
		}
		local option = FilterOption.BlockOption.new("block", function(): any
			return value
		end, function(b: any)
			value = b
			tell(b.name)
		end, function(b: any): boolean
			if many == 0 then
				return b.id > 0 and b.id < 13
			end
			return b.id < many
		end)
		option.changed = changed
		root({ option })
	end, {
		left = button(KeyCode.mouseLeft),
		middle = button(KeyCode.mouseMiddle),
		right = button(KeyCode.mouseRight),
		clip = function(v: number)
			clipboard = CLIPS[v]
		end,
		pick = function(v: number)
			touch(picked(v), KeyCode.mouseLeft, 0.5)
		end,
		over = function(v: number)
			screens.pointer(picked(v), Type.enter)
		end,
		off = function(v: number)
			screens.pointer(picked(v), Type.exit)
		end,
	}, vectors)
	Vars.ui = ui
	for block, icon in icons do
		block.uiIcon = icon[1]
	end
	if not ok then
		error(why, 0)
	end
end

local function logic()
	local ui = Vars.ui
	local filter = LogicFilter.new()
	local ok, why = pcall(dialogs.play, "logic", function()
		Vars.ui = {
			logic = {
				show = function(_: any, code: string?, executor: any, privileged: boolean, modified: (string) -> ())
					tell(`{code or "null"}{executor == nil}{privileged}`)
					modified(if code == nil then "first" else code .. "+")
				end,
			},
		}
		local options = filter:options()
		for _, option in options do
			option.changed = changed
		end
		root(options)
	end, {
		touch = function(v: number)
			touch(nth(Button, v), KeyCode.mouseLeft, 0.5)
			tell(`{filter.code}{filter.loop}`)
		end,
	}, vectors)
	Vars.ui = ui
	if not ok then
		error(why, 0)
	end
end

-- VectorsMapsFilterOptions.offered.
local function offered()
	maptiles.withContent()
	local core, vars = Core :: any, Vars :: any
	local atlas, headless, icons = core.atlas, vars.headless, {}
	core.atlas = {
		isFound = function(_: any, region: any): boolean
			return region ~= "error"
		end,
	}
	vars.headless = false
	local wrong = {}
	for _, block in Vars.content:blocks() do
		icons[block] = { block.fullIcon }
		block.fullIcon = if block.id % 4 == 3 then "error" else "white"
	end
	local kinds = 0
	for name, digits in vectors.offered do
		kinds += 1
		assert.equal(#digits, Vars.content:blocks().size, name)
		for _, block in Vars.content:blocks() do
			local want = string.sub(digits, block.id + 1, block.id + 1) == "1"
			if (FilterOption :: any)[name](block) ~= want then
				table.insert(wrong, `{name}({block.name})`)
			end
		end
	end
	for block, icon in icons do
		block.fullIcon = icon[1]
	end
	core.atlas, vars.headless = atlas, headless
	assert.equal(kinds, 8)
	assert.none(wrong, "blocks offered")
end

return maptiles.spec({
	["each kind of option offers the blocks with icons that Java's does"] = offered,
	["a slider shows, sets and tells of its value as Java's does"] = sliders,
	["a toggle is Java's"] = toggles,
	["a block is copied, pasted and picked as Java's is"] = function()
		blocks("dozen", 0)
	end,
	["a picker of a hundred blocks fits them, and of more fills the screen"] = function()
		blocks("hundred", 100)
		blocks("more", 101)
	end,
	["a LogicFilter's button opens its code in the logic dialog"] = logic,
})
