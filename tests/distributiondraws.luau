--!strict
-- Rodustry: original file (GPL-3.0).
-- For tests/distributionreplay.luau: the "draws" of a log, which are what tools/extract/VectorsDistribution.java's View
-- saw upstream's buildings draw, and what placing one of the blocks shows. Draws the same on the port's buildings and
-- compares the lists (tests/drawn.luau).
local Block: any = require("../src/core/world/Block")
local BaseDrawable: any = require("../src/core/arc/scene/style/BaseDrawable")
local Blocks: any = require("../src/core/content/Blocks")
local BuildPlan: any = require("../src/core/entities/units/BuildPlan")
local Camera: any = require("../src/core/arc/graphics/Camera")
local check = require("./assert")
local Color = require("../src/core/arc/graphics/Color")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local drawn = require("./drawn")
local DrawList = require("../src/view/DrawList")
local InputHandler: any = require("../src/core/input/InputHandler")
local Layer = require("../src/core/graphics/Layer")
local Lines = require("../src/core/arc/graphics/g2d/Lines")
local Liquid = require("../src/core/type/Liquid")
local MirrorFilter = require("../src/core/maps/filters/MirrorFilter")
local Num = require("../src/core/java/Num")
local QuadTree: any = require("../src/core/arc/math/geom/QuadTree")
local Rect: any = require("../src/core/arc/math/geom/Rect")
local Seq: any = require("../src/core/arc/struct/Seq")
local Sprites = require("../src/view/Sprites")
local Team = require("../src/core/game/Team")
local Texture: any = require("../src/core/arc/graphics/Texture")
local Time = require("../src/core/arc/util/Time")
local UnlockableContent: any = require("../src/core/ctype/UnlockableContent")
local Vars: any = require("../src/core/Vars")

local distributiondraws = {}

local atlas: any = nil
local frames: { { any } } = {}

-- Gives the lane's blocks and what they carry their regions, as View.load does. The rest of the game leaves the atlas
-- unset, so it is only there meanwhile. extra is the replay's own block, in no content loader.
function distributiondraws.load(extra: any)
	atlas = Sprites.atlas()
	local saved = Core.atlas
	Core.atlas = atlas
	for i, kind in { "liquid", "gas" } do
		frames[i] = {}
		for j = 1, Liquid.animationFrames do
			frames[i][j] = atlas:find(`fluid-{kind}-{j - 1}`)
		end
	end
	for _, item in Vars.content:items() do
		-- Item's own only adds an animated icon's frames, which nothing here has.
		UnlockableContent.loadIcon(item)
	end
	for _, liquid in Vars.content:liquids() do
		liquid:loadIcon()
	end
	local function load(block: any)
		block:loadIcon()
		-- A mass driver also loads its bolt, whose drawing is the bullets lane's: nothing here draws one.
		if block.bullet ~= nil then
			Block.load(block)
		else
			block:load()
		end
	end
	for _, block in Vars.content:blocks() do
		if distributiondraws.mine(block) then
			load(block)
		end
	end
	if extra ~= nil then
		load(extra)
		-- It has no sprites of its own.
		extra.bottomRegion, extra.topRegion = atlas:find("duct-router"), atlas:find("duct-router-top")
	end
	Core.atlas = saved
end

local FOLDERS = { "distribution", "storage", "sandbox" }
local classes: { [any]: boolean }? = nil

-- Whether the block's class is this lane's. A power source's drawing is PowerNode's, the power lane's.
function distributiondraws.mine(block: any): boolean
	if classes == nil then
		local found: { [any]: boolean } = {}
		for _, folder in FOLDERS do
			for _, name in distributiondraws.names[folder] do
				found[(require :: any)(`../src/core/world/blocks/{folder}/{name}`)] = true
			end
		end
		classes = found
	end
	return (classes :: any)[getmetatable(block)] == true
end

distributiondraws.names = {
	distribution = {
		"ArmoredConveyor",
		"BufferedItemBridge",
		"Conveyor",
		"DirectionLiquidBridge",
		"DirectionalUnloader",
		"Duct",
		"DuctBridge",
		"DuctJunction",
		"DuctRouter",
		"ItemBridge",
		"Junction",
		"MassDriver",
		"OverflowDuct",
		"OverflowGate",
		"Router",
		"Sorter",
		"StackConveyor",
		"StackRouter",
	},
	storage = { "CoreBlock", "StorageBlock", "Unloader" },
	sandbox = { "ItemSource", "ItemVoid", "LiquidSource", "LiquidVoid", "PowerVoid" },
} :: { [string]: { string } }

