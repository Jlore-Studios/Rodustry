--!strict
-- Rodustry: original file (GPL-3.0).
-- The screen of one of the soak's players (tools/soak/client.luau): the game's own renderer, which draws what a camera sees into a draw list as
-- roblox/client/Stage.luau has it, and all that roblox/client/init.client.luau has a client leave out or do later. It is loaded in
-- that client's set of modules.
--
--   sight.begin(options)     as the client's modules have been made
--   sight.frame(ticks)       after the game's update: the world is drawn, or rests
--   sight.look()             what is drawn now from all that was kept, held to the same moment drawn from nothing: what differs, as texts
--
-- What was kept is the renderer's: its trees, the chunks of blocks and of the floor, the shadows, the darkness, the fog, the small map,
-- the belts (Board), the units (Pictures) and the lasers (Lasers). And past the list, the sprites that SpriteFrame has left standing.
local Asks = require("../../src/view/Asks") :: any
local Board = require("../../src/view/Board") :: any
local BoardParts = require("../../roblox/client/render/BoardParts") :: any
local BlockRenderer = require("../../src/core/graphics/BlockRenderer") :: any
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local CrowdUnits = require("../../src/view/CrowdUnits") :: any
local DrawList = require("../../src/view/DrawList") :: any
local Effect = require("../../src/core/entities/Effect") :: any
local Events = require("../../src/core/arc/Events") :: any
local FloorRenderer = require("../../src/core/graphics/FloorRenderer") :: any
local Fonts = require("../../src/core/ui/Fonts") :: any
local FogRenderer = require("../../src/core/graphics/FogRenderer") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local FarUnits = require("../../src/view/FarUnits") :: any
local Horizon = require("../../src/view/Horizon") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local Icon = require("../../src/core/gen/Icon") :: any
local Idle = require("../../src/core/entities/Idle") :: any
local Lasers = require("../../src/view/Lasers") :: any
local LightRenderer = require("../../src/core/graphics/LightRenderer") :: any
local Logic = require("../../src/core/core/Logic") :: any
local Mathf = require("../../src/core/arc/math/Mathf") :: any
local MinimapRenderer = require("../../src/core/graphics/MinimapRenderer") :: any
local OverlayRenderer = require("../../src/core/graphics/OverlayRenderer") :: any
local Pictures = require("../../src/view/Pictures") :: any
local PowerGraphs = require("../../src/view/PowerGraphs") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local Reach = require("../../src/view/Reach") :: any
local Renderer = require("../../src/core/core/Renderer") :: any
local SpriteFrame = require("../../roblox/client/render/SpriteFrame") :: any
local Teams = require("../../src/core/game/Teams") :: any
local TextureRegionDrawable = require("../../src/core/arc/scene/style/TextureRegionDrawable") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local UnitSteps = require("../../src/view/UnitSteps") :: any
local Vars = require("../../src/core/Vars") :: any
local gamefonts = require("../../tests/gamefonts") :: any
local painted = require("./painted")
local recording = require("../../tests/roblox/backend")
local seen = require("./seen")

export type Options = {
	-- The screen, in pixels.
	width: number,
	height: number,
	seed: number,
	-- For how many ticks at most the world isn't drawn (roblox/client/Slow).
	waits: number,
	-- From how many units in view on they go as a crowd (src/view/CrowdUnits), or nil for never.
	crowd: number?,
	-- roblox/client's modules, in this set (tests/roblox/host).
	load: (path: string) -> any,
}

local sight = {}

local options: Options
local Turns: any
local renderer: any
local list: any
local backend: any
local frames: any
local buffers = painted.new()
local rand = Rand.new(0)
local rests, ticks = false, 0
local lastTiles: any = nil
-- Where the camera is on its own, and until when; or nil if it follows the player.
local away: { x: number, y: number }? = nil
local till = 0
local clock = 0
-- Whether the camera stands where it is, for a look.
local still = false

local function no(): boolean
	return false
end

local function silent(fields: { [string]: any }): any
	return setmetatable(fields, {
		__index = function()
			return function() end
		end,
	})
end

