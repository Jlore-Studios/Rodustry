--!strict
-- Rodustry: original file (GPL-3.0).
-- For tests/payloadreplay.luau: the operation "launch" of tools/extract/VectorsPayloads.java (Scenario.launch says what it
-- logs). An accelerator with a battery at its right launches a core, as a client that sees all of it does: every sound,
-- effect, bullet and shake of each tick, where the camera is, the image that fades in, and what the launch leaves.
local assert = require("./assert")
local Blocks = require("../src/core/content/Blocks")
local Color = require("../src/core/arc/graphics/Color")
local Camera = require("../src/core/arc/graphics/Camera")
local ContentType = require("../src/core/ctype/ContentType")
local Core = require("../src/core/arc/Core")
local Element = require("../src/core/arc/scene/Element")
local Events = require("../src/core/arc/Events")
local EventType = require("../src/core/game/EventType")
local Fx = require("../src/core/content/Fx")
local GameState = require("../src/core/core/GameState")
local Groups = require("../src/core/gen/Groups")
local MockApplication = require("../src/core/arc/mock/MockApplication")
local MockGraphics = require("../src/core/arc/mock/MockGraphics")
local Num = require("../src/core/java/Num")
local Planets = require("../src/core/content/Planets")
local Scene = require("../src/core/arc/scene/Scene")
local Seq = require("../src/core/arc/struct/Seq")
local Table = require("../src/core/arc/scene/ui/layout/Table")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local Time = require("../src/core/arc/util/Time")
local Universe = require("../src/core/game/Universe")
local Vars = require("../src/core/Vars")

local fromBits, toBits = Num.intBitsToFloat, Num.floatToIntBits
local SOUNDS = { "chargeSound", "constructSound", "launchSound", "lightningSound" }

-- A float as the log has it: its bits, without a sign.
local function bits(value: number): number
	return toBits(value) % 4294967296
end

