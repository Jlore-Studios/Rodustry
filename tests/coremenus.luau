--!strict
-- Rodustry: original file (GPL-3.0).
-- For tests/payloadreplay.luau: the operations of tools/extract/VectorsDistribution.java's Menus, which show a core as a
-- client's player sees it: its unit in its stats, the teams it can be set to, and the screen as it lands and launches.
-- prepare makes what they use, beside what tests/blockbars.luau's does.
local Camera = require("../src/core/arc/graphics/Camera")
local Core = require("../src/core/arc/Core")
local Element = require("../src/core/arc/scene/Element")
local Fonts = require("../src/core/ui/Fonts")
local Fx = require("../src/core/content/Fx")
local GameState = require("../src/core/core/GameState")
local Groups = require("../src/core/gen/Groups")
local ImageButton = require("../src/core/arc/scene/ui/ImageButton")
local Label = require("../src/core/arc/scene/ui/Label")
local Num = require("../src/core/java/Num")
local Planets = require("../src/core/content/Planets")
local SectorInfo = require("../src/core/game/SectorInfo")
local Seq = require("../src/core/arc/struct/Seq")
local Stat = require("../src/core/world/meta/Stat")
local Styles = require("../src/core/ui/Styles")
local Table = require("../src/core/arc/scene/ui/layout/Table")
local TextButton = require("../src/core/arc/scene/ui/TextButton")
local Time = require("../src/core/arc/util/Time")
local Vars = require("../src/core/Vars")
local assert = require("./assert")
local blockbars = require("./blockbars")
local blockmenus = require("./blockmenus")

local vars: any = Vars

local coremenus = {}

type Same = (what: string, ours: any, java: any) -> ()

local function bits(value: number): number
	return Num.floatToIntBits(value) % 4294967296
end

-- Runs a function as a client, and puts what a client has back after it.
local function client(run: () -> ())
	local headless, ui, renderer, camera = Vars.headless, vars.ui, vars.renderer, Core.camera
	Vars.headless = false
	local ok, err = xpcall(run, function(message: any): string
		return `{message}\n{debug.traceback()}`
	end)
	Vars.headless, vars.ui, vars.renderer, Core.camera = headless, ui, renderer, camera
	if not ok then
		error(err, 0)
	end
end

-- A list as Java writes one.
local function listed(log: { string }): string
	return `[{table.concat(log, ", ")}]`
end

local function unitStat(op: any, same: Same)
	local block: any = Vars.content:block(op.block)
	local unit, settings, log = block.unitType, Core.settings, {}
	local name, unlocked = unit.localizedName, unit.unlocked
	unit.localizedName, unit.unlocked = op.name, op.unlocked
	settings:put("console", op.console)
	client(function()
		-- Java's stands in the headless game, whose stats are the same.
		Vars.headless = true
		vars.ui = {
			content = {
				show = function(_self: any, content: any)
					table.insert(log, `show {content.name}`)
				end,
			},
		}
		local shown: any = Table.new()
		Core.scene:add(shown)
		block:checkStats()
		for _, stats in block.stats:toMap():values() do
			if stats:containsKey(Stat.unitType) then
				stats:get(Stat.unitType):first()(shown)
			end
		end
		shown:pack()
		Core.scene:act(Num.f32(1 / 60))
		local button = blockmenus.all(shown, TextButton)[1]
		button:fireClick()
		same(`{op.block}'s unit`, { blockmenus.tree(shown), button.visibleField, listed(log) } :: { any }, op.out)
		shown:remove()
	end)
	settings:remove("console")
	unit.localizedName, unit.unlocked = name, unlocked
end

local function teams(op: any, same: Same)
	local core = Vars.world:build(op.x, op.y)
	local shown = Table.new()
	core:buildConfiguration(shown)
	local colors: { number } = {}
	for _, button in blockmenus.all(shown, ImageButton) do
		table.insert(colors, button:getStyle().imageUpColor:rgba() % 4294967296)
	end
	same("the teams' colors", { colors, core:shouldHideConfigure(vars.player) } :: { any }, op.out)
end

