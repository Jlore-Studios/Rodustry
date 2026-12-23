--!strict
-- Rodustry: original file (GPL-3.0).
-- The corner's minimap, the wave editor's graph and what UI.loadSync sets up against upstream's (data/upstream/vectors/uimaps.json, by
-- tools/extract/VectorsUiMaps.java, whose header says what the steps are).

local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local scenes = require("../../scenes")
local screens = require("../../screens")
local stages = require("../../stages")
local Actions = require("../../../src/core/arc/scene/actions/Actions") :: any
local ClickListener = require("../../../src/core/arc/scene/event/ClickListener") :: any
local Color = require("../../../src/core/arc/graphics/Color")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local Core = require("../../../src/core/arc/Core") :: any
local Dialog = require("../../../src/core/arc/scene/ui/Dialog") :: any
local Draw = require("../../../src/core/arc/graphics/g2d/Draw") :: any
local Font = require("../../../src/core/arc/graphics/g2d/Font") :: any
local Fonts = require("../../../src/core/ui/Fonts") :: any
local InputEvent = require("../../../src/core/arc/scene/event/InputEvent")
local InputMultiplexer = require("../../../src/core/arc/input/InputMultiplexer") :: any
local Interp = require("../../../src/core/arc/math/Interp")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local Minimap = require("../../../src/core/ui/Minimap")
local Obj = require("../../../src/core/java/Obj")
local ScissorStack = require("../../../src/core/arc/graphics/g2d/ScissorStack") :: any
local Settings = require("../../../src/core/arc/Settings")
local Sounds = require("../../../src/core/gen/Sounds") :: any
local SpawnGroup = require("../../../src/core/game/SpawnGroup") :: any
local Styles = require("../../../src/core/ui/Styles") :: any
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion")
local Throwable = require("../../../src/core/java/Throwable")
local Tiles = require("../../../src/core/world/Tiles")
local Time = require("../../../src/core/arc/util/Time")
local Tmp = require("../../../src/core/arc/util/Tmp")
local Tooltip = require("../../../src/core/arc/scene/ui/Tooltip") :: any
local Vars = require("../../../src/core/Vars") :: any
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local WaveGraph = require("../../../src/core/editor/WaveGraph")

local vectors = json.decode(fs.readFile("data/upstream/vectors/uimaps.json"))

local BUNDLE = {
	["waves.units.hide"] = "ab",
	["waves.units.show"] = "ba c",
	["wavemode.counts"] = "a",
	["wavemode.totals"] = "bb",
	["wavemode.health"] = "cab",
}

local tell, bits = stages.tell, screens.bits
local enter = InputEvent.InputEventType.enter

-- Where what is drawn now shows.
local function clip(): any
	local view = ScissorStack.getViewport()
	return bits(view.x, view.y, view.width, view.height)
end

local function play(case: string, build: (any) -> (), act: (number) -> (), ops: stages.Ops?)
	local at = scenes.pointer
	local left, right = KeyCode.mouseLeft, KeyCode.mouseRight
	local all: stages.Ops = {
		clip = function()
			tell("clip", clip())
		end,
		mouse = function(n)
			at.x, at.y = n // 1000, n % 1000
		end,
		move = function()
			Core.scene:mouseMoved(at.x, at.y)
			local hit = Core.scene:hit(at.x, at.y, true)
			if hit ~= nil then
				local event = InputEvent.new()
				event.type = enter
				event.pointer = -1
				hit:fire(event)
			end
			Core.scene:act(0.1)
		end,
		wheel = function(n)
			tell(Core.scene:scrolled(0, n))
		end,
		hold = function(n)
			at.held = n > 0
		end,
		right = function()
			tell(Core.scene:touchDown(at.x, at.y, 0, right))
		end,
		unright = function()
			tell(Core.scene:touchUp(at.x, at.y, 0, right))
		end,
		nth = function(n)
			stages.press(nil, n)
		end,
	}
	for pointer, suffix in { [0] = "", [1] = "2" } do
		all["down" .. suffix] = function()
			tell(Core.scene:touchDown(at.x, at.y, pointer, left))
		end
		all["drag" .. suffix] = function()
			tell(Core.scene:touchDragged(at.x, at.y, pointer))
		end
		all["up" .. suffix] = function()
			tell(Core.scene:touchUp(at.x, at.y, pointer, left))
		end
	end
	for name, op in ops or {} :: stages.Ops do
		all[name] = op
	end
	stages.play(vectors, BUNDLE, vectors.cases[case], function(root)
		Time.clear()
		for _ = 1, 20 do
			Time.update()
		end
		at = scenes.pointer
		at.x, at.y = 0, 0
		at.mouseReturn = Vec2.new()
		Core.settings = Settings.new()
		Vars.world = {
			tiles = Tiles.new(20, 10),
			width = function(self: any): number
				return self.tiles.width
			end,
			height = function(self: any): number
				return self.tiles.height
			end,
		}
		build(root)
	end, act, all, {})