local CALLS: { [string]: (any) -> () } = {
	landed = function(core: any)
		local was = core.thrusterTime
		core.thrusterTime = Num.f32(0.45)
		core:draw()
		core.thrusterTime = was
	end,
	drawLandingThrusters = function(core: any)
		Draw.alpha(0.8)
		core:drawLandingThrusters(13, -4, 200.5, Num.f32(0.35))
	end,
}

-- Runs body in a view of the game: the batch, the atlas, the renderer, a player of team sharded, and the building whose
-- settings it has open.
local function viewed(body: (any, { any }) -> ())
	local list = DrawList.new()
	local selected: { any } = {}
	local config = {}
	function config.isShown(_self: any): boolean
		return selected[1] ~= nil
	end
	function config.getSelected(_self: any): any
		return selected[1]
	end
	local player = {}
	function player.team(_self: any): any
		return Team.sharded
	end
	local lights = {}
	function lights.add(_self: any, x: number, y: number, radius: number, color: any, opacity: number)
		Draw.color(color, opacity)
		Draw.rect("circle-shadow", x, y, radius, radius)
	end

	-- The lasers of the power nodes in reach, which no log has where it places a block that uses power.
	local drawPotentialLinks = Block.drawPotentialLinks
	Block.drawPotentialLinks = function() end
	local batch, savedAtlas, scl = Core.batch, Core.atlas, Draw.sclField
	local renderer, savedPlayer, control = Vars.renderer, Vars.player, Vars.control
	Core.batch, Core.atlas = list, atlas
	Vars.renderer = { lights = lights, fluidFrames = frames }
	Vars.player, Vars.control = player, { input = { config = config } }
	local layer = Draw.z()
	Draw.sclField = 0.25

	local ok, err = pcall(body, list, selected)

	Draw.reset()
	Draw.z(layer)
	Draw.sclField = scl
	Core.batch, Core.atlas = batch, savedAtlas
	Vars.renderer, Vars.player, Vars.control = renderer, savedPlayer, control
	Block.drawPotentialLinks = drawPotentialLinks
	if not ok then
		error(err, 0)
	end
end

-- What a job draws, and then a sprite and a line (View.drawn), against Java's.
local function compare(list: any, what: string, want: { any }, job: () -> ())
	Draw.reset()
	Draw.blend()
	Draw.z(Layer.block)
	list:begin()
	job()
	Draw.rect("router", 1, 2)
	Lines.line(3, 4, 5, 6)
	local difference = drawn.difference(list, want)
	if difference ~= nil then
		error(`{what}: {difference}`, 0)
	end
end

function distributiondraws.run(op: any)
	viewed(function(list: any, selected: { any })
		for _, entry in op.builds do
			local x, y = entry[1], entry[2]
			local build = assert(Vars.world:build(x, y), `no building at {x}, {y}`)
			for _, call in entry[3] do
				local name = call[1]
				compare(list, `{build.block.name} at {x}, {y}, {name}`, call[2], function()
					if CALLS[name] ~= nil then
						CALLS[name](build)
					else
						build[name](build)
					end
				end)
			end
		end
		for _, entry in op.places do
			local name, x, y, rotation = entry[1], entry[2], entry[3], entry[4]
			selected[1] = if entry[7] then Vars.world:build(entry[5], entry[6]) else nil
			compare(list, `{name} placed at {x}, {y}, {rotation}`, entry[8], function()
				Vars.content:block(name):drawPlace(x, y, rotation, true)
			end)
		end
	end)
end