local SETTINGS: { [string]: any } = {
	animatedwater = true,
	atmosphere = true,
	blockstatus = true,
	bridgeopacity = 100,
	destroyedblocks = true,
	drawlight = true,
	effects = true,
	hidedisplays = false,
	indicators = true,
	lasersopacity = 100,
	pixelate = false,
	playerindicators = true,
	screenshake = 4,
	showotherbuildplans = true,
	showpings = true,
	showweather = true,
	unitlaseropacity = 100,
	bloom = false,
}

-- A backend that keeps what it is told, with what a board needs of one (roblox/client/render/PartBackend).
local function newBackend(): any
	local to = recording()
	to.AWAY = false
	local create = to.create
	local room = 5000
	function to.create(self: any, look: any): any
		if #to.sprites > room then
			-- It keeps those that are gone.
			local alive = {}
			for _, sprite in to.sprites do
				if sprite.alive then
					table.insert(alive, sprite)
				end
			end
			to.sprites, room = alive, #alive * 2 + 5000
		end
		local sprite = create(self, look)
		sprite.part = sprite
		return sprite
	end
	function to.frameOf(_self: any, _sprite: any, x: number, y: number, level: number, rotation: number): any
		return { x, y, level, rotation }
	end
	function to.lifted(self: any, place: any, levels: number): any
		return if place == self.AWAY then place else { place[1], place[2], place[3] + levels, place[4] }
	end
	-- None waits here.
	function to.spare(self: any, sprite: any)
		self:destroy(sprite)
	end
	-- Turned over nobody sees it, as if it was away.
	function to.backOf(self: any): any
		return self.AWAY
	end
	function to.send(_self: any, parts: { any }, places: { any })
		for i, sprite in parts do
			local at = places[i]
			sprite.shown = at ~= false
			if at then
				sprite.x, sprite.y, sprite.level, sprite.rotation = table.unpack(at)
			end
		end
	end
	return to
end

local function newFrames(to: any): any
	local made: any
	made = SpriteFrame.new(to, {
		-- A place bakes the floor's chunks into images. As sprites they are a thousand each, and more than it lets go of in time.
		floors = {
			see = function(): boolean
				return true
			end,
		},
		boards = function(resolve: any): any
			return BoardParts.new(to, resolve)
		end,
		still = 0.05,
		waiting = 1024,
		ahead = 30,
	})
	return made
end

function sight.begin(given: Options)
	options = given
	rand:setSeed(given.seed)
	for name, value in SETTINGS do
		Core.settings:put(name, value)
	end
	local graphics = Core.graphics
	function graphics.getWidth(): number
		return options.width
	end
	function graphics.getHeight(): number
		return options.height
	end
	list = DrawList.new()
	Core.batch = list
	list:begin()
	-- As init.client.luau has it.
	BlockRenderer.joins, BlockRenderer.later = true, true
	OverlayRenderer.apart = 2
	Teams.LOOKS, Teams.COUNT, UnitSteps.RANKS = 10, 25, 30
	FloorRenderer.dynamic, MinimapRenderer.later = true, true
	FloorRenderer.jumps = true
	DrawList.sees = Reach.sees
	Renderer.drawGroup = Pictures.group
	Turns = given.load("roblox/client/Turns")
	local Detail = given.load("roblox/client/Detail")
	Detail.reset()
	Effect.spares = Detail.spares
	Logic.updateUnits, Logic.updateBuildings, Logic.updateTeamStats =
		Turns.updateUnits, Turns.updateBuildings, Turns.updateTeamStats
	Logic.updateBullets, Logic.updateEffects, Logic.updateAll =
		Turns.updateBullets, Turns.updateEffects, Turns.updateAll
	Logic.updateGraphs = PowerGraphs.update
	NetClient.hears = FarUnits.catch
	CrowdUnits.FROM = options.crowd
	Horizon.ask = function(places: { number })
		Vars.net:send({ call = Asks.INTENT, intent = { type = Asks.INTENT, places = places } }, true)
	end

	renderer = Renderer.new()
	Vars.renderer = renderer
	local input = Vars.control.input
	input.isPlacing, input.isBreaking, input.isRebuildSelecting, input.isUsingSchematic = no, no, no, no
	input.isDroppingItem = no
	input.config = { isShown = no }
	input.logicCutscene = false
	input.selectedUnits = { size = 0 }
	silent(input)
	Vars.ui.hudfrag = silent({
		blockfrag = silent({}),
		shown = function(): boolean
			return true
		end,
	})
	Core.scene.hasKeyboard, Core.scene.hasMouse, Core.scene.hasField = no, no, no
	renderer.enableEffects = true
	backend = newBackend()
	frames = newFrames(backend)
	-- As ClientLoadEvent has it: the others that hear that one want files.
	local cracks = {}
	for size = 1, BlockRenderer.maxCrackSize do
		cracks[size] = {}
		for i = 0, BlockRenderer.crackRegions - 1 do
			cracks[size][i + 1] = Core.atlas:find(`cracks-{size}-{i}`)
		end
	end
	renderer.blocks.cracks = cracks
	renderer:loadFluidFrames()
	-- Conduits cut some of their own from those.
	for _, block in Vars.content:blocks() do
		if block.rotateRegions ~= nil then
			block:load()
		end
	end
	-- As Control has it from the atlas's scale_marker: a world unit has four of a sprite's pixels.
	Draw.sclField = 0.25
	local icon = TextureRegionDrawable.new(Core.atlas:find("warning-icon"))
	Icon.warning, Icon.adminSmall = icon, icon
	Fonts.outline = gamefonts.font("outline", gamefonts.world())