end

local tests: { [string]: () -> () } = {}

for case, mobile in { minimap = false, ["minimap mobile"] = true } do
	tests[`the {case} is Java's`] = function()
		local region: any, texture: any = nil, nil
		local alpha = 1
		local page: any = nil
		local control = Vars.control
		local ok, e = pcall(play, case, function(root)
			page = Core.atlas:find("whiteui").texture
			Vars.mobile = mobile
			Vars.renderer = {
				minimap = {
					getRegion = function()
						return region
					end,
					getTexture = function()
						return texture
					end,
					zoomBy = function(_: any, amount: number)
						tell("zoomBy", bits(amount))
					end,
					setZoom = function(_: any, amount: number)
						tell("setZoom", bits(amount))
					end,
					drawEntities = function(_: any, x: number, y: number, w: number, h: number, fullView: boolean)
						tell("drawEntities", bits(x, y, w, h), fullView, bits(Draw.getColor().a), clip())
						Draw.rect("whiteui", x, y, 5, 6)
					end,
				},
			}
			Vars.control = {
				input = {
					panCamera = function(_: any, position: any)
						tell("panCamera", bits(position.x, position.y))
					end,
				},
			}
			Vars.ui.minimapfrag = {
				toggle = function()
					tell("toggle")
				end,
			}
			root:left():bottom():add(Minimap.new()):pad(7.3)
			root:update(function()
				root.color.a = alpha
			end)
		end, function(n)
			if n == 0 then
				region = nil
			elseif n == 1 then
				region = TextureRegion.newInt(page, 100, 50, 300, 200)
			elseif n == 2 then
				texture = page
			elseif n == 3 or n == 4 then
				alpha = if n == 3 then 0.5 else 1
			elseif n == 5 then
				Vars.world.tiles = Tiles.new(70, 130)
			end
		end)
		Vars.renderer, Vars.control = nil, control
		if not ok then
			error(e, 0)
		end
	end
end

for kind, case in { "graph empty", "graph", "graph large" } do
	tests[`the {case} is Java's`] = function()
		-- its own content, since an earlier spec's may have been through init, which adds a unit, and a unit's color is its
		-- part of them all
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
		local graph: any = nil
		local had = {}
		local large = kind == 3
		local names = if kind == 1 then {} else { "dagger", "flare", "mace", "zenith", "dagger" }
		local ok, e = pcall(play, case, function(root)
			local data = Fonts.outline:getData()
			for i = 0, 9 do
				data:setGlyph(48 + i, data:getGlyph(string.byte("abcxMFEabc", i + 1)))
			end
			Tmp.c1:set(Color.white)
			graph = WaveGraph.new()
			root:add(graph):size(560.3, if large then 300 else 400)
			for n, name in names do
				local i, unit = n - 1, Vars.content:unit(name)
				if had[unit] == nil then
					had[unit] = { unit.uiIcon }
				end
				unit.uiIcon = Core.atlas:find(name)
				local group = SpawnGroup.new(unit)
				group.begin = i * 2
				group["end"] = if large then 30 + i else SpawnGroup.never
				group.unitScaling = 1 + i
				group.unitAmount = if large then 13 * (i + 1) else 1 + i
				group.spacing = 1 + i % 3
				group.max = if large then 4000 else 20 + i
				graph.groups:add(group)
			end
		end, function(n)
			if n == 1 then
				graph.groups:removeInt(0)
				graph:rebuild()
			elseif n == 2 then
				Core.scene:resize(500, 420)
			else
				graph.color.a = 0.5
			end
		end, {
			step = function(n)
				tell("step", WaveGraph.nextStep(n))
			end,
			mode = function(n)
				graph:getChildren():peek():getChildren():get(n):fireClick()
			end,
		})
		for unit, icon in had do
			unit.uiIcon = icon[1]
		end
		if not ok then
			error(e, 0)
		end
	end