local function play(op: any, b: any, clock: any)
	local kind = b.block
	local delta = fromBits(op.delta)
	local ui, state = Vars.ui :: any, Vars.state
	local calls: { any } = {}
	local listener: ((any) -> ())? = nil

	function ui.planet.showPlanetLaunch(_self: any, sector: any, candidates: any, cons: (any) -> ())
		table.insert(calls, { "showPlanetLaunch", sector.id, sector.planet.name, candidates.size } :: any)
		listener = cons
	end
	local heard: { any } = {}
	for _, name in SOUNDS do
		kind[name] = {
			at = function(_self: any, at: any, pitch: number?, volume: number?)
				table.insert(heard, { name, bits(at.x), bits(at.y), bits(pitch or 1), bits(volume or 1) } :: any)
			end,
		}
	end
	local effects: { [any]: string } = {}
	for name, effect in Fx :: any do
		if type(effect) == "table" then
			effects[effect] = name
		end
	end

	-- The Renderer's own, over the time that the log gives.
	local renderer: any = Vars.renderer
	local time, launching, shook, shakeTime = 0, false, 0, 0
	function renderer.getLandTime(_self: any): number
		return time
	end
	function renderer.getLandTimeIn(_self: any): number
		local fin = Num.f32(time / b:launchDuration())
		return if launching then fin else Num.f32(1 - fin)
	end
	function renderer.isLaunching(_self: any): boolean
		return launching
	end
	function renderer.shake(_self: any, intensity: number, duration: number)
		shook, shakeTime = math.max(shook, intensity), math.max(shakeTime, duration)
	end
	function renderer.showLaunch(_self: any, animator: any)
		table.insert(calls, { "showLaunch" } :: any)
		launching = true
		time = animator:launchDuration()
		animator:beginLaunch(true)
	end
	local breach = Vars.content:getByName(ContentType.block, "breach")
	-- The planet's own is a core, which is always unlocked.
	Planets.erekir.unlockedOnLand:add(breach)
	local control: any = (Vars :: any).control
	function control.playSector(_self: any, sector: any)
		local universe: any = Vars.universe
		local items: { any } = {}
		for _, stack in universe:getLaunchResources():toSeq() do
			table.insert(items, { stack.item.name, stack.amount } :: any)
		end
		local loadout = universe:getLastLoadout()
		table.insert(
			calls,
			{
				"playSector",
				sector.id,
				sector.planet.name,
				items,
				loadout.tiles:first().block.name,
				loadout.tiles.size,
				loadout.width,
				loadout.height,
				breach.unlocked,
				Core.settings:has("lastloadout-core-shard"),
			} :: any
		)
	end

	Time.setDeltaProvider(function(): number
		return delta
	end)
	-- What it schedules by the wall clock, run by hand at its time as the harness does.
	local task: any = nil
	Time.runTask = function(delayTicks: number, r: () -> ()): any
		task = { due = Num.f32(delayTicks / 60), run = r }
		return task
	end
	Core.settings:put("lastloadout-core-shard", "old")
	local used = false
	local function use()
		used = true
	end
	Events.run(EventType.Trigger.acceleratorUse, use)

	-- Not built, short of power, just short, idle, with just enough, and with more.
	local graph = b.power.graph
	local function charge(status: number)
		for _, battery in graph.batteries do
			battery.power.status = status
		end
	end
	charge(Num.f32(0.8))
	assert.equal(bits(graph:getBatteryStored()), op.needs, "what the batteries hold")
	b.block.powerBufferRequirement = graph:getBatteryStored()
	for i, opened in op.opened do
		b.progressField = fromBits(opened[1])
		charge(fromBits(opened[2]))
		b.efficiency = fromBits(opened[3])
		used = false
		b:buildConfiguration(nil)
		assert.equal({ b:canLaunch(), used, listener ~= nil }, { opened[4], opened[5], opened[6] }, `opened {i}`)
		if b:canLaunch() then
			assert.equal(b:getCursor().name, opened[7], `the cursor {i}`)
		end
	end
	-- A launch that can't happen any more, then one that does.
	local target = Planets.erekir.sectors:get(10)
	local pick = listener :: (any) -> ()
	b.progressField = 0.5
	pick(target)
	b.progressField = 1
	local carried = b.items:total()
	pick(target)
	assert.equal({
		carried,
		b.items:total(),
		bits(b.progressField),
		bits(graph:getBatteryStored()),
		b.launching,
		bits(b.cloudSeed),
	}, op.begun, "begun")
	assert.equal(bits(task.due), op.due, "when it arrives")
	local children = Core.scene.root:getChildren()
	local image = children:peek()
	assert.equal({ image.touchableField.name, image.fillParent, bits(image.color.a) } :: { any }, op.fade, "the image")
	Core.scene:add(Element.new())

	time = b:launchDuration()
	for i, tick in op.ticks do
		clock.tick += 1
		Time.update()
		if task ~= nil and b:launchDuration() - time >= Num.f32(task.due * 60) then
			task.run()
			task = nil
		end
		b:updateLaunch()
		local zoom = b:zoomLaunch()
		local position = Core.camera.position
		local cx, cy = position.x, position.y
		position:setZero()
		Core.scene:act(Num.f32(delta / 60))
		local now = heard
		heard = {}
		for _, e in Groups.effect:copy(Seq.new()) do
			local points: { number } = {}
			if Seq.instanceOf(e.data) then
				for _, at in e.data do
					table.insert(points, bits(at.x))
					table.insert(points, bits(at.y))
				end
			end
			table.insert(
				now,
				{ effects[e.effect], bits(e.x), bits(e.y), bits(e.rotation), e.color:rgba() % 4294967296, points } :: any
			)
			e:remove()
		end
		for _, shot in Groups.bullet:copy(Seq.new()) do
			table.insert(
				now,
				{ "bullet", bits(shot.x), bits(shot.y), bits(shot:rotation()), bits(shot.damage), shot.team.id } :: any
			)
			shot:remove()
		end
		if shook ~= 0 then
			table.insert(now, { "shake", bits(shook), bits(shakeTime) } :: any)
		end
		shook, shakeTime = 0, 0
		assert.equal(#now, #tick[1], `tick {i}: how much happens`)
		for k, what in now do
			assert.equal(what, tick[1][k], `tick {i}, {k}`)
		end
		local alpha: any = if image.parent == nil then "null" else bits(image.color.a)
		assert.equal({
			bits(b.launchTime),
			bits(zoom),
			bits(cx),
			bits(cy),
			alpha,
			b.launching,
			image:getZIndex(),
			ui.over:getZIndex(),
		}, { tick[2], tick[3], tick[4], tick[5], tick[6], tick[7], tick[8], tick[9] }, `tick {i}`)
		time = Num.f32(time - delta)
	end
	assert.equal(calls, op.calls, "whom it called")
	b:endLaunch()
	-- The image stays for a moment.
	local stays = 0
	while image.parent ~= nil do
		Core.scene:act(Num.f32(delta / 60))
		stays += 1
	end
	assert.equal({ b.launching, bits(b.launchTime), stays } :: { any }, op.ended, "ended")

	-- One that lands does nothing, and the menu takes the image away.
	b:beginLaunch(false)
	local landing = b.launching
	b:beginLaunch(true)
	image = children:peek()
	Core.scene:act(Num.f32(0.1))
	local shown, under = image.parent ~= nil, image:getZIndex() < ui.over:getZIndex()
	state:set(GameState.State.menu)
	Core.scene:act(Num.f32(0.1))
	local gone = image.parent == nil
	state:set(GameState.State.playing)
	b:endLaunch()
	assert.equal({ landing, shown, under, gone, b.launching }, op.after, "after")
	Time.clear()
	Events.remove(EventType.Trigger.acceleratorUse, use)
	for _, e in Groups.effect:copy(Seq.new()) do
		e:remove()
	end
end

return function(op: any, b: any, clock: any)
	local kind = b.block
	local vars: any = Vars
	local core = table.clone(Core)
	local renderer, control, ui, universe = Vars.renderer, vars.control, Vars.ui, Vars.universe
	-- Dust has its floor's color, brightened.
	local floor = (Blocks.stone :: any).mapColor
	local map = floor:cpy()
	floor:set(Color.new():rgba8888(0x61473dff))
	local requirement, runTask, sounds = kind.powerBufferRequirement, Time.runTask, {}
	for _, name in SOUNDS do
		sounds[name] = kind[name]
	end

	Core.camera = Camera.new()
	Core.camera.width, Core.camera.height = 10000, 10000
	Core.atlas = TextureAtlas.new()
	Core.atlas:addRegion("white", Texture.new("white", 1, 1), 0, 0, 1, 1)
	Core.app = MockApplication.new()
	Core.graphics = MockGraphics.new()
	Core.scene = Scene.new()
	Vars.renderer = { enableEffects = true } :: any
	Vars.universe = Universe.new()
	-- What is selected isn't the accelerator, so it hides nothing.
	local config = {
		getSelected = function() end,
		hideConfig = function()
			error("hidden", 0)
		end,
	}
	vars.control = { input = { config = config } }
	local over = Table.new()
	Core.scene:add(over)
	Vars.ui = {
		over = over,
		planet = {},
		loadfrag = {
			toFront = function(_self: any)
				over:toFront()
			end,
		},
	} :: any
	Vars.headless = false

	local ok, err = xpcall(play, function(message: any): string
		return `{message}\n{debug.traceback()}`
	end, op, b, clock)

	Vars.headless = true
	floor:set(map)
	kind.powerBufferRequirement, Time.runTask = requirement, runTask
	for _, name in SOUNDS do
		kind[name] = sounds[name]
	end
	for _, name in { "app", "camera", "atlas", "graphics", "scene" } do
		(Core :: any)[name] = (core :: any)[name]
	end
	Vars.renderer, vars.control, Vars.ui, Vars.universe = renderer, control, ui, universe
	local land = Planets.erekir.unlockedOnLand
	if land:peek().name == "breach" then
		land:pop():clearUnlock()
	end
	if not ok then
		error(err, 0)
	end
end