end

-- Reads a finished list as a host does, and begins the next.
local function show()
	buffers:read(list)
	if not Vars.state:isMenu() then
		local camera = Core.camera
		local x, y, width, height = camera.position.x, camera.position.y, camera.width / 2, camera.height / 2
		frames:show(list, x - width, y - height, x + width, y + height, options.width / camera.width, 0)
	end
	list:begin()
end

local function draw(delta: number)
	list.board = list.board or Board.new()
	list.pictures = list.pictures or Pictures.new()
	list.lasers = list.lasers or Lasers.new()
	local before = Time.delta
	Time.delta = delta
	function renderer.draw(own: any)
		getmetatable(own).draw(own)
	end
	local ok, fault = xpcall(renderer.update, debug.traceback, renderer)
	renderer.draw = nil
	Time.delta = before
	if not ok then
		list:abandon()
		error(fault, 0)
	end
	list:finish()
end

-- Where the camera is: with the player, or now and then somewhere else in the world for a while.
local function move()
	local camera, player = Core.camera, Vars.player
	clock += Time.delta
	if clock >= till and not still then
		till = clock + 200 + rand:randomInt(900)
		away = nil
		if rand:randomInt(2) ~= 0 then
			sight.jump()
		end
		renderer:setScale(({ 0.75, 1.5, 2, 3, 4, 6 })[1 + rand:randomInt(5)])
	end
	if away ~= nil then
		camera.position:set(away.x, away.y)
	elseif player ~= nil and not player:dead() then
		camera.position:set(player.x, player.y)
	end
end

-- Puts the camera at some building, at some unit, or anywhere.
function sight.jump()
	local kind, world = rand:randomInt(9), Vars.world
	local group = if kind < 7 then Groups.build elseif kind < 9 then Groups.unit else nil
	if group ~= nil and group:size() > 0 then
		local at = group:index(rand:randomInt(group:size() - 1))
		away = { x = at.x + rand:randomInt(80) - 40, y = at.y + rand:randomInt(80) - 40 }
	else
		away = { x = rand:randomInt(world:unitWidth()), y = rand:randomInt(world:unitHeight()) }
	end
end

function sight.stand(stands: boolean)
	still = stands
	if stands and away == nil then
		away = { x = Core.camera.position.x, y = Core.camera.position.y }
	elseif not stands then
		away, till = nil, 0
	end
end

function sight.zoom(scale: number)
	renderer:setScale(scale)
	renderer.camerascale = renderer.targetscale
end