end

for case, mobile in { load = false, ["load mobile"] = true } do
	tests[`what UI.loadSync sets up is Java's: {case}`] = function()
		local tips: any, hadTips = nil, {}
		local clicked = ClickListener.clickedField
		local uiButton = Sounds.uiButton
		local ok, e = pcall(play, case, function()
			tips = Tooltip.Tooltips.getInstance()
			hadTips = table.clone(tips)
			Vars.mobile = mobile
			local def, outline = Fonts.def, Fonts.outline
			def:getData().markupEnabled, outline:getData().markupEnabled = false, false
			def:setOwnsTexture(true)
			def:setUseIntegerPositions(false)
			outline:setUseIntegerPositions(false)
			Core.assets = {
				getAll = function(_: any, class: any, out: any): any
					tell("all", if class == Font then "Font" else "?")
					out:add(def)
					return out
				end,
			}
			scenes.pointer.inputMultiplexer = InputMultiplexer.new()
			local screen = scenes.screen
			screen.width, screen.height = 700, 500
			function screen.getSafeInsets(): { number }
				return { 1, 2, 3, 4 }
			end
			function screen.newCursorString(_: any, name: string, scale: number): any
				tell("cursor", name, scale)
				return nil
			end
		end, function(n)
			if n == 0 then
				local before = tips.offsetY
				local processors = Core.input:getInputProcessors().size
				Vars.ui:loadSync()
				local def, outline, scene = Fonts.def, Fonts.outline, Core.scene
				tell(def:getData().markupEnabled, outline:getData().markupEnabled, def:ownsTexture())
				tell(def:usesIntegerPositions(), outline:usesIntegerPositions())
				local now = Core.input:getInputProcessors()
				tell(bits(tips.offsetY - before), tips.animations, now.size - processors, now:peek() == scene)
				tell(bits(scene:getWidth(), scene:getHeight(), scene.marginLeft, scene.marginRight))
				tell(bits(scene.marginTop, scene.marginBottom))
			elseif n == 1 then
				Dialog.new("abc"):show()
			elseif n == 2 then
				Core.scene:getDialog():hide()
			elseif n == 3 then
				local shown = tips:create("ab"):getContainer()
				shown:pack()
				tell(shown:getBackground() == Styles.black8, bits(shown:getWidth(), shown:getHeight()))
				tell(shown:getChildren():first():getText())
			elseif n == 4 then
				Core.settings.errorHandler(Throwable.new("java.lang.RuntimeException", "a"))
			elseif n == 5 then
				Sounds.uiButton = {
					play = function()
						tell("click")
					end,
				}
				ClickListener.clickedField()
			end
			for _, x in Core.scene.root:getChildren() do
				tell(Obj.instanceOf(x, Dialog), bits(x.color.a, x.x, x.y, x:getWidth(), x:getHeight()))
			end
		end)
		for name, had in hadTips do
			tips[name] = had
		end
		ClickListener.clickedField, Sounds.uiButton = clicked, uiButton
		-- Dialog's own.
		Dialog.setShowAction(function()
			return Actions.sequence(Actions.alpha(0), Actions.fadeIn(0.4, Interp.fade))
		end)
		Dialog.setHideAction(function()
			return Actions.fadeOut(0.4, Interp.fade)
		end)
		if not ok then
			error(e, 0)
		end
	end
end

return keep({ Vars, Core }, tests)