local function fade(op: any, same: Same)
	local b: any = Vars.world:build(op.x, op.y)
	local block, rules = b.block, Vars.state.rules :: any
	local landSound, launchSound, told = block.landSound, block.launchSound, vars.showSectorLandInfo
	local log: { string } = {}
	local function sound(name: string): any
		return {
			at = function(_self: any, at: any, pitch: number, volume: number)
				table.insert(log, `{name} {bits(at.x)} {bits(at.y)} {bits(pitch)} {bits(volume)}`)
			end,
		}
	end
	local at: any = if op.sector == -1 then nil else Planets.serpulo.sectors:get(op.sector)
	local info, preset = at and at.info, at and at.preset
	local effects: { [any]: string } = {}
	for name, effect in Fx :: any do
		if type(effect) == "table" then
			effects[effect] = name
		end
	end
	local image: any, over: any
	local ok, err = pcall(client, function()
		block.landSound, block.launchSound = sound("land"), sound("launch")
		local camera = Camera.new()
		camera.width, camera.height = 10000, 10000
		camera.position:set(100, 50)
		Core.camera = camera
		local shook, shakeTime = 0, 0
		vars.renderer = {
			enableEffects = true,
			isLaunching = function(_self: any): boolean
				return op.leaving
			end,
			shake = function(_self: any, intensity: number, duration: number)
				shook, shakeTime = math.max(shook, intensity), math.max(shakeTime, duration)
			end,
		}
		over = Table.new()
		Core.scene:add(over)
		vars.ui = {
			loadfrag = {
				toFront = function(_self: any)
					over:toFront()
				end,
			},
			announce = function(_self: any, text: string, duration: number)
				table.insert(log, string.format("%s for %.1f", text, duration))
			end,
		}
		vars.showSectorLandInfo = op.info
		rules.sector = at
		if at ~= nil then
			at.info = SectorInfo.new()
			at.info.name = `Landing {op.sector}`
			for _, name in op.resources do
				at.info.resources:add(Vars.content:item(name))
			end
			at.preset = if op.preset == "" then nil else { showSectorLandInfo = op.preset == "tells" }
		end
		Time.setDeltaProvider(function(): number
			return 1
		end)
		b.thrusterTime = 0
		b:beginLaunch(op.launching)
		image = Core.scene.root:getChildren():peek()
		Core.scene:add(Element.new())
		same(
			"as it begins",
			{
				image.touchableField.name,
				image.fillParent,
				bits(image.color.a),
				listed(log),
				bits(b.cloudSeed),
			} :: { any },
			op.begun
		)
		table.clear(log)
		for i, tick in op.ticks do
			if i - 1 == op.menuAt then
				Vars.state:set(GameState.State.menu)
			end
			Time.update()
			Core.scene:act(Num.f32(1 / 60))
			for _, e in Groups.effect:copy(Seq.new()) do
				table.insert(log, `{effects[e.effect]} {bits(e.x)} {bits(e.y)} {bits(e.rotation)}`)
				e:remove()
			end
			if shook ~= 0 then
				table.insert(log, `shake {bits(shook)} {bits(shakeTime)}`)
			end
			shook, shakeTime = 0, 0
			assert.equal(
				{
					if image.parent == nil then "null" else bits(image.color.a),
					image:getZIndex() - over:getZIndex(),
					bits(b.thrusterTime),
					listed(log),
				} :: { any },
				tick,
				`tick {i}`
			)
			table.clear(log)
		end
	end)
	Vars.state:set(GameState.State.playing)
	if image ~= nil then
		image:remove()
	end
	if over ~= nil then
		over:remove()
	end
	Time.clear()
	if at ~= nil then
		at.info, at.preset = info, preset
	end
	rules.sector = nil
	block.landSound, block.launchSound, vars.showSectorLandInfo = landSound, launchSound, told
	if not ok then
		error(err, 0)
	end
end

-- The menus' own operation, for blocks that are drawn again as they change.
local plainMenu = blockmenus.ops.menu
local function menu(op: any, same: Same)
	local renderer = vars.renderer
	vars.renderer = {
		blocks = {
			recacheBuilding = function(_self: any, layer: any, tile: any)
				table.insert(blockmenus.log, `redraw {layer.name} {tile.x} {tile.y}`)
			end,
		},
		minimap = {
			update = function(_self: any, tile: any)
				table.insert(blockmenus.log, `map {tile.x} {tile.y}`)
			end,
		},
	}
	local ok, err = pcall(plainMenu, op, same)
	vars.renderer = renderer
	if not ok then
		error(err, 0)
	end
end

local OPS = { menu = menu, unitStat = unitStat, teams = teams, fade = fade } :: { [string]: any }

-- The content is there, and a spec that calls it keeps Core, Fonts, Icon, Styles, Tex and UI.
function coremenus.prepare()
	blockbars.prepare()
	Styles.clearTogglei = blockmenus.button("clearTogglei")
	Styles.grayPanel = blockmenus.drawable("panel")
	local style = TextButton.TextButtonStyle.new()
	style.font = Core.scene:getStyle(Label.LabelStyle).font
	style.up = blockmenus.drawable("bordered")
	Styles.flatBordert = style
	local texts = (Core.bundle :: any):getProperties()
	texts:put("bar.capacity", "holds {0}")
	texts:put("sectors.resources", "Has:")
	Fonts.getUnicodeStr = function(name: string): string
		return if name == "copper" or name == "titanium" then `<{name}>` else ""
	end
	for name, run in OPS do
		blockmenus.ops[name] = run
	end
end

-- Takes what the operations left away again.
function coremenus.clear()
	for name in OPS do
		blockmenus.ops[name] = nil :: any
	end
	blockmenus.ops.menu = plainMenu
	blockbars.clear()
end

return coremenus