function sight.frame()
	if Vars.state:isMenu() then
		rests, ticks, lastTiles = false, 0, nil
		list.board, list.pictures, list.lasers = nil, nil, nil
		renderer:update()
		list:finish()
		show()
		return
	end
	move()
	ticks += Time.delta
	local again = not (
		(not rests or ticks < options.waits)
		and lastTiles == Vars.world.tiles
		and list.records == 0
		and renderer.landTime <= 0
	)
	rests = not again
	if again then
		lastTiles = Vars.world.tiles
		local delta = ticks
		ticks = 0
		draw(delta)
		show()
	else
		-- The rest of Renderer.update.
		function renderer.draw() end
		local ok, fault = xpcall(renderer.update, debug.traceback, renderer)
		renderer.draw = nil
		if not ok then
			error(fault, 0)
		end
		Core.camera:update()
		-- What a rest draws goes into the next frame's list.
	end
	Turns.draws = rests and (not Turns.draws or (options.waits > 0 and ticks + Time.delta >= options.waits))
end

-- The box that the camera sees.
local function box(): { number }
	local camera = Core.camera
	local x, y, width, height = camera.position.x, camera.position.y, camera.width / 2, camera.height / 2
	return { x - width, y - height, x + width, y + height }
end

-- What differs, as texts: a kind of difference, a colon, and the thing itself.
function sight.look(): { string }
	local out: { string } = {}
	if Vars.state:isMenu() or list.records ~= 0 then
		return out
	end
	local random = Mathf.rand
	-- Whoever draws by chance has the same luck each time.
	-- And it is another frame: a display is drawn once in each.
	local function lucky()
		Mathf.rand = Rand.new(7)
		Core.graphics:incrementFrameId()
	end
	lucky()
	-- A node that is linked to one outside of the view has its laser there once the camera has moved by a tile, as upstream.
	renderer.blocks.lastCamX = -99
	-- A shaken camera is elsewhere in each picture (Renderer.update), and the one from nothing isn't shaken.
	local shakeTime, shakeIntensity = renderer.shakeTime, renderer.shakeIntensity
	renderer.shakeTime = 0
	draw(0)
	renderer.shakeTime, renderer.shakeIntensity = shakeTime, shakeIntensity
	buffers:read(list)
	local bounds = box()
	local kept = seen.of(list, bounds, renderer)

	-- What a renderer's sprites show of it that has shown all lists before, and one that begins with this one.
	local scale = options.width / Core.camera.width
	frames:show(list, bounds[1], bounds[2], bounds[3], bounds[4], scale, 0)
	for _ = 1, 40 do
		if not frames.pending then
			break
		end
		frames:show(list, bounds[1], bounds[2], bounds[3], bounds[4], scale, 0)
	end
	local anew = newBackend()
	local other = newFrames(anew)
	for _ = 1, 40 do
		other:show(list, bounds[1], bounds[2], bounds[3], bounds[4], scale, 0)
		if not other.pending then
			break
		end
	end
	seen.sprites(backend, anew, bounds, out)
	other:destroy()
	list:begin()

	-- The same from nothing.
	local before = {}
	for _, name in { "blocks", "fog", "minimap", "lights" } do
		before[name] = renderer[name]
	end
	local visible, flags = {}, {}
	for _, tile in Vars.world.tiles do
		local build = tile.build
		if build ~= nil and rawequal(build.tile, tile) then
			visible[build] = build.wasVisible
			flags[build] = { build.visibleFlagsHi, build.visibleFlagsLo }
		end
	end
	local wake, sees, batch = Idle.wake, DrawList.sees, Core.batch
	local fresh = DrawList.new()
	local freshBuffers = painted.new()
	local drop: () -> ()
	local ok, fault = xpcall(function()
		Idle.wake = function() end
		DrawList.sees, Renderer.drawGroup = nil, nil
		FloorRenderer.dynamic, MinimapRenderer.later = false, false
		BlockRenderer.joins, BlockRenderer.later = false, false
		Core.batch = fresh
		fresh:begin()
		drop = Events.collect(function()
			renderer.blocks = BlockRenderer.new()
			renderer.fog = FogRenderer.new()
			renderer.minimap = MinimapRenderer.new()
			renderer.lights = LightRenderer.new()
		end)
		renderer.blocks.cracks, renderer.blocks.brokenFade = before.blocks.cracks, before.blocks.brokenFade
		renderer.blocks:reload()
		-- Only what is in view: a whole floor takes seconds.
		FloorRenderer.dynamic = true
		renderer.blocks.floor:reload()
		renderer.minimap:reset()
		renderer.minimap:updateAll()
		fresh:finish()
		freshBuffers:read(fresh)
		fresh:begin()
		lucky()
		local delta = Time.delta
		Time.delta = 0
		renderer:draw()
		Time.delta = delta
		fresh:finish()
		freshBuffers:read(fresh)
	end, debug.traceback)
	Core.batch = batch
	Idle.wake, DrawList.sees, Renderer.drawGroup = wake, sees, Pictures.group
	FloorRenderer.dynamic, MinimapRenderer.later = true, true
	BlockRenderer.joins, BlockRenderer.later = true, true
	if drop ~= nil then
		drop()
	end
	local blocks, fog, minimap = renderer.blocks, renderer.fog, renderer.minimap
	if ok then
		seen.compare(kept, seen.of(fresh, bounds, renderer), out)
	end
	for name, value in before do
		renderer[name] = value
	end
	-- One that has no update, as a wall, is seen for the first time as it is drawn, upstream too: until then a player who has changed teams has
	-- none on the small map, and no shadow. From nothing all of the team's are.
	local unseen = {}
	for build, was in visible do
		if build.wasVisible ~= was then
			local x, y, half = build.x, build.y, build.block.size * Vars.tilesize / 2
			if
				not was
				and not build.block.update
				and (x + half < bounds[1] or x - half > bounds[3] or y + half < bounds[2] or y - half > bounds[4])
			then
				unseen[build] = true
			elseif not was then
				table.insert(
					out,
					`a building in sight that isn't drawn: {build.block.name} at {build:tileX()}, {build:tileY()}`
				)
			end
			build.wasVisible = was
		end
		build.visibleFlagsHi, build.visibleFlagsLo = flags[build][1], flags[build][2]
	end
	Mathf.rand = random
	if not ok then
		error(fault, 0)
	end
	local function skip(x: number, y: number): boolean
		local tile = Vars.world:tile(x, y)
		return tile ~= nil and tile.build ~= nil and unseen[tile.build] == true
	end
	buffers:compare("shadow", before.blocks.shadows, freshBuffers, blocks.shadows, out, skip)
	buffers:compare("darkness", before.blocks.dark, freshBuffers, blocks.dark, out, skip)
	if Vars.state.rules.fog and Vars.state.rules.staticFog then
		buffers:blurred("fog", before.fog.staticFog, freshBuffers, fog.staticFog, out)
	end
	-- The small map, whose own pixels are done some frames later.
	before.minimap.updateCounter = 100
	before.minimap:update()
	local mine, theirs = before.minimap:getPixmap(), minimap:getPixmap()
	local wrong, first = 0, ""
	for x = 0, theirs.width - 1 do
		for y = 0, theirs.height - 1 do
			if mine:get(x, y) ~= theirs:get(x, y) and not skip(x, theirs.height - 1 - y) then
				wrong += 1
				if wrong == 1 then
					local tile = Vars.world:tile(x, theirs.height - 1 - y)
					first = string.format(
						"%d, %d (%s on %s): %08x, from nothing %08x",
						tile.x,
						tile.y,
						tile:block().name,
						tile:floor().name,
						mine:get(x, y),
						theirs:get(x, y)
					)
				end
			end
		end
	end
	if wrong > 0 then
		table.insert(out, `the small map, {wrong} pixels: {first}`)
	end
	Color.white:set(1, 1, 1, 1)
	return out
end

-- For who measures what grows (Mirror.sizes).
function sight.sizes(): { [string]: number }
	local alive = 0
	for _, sprite in backend.sprites do
		alive += if sprite.alive then 1 else 0
	end
	return { sprites = alive }
end

return sight