-- What MirrorFilter's guides draw (mirrorguides.json), and the rectangle each preview's map takes.
function distributiondraws.guides(cases: { any }, float: (number) -> number)
	viewed(function(list: any)
		for i, case in cases do
			local filter = MirrorFilter.new()
			filter.angle, filter.axisX, filter.axisY = case.angle, float(case.axis[1]), float(case.axis[2])
			-- An Image, as far as the guide asks.
			local drawable = BaseDrawable.new()
			drawable:setMinWidth(float(case.min[1]))
			drawable:setMinHeight(float(case.min[2]))
			local image = {
				x = float(case.image[1]),
				y = float(case.image[2]),
				getWidth = function(_self: any): number
					return float(case.image[3])
				end,
				getHeight = function(_self: any): number
					return float(case.image[4])
				end,
				getDrawable = function(_self: any): any
					return drawable
				end,
			}
			local rect = Rect.new()
			MirrorFilter.getDrawRect(image, rect)
			check.equal({ rect.x, rect.y, rect.width, rect.height }, {
				float(case.rect[1]),
				float(case.rect[2]),
				float(case.rect[3]),
				float(case.rect[4]),
			}, `rectangle {i}`)
			compare(list, `guide {i}`, case.drawn, function()
				filter:draw(image)
			end)
		end
	end)
end

-- What a core draws as it launches and lands, where the camera goes, and when it throws up dust (Scenario.launch).
function distributiondraws.launch(op: any, core: any, float: (number) -> number, look: (() -> ()) -> ())
	local camera, assets, delta = Core.camera, Core.assets, Time.delta
	local floor: any = Blocks.stone.mapColor
	local floorWas = Color.new(floor)
	local cloudColor = (Vars.state.rules :: any).cloudColor
	local ok, err = pcall(viewed, function(list: any)
		local renderer: any = Vars.renderer
		local launching, time, display = false, 0, 1
		-- The Renderer's own.
		function renderer.isLaunching(_self: any): boolean
			return launching
		end
		function renderer.getDisplayScale(_self: any): number
			return display
		end
		function renderer.getLandTimeIn(_self: any): number
			local fin = Num.f32(time / core:launchDuration())
			return if launching then fin else Num.f32(1 - fin)
		end
		Core.camera = Camera.new()
		Core.camera.width, Core.camera.height = 480, 270
		Core.assets = {
			get = function(_self: any, name: string): any
				return Texture.new(name, 256, 256)
			end,
		}
		for i, show in op.shows do
			launching, time, display = show[1], float(show[2]), float(show[3])
			core.cloudSeed = float(show[4])
			cloudColor:set(Color.new():rgba8888(show[5]))
			Core.camera.position:set(op.x * 8 - 5, op.y * 8 + 11)
			compare(list, `launch {i}`, show[9], function()
				core:drawLaunch()
			end)
			local zoom, position = core:zoomLaunch(), Core.camera.position
			check.equal(
				{ zoom, position.x, position.y },
				{ float(show[6]), float(show[7]), float(show[8]) },
				`zoom {i}`
			)
		end
		launching = false
		Time.delta = Num.f32(1.3)
		-- The dust has the floor's color.
		floor:set(Color.new():rgba8888(0x4a5a6cff))
		time = core:launchDuration()
		for i, timer in op.timers do
			look(function()
				core:updateLaunch()
			end)
			check.equal(core.landParticleTimer, float(timer), `dust {i}`)
			time -= 4
		end
	end)
	Core.camera, Core.assets, Time.delta = camera, assets, delta
	cloudColor:set(0, 0, 0, 0)
	floor:set(floorWas)
	if not ok then
		error(err, 0)
	end
end

-- InputHandler's QueryEachable: a tree of the plans, which finds by place, or a list, which looks at them all.
local function queryEachable(plans: { any }, inTree: boolean): any
	local tree: any = nil
	if inTree then
		tree = QuadTree.new(Rect.new(0, 0, Vars.world:unitWidth(), Vars.world:unitHeight()))
		for _, plan in plans do
			tree:insert(plan)
		end
	end
	return InputHandler.QueryEachable.new(tree, if inTree then {} else { Seq.with(table.unpack(plans)) })
end

-- What plans draw (View.plans). configValue reads a plan's configuration.
function distributiondraws.plans(op: any, configValue: (any) -> any)
	viewed(function(list: any)
		local plans: { any } = {}
		for i, entry in op.plans do
			plans[i] = BuildPlan.new(entry[2], entry[3], entry[4], Vars.content:block(entry[1]), configValue(entry[6]))
			plans[i].worldContext = entry[5]
		end
		local eachable = queryEachable(plans, op.tree)
		for i, plan in plans do
			compare(list, `plan {i - 1}, {plan.block.name} at {plan.x}, {plan.y}`, op.draws[i], function()
				plan.block:drawPlanRegion(plan, eachable)
				plan.block:drawPlanConfigTop(plan, eachable)
			end)
		end
	end)
end

return distributiondraws
